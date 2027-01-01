"""Contracts for owned XCTest captures and the release review gate."""
import argparse
import base64
import hashlib
import io
import json
from pathlib import Path
import re
import sys
import struct
import subprocess
import tempfile
import unittest
from contextlib import redirect_stdout
from unittest.mock import patch
import zipfile
import zlib

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import ci_scope
import review_ui_warning_evidence as review
import ui_test_manifest
import ui_warning_evidence as evidence

def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))


def fixture_png(width, height):
    return (evidence.PNG_START + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 0, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(b"\0" * (width + 1) * height)) + evidence.PNG_END)


PNG = fixture_png(300, 600)
COMMIT = "a" * 40
TEST = "testRetentionMarkerRecoversAutomaticallyAndPreservesOriginals"
CAPTURE = "retention-recovered-dialog"


class ScreenshotEvidenceTests(unittest.TestCase):
    def setUp(self):
        self.scratch = self.enterContext(tempfile.TemporaryDirectory())
        self.root = Path(self.scratch)
        self.export = self.root / "export"
        self.export.mkdir()
        self.result = self.root / "result"
        self.result.mkdir()
        self.png = self.export / "0_OWNED.png"
        self.png.write_bytes(PNG)
        self.attachment = {"suggestedHumanReadableName": f"takupoke-warning--{CAPTURE}.png",
                           "exportedFileName": self.png.name}
        self.unrelated = {"suggestedHumanReadableName": "Test Runner Diagnostics", "exportedFileName": "../../unsafe"}

    def export_fixture(self, entries=None, test=TEST, *, profile="ja", label="Observed fictional label",
                       omit_label=False, receipt_override=None):
        attachments = [self.attachment, self.unrelated] if entries is None else list(entries)
        registered = {match[1] for attachment in attachments
                      if (match := evidence.SCREENSHOT.fullmatch(attachment["suggestedHumanReadableName"]))}
        if not omit_label:
            settings = evidence.language_settings(profile)
            for checkpoint in registered:
                metadata = {"label": label, "sha256": hashlib.sha256(self.png.read_bytes()).hexdigest(),
                            "nativeLocale": (f"{settings['appLanguage']}|{settings['locale']}|"
                                             f"{settings['locale'][-2:]}|{settings['requestedLanguage']}")} | (receipt_override or {})
                name = f"{checkpoint}.json"
                (self.export / name).write_text(json.dumps(metadata), encoding="utf-8")
                attachments.append({"suggestedHumanReadableName": f"takupoke-label--{checkpoint}.json",
                                    "exportedFileName": name})
        manifest = [{"testIdentifier": f"ApplicationChecks/{test}()", "attachments": attachments}]
        (self.export / "manifest.json").write_text(json.dumps(manifest))

    def collect(self):
        return evidence.export_checkpoints(self.export, self.result, {TEST}, evidence.checkpoints(), "large")

    def test_only_the_registered_synthetic_png_is_exported(self):
        self.export_fixture()
        [capture] = self.collect()
        self.assertEqual(capture["id"], CAPTURE)
        self.assertEqual(capture["test"], TEST)
        self.assertEqual(capture["textSize"], "large")
        self.assertEqual(capture["label"], "Observed fictional label")
        self.assertEqual(capture["locale"], "ja_JP")
        self.assertEqual(capture["sha256"], hashlib.sha256(PNG).hexdigest())
        self.assertEqual(list(self.result.iterdir()), [self.result / capture["file"]])
        self.assertEqual((self.result / capture["file"]).read_bytes(), PNG)

    def test_a_case_attested_by_its_deferred_retry_is_skipped_not_rejected(self):
        self.export_fixture()
        with self.assertRaisesRegex(ValueError, "Unregistered evidence"):
            evidence.export_checkpoints(self.export, self.result, {"testOther"}, evidence.checkpoints(), "large")
        self.assertEqual(evidence.export_checkpoints(self.export, self.result, {"testOther"}, evidence.checkpoints(),
                                                     "large", excluded=frozenset({TEST})), [])

    def test_native_attachment_suffix_preserves_the_checkpoint_owner_and_text_size(self):
        checkpoint = "week-narrow-header-accessibility"
        text_size = "accessibility-extra-extra-extra-large"
        registered = evidence.checkpoints()
        test, _ = registered[checkpoint]
        native_attachment = self.attachment | {
            "suggestedHumanReadableName": f"takupoke-warning--{checkpoint}--{text_size}_42_"
                                         "01234567-89AB-4CDE-8FAB-0123456789CD.png",
        }
        self.export_fixture([native_attachment], test=TEST)
        with self.assertRaisesRegex(ValueError, "Unregistered evidence for a selected test"):
            evidence.export_checkpoints(self.export, self.result, {test, TEST}, registered, "large")
        self.export_fixture([native_attachment | {
            "suggestedHumanReadableName": native_attachment["suggestedHumanReadableName"].replace(text_size, "large"),
        }], test=test)
        with self.assertRaisesRegex(ValueError, "Unexpected Dynamic Type override"):
            evidence.export_checkpoints(self.export, self.result, {test}, registered, "large")
        self.export_fixture([native_attachment], test=test)
        [capture] = evidence.export_checkpoints(self.export, self.result, {test}, registered, "large")
        self.assertEqual((capture["id"], capture["test"], capture["textSize"]), (checkpoint, test, text_size))
        self.assertEqual(capture["file"], f"{test}--{checkpoint}--{text_size}.png")
        self.assertEqual((self.result / capture["file"]).read_bytes(), PNG)

    def test_native_attachment_suffix_rejects_non_index_uuid_forms(self):
        uuid = "01234567-89ab-4cde-8fab-0123456789cd"
        for suffix in (f"_{uuid}.png", f"_-1_{uuid}.png", f"_four_{uuid}.png", f"_1_{uuid[:-1]}.png",
                       f"_1_{uuid}.jpg", f"_1_{uuid}.png.bak", f".png_1_{uuid}.png", f"_1_../{uuid}.png"):
            with self.subTest(suffix=suffix):
                self.export_fixture([self.attachment | {
                    "suggestedHumanReadableName": f"takupoke-warning--{CAPTURE}{suffix}",
                }])
                with self.assertRaisesRegex(ValueError, "Malformed named evidence attachment"):
                    self.collect()

    def test_unknown_checkpoint_unselected_test_and_unsafe_paths_fail_closed(self):
        variations = ((self.attachment | {"suggestedHumanReadableName": "takupoke-warning--unregistered.png"}, TEST),
                      (self.attachment, "testWrongCase"),
                      (self.attachment | {"exportedFileName": "../0_OWNED.png"}, TEST))
        for attachment, test in variations:
            with self.subTest(attachment=attachment, test=test):
                self.export_fixture([attachment], test)
                with self.assertRaises(ValueError):
                    self.collect()

    def test_duplicate_checkpoint_fails(self):
        self.export_fixture([self.attachment, self.attachment | {
            "suggestedHumanReadableName": f"takupoke-warning--{CAPTURE}_0_01234567-89ab-4cde-8fab-0123456789cd.png",
        }])
        with self.assertRaisesRegex(ValueError, "Duplicate"):
            self.collect()

    def test_default_checkpoints_reject_an_unexpected_text_size_override(self):
        self.export_fixture([self.attachment | {
            "suggestedHumanReadableName": f"takupoke-warning--{CAPTURE}--small.png"}])
        with self.assertRaisesRegex(ValueError, "Unexpected Dynamic Type override"):
            self.collect()

    def test_bad_png_never_becomes_evidence(self):
        self.export_fixture()
        self.png.write_bytes(PNG[:-1])
        with self.assertRaisesRegex(ValueError, "bounded PNG"):
            self.collect()

    def test_middle_corruption_is_rejected_even_with_an_intact_header_and_end(self):
        changed = bytearray(PNG)
        changed[60] ^= 1
        with self.assertRaisesRegex(ValueError, "damaged"):
            evidence.png_dimensions(bytes(changed))

    def test_real_sized_notice_crop_passes_collection_and_archive_review(self):
        checkpoint = "week-warning-collapsed-crop"
        registered = evidence.checkpoints()
        test, _ = registered[checkpoint]
        crop = fixture_png(670, 88)  # 44 pt disclosure on a 2x display.
        self.png.write_bytes(crop)
        self.export_fixture([self.attachment | {
            "suggestedHumanReadableName": f"takupoke-warning--{checkpoint}.png",
        }], test=test)
        [capture] = evidence.export_checkpoints(self.export, self.result, {test}, registered, "large")
        self.assertEqual((capture["width"], capture["height"]), (670, 88))
        result = self.make_archive(capture=capture, png=crop, tests=[test])
        _, observed = review.inspect_archive(result, commit=COMMIT, run_id=123, attempt=2, major=26)
        self.assertEqual(observed, [(checkpoint, 26, "light", "large", "iPhone 16", "ja")])

        self.export_fixture()
        with self.assertRaisesRegex(ValueError, "invalid dimensions"):
            self.collect()
        with self.assertRaisesRegex(ValueError, "invalid dimensions"):
            evidence.png_dimensions(fixture_png(670, 1), element_crop=True)
        forged = capture | {"id": CAPTURE, "test": TEST, "file": f"{TEST}--{CAPTURE}--large.png"}
        forged.update(registered[CAPTURE][1])
        result = self.make_archive(capture=forged, png=crop, tests=[TEST])
        with self.assertRaisesRegex(ValueError, "invalid dimensions"):
            review.inspect_archive(result, commit=COMMIT, run_id=123, attempt=2, major=26)

    def test_switched_notifications_bind_each_native_locale_png_and_exact_probe(self):
        registered = evidence.checkpoints()
        checkpoints = {"localized-countdown-pending-english": "en|en_US|US|en",
                       "localized-countdown-delivered-japanese": "ja|en_US|US|en"}
        test, _ = registered[next(iter(checkpoints))]
        captures = []
        for checkpoint, receipt in checkpoints.items():
            attachment = self.attachment | {"suggestedHumanReadableName": f"takupoke-warning--{checkpoint}.png"}
            for invalid in ("ja|ja_JP|JP|ja", ("ja" if receipt.startswith("en") else "en") + receipt[2:]):
                self.export_fixture([attachment], test=test, receipt_override={"nativeLocale": invalid})
                with self.assertRaisesRegex(ValueError, "invalid observed label"):
                    evidence.export_checkpoints(self.export, self.result, {test}, registered, "large")
            self.export_fixture([attachment], test=test, receipt_override={"nativeLocale": receipt})
            [capture] = evidence.export_checkpoints(self.export, self.result, {test}, registered, "large")
            self.assertEqual(capture["nativeLocale"], receipt)
            self.assertEqual(capture["nativeAppLanguage"], receipt[:2])
            captures.append(capture)
        requirements = dict(commit=COMMIT, run_id=123, attempt=2, major=27, expected_tests=(test,))
        path = self.make_archive(capture=captures[0], iOS="27.2", tests=[test], phase="ios-27-remaining")
        with self.assertRaisesRegex(ValueError, "lacks a registered native checkpoint"):
            review.inspect_archive(path, **requirements)
        path = self.make_archive(capture=captures[0], iOS="27.2", tests=[test], phase="ios-27-remaining", screenshots=captures)
        with zipfile.ZipFile(path, "a") as archive:
            archive.writestr("ios-27-remaining/" + captures[1]["file"], PNG)
        digest, observations = review.inspect_archive(path, **requirements)
        self.assertEqual(len(digest), 64)
        self.assertEqual({observation[0] for observation in observations}, checkpoints.keys())
        with self.assertRaisesRegex(ValueError, "another native probe"):
            review.inspect_archive(path, **(requirements | {"expected_tests": (TEST,)}))

    def test_screen_catalog_uses_known_cases_and_keeps_pending_routes_explicit(self):
        registered = evidence.checkpoints()
        valid_tests = set(ui_test_manifest.selected_tests("all")) | set(ui_test_manifest.MANUAL_CASES) \
            | set(ui_test_manifest.ISOLATED_WARNING_TESTS) \
            | {test for tests in ui_test_manifest.LOCALIZATION_PROBES.values() for test in tests}
        self.assertTrue({case for case, _ in registered.values()} <= valid_tests)
        expected = evidence.read_json(evidence.CATALOG)["requiredCheckpoints"]
        self.assertEqual(len(set(expected)), len(expected))
        self.assertTrue(registered.keys() <= set(expected))
        self.assertTrue(all(entry["screen"] and entry["state"] and entry["position"] for _, entry in registered.values()))

    def test_every_literal_capture_in_the_ui_tests_is_registered(self):
        # 51980892665: every test passed, and the jobs still failed because four new captures were not registered.
        registered = evidence.checkpoints()
        for path in sorted((Path(evidence.ROOT) / "tests/ui").glob("*.swift")):
            names = re.findall(r'captureWarningEvidence\(\s*"([^"\\]+)"\s*,', path.read_text(encoding="utf-8"))
            for name in names:
                with self.subTest(file=path.name, capture=name):
                    self.assertIn(name, registered)

    def test_positive_week_evidence_keeps_distinct_viewports_and_text_sizes(self):
        registered = evidence.checkpoints()
        required = set(evidence.read_json(evidence.CATALOG)["requiredCheckpoints"])
        merged = "testMergedCardsFromAllSources"
        recovery = "testTimetableWeekWarningsStackAboveACompactHeaderAndClearAfterSavedRecovery"
        overlap = "testSharedTimetableRectanglesFollowVisibleOverlap"
        variants = [
            ("week-multi-source-standard", merged, "large", "leading-three-days-first-periods"),
            ("week-multi-source-enlarged", merged, "extra-extra-extra-large", "leading-three-days-first-periods"),
            ("week-weekend-makeup-and-event", merged, "large", "far-right-weekend-columns"),
            ("week-overlapping-exam-and-return", recovery, "large", "wednesday-first-period"),
            ("week-warning-collapsed", recovery, "large", "initial-viewport"),
            ("week-warning-expanded", recovery, "large", "weekday-conflict-detail-viewport"),
            ("week-warning-expanded-crop", recovery, "large", "weekday-conflict-detail"),
            ("week-warning-collapsed-accessibility-crop", recovery, "accessibility-extra-extra-extra-large", "disclosure-row"),
            ("week-warning-expanded-accessibility", recovery, "accessibility-extra-extra-extra-large", "notice-viewport"),
            ("week-warning-material-recovery", recovery, "large", "error-code"),
            ("week-warning-free", recovery, "large", "following-week-first-day"),
            ("week-rectangles-overlap", overlap, "large", "monday-periods-three-and-four"),
        ]
        for checkpoint, test, size, position in variants:
            with self.subTest(checkpoint=checkpoint):
                self.assertIn(checkpoint, required)
                self.assertIn(test, ui_test_manifest.selected_tests("all"))
                tag = f"--{size}" if size != "large" else ""
                self.export_fixture([self.attachment | {
                    "suggestedHumanReadableName": f"takupoke-warning--{checkpoint}{tag}.png",
                }], test=test)
                [capture] = evidence.export_checkpoints(self.export, self.result, {test}, registered, "large")
                self.assertEqual((capture["test"], capture["textSize"], capture["position"]), (test, size, position))

    def test_scrolled_se_lesson_collection_and_review_require_the_exact_language_profile(self):
        test = ui_test_manifest.TIMETABLE_WARNING_TEST
        checkpoint = "week-se-tuesday-first-period-after-scroll"
        base = {key for key, (owner, _) in evidence.checkpoints().items() if owner == test} - {checkpoint}
        self.assertEqual(len(base), 19)
        xcresult = self.root / "owned.xcresult"
        xcresult.mkdir()
        args = dict(commit=COMMIT, run_id=123, attempt=2, phase="ios-26-remaining", result="passed",
                    device="iPhone SE (3rd generation)", runtime="26.5", build="23F77", sdk="26.5",
                    appearance="dark", text_size="large", xcresult=xcresult, log=self.root / "native.log",
                    fallback_log=self.root / "fallback.log", tests=[test])

        def collect(identifiers, *, tag, language="ja", owner=test, **changes):
            attachments = []
            for identifier in sorted(identifiers):
                size = evidence.TEXT_SIZE_OVERRIDES.get(identifier)
                name = identifier + (f"--{size}" if size else "")
                attachments.append(self.attachment | {"suggestedHumanReadableName": f"takupoke-warning--{name}.png"})
            self.export_fixture(attachments, test=owner, profile=language, label="Observed fictional Tuesday first-period lesson")

            def export(command, **kwargs):
                destination = Path(command[command.index("--output-path") + 1])
                for file in self.export.iterdir():
                    (destination / file.name).write_bytes(file.read_bytes())

            output = self.root / tag
            with patch.object(evidence.subprocess, "run", side_effect=export):
                evidence.collect(argparse.Namespace(**(args | changes), output=output, language=language))
            return output / (args | changes)["phase"]

        for language, group in (("ja", "small-dark-timetable"), ("en", "localization-26-small-timetable")):
            folder = collect(base | {checkpoint}, tag=language, language=language)
            archive = self.root / f"{language}.zip"
            with zipfile.ZipFile(archive, "w") as bundle:
                for file in folder.iterdir():
                    bundle.write(file, f"{folder.name}/{file.name}")
            requirements = dict(commit=COMMIT, run_id=123, attempt=2, major=26, expected_device=args["device"],
                                profile=language, expected_tests=(test,))
            _, observed = review.inspect_archive(archive, artifact_group=group, **requirements)
            self.assertEqual({item[0] for item in observed}, base | {checkpoint})
            with self.subTest(language=language), self.assertRaisesRegex(ValueError, f"missing required evidence: {checkpoint}"):
                collect(base, tag=f"missing-{language}", language=language)
            with self.subTest(language=language), self.assertRaisesRegex(ValueError, "outside its required capture profile"):
                review.inspect_archive(archive, artifact_group="small-dark", **requirements)

        # The Japanese job runs two tests; a passed in-job retry leaves one manifest for each phase.
        tabs = ui_test_manifest.DARK_STANDARD_SIZE_TESTS[1]
        tab_images = {key for key, (owner, _) in evidence.checkpoints().items() if owner == tabs}
        warnings = collect(base | {checkpoint}, tag="split-warnings")
        retried = collect(tab_images, tag="split-tabs", owner=tabs, tests=[tabs], phase="ios-26-retry-remaining")
        repeated = collect(tab_images, tag="split-repeat", owner=tabs, tests=[tabs], phase="ios-26-retry-again")

        def inspect(*folders, expected=ui_test_manifest.DARK_STANDARD_SIZE_TESTS):
            split = self.root / "split.zip"
            with zipfile.ZipFile(split, "w") as bundle:
                for folder in folders:
                    for file in folder.iterdir():
                        bundle.write(file, f"{folder.name}/{file.name}")
            return review.inspect_archive(split, commit=COMMIT, run_id=123, attempt=2, major=26, profile="ja",
                                          expected_device=args["device"], expected_tests=expected,
                                          artifact_group="small-dark-timetable")[1]

        self.assertEqual({item[0] for item in inspect(warnings, retried)}, base | {checkpoint} | tab_images)
        for folder in (warnings, retried):
            with self.subTest(only=folder.name), self.assertRaisesRegex(ValueError, "lacks one of its native tests"):
                inspect(folder)
        with self.assertRaisesRegex(ValueError, "belongs to another native probe"):
            inspect(warnings, retried, repeated)
        with self.assertRaisesRegex(ValueError, "belongs to another native probe"):
            inspect(warnings, retried, expected=(test,))

        for index, changes in enumerate(({"device": "iPhone 16"}, {"runtime": "27.0"}, {"sdk": "27.1"},
                                         {"appearance": "light"}, {"text_size": "accessibility-large"}, {"language": "pseudo"})):
            with self.subTest(changes=changes):
                folder = collect(base, tag=f"normal-{index}", **changes)
                manifest = evidence.read_json(folder / "manifest.json")
                self.assertEqual({item["id"] for item in manifest["screenshots"]}, base)
                with self.assertRaisesRegex(ValueError, "Could not export owned XCTest screenshot evidence"):
                    collect(base | {checkpoint}, tag=f"extra-{index}", **changes)

    def test_scrolled_se_lesson_is_required_in_both_small_language_groups_only(self):
        checkpoint = "week-se-tuesday-first-period-after-scroll"
        registered = {key: entry for key, entry in evidence.checkpoints().items()
                      if entry[0] == ui_test_manifest.TIMETABLE_WARNING_TEST}
        ordinary = {(key, major, "light", "large", "iPhone 16", language) for key in registered.keys() - {checkpoint}
                    for major in (26, 27) for language in ("ja", "en")}
        small = {(key, 26, "dark", "large", "iPhone SE (3rd generation)", language) for key in registered
                 for language in ("ja", "en")}
        with patch.object(review, "read_json", return_value={"requiredCheckpoints": list(registered)}), \
                patch.object(review, "checkpoints", return_value=registered):
            review.check_coverage(ordinary | small)
            for language in ("ja", "en"):
                without_lesson = (ordinary | small) - {(checkpoint, 26, "dark", "large", "iPhone SE (3rd generation)", language)}
                with self.subTest(language=language), self.assertRaisesRegex(ValueError, f"{checkpoint}/small-dark-timetable/{language}"):
                    review.check_coverage(without_lesson)

    def test_dark_standard_size_tabs_are_required_from_the_japanese_small_job_only(self):
        # #243: home, learning, its links, timetable and settings in dark at the standard text size.
        test = "testMainTabsStayReadableInPortraitAndLandscape"
        self.assertEqual(ui_test_manifest.DARK_STANDARD_SIZE_TESTS, (ui_test_manifest.TIMETABLE_WARNING_TEST, test))
        job = next(entry for entry in ci_scope.EVIDENCE_MATRIX if entry["profile"] == "small-dark-timetable")
        self.assertEqual((job["appearance"], job["text_size"]), ("dark", "large"))
        self.assertEqual(ui_test_manifest.probe_groups()[job["probe"]], ui_test_manifest.DARK_STANDARD_SIZE_TESTS)
        registered = {key: entry for key, entry in evidence.checkpoints().items() if entry[0] == test}
        self.assertEqual(len(registered), 10)
        complete = {(key, major, "light", "large", "iPhone 16", language) for key in registered
                    for major in (26, 27) for language in ("ja", "en")}
        dark = {(key, 26, "dark", "large", "iPhone SE (3rd generation)", "ja") for key in registered}
        for size, major, device, appearance in (("accessibility-large", 26, "iPhone SE (3rd generation)", "dark"),
                                                ("extra-extra-extra-large", 27, "iPhone 16 Pro Max", "light")):
            complete |= {(key, major, appearance, size, device, "ja") for key in registered}
        with patch.object(review, "read_json", return_value={"requiredCheckpoints": list(registered)}), \
                patch.object(review, "checkpoints", return_value=registered):
            review.check_coverage(complete | dark)
            with self.assertRaisesRegex(ValueError, "main-home-portrait/small-dark-timetable/ja"):
                review.check_coverage(complete)

    def test_coverage_omits_only_screens_of_waived_tests(self):
        files = "testSetupAndMaterialsCancelTheNativeFilePicker"
        registered = {key: entry for key, entry in evidence.checkpoints().items()
                      if entry[0] in (files, TEST) and "captureProfile" not in entry[1]}
        complete = {(key, major, "light", "large", "iPhone 16", language) for key in registered
                    for major in (26, 27) for language in ("ja", "en")}
        without_files = {item for item in complete if registered[item[0]][0] != files}
        with patch.object(review, "read_json", return_value={"requiredCheckpoints": list(registered)}), \
                patch.object(review, "checkpoints", return_value=registered):
            review.check_coverage(complete)
            with self.assertRaisesRegex(ValueError, "incomplete"):
                review.check_coverage(without_files)
            output = io.StringIO()
            with redirect_stdout(output):
                review.check_coverage(without_files, waived={files})
            self.assertIn("Not reviewed under the user's waiver: ", output.getvalue())
            with self.assertRaisesRegex(ValueError, "incomplete"):
                review.check_coverage(without_files - {next(iter(without_files))}, waived={files})

    def test_coverage_excuses_only_ios27_screens_of_tests_covered_by_ios26(self):
        files = "testSetupAndMaterialsCancelTheNativeFilePicker"
        registered = {key: entry for key, entry in evidence.checkpoints().items()
                      if entry[0] in (files, TEST) and "captureProfile" not in entry[1]}
        complete = {(key, major, "light", "large", "iPhone 16", language) for key in registered
                    for major in (26, 27) for language in ("ja", "en")}
        without_27 = {item for item in complete if not (registered[item[0]][0] == files and item[1] == 27)}
        without_26 = {item for item in complete if not (registered[item[0]][0] == files and item[1] == 26)}
        with patch.object(review, "read_json", return_value={"requiredCheckpoints": list(registered)}), \
                patch.object(review, "checkpoints", return_value=registered):
            output = io.StringIO()
            with redirect_stdout(output):
                review.check_coverage(without_27, covered={files})
            self.assertIn("Not reviewed on iOS 27 (failed there, passed in its iOS 26 twin): ", output.getvalue())
            # The iOS 26 screens of a covered test are still required.
            with self.assertRaisesRegex(ValueError, "incomplete"):
                review.check_coverage(without_26, covered={files})

    def test_special_recovery_preview_evidence_is_required_in_both_languages_on_both_os_versions(self):
        test = "testSpecialRecoveryShowsMergedAndDifferentDayClocksBeforeAdoption"
        positions = {"merged": "first-day-merged-periods", "next-day": "second-day-first-period"}
        screens = {"exam": "Exam Timetable Recovery", "return": "Exam Return Timetable Recovery"}
        expected = {f"recovery-{kind}-preview-{row}": (screen, position)
                    for kind, screen in screens.items() for row, position in positions.items()}
        registered = evidence.checkpoints()
        required = evidence.read_json(evidence.CATALOG)["requiredCheckpoints"]
        self.assertTrue(expected.keys() <= set(required))
        self.assertIn(test, ui_test_manifest.selected_tests("B"))
        self.assertIn(test, ui_test_manifest.probe_groups()["localization-errors-B"])
        for identifier, (screen, position) in expected.items():
            self.assertEqual(registered[identifier], (test, {
                "id": identifier, "screen": screen, "state": "preview-awaits-adoption", "position": position,
            }))

        images = []
        for language, merged_label, next_day_label in (
            ("ja", "2026-10-01 · 1・2限", "2026-10-02 · 1限"),
            ("en", "Oct 1, 2026 · Periods 1–2", "Oct 2, 2026 · Period 1"),
        ):
            output = self.result / language
            output.mkdir()
            captures = []
            for identifier in expected:
                label = next_day_label if identifier.endswith("-next-day") else merged_label
                self.export_fixture([self.attachment | {
                    "suggestedHumanReadableName": f"takupoke-warning--{identifier}.png",
                }], test=test, profile=language, label=label)
                [capture] = evidence.export_checkpoints(self.export, output, {test}, registered, "large", language)
                self.assertEqual(capture["label"], label)
                captures.append(capture)
            for major, version in ((26, "26.5"), (27, "27.2")):
                phase = f"ios-{major}-remaining"
                path = self.make_archive(capture=captures[0], iOS=version, tests=[test], phase=phase, profile=language,
                                         screenshots=captures)
                with zipfile.ZipFile(path, "a") as archive:
                    for capture in captures[1:]:
                        archive.write(output / capture["file"], f"{phase}/{capture['file']}")
                _, observed = review.inspect_archive(path, commit=COMMIT, run_id=123, attempt=2, major=major,
                                                     profile=language, expected_tests=(test,))
                self.assertEqual(set(observed), {(key, major, "light", "large", "iPhone 16", language) for key in expected})
                images.extend(observed)
        with patch.object(review, "read_json", return_value={"requiredCheckpoints": list(expected)}), \
                patch.object(review, "checkpoints", return_value={key: registered[key] for key in expected}):
            review.check_coverage(images)
            for capture in images:
                identifier, major, _, _, _, language = capture
                with self.subTest(capture=capture), self.assertRaisesRegex(ValueError, f"{identifier}/{language}/iOS {major}"):
                    review.check_coverage(set(images) - {capture})

    def make_archive(self, *, capture=None, png=PNG, profile="ja", **changes):
        if capture is None:
            self.export_fixture()
            capture = self.collect()[0]
        manifest = {"schemaVersion": evidence.MANIFEST_SCHEMA, **evidence.language_settings(profile), "commit": COMMIT, "runID": 123, "attempt": 2, "phase": "ios-26-remaining",
                    "result": "passed", "device": "iPhone 16", "iOS": "26.5", "runtimeBuild": "23F77",
                    "appearance": "light", "systemTextSize": "large", "tests": [TEST],
                    "missing": [], "exportFailed": False, "screenshots": [capture]} | changes
        # iOS 26 runs with Xcode 26.6 (SDK 26.5) on the macos-26 image since 2026-12-20; iOS 27 with SDK 27.2.
        manifest.setdefault("sdk", "26.5" if str(manifest["iOS"]).startswith("26") else "27.2")
        path = self.root / "archive.zip"
        with zipfile.ZipFile(path, "w") as archive:
            archive.writestr(manifest["phase"] + "/manifest.json", json.dumps(manifest))
            archive.writestr(manifest["phase"] + "/" + capture["file"], png)
        return path

    def test_waived_failed_phase_is_accepted_only_for_the_waived_tests_missing_screens(self):
        files = "testSetupAndMaterialsCancelTheNativeFilePicker"
        registered = evidence.checkpoints()
        files_captures = sorted(identifier for identifier, (test, _) in registered.items() if test == files)
        self.assertTrue(files_captures)
        self.export_fixture()
        capture = self.collect()[0]
        failure = {"id": "failure-diagnostic", "state": "test-failure", "screen": "simulator", "test": files,
                   "file": "failure-diagnostic.png", "sha256": hashlib.sha256(PNG).hexdigest()}
        failed = dict(result="failed", tests=[files, TEST], missing=files_captures)
        path = self.make_archive(capture=capture, **failed)
        with zipfile.ZipFile(path, "a") as archive:
            archive.writestr("ios-26-remaining/failure-diagnostic.png", PNG)
        manifest_with_failure = None
        with zipfile.ZipFile(path) as archive:
            manifest_with_failure = json.loads(archive.read("ios-26-remaining/manifest.json"))
        manifest_with_failure["screenshots"].append(failure)
        rebuilt = self.root / "waived.zip"
        with zipfile.ZipFile(path) as source, zipfile.ZipFile(rebuilt, "w") as archive:
            for item in source.infolist():
                data = source.read(item.filename)
                if item.filename.endswith("manifest.json"):
                    data = json.dumps(manifest_with_failure).encode("utf-8")
                archive.writestr(item.filename, data)
        requirements = dict(commit=COMMIT, run_id=123, attempt=2, major=26)
        with self.assertRaisesRegex(ValueError, "incomplete"):
            review.inspect_archive(rebuilt, **requirements)
        _, images = review.inspect_archive(rebuilt, waived={files}, **requirements)
        self.assertEqual(images, [(CAPTURE, 26, "light", "large", "iPhone 16", "ja")])
        # An iOS 26 twin covers iOS 27 failures only; an iOS 26 phase still needs its screens.
        with self.assertRaisesRegex(ValueError, "incomplete"):
            review.inspect_archive(rebuilt, covered={files}, **requirements)
        # A missing screen of any other test is never covered by the waiver.
        with self.assertRaisesRegex(ValueError, "incomplete"):
            review.inspect_archive(self.make_archive(capture=capture, **(failed | {"missing": [CAPTURE]})),
                                   waived={files}, **requirements)

    def test_waiver_admits_a_failed_review_run_and_reports_unreviewed_screens(self):
        run = {"id": 123, "run_attempt": 2, "head_sha": COMMIT, "path": ".github/workflows/ios-release.yml",
               "repository": {"full_name": review.REPO}, "head_branch": "main", "event": "workflow_dispatch",
               "status": "completed", "conclusion": "failure"}
        with self.assertRaises(ValueError):
            review.validate_run(run, COMMIT, 123, 2)
        review.validate_run(run, COMMIT, 123, 2, waived={"testVoiceOverReadsTimetableCard"})
        # A run whose failures its iOS 26 twins cover is admitted; review_digest then checks every job.
        review.validate_run(run, COMMIT, 123, 2, failure_allowed=True)
        with self.assertRaises(ValueError):
            review.validate_run(run | {"conclusion": "cancelled"}, COMMIT, 123, 2, failure_allowed=True)

    def test_review_digest_admits_a_failed_run_only_through_the_release_gate(self):
        import release_gate
        run = {"id": 123, "run_attempt": 2, "head_sha": COMMIT, "path": ".github/workflows/ios-release.yml",
               "repository": {"full_name": review.REPO}, "head_branch": "main", "event": "push",
               "status": "completed", "conclusion": "failure"}
        failed = "Application iOS 27 UI W2"

        def read(path, pages=False):
            if path.endswith("/runs/123"):
                return run
            if "/jobs" in path:
                return [{"jobs": [{"name": failed, "conclusion": "failure"}]}]
            return [{"artifacts": []}]

        def covered(jobs, *, covered_out, waived, **_):
            self.assertEqual(waived, frozenset())
            covered_out[failed] = ["testSetupAndMaterialsCancelTheNativeFilePicker"]
            return {}

        with patch.object(release_gate, "require_waived", side_effect=covered) as gate:
            with self.assertRaisesRegex(ValueError, "Missing screenshot artifacts"):
                review.review_digest(COMMIT, 123, 2, read=read)
            gate.assert_called_once()
        with patch.object(release_gate, "require_waived", side_effect=ValueError("Required check did not succeed")):
            with self.assertRaisesRegex(ValueError, "Required check did not succeed"):
                review.review_digest(COMMIT, 123, 2, read=read)
        failed = "Unrequired job"
        with self.assertRaisesRegex(ValueError, "successful, completed"):
            review.review_digest(COMMIT, 123, 2, read=read)

    def test_rerunning_failed_jobs_keeps_the_carried_jobs_screenshots(self):
        def artifact(name, identifier):
            return {"name": f"warning-evidence-{name}", "id": identifier, "expired": False, "size_in_bytes": 10}

        groups = {"small-dark": (), "small-dark-timetable": (), "permission-ios26": ()}
        pages = [{"artifacts": [artifact("small-dark-attempt-1", 1), artifact("small-dark-timetable-attempt-1", 2),
                                artifact("permission-ios26-attempt-1", 3), artifact("permission-ios26-attempt-2", 4)]}]
        selected = review.select_artifacts(pages, groups, 2, carried=True)
        self.assertEqual({group: value[1] for group, value in selected.items()},
                         {"small-dark": 1, "small-dark-timetable": 2, "permission-ios26": 4})
        self.assertEqual(selected["small-dark"][2], 1, "the carried screenshots are checked against their own attempt")
        with self.assertRaisesRegex(ValueError, "Missing screenshot artifacts: warning-evidence-small-dark-attempt-2"):
            review.select_artifacts(pages, groups, 2)
        with self.assertRaisesRegex(ValueError, "Duplicate"):
            review.select_artifacts(pages + [{"artifacts": [artifact("small-dark-attempt-1", 5)]}], groups, 2, carried=True)
        expired = [{"artifacts": [artifact("small-dark-attempt-1", 1) | {"expired": True}]}]
        with self.assertRaisesRegex(ValueError, "expired"):
            review.select_artifacts(expired, {"small-dark": ()}, 2, carried=True)
        replaced = expired + [{"artifacts": [artifact("small-dark-attempt-2", 6)]}]
        self.assertEqual(review.select_artifacts(replaced, {"small-dark": ()}, 2, carried=True)["small-dark"][1], 6,
                         "an expired older screenshot that is not used does not matter")

        # GitHub lists carried jobs under the new attempt with its number but their original times.
        started = "2026-12-20T19:02:31Z"
        rerun = {"name": "Warning evidence / permission-ios26", "run_attempt": 2, "conclusion": "success",
                 "started_at": "2026-12-20T19:02:35Z", "completed_at": "2026-12-20T19:12:34Z"}
        kept = {"name": "Warning evidence / small-dark", "run_attempt": 2, "conclusion": "success",
                "started_at": "2026-12-20T17:07:21Z", "completed_at": "2026-12-20T17:24:05Z"}
        skipped = {"name": "Build and publish AltStore release", "conclusion": "skipped",
                   "started_at": "2026-12-20T19:02:33Z", "completed_at": "2026-12-20T14:34:09Z"}
        self.assertTrue(review.carried_artifacts_allowed([rerun, kept, skipped], started))
        self.assertFalse(review.carried_artifacts_allowed([rerun | {"conclusion": "failure"}, kept], started),
                         "a rerun job that failed may not have replaced its screenshots")
        self.assertFalse(review.carried_artifacts_allowed([rerun], started), "nothing was carried over")
        self.assertFalse(review.carried_artifacts_allowed([rerun, kept | {"completed_at": None}], started))
        self.assertFalse(review.carried_artifacts_allowed([rerun, kept], None))

    def test_review_checks_exact_commit_attempt_and_file_bytes(self):
        result = self.make_archive()
        requirements = dict(commit=COMMIT, run_id=123, attempt=2, major=26)
        digest, images = review.inspect_archive(result, **requirements)
        self.assertEqual(len(digest), 64)
        self.assertEqual(images, [(CAPTURE, 26, "light", "large", "iPhone 16", "ja")])
        for changes in ({"commit": "b" * 40}, {"run_id": 99}, {"attempt": 3}, {"major": 27}):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                review.inspect_archive(result, **(requirements | changes))
        with zipfile.ZipFile(result, "a") as archive:
            archive.writestr("ios-26-remaining/unexpected.log", "must never ship")
        with self.assertRaisesRegex(ValueError, "unexpected files"):
            review.inspect_archive(result, **requirements)

    def test_missing_native_label_receipt_or_language_is_rejected(self):
        for case in ({"omit_label": True}, {"label": ""}, {"receipt_override": {"sha256": "x" * 64}},
                     {"receipt_override": {"nativeLocale": "ja|en_US|US|ja"}}):
            with self.subTest(case=case), self.assertRaisesRegex(ValueError, "invalid observed label"):
                self.export_fixture(**case)
                self.collect()

        self.export_fixture(profile="en")
        [capture] = evidence.export_checkpoints(self.export, self.result, {TEST}, evidence.checkpoints(), "large", "en")
        archive = self.make_archive(capture=capture, profile="en")
        requirements = dict(commit=COMMIT, run_id=123, attempt=2, major=26)
        _, observed = review.inspect_archive(archive, profile="en", **requirements)
        self.assertEqual(observed, [(CAPTURE, 26, "light", "large", "iPhone 16", "en")])
        with self.assertRaisesRegex(ValueError, "another commit, attempt or environment"):
            review.inspect_archive(archive, profile="ja", **requirements)
        forged = self.make_archive(capture=capture | {"locale": "ja_JP"}, profile="en")
        with self.assertRaisesRegex(ValueError, "another language environment"):
            review.inspect_archive(forged, profile="en", **requirements)

    def test_unsupported_french_accepts_negotiated_japanese_with_actual_french_region(self):
        for observed in ("fr_FR", "ja_FR", "en_FR", "ja_FR@calendar=gregorian"):
            self.assertTrue(evidence.valid_native_locale("fr", f"ja|{observed}|FR|fr"))
        for wrong in ("en|en_FR|FR|fr", "fr|en_FR|FR|fr", "ja|en_FR|FR|en", "ja|en_US|US|fr",
                      "ja|ja_JP|JP|fr", "ja|ja_FR|JP|fr", "ja|ja_FR|FR|ja"):
            self.assertFalse(evidence.valid_native_locale("fr", wrong))
        self.assertFalse(evidence.valid_native_locale("en", "en|en_FR|FR|en"))
        self.assertFalse(evidence.valid_native_locale("ja", "ja|ja_FR|FR|ja"))
        receipt = "ja|ja_FR@calendar=gregorian|FR|fr"
        self.export_fixture(profile="fr", receipt_override={"nativeLocale": receipt})
        [capture] = evidence.export_checkpoints(self.export, self.result, {TEST}, evidence.checkpoints(), "large", "fr")
        self.assertEqual(capture["nativeLocale"], receipt)
        archive = self.make_archive(capture=capture, profile="fr")
        requirements = dict(commit=COMMIT, run_id=123, attempt=2, major=26, profile="fr")
        digest, _ = review.inspect_archive(archive, **requirements)
        changed = self.make_archive(capture=capture | {"nativeLocale": "ja|fr_FR|FR|fr"}, profile="fr")
        changed_digest, _ = review.inspect_archive(changed, **requirements)
        self.assertNotEqual(digest, changed_digest)

    def test_missing_required_route_prevents_review(self):
        with self.assertRaisesRegex(ValueError, "Missing route"):
            review.check_coverage([(CAPTURE, 26, "light", "large", "iPhone 16", "ja")])

    def test_diagnostic_case_is_bound_to_the_captured_image_in_a_multi_case_phase(self):
        later = "testLaterCase"
        log = self.root / "native.log"
        fallback = self.root / "fallback.log"
        def frames(owner):
            return (f"TAKUPOKE_UI_IMAGE BEGIN simulator-failure {hashlib.sha256(PNG).hexdigest()} {len(PNG)}{owner}\n"
                    f"TAKUPOKE_UI_IMAGE DATA simulator-failure 0 {base64.b64encode(PNG).decode('ascii')}\n"
                    "TAKUPOKE_UI_IMAGE END simulator-failure 1\n")
        args = argparse.Namespace(commit=COMMIT, run_id=123, attempt=2, phase="ios-26-remaining",
                                  result="failed", device="iPhone 16", runtime="26.5", build="23F77",
                                  sdk="26.5", appearance="light", text_size="large", xcresult=self.root / "absent",
                                  log=log, fallback_log=fallback, tests=[TEST, later], language="ja")
        for index, (image_log, owner, expected) in enumerate(((log, " " + TEST, TEST),
                (log, " testUnselectedCase", "xctest"), (fallback, "", "simulator-runner"))):
            with self.subTest(owner=owner, source=image_log.name):
                log.write_text(f"Test Case '-[PickerTapChecks.ApplicationChecks {later}]' started\n")
                fallback.write_text("")
                with image_log.open("a") as output:
                    output.write(frames(owner))
                    output.write(f"Test Case '-[PickerTapChecks.ApplicationChecks {later}]' failed\n")
                args.output = self.root / f"diagnostic-{index}"
                evidence.collect(args)
                directory = args.output / args.phase
                manifest = evidence.read_json(directory / "manifest.json")
                [capture] = manifest["screenshots"]
                self.assertEqual((capture["id"], capture["test"]), ("failure-diagnostic", expected))
                self.assertEqual((directory / capture["file"]).read_bytes(), PNG)

    def test_passing_xctest_without_its_required_capture_fails_collection(self):
        xcresult = self.root / "owned.xcresult"
        xcresult.mkdir()
        output = self.root / "output"
        args = argparse.Namespace(commit=COMMIT, run_id=123, attempt=2, phase="ios-26-remaining",
                                  result="passed", device="iPhone 16", runtime="26.5", build="23F77",
                                  sdk="26.5", appearance="light", text_size="large", xcresult=xcresult,
                                  log=self.root / "native.log", fallback_log=self.root / "fallback.log",
                                  output=output, tests=[TEST], language="ja")
        with patch.object(evidence.subprocess, "run") as command:
            with self.assertRaisesRegex(ValueError, "Passed UI phase is missing required evidence"):
                evidence.collect(args)
        command.assert_called_once()
        manifest = evidence.read_json(output / args.phase / "manifest.json")
        self.assertEqual(manifest["result"], "passed")
        self.assertEqual(set(manifest["missing"]), {"retention-recovered-dialog", "retention-recovered-home"})
        self.assertEqual(manifest["screenshots"], [])

    def test_timed_out_attachment_export_uses_a_clean_directory_once(self):
        xcresult = self.root / "owned.xcresult"
        xcresult.mkdir()
        expected = {CAPTURE, "retention-recovered-home"}
        self.export_fixture([self.attachment | {"suggestedHumanReadableName": f"takupoke-warning--{name}.png"}
                             for name in sorted(expected)])
        args = argparse.Namespace(commit=COMMIT, run_id=123, attempt=2, phase="ios-26-remaining",
                                  result="passed", device="iPhone 16", runtime="26.5", build="23F77",
                                  sdk="26.5", appearance="light", text_size="large", xcresult=xcresult,
                                  log=self.root / "native.log", fallback_log=self.root / "fallback.log",
                                  output=self.root / "retry", tests=[TEST], language="ja")
        destinations = []

        def export(command, *, check, timeout):
            self.assertTrue(check)
            self.assertEqual(timeout, 120)
            destination = Path(command[command.index("--output-path") + 1])
            destinations.append(destination)
            self.assertEqual(list(destination.iterdir()), [])
            if len(destinations) == 1:
                (destination / "manifest.json").write_text("incomplete export", encoding="utf-8")
                raise subprocess.TimeoutExpired(command, timeout)
            self.assertFalse(destinations[0].exists())
            self.assertNotEqual(destination, destinations[0])
            for file in self.export.iterdir():
                (destination / file.name).write_bytes(file.read_bytes())

        with patch.object(evidence.subprocess, "run", side_effect=export) as command:
            evidence.collect(args)
        self.assertEqual(command.call_count, 2)
        manifest = evidence.read_json(args.output / args.phase / "manifest.json")
        self.assertEqual({image["id"] for image in manifest["screenshots"]}, expected)
        self.assertFalse(manifest["exportFailed"])
        self.assertEqual(manifest["missing"], [])

        args.output = self.root / "double-timeout"
        with patch.object(evidence.subprocess, "run", side_effect=subprocess.TimeoutExpired("xcresulttool", 120)) as command:
            with self.assertRaisesRegex(ValueError, "Could not export owned XCTest screenshot evidence"):
                evidence.collect(args)
        self.assertEqual(command.call_count, 2)
        manifest = evidence.read_json(args.output / args.phase / "manifest.json")
        self.assertTrue(manifest["exportFailed"])
        self.assertEqual(set(manifest["missing"]), expected)
        self.assertEqual(manifest["screenshots"], [])

    def test_required_both_explicit_distinct_receipts(self):
        digest = "c" * 64
        payload = f"{COMMIT} 123.2 {digest}"
        good = "Codex approved " + payload, "User approved " + payload
        review.require_review_receipts(COMMIT, 123, 2, digest, *good)
        for codex, user in (("", good[1]), (good[0], ""), good[::-1], (good[0], good[1][:-1])):
            with self.subTest(codex=codex, user=user), self.assertRaises(ValueError):
                review.require_review_receipts(COMMIT, 123, 2, digest, codex, user)
        # Claude may stand in for Codex (2026-12-10); a user attestation never stands in for either.
        review.require_review_receipts(COMMIT, 123, 2, digest, "Claude approved " + payload, good[1])
        for reviewer in ("User approved " + payload, "claude approved " + payload, "Claude approved " + payload + " "):
            with self.subTest(reviewer=reviewer), self.assertRaises(ValueError):
                review.require_review_receipts(COMMIT, 123, 2, digest, reviewer, good[1])
        with patch.object(review, "review_digest") as lookup, self.assertRaises(ValueError):
            review.require_release_review(COMMIT, {})
        lookup.assert_not_called()


if __name__ == "__main__":
    unittest.main()
