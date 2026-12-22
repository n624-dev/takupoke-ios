import io
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import ci_scope
import localization_test_matrix
import ui_test_manifest as manifest

CHECKS = """import XCTest

extension ApplicationChecks {
    func testFirst() {
        helper()
        XCTAssertTrue(true)
    }

    func testSecond() {
        XCTAssertTrue(true)
    }

    func testThird() {
        nested()
    }

    private func helper() {
        let value = 1
        XCTAssertEqual(value, 1)
    }

    private func nested() {
        helper()
    }

    override func setUp() {
        continueAfterFailure = false
    }

    func testBraces() {
        let text = "{ unbalanced"
        XCTAssertFalse(text.isEmpty) // }
    }

    @MainActor
    func testFourth() {
        XCTAssertTrue(true)
    }
}

let shared = 1
"""


class ScopeRepository:
    """A temporary Git repository holding one UI check file and the real catalogue."""

    def __init__(self):
        self.directory = tempfile.TemporaryDirectory()
        self.root = Path(self.directory.name)
        self.run("init", "-q")
        self.write("tests/ui/ApplicationChecks+Scope.swift", CHECKS)
        self.write("tests/test-catalog.json", (ROOT / "tests/test-catalog.json").read_text(encoding="utf-8"))
        self.write("docs/guide.md", "guide\n")
        self.commit()
        self.base = self.run("rev-parse", "HEAD").strip()

    def run(self, *args):
        return subprocess.check_output(["git", "-c", "user.name=test", "-c", "user.email=test@example.invalid",
                                        *args], cwd=self.root, text=True)

    def write(self, path, text):
        target = self.root / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(text, encoding="utf-8")

    def edit(self, old, new, path="tests/ui/ApplicationChecks+Scope.swift"):
        text = (self.root / path).read_text(encoding="utf-8")
        self.assertion(old in text)
        self.write(path, text.replace(old, new, 1))

    @staticmethod
    def assertion(value):
        if not value:
            raise AssertionError("fixture text not found")

    def commit(self):
        self.run("add", "-A")
        self.run("commit", "-q", "-m", "change")

    def plan(self):
        self.commit()
        fixture_tests = {"testFirst", "testSecond", "testThird", "testBraces", "testFourth"}
        with patch.object(ci_scope, "runnable_tests", return_value=fixture_tests):
            return ci_scope.plan(self.root, "push", self.base, "")

    def close(self):
        self.directory.cleanup()


