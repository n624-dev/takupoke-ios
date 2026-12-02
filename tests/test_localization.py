"""Validate catalog data, compiled bundle resources, and bilingual CI selection."""
from collections import Counter
import json
from pathlib import Path
import plistlib
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import check_localization as check
import localization_test_matrix as native_jobs
from localization_source_checks import checked_sources
import review_ui_warning_evidence as review
from ui_test_manifest import probe_groups
from ui_warning_evidence import checkpoints


def unit(value):
    return {"stringUnit": {"value": value, "state": "translated"}}


def write_plist(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(plistlib.dumps(data))


class LocalizationChecks(unittest.TestCase):
    def setUp(self):
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory()))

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
                      "First missing branch", "Second missing branch", "Missing declared resource", "要確認"):
            self.assertIn(value, issues)
        for value in ("学校由来", "設定", "<arg>に保存", "Ignored", " / 4", "%@　%@"):
            self.assertNotIn(value, issues)
        source.write_text('Text("設定")', encoding="utf-8")
        self.assertIn("unused localization exclusion", next(checked_sources(self.root, allowed, {"設定"})))

    def test_compiled_resources_require_native_fallback_identity_and_both_languages(self):
        catalogs = {"Localizable": {"ホーム": {"localizations": {"ja": unit("ホーム"), "en": unit("Home")}}},
                    "InfoPlist": {"CFBundleDisplayName": {"localizations": {"ja": unit("たくポケ"), "en": unit("Takupoke")}}}}
        info = dict(CFBundleDevelopmentRegion="ja", UIDeviceFamily=[1],
                    UISupportedInterfaceOrientations=["UIInterfaceOrientationPortrait"])
        write_plist(self.root / "Info.plist", info)
        write_plist(self.root / "ja.lproj/Localizable.strings", {"ホーム": "ホーム"})
        write_plist(self.root / "en.lproj/Localizable.strings", {"ホーム": "Home"})
        write_plist(self.root / "ja.lproj/InfoPlist.strings", {"CFBundleDisplayName": "たくポケ"})
        write_plist(self.root / "en.lproj/InfoPlist.strings", {"CFBundleDisplayName": "Takupoke"})
        self.assertEqual(check.check_app(self.root, catalogs), [])
        write_plist(self.root / "Info.plist", info | {"CFBundleDevelopmentRegion": "en", "UIDeviceFamily": [1, 2]})
        write_plist(self.root / "en.lproj/Localizable.strings", {"ホーム": "ホーム"})
        self.assertEqual(len(check.check_app(self.root, catalogs)), 3)

    def test_empty_settings_and_live_loading_have_bilingual_release_checkpoints(self):
        catalog = json.loads((Path(__file__).resolve().parent / "ui-warning-evidence.json").read_text())
        scenes = {
            "localized-class-settings", "localized-syllabus-department", "localized-timetable-target-classes",
            "localized-main-color-menu", "localized-link-opening-menu", "localized-main-color-saved",
            "localized-link-opening-saved", "localized-empty-home-class", "localized-empty-links",
            "localized-empty-hidden-links", "localized-empty-timetable", "localized-empty-school-events",
            "localized-empty-countdown", "localized-empty-countdown-school-events", "localized-empty-setup-data",
            "localized-empty-setup-files", "localized-empty-setup-class", "localized-school-events-detail",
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
        self.assertTrue(set(review.LOCALIZED_ARTIFACTS) <= {job["name"] for job in matrix})
        required = {test for test, _ in checkpoints().values() if not test.startswith(("testNative", "testIPad"))}
        for ios in (26, 27):
            counts = Counter(test for job in matrix
                             if job["language"] == "en" and job["ios"] == ios and job["device"] == "iPhone 16"
                             for test in ([job["case"]] if job["case"] else groups[job["probe"]])
                             if test in required)
            self.assertEqual(counts, Counter(required))

    def test_notification_and_language_switch_own_required_gui_artifacts(self):
        matrix = {job["name"]: job for job in native_jobs.matrix()}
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
