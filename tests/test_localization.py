"""Validate catalog data, compiled bundle resources, and bilingual CI selection."""
from collections import Counter
import json
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import sys
import tempfile
import unittest
from test_manual_input_lifecycle import block

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import check_localization as check
import localization_test_matrix as native_jobs
from localization_source_checks import checked_sources
import review_ui_warning_evidence as review
from ui_test_manifest import MANUAL_UPLOAD_SLOTS, probe_groups
from ui_warning_evidence import checkpoints


def unit(value):
    return {"stringUnit": {"value": value, "state": "translated"}}


def write_plist(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(plistlib.dumps(data))


class LocalizationChecks(unittest.TestCase):
    def setUp(self):
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory()))

    def test_school_countdown_fixture_saves_the_exact_notification_day(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift required for the school countdown fixture")
        app = ROOT / "Takupoke"
        fixture = (ROOT / "tests/ui/ApplicationFixture+NotificationAcceptance.swift").read_text(encoding="utf-8")
        constants = "\n".join(line for line in fixture.splitlines()
                              if any(f"let {name} =" in line for name in
                                     ("schoolTitle", "countdownID", "countdownFireKey", "countdownIdentifierKey")))
        school_day = block((app / "TimetableDaySchedule.swift").read_text(encoding="utf-8"), "static func schoolDay(at date:")
        probe = self.root / "SchoolCountdownProbe.swift"
        probe.write_text(f"""
import Foundation

enum TimetableDaySchedule {{
    {school_day}
}}

@main @MainActor enum SchoolCountdownProbe {{
{constants}
    {block(fixture, "static func seedSchoolCountdown(")}

    static func main() throws {{
        let base = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        defer {{
            UserDefaults.standard.removeObject(forKey: countdownFireKey)
            UserDefaults.standard.removeObject(forKey: countdownIdentifierKey)
        }}
        try seedSchoolCountdown(in: base)
        let fire = UserDefaults.standard.object(forKey: countdownFireKey) as! Date
        let day = TimetableDaySchedule.schoolDay(at: fire)
        let store = try SchoolEventsStore(root: base.appendingPathComponent("SchoolEventsAPI"))
        let saved = try store.loadAll()[day.schoolYear]!
        let event = saved.payload.identifiedEvents!.onlyElement()
        precondition(event.ranges.onlyElement() == .init(startDate: day.iso8601, endDate: day.iso8601))
        let registration = try CountdownStore(root: base).load().registrations.onlyElement()
        guard case let .school(reference, dates, _) = registration.target else {{ preconditionFailure("Expected school event") }}
        precondition(dates.ranges.onlyElement() == .init(start: day, end: day))
        precondition(reference == .init(year: day.schoolYear, eventID: event.eventId))
        precondition(dates.title == event.title)
        let reminder = registration.preferences.reminders.onlyElement()
        precondition(reminder.daysBefore == 0 && reminder.fireDate(start: dates.start) == fire)
    }}
}}

private extension Array {{
    func onlyElement() -> Element {{
        precondition(count == 1)
        return self[0]
    }}
}}
""", encoding="utf-8")
        countdown = (app / "Countdown.swift").read_text(encoding="utf-8")
        countdown_models = self.root / "Countdown.swift"
        countdown_models.write_text(countdown.replace(block(countdown, "static func classExamInputIssue("), "", 1),
                                    encoding="utf-8")
        events = (app / "SchoolEventsAPI.swift").read_text(encoding="utf-8")
        event_models = self.root / "SchoolEventsAPI.swift"
        # The PDF projection and selected-class diagnostic are independent of the stored event and its reminder.
        event_models.write_text(events.replace(block(events, "var projectedEvents:"), "", 1), encoding="utf-8")
        dependencies = [app / name for name in ("SchoolDate.swift", "SchoolDataRetention.swift",
                        "SchoolEventsSourceStatus.swift", "SchoolEventsStore.swift")]
        binary = self.root / self.root.name
        # This probe is one small module. Compile unoptimized in one front-end job
        # to avoid reloading Foundation and the shared types for each primary file.
        subprocess.run(
            [compiler, "-whole-module-optimization", "-Onone", "-o", binary,
             probe, countdown_models, event_models, *dependencies],
            check=True, timeout=60,
        )
        subprocess.run([binary, self.root], check=True, timeout=10)

    def catalog(self, key, ja, en):
        file = self.root / "Localizable.xcstrings"
        contents = {"sourceLanguage": "ja", "version": "1.0", "strings": {
            key: {"comment": "A fictional application label.", "localizations": {"en": en, "ja": ja}},
        }}
        file.write_text(json.dumps(contents), encoding="utf-8")
        return check.check_catalog(file, [("時間割", "Timetable", ["Schedule"]), ("設定", "Settings", [])])[1]

    def test_placeholder_roles_types_and_positions_are_preserved(self):
        key = "%lld日、%@"
        self.assertEqual(self.catalog(key, unit(key), unit("%2$@ across %1$lld days")), [])
        for en in ("%@ days", "%2$lld, %1$@", "%1$lld, %@", "%3$lld, %2$@", "%lld days, %@, %@"):
            with self.subTest(en=en):
                self.assertTrue(self.catalog(key, unit(key), unit(en)))

    def test_plural_forms_require_singular_plural_and_original_numeric_types(self):
        key = "%lld件"
        def variation(**forms):
            return {"variations": {"plural": {kind: unit(value) for kind, value in forms.items()}}}
        self.assertFalse(self.catalog(key, unit(key), variation(one="%lld item", other="%lld items")))
        self.assertTrue(self.catalog(key, unit(key), variation(other="%lld items")))
        self.assertTrue(self.catalog(key, unit(key), variation(one="%lld items", other="%lld items")))
        self.assertTrue(self.catalog(key, unit(key), variation(one="%@ item", other="%lld items")))
        self.assertTrue(self.catalog(key, variation(one="%lld件", other="%lld件"), unit("%lld items")))

    def test_multiple_plural_variables_have_distinct_correct_positions(self):
        def rule(argument):
            return {"argNum": argument, "formatSpecifier": "lld", "variations": {"plural": {
                "one": unit("%lld item"), "other": unit("%lld items"),
            }}}
        key = "%lld件・%lld日"
        english = unit("%#@days@ with %#@items@") | {"substitutions": {"days": rule(2), "items": rule(1)}}
        self.assertFalse(self.catalog(key, unit(key), english))
        english["substitutions"]["days"]["argNum"] = 1
        self.assertTrue(self.catalog(key, unit(key), english))
        english["substitutions"]["days"]["argNum"] = 2
        english["stringUnit"]["value"] = "%#@days@ with %#@items@ and %#@items@"
        self.assertTrue(self.catalog(key, unit(key), english))

    def test_english_glossary_american_spelling_and_missing_localizations(self):
        self.assertTrue(self.catalog("時間割を表示", unit("時間割を表示"), unit("Show Schedule")))
        self.assertTrue(self.catalog("設定", unit("設定"), unit("Preferences")))
        self.assertTrue(self.catalog("色", unit("色"), unit("Colour")))
        self.assertTrue(self.catalog("設定", unit("設定"), {}))
        self.assertTrue(self.catalog("文言", unit("文言"), unit("Plain English 文字")))
        key = "「全」の対象クラスを確認し、この行に入力してください。"
        self.assertFalse(self.catalog(key, unit(key), unit("Check the classes included in “全.”")))
        self.assertTrue(self.catalog(key, unit(key), unit("Check the classes included in “全” and 名前.")))

    def test_labels_quoted_from_the_public_syllabus_keep_its_words(self):
        document = self.root / "localization.md"
        document.write_text("""## 英語統一用語集
### シラバスの項目
| 日本語 | 英語 |
|---|---|
| 担当教員 | Instructor |
### 同じ概念に使わない語
| 概念 | 統一する用語 | 同じ意味では使用しない用語 |
|---|---|---|
| 教員 | Teacher | Instructor |
""", encoding="utf-8")
        terms = check.glossary(document)
        self.assertEqual(list(check.english_errors("担当教員", "Instructor", terms)), [])
        self.assertTrue(list(check.english_errors("担当教員", "Teacher", terms)))
        # Only those labels: every other text follows the common terms.
        self.assertTrue(list(check.english_errors("担当教員を表示", "Show Instructor", terms)))
        self.assertTrue(list(check.english_errors("教員", "Instructor", terms)))

    def test_duplicate_json_keys_are_rejected(self):
        path = self.root / "Localizable.xcstrings"
        path.write_text('{"sourceLanguage":"ja","sourceLanguage":"en"}', encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "repeated JSON key"):
            check.read_json(path)

    def test_literal_audit_covers_localizable_verbatim_and_state_inputs(self):
        source = self.root / "Screen.swift"
        source.write_text(r'''
            Text("設定")
            Text("Unregistered English")
            Text(ready ? "First missing branch" : "Second missing branch")
            let title: LocalizedStringKey = "Missing declared resource"
            if "要確認" == status.label { }
            Text(verbatim: "学校由来")
            Text(String("Wrong literal overload"))
            Text("\(count) / 4")
            Text("\(heading)　\(detail)")
            Button("\(name)に保存") { }
            label.text = "Hardcoded UIKit copy"
            Text("\(String(localized: "Missing nested translation"))")
            let _ = NSLocalizedString("%@\u{3000}%@", comment: "Checked English and Japanese format")
            if status.title == "未確認" { }
            if message == String(localized: "更新待ち") { }
            // Text("Ignored comment")
            /* /* nested */ Text("Ignored block") */
        ''', encoding="utf-8")
        allowed = [dict(file=source.name, role="Text:verbatim", literal="学校由来", kind="school",
                        reason="The parser's exact outgoing source label.")]
        issues = "\n".join(checked_sources(self.root, allowed, {"設定", "<arg>に保存", "更新待ち", "%@　%@"}))
        for value in ("Unregistered English", "Wrong literal overload", "Hardcoded UIKit copy",
                      "state-comparison", "localized-state-comparison", "Missing nested translation",
                      "First missing branch", "Second missing branch", "Missing declared resource", "要確認",
                      r"'<arg>\u3000<arg>'"):
            self.assertIn(value, issues)
        for value in ("学校由来", "設定", "<arg>に保存", "Ignored", " / 4", "%@　%@"):
            self.assertNotIn(value, issues)
        source.write_text('Text("設定")', encoding="utf-8")
        self.assertIn("unused localization exclusion", next(checked_sources(self.root, allowed, {"設定"})))

    def test_compiled_resources_require_native_fallback_identity_and_both_languages(self):
        catalogs = {"Localizable": {"ホーム": {"localizations": {"ja": unit("ホーム"), "en": unit("Home")}}},
                    "InfoPlist": {"CFBundleDisplayName": {"localizations": {"ja": unit("たくポケ"), "en": unit("Takupoke")}}}}
        info = dict(CFBundleDevelopmentRegion="ja", UIDeviceFamily=[1, 2],
                    UISupportedInterfaceOrientations=check.APPROVED_ORIENTATIONS)
        write_plist(self.root / "Info.plist", info)
        write_plist(self.root / "ja.lproj/Localizable.strings", {"ホーム": "ホーム"})
        write_plist(self.root / "en.lproj/Localizable.strings", {"ホーム": "Home"})
        write_plist(self.root / "ja.lproj/InfoPlist.strings", {"CFBundleDisplayName": "たくポケ"})
        write_plist(self.root / "en.lproj/InfoPlist.strings", {"CFBundleDisplayName": "Takupoke"})
        self.assertEqual(check.check_app(self.root, catalogs), [])
        write_plist(self.root / "Info.plist", info | {"CFBundleDevelopmentRegion": "en", "UIDeviceFamily": [1]})
        write_plist(self.root / "en.lproj/Localizable.strings", {"ホーム": "ホーム"})
        self.assertEqual(len(check.check_app(self.root, catalogs)), 3)

    def test_empty_settings_and_live_loading_have_bilingual_release_checkpoints(self):
        catalog = json.loads((Path(__file__).resolve().parent / "ui-warning-evidence.json").read_text())
        scenes = {
            "localized-class-settings", "localized-syllabus-department", "localized-timetable-target-classes",
            "localized-main-color-menu", "localized-link-opening-menu", "localized-main-color-saved",
            "localized-link-opening-saved", "localized-empty-home-class", "localized-first-links",
            "localized-empty-hidden-links", "localized-empty-timetable", "localized-empty-school-events",
            "localized-empty-countdown", "localized-empty-countdown-school-events", "localized-empty-setup-data",
            "localized-empty-setup-files", "localized-empty-setup-class", "localized-empty-setup-onedrive", "localized-school-events-detail",
            "localized-license-zipfoundation", "localized-license-schedule-csv", "localized-license-grdb",
            "events-fetch-in-progress", "recovery-work-in-progress",
        }
        registered = checkpoints()
        self.assertTrue(scenes <= set(catalog["requiredCheckpoints"]))
        groups = probe_groups()
        owners = {registered[scene][0] for scene in scenes if registered[scene][0].startswith("testNative")}
        for lang in ("ja", "en"):
            for ios in (26, 27):
                jobs = [job for job in native_jobs.matrix() if job["language"] == lang and job["ios"] == ios
                        and job["name"].startswith(f"localization-{ios}-screens-")]
                self.assertEqual(len(jobs), 1)
                self.assertTrue(owners <= set(groups[jobs[0]["probe"]]))

    def test_native_matrix_selects_each_registered_evidence_owner_in_english(self):
        matrix = native_jobs.matrix()
        groups = probe_groups()
        self.assertEqual(len({job["name"] for job in matrix}), len(matrix))
        # A grouped manual job uploads one artifact per case of its group (2026-12-20).
        # A bundled job uploads one artifact per part, in order (2026-12-20).
        cases = [f"case{index}" for index in range(1, MANUAL_UPLOAD_SLOTS + 1)]
        parts = [f"part{index}" for index in range(1, native_jobs.PART_SLOTS + 1)]
        uploaded = [job[key] for job in matrix if not job["case"] for key in parts if job[key]] + [
            f"localization-{job['ios']}-manual-{job[key]}" for job in matrix if job["case"]
            for key in cases if job[key]]
        self.assertEqual(len(uploaded), len(set(uploaded)))
        self.assertEqual(set(review.LOCALIZED_ARTIFACTS), set(uploaded))
        for job in matrix:
            if job["case"]:
                self.assertEqual(tuple(filter(None, (job[key] for key in cases))), native_jobs.job_tests(job))
                self.assertEqual(job["parts"], "")
            else:
                self.assertEqual([name for name, _ in native_jobs.job_parts(job)], [job[key] for key in parts if job[key]])
        required = {test for test, _ in checkpoints().values() if not test.startswith(("testNative", "testIPad", "testDuo"))}
        for ios in (26, 27):
            counts = Counter(test for job in matrix
                             if job["language"] == "en" and job["ios"] == ios and job["device"] == "iPhone 16"
                             for test in native_jobs.job_tests(job, groups)
                             if test in required)
            self.assertEqual(counts, Counter(required))

    def test_bundled_parts_share_one_device_setup_and_need_nothing_else_before_boot(self):
        workflow = (ROOT / ".github/workflows/ios-localization.yml").read_text(encoding="utf-8")
        self.assertIn("TKPK_UI_PARTS: ${{ matrix.parts }}", workflow)
        for index in range(1, native_jobs.PART_SLOTS + 1):
            self.assertIn(f"warning-evidence-${{{{ matrix.part{index} }}}}-attempt-", workflow)
        artifacts = {job["name"]: job for job in native_jobs.artifact_jobs()}
        bundled = [job for job in native_jobs.matrix() if len(native_jobs.job_parts(job)) > 1]
        self.assertEqual(len(bundled), len(native_jobs.BUNDLES))
        preferred = {"localization-settings", "localization-notification-language-change"}
        for job in bundled:
            probes = [probe for _, probe in native_jobs.job_parts(job)]
            for name, probe in native_jobs.job_parts(job):
                self.assertEqual(artifacts[name]["probe"], probe)
                for key in native_jobs.SHARED:
                    self.assertEqual(artifacts[name][key], job[key])
                phases = subprocess.run([sys.executable, "-B", str(ROOT / "tools/ui_test_manifest.py"), "--shard", "all",
                                         "--relaunch-probe", "--probe-case", probe, "--mode", "phases"],
                                        cwd=ROOT, capture_output=True, text=True, check=True).stdout.split()
                self.assertEqual(phases, ["remaining"])
            # Only parts that all need the same preferred languages before boot share a simulator.
            self.assertIn(len(preferred & set(probes)), (0, len(probes)))
        groups = probe_groups()
        chosen = groups["localization-notification-background"][0]
        kept = native_jobs.selected(native_jobs.matrix(), chosen)
        for job in kept:
            if not job["case"]:
                self.assertTrue(all(chosen in groups[probe] for _, probe in native_jobs.job_parts(job)))

    def test_notification_and_language_switch_own_required_gui_artifacts(self):
        matrix = {job["name"]: job for job in native_jobs.artifact_jobs()}
        probes = review.DEDICATED_NATIVE_PROBES
        self.assertEqual(len(probes), 6)
        self.assertEqual({(matrix[key]["ios"], matrix[key]["language"]) for key in review.BACKGROUND_NOTIFICATION_ARTIFACTS},
                         {(26, "ja"), (26, "en"), (27, "ja"), (27, "en")})
        for artifact, probe in probes.items():
            job = matrix[artifact]
            self.assertEqual((job["probe"], job["frontend"], job["device"], job["case"]), (probe, "gui", "iPhone 16", ""))
            checks = [record for test, record in checkpoints().values() if test in probe_groups()[probe]]
            self.assertEqual(len(checks), 2)
            if probe in review.SWITCH_LANGUAGE_PROBES:
                self.assertEqual({entry["nativeAppLanguage"] for entry in checks}, {"ja", "en"})


if __name__ == "__main__":
    unittest.main()