class ScopeTests(unittest.TestCase):
    def setUp(self):
        self.repository = ScopeRepository()
        self.addCleanup(self.repository.close)

    def test_documentation_runs_no_simulator_job(self):
        self.repository.write("docs/guide.md", "changed\n")
        outputs = self.repository.plan()
        self.assertEqual(outputs["suite"], "none")
        self.assertFalse(outputs["localization"] or outputs["warning_any"] or outputs["manual_any"])
        self.assertFalse(any(outputs[key] for key in ci_scope.APP_JOBS))
        self.assertFalse(outputs["full"])

    def test_test_body_selects_only_that_test(self):
        self.repository.edit("XCTAssertTrue(true)\n    }\n\n    func testThird", "XCTAssertFalse(false)\n    }\n\n    func testThird")
        outputs = self.repository.plan()
        self.assertEqual(outputs["suite"], "selected")
        self.assertEqual(outputs["only_tests"], "testSecond")
        self.assertFalse(outputs["full"])
        self.assertTrue(outputs["localization"])  # A UI test file change still runs its localization jobs.
        self.assertEqual(outputs["localization_tests"], "testSecond")

    def test_helper_change_selects_its_direct_and_indirect_callers(self):
        self.repository.edit("let value = 1", "let value = 2")
        self.assertEqual(self.repository.plan()["only_tests"], "testFirst,testThird")

    def test_setup_and_tests_no_release_job_runs_need_the_full_suite(self):
        self.repository.edit("continueAfterFailure = false", "continueAfterFailure = true")
        outputs = self.repository.plan()
        self.assertEqual(outputs["suite"], "full")
        self.assertIn("setUp is not reached", outputs["reason"])

    def test_tests_no_release_job_runs_need_the_full_suite(self):
        self.repository.edit("let value = 1", "let value = 2")
        self.repository.commit()
        with patch.object(ci_scope, "runnable_tests", return_value={"testFirst"}):
            outputs = ci_scope.plan(self.repository.root, "push", self.repository.base, "")
        self.assertEqual(outputs["suite"], "full")
        self.assertIn("testThird", outputs["reason"])

    def test_braces_in_strings_and_comments_keep_function_spans(self):
        self.repository.edit("XCTAssertFalse(text.isEmpty) // }", "XCTAssertFalse(text.isEmpty) // } changed")
        self.assertEqual(self.repository.plan()["only_tests"], "testBraces")

    def test_deleting_an_attribute_touches_the_following_function(self):
        self.repository.edit("    @MainActor\n    func testFourth", "    func testFourth")
        self.assertEqual(self.repository.plan()["suite"], "full")

    def test_change_outside_any_function_needs_the_full_suite(self):
        self.repository.edit("let shared = 1", "let shared = 2")
        outputs = self.repository.plan()
        self.assertEqual(outputs["suite"], "full")
        self.assertIn("outside a function", outputs["reason"])
        self.assertEqual(outputs["only_tests"], "")
        self.assertTrue(outputs["full"])

    def test_shared_and_unknown_files_need_the_full_suite(self):
        for path in ("Takupoke/NewFeature.swift", "Takupoke/ContentView.swift", "Takupoke/LocalMaterialDatabase+Schema.swift",
                     "tests/ui/ApplicationFixture.swift", "tools/test-app-ui.sh", ".github/workflows/ios-release.yml",
                     "Takupoke/Localizable.xcstrings", "Takupoke.xcodeproj/project.pbxproj"):
            with self.subTest(path=path):
                repository = ScopeRepository()
                self.addCleanup(repository.close)
                repository.write(path, "changed\n")
                outputs = repository.plan()
                self.assertEqual(outputs["suite"], "full")
                self.assertIn(path, outputs["reason"])

    def test_missing_base_and_manual_dispatch_run_everything(self):
        for event, base, suite in (("push", ci_scope.ZERO, ""), ("push", "", ""), ("workflow_dispatch", "", "full"),
                                   ("workflow_dispatch", "", ""), ("workflow_dispatch", "", "auto")):
            with self.subTest(event=event, base=base, suite=suite):
                outputs = ci_scope.plan(self.repository.root, event, base, suite)
                self.assertEqual(outputs["suite"], "full")
                self.assertTrue(all(outputs[key] for key in ci_scope.APP_JOBS))
                self.assertEqual(outputs["warning"]["include"], ci_scope.WARNING_MATRIX)
                self.assertEqual(outputs["evidence"]["include"], ci_scope.EVIDENCE_MATRIX)
                self.assertEqual(outputs["manual"], [manifest.manual_matrix_entry(group) for group in manifest.MANUAL_GROUPS])
                self.assertTrue(outputs["native_parsing"] and outputs["localization"])
                self.assertEqual(outputs["localization_tests"], "")

    def test_auto_dispatch_chooses_from_the_diff(self):
        self.repository.write("docs/guide.md", "changed\n")
        self.repository.commit()
        self.assertEqual(ci_scope.plan(self.repository.root, "workflow_dispatch", self.repository.base, "auto")["suite"],
                         "none")

    def test_dispatch_tests_run_only_the_named_tests_and_areas(self):
        self.repository.write("docs/guide.md", "changed\n")
        self.repository.commit()
        outputs = ci_scope.plan(ROOT, "workflow_dispatch", self.repository.base, "full",
                                " testIPadShowsTheTimetableSidePaneAndLinkColumns, ,testAuthenticationFailureIsVisibleInSettingsAndSetup")
        self.assertEqual((outputs["suite"], outputs["reason"], outputs["full"]), ("selected", "manual selection", False))
        self.assertEqual(outputs["only_tests"],
                         "testAuthenticationFailureIsVisibleInSettingsAndSetup,testIPadShowsTheTimetableSidePaneAndLinkColumns")
        self.assertEqual(outputs["localization_tests"], outputs["only_tests"])
        self.assertFalse(outputs["native_parsing"])
        self.assertIn("ipad-native", [entry["profile"] for entry in outputs["evidence"]["include"]])
        self.assertNotIn("duo-inner", [entry["profile"] for entry in outputs["evidence"]["include"]])
        area = ci_scope.plan(ROOT, "workflow_dispatch", "", "", "syllabus")
        self.assertEqual(area["suite"], "selected")
        self.assertTrue(area["native_parsing"])
        self.assertFalse(area["localization"])
        self.assertEqual(set(area["only_tests"].split(",")),
                         ci_scope.area_tests(ROOT, "syllabus", ci_scope.runnable_tests(localization=False)))
        # Only a dispatch reads the input; pushes keep choosing from the diff.
        self.assertEqual(ci_scope.plan(self.repository.root, "push", self.repository.base, "", "syllabus")["suite"], "none")

    def test_dispatch_can_build_the_widget_alone_or_beside_named_tests(self):
        alone = ci_scope.plan(ROOT, "workflow_dispatch", "", "", "widget")
        self.assertEqual((alone["suite"], alone["widget_build"], alone["only_tests"], alone["full"]), ("selected", True, "", False))
        self.assertFalse(alone["native_parsing"] or alone["localization"] or alone["warning_any"] or alone["evidence_any"]
                         or alone["manual_any"] or any(alone[key] for key in ci_scope.APP_JOBS))
        test = "testAuthenticationFailureIsVisibleInSettingsAndSetup"
        both = ci_scope.plan(ROOT, "workflow_dispatch", "", "", f"{test}, widget")
        self.assertEqual((both["only_tests"], both["widget_build"]), (test, True))
        self.assertFalse(ci_scope.plan(ROOT, "workflow_dispatch", "", "", test)["widget_build"])
        self.assertTrue(ci_scope.plan(ROOT, "workflow_dispatch", "", "full")["widget_build"])

    def test_dispatch_tests_refuse_unknown_names_and_the_shared_area(self):
        for names in ("testNoSuchCheck", "shared", " ", " , ", "testIPadShowsTheTimetableSidePaneAndLinkColumns,typo"):
            with self.subTest(names=names), self.assertRaises(ValueError):
                ci_scope.plan(ROOT, "workflow_dispatch", "", "auto", names)


class AppAreaTests(unittest.TestCase):
    def test_every_app_entry_belongs_to_exactly_one_area(self):
        for entry in sorted((ROOT / "Takupoke").iterdir()):
            with self.subTest(entry=entry.name):
                self.assertIn(ci_scope.app_area(f"Takupoke/{entry.name}"), ci_scope.APP_AREAS)
        with self.assertRaises(ci_scope.Full):
            ci_scope.app_area("Takupoke/UnlistedScreen.swift")

    def test_every_area_runs_release_tests_from_existing_check_files(self):
        runnable = ci_scope.runnable_tests(localization=False)
        for name, area in ci_scope.APP_AREAS.items():
            with self.subTest(area=name):
                tests = ci_scope.area_tests(ROOT, name, runnable)
                if name == "shared":
                    self.assertEqual(tests, set())
                    continue
                self.assertTrue(tests)
                self.assertLessEqual(set(area["tests"]), tests)

    def change(self, path, checks=()):
        repository = ScopeRepository()
        self.addCleanup(repository.close)
        for check in checks:
            repository.write(f"tests/ui/{check}", (ROOT / "tests/ui" / check).read_text(encoding="utf-8"))
        repository.write(path, "original\n")
        repository.commit()
        repository.base = repository.run("rev-parse", "HEAD").strip()
        repository.write(path, "changed\n")
        repository.run("add", "-A")
        repository.run("commit", "-q", "-m", "change")
        return ci_scope.plan(repository.root, "push", repository.base, "")

    def test_a_screen_change_runs_its_area_on_both_os(self):
        area = ci_scope.APP_AREAS["timetable"]
        outputs = self.change("Takupoke/TimetableView+Cards.swift", area["checks"])
        self.assertEqual(outputs["suite"], "selected")
        selected = set(outputs["only_tests"].split(","))
        self.assertIn("testVoiceOverReadsTimetableCard", selected)
        self.assertIn("testPreparedWeeksMoveContinuouslyAndKeepTheirHeadersStable", selected)
        self.assertLessEqual(set(area["tests"]), selected)
        self.assertNotIn("testRecoveryModelRuntimeFailureCanRetry", selected)
        self.assertTrue(outputs["native_parsing"])  # swift test runs every unit test of the app.
        self.assertFalse(outputs["full"])
        # 2026-12-19 user decision: an app area never starts the localization jobs.
        self.assertFalse(outputs["localization"])
        self.assertEqual(outputs["localization_tests"], "")
        self.assertLessEqual(selected, ci_scope.runnable_tests(localization=False))
        self.assertFalse(any(test.startswith(("testNativeLocalized", "testNativeIPad")) for test in selected))
        app, warning, evidence, manual = ci_scope.entries(selected)
        for ios in (26, 27):
            self.assertTrue(any(app[key] for key, (version, _) in ci_scope.APP_JOBS.items() if version == ios)
                            or any(entry["ios"] == ios for entry in warning))

    def test_pdf_and_recovery_also_run_the_manual_cases(self):
        outputs = self.change("Takupoke/PDFSchoolParser.swift", ci_scope.APP_AREAS["pdf-recovery"]["checks"])
        self.assertEqual(outputs["suite"], "selected")
        self.assertTrue(outputs["native_parsing"])
        self.assertEqual(outputs["manual"], [manifest.manual_matrix_entry(group) for group in manifest.MANUAL_GROUPS])

    def test_an_area_without_its_check_file_needs_the_full_suite(self):
        outputs = self.change("Takupoke/SettingsView.swift")
        self.assertEqual(outputs["suite"], "full")
        self.assertIn("missing", outputs["reason"])


class SelectionTests(unittest.TestCase):
    def test_jobs_follow_the_selected_tests_on_both_os(self):
        test = manifest.SHARDS["W2"][0]
        app, warning, evidence, manual = ci_scope.entries({test})
        self.assertFalse(any(app.values()))
        self.assertEqual([(entry["ios"], entry["shard"]) for entry in warning], [(26, "W2"), (27, "W2")])
        self.assertEqual(manual, [])
        # A selected case runs its whole group (2026-12-20): one build and simulator for the group.
        case = manifest.MANUAL_CASES[0]
        group = next(name for name, cases in manifest.MANUAL_GROUPS.items() if case in cases)
        self.assertEqual(ci_scope.entries({case})[3], [manifest.manual_matrix_entry(group)])
        self.assertEqual(manifest.manual_matrix_entry(group)["group"], group)
        self.assertIn(case, [value for key, value in manifest.manual_matrix_entry(group).items() if key != "group"])
        app, *_ = ci_scope.entries({manifest.SHARDS["A"][0]})
        self.assertEqual({key for key, value in app.items() if value}, {"app_27_a", "app_26_a"})

    def test_matrix_lists_cover_every_evidence_profile_and_probe(self):
        groups = manifest.probe_groups()
        self.assertEqual(len({entry["profile"] for entry in ci_scope.EVIDENCE_MATRIX}), 7)
        self.assertTrue(all(entry["probe"] in groups for entry in ci_scope.EVIDENCE_MATRIX))
        # Only the iPhone Duo leaves the release toolchain: XCUIHinge needs Xcode and iOS 27.3 (#252).
        self.assertEqual({entry["profile"]: entry["sdk"] for entry in ci_scope.EVIDENCE_MATRIX if "sdk" in entry},
                         {"duo-inner": "27.3"})
        self.assertEqual({f"Warning evidence / {entry['profile']}" for entry in ci_scope.EVIDENCE_MATRIX},
                         __import__("release_gate").WARNING_EVIDENCE_JOBS)

    def test_runner_filter_keeps_only_chosen_tests_and_refuses_an_empty_job(self):
        tests = manifest.SHARDS["A"][:3]
        self.assertEqual(manifest.only_selected(tests, ""), tuple(tests))
        self.assertEqual(manifest.only_selected(tests, tests[1] + ",other"), (tests[1],))
        with self.assertRaises(SystemExit):
            manifest.only_selected(tests, "other")
        with patch.dict(os.environ, {"TKPK_UI_ONLY_TESTS": tests[2]}):
            self.assertEqual(manifest.only_selected(tests), (tests[2],))

    def test_localization_matrix_keeps_only_jobs_running_a_chosen_test(self):
        jobs = localization_test_matrix.matrix()
        self.assertEqual(localization_test_matrix.selected(jobs, ""), jobs)
        case = manifest.MANUAL_CASES[0]
        kept = localization_test_matrix.selected(jobs, case)
        group = next(name for name, cases in manifest.MANUAL_GROUPS.items() if case in cases)
        self.assertEqual({job["case"] for job in kept}, {group})
        self.assertEqual({job["name"] for job in kept}, {f"localization-{ios}-manual-{group}" for ios in (26, 27)})
        self.assertEqual({job["ios"] for job in kept}, {26, 27})
        self.assertEqual(localization_test_matrix.selected(jobs, "testDoesNotExist"), [])

    def test_outputs_are_single_line_github_values(self):
        stream = io.StringIO()
        ci_scope.write(ci_scope.plan(ROOT, "workflow_dispatch", "", "full"), stream)
        lines = stream.getvalue().splitlines()
        self.assertIn("suite=full", lines)
        self.assertIn("full=true", lines)
        self.assertIn("only_tests=", lines)
        self.assertTrue(any(line.startswith("warning={\"include\":[") for line in lines))


if __name__ == "__main__":
    unittest.main()
