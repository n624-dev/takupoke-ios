"""Contracts for owned XCTest captures and the release review gate."""
import argparse
from contextlib import redirect_stdout
import hashlib
import io
import json
from pathlib import Path
import sys
import struct
import subprocess
import tempfile
import unittest
from unittest.mock import patch
import zipfile
import zlib

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import review_ui_warning_evidence as review
import ui_test_manifest
import ui_warning_evidence as evidence

def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data))


PNG = (evidence.PNG_START + chunk(b"IHDR", struct.pack(">IIBBBBB", 300, 600, 8, 0, 0, 0, 0))
       + chunk(b"IDAT", zlib.compress(b"\0" * 301 * 600)) + evidence.PNG_END)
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

    def export_fixture(self, entries=None, test=TEST):
        manifest = [{"testIdentifier": f"ApplicationChecks/{test}()",
                     "attachments": [self.attachment, self.unrelated] if entries is None else entries}]
        (self.export / "manifest.json").write_text(json.dumps(manifest))

    def collect(self):
        return evidence.export_checkpoints(self.export, self.result, {TEST}, evidence.checkpoints(), "large")

    def test_only_the_registered_synthetic_png_is_exported(self):
        self.export_fixture()
        [capture] = self.collect()
        self.assertEqual(capture["id"], CAPTURE)
        self.assertEqual(capture["test"], TEST)
        self.assertEqual(capture["textSize"], "large")
        self.assertEqual(capture["sha256"], hashlib.sha256(PNG).hexdigest())
        self.assertEqual(list(self.result.iterdir()), [self.result / capture["file"]])
        self.assertEqual((self.result / capture["file"]).read_bytes(), PNG)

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
        self.export_fixture([self.attachment, self.attachment])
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

    def test_screen_catalog_uses_known_cases_and_keeps_pending_routes_explicit(self):
        registered = evidence.checkpoints()
        valid_tests = set(ui_test_manifest.selected_tests("all")) | set(ui_test_manifest.MANUAL_CASES) \
            | set(ui_test_manifest.ISOLATED_WARNING_TESTS)
        self.assertTrue({case for case, _ in registered.values()} <= valid_tests)
        expected = evidence.read_json(evidence.CATALOG)["requiredCheckpoints"]
        self.assertEqual(len(set(expected)), len(expected))
        self.assertTrue(registered.keys() <= set(expected))
        self.assertTrue(all(entry["screen"] and entry["state"] and entry["position"] for _, entry in registered.values()))

    def make_archive(self, **changes):
        self.export_fixture()
        capture = self.collect()[0]
        manifest = {"schemaVersion": 1, "commit": COMMIT, "runID": 123, "attempt": 2, "phase": "ios-26-remaining",
                    "result": "passed", "device": "iPhone 16", "iOS": "26.5", "runtimeBuild": "23F77",
                    "sdk": "27.2", "appearance": "light", "systemTextSize": "large", "tests": [TEST],
                    "missing": [], "exportFailed": False, "screenshots": [capture]} | changes
        path = self.root / "archive.zip"
        with zipfile.ZipFile(path, "w") as archive:
            archive.writestr("ios-26-remaining/manifest.json", json.dumps(manifest))
            archive.writestr("ios-26-remaining/" + capture["file"], PNG)
        return path

    def test_review_checks_exact_commit_attempt_and_file_bytes(self):
        result = self.make_archive()
        requirements = dict(commit=COMMIT, run_id=123, attempt=2, major=26)
        digest, images = review.inspect_archive(result, **requirements)
        self.assertEqual(len(digest), 64)
        self.assertEqual(images, [(CAPTURE, 26, "light", "large", "iPhone 16")])
        for changes in ({"commit": "b" * 40}, {"run_id": 99}, {"attempt": 3}, {"major": 27}):
            with self.subTest(changes=changes), self.assertRaises(ValueError):
                review.inspect_archive(result, **(requirements | changes))
        with zipfile.ZipFile(result, "a") as archive:
            archive.writestr("ios-26-remaining/unexpected.log", "must never ship")
        with self.assertRaisesRegex(ValueError, "unexpected files"):
            review.inspect_archive(result, **requirements)

    def test_missing_required_route_prevents_review(self):
        with self.assertRaisesRegex(ValueError, "Missing route"):
            review.check_coverage([(CAPTURE, 26, "light", "large", "iPhone 16")])

    def test_passing_xctest_without_its_required_capture_fails_collection(self):
        xcresult = self.root / "owned.xcresult"
        xcresult.mkdir()
        output = self.root / "output"
        args = argparse.Namespace(commit=COMMIT, run_id=123, attempt=2, phase="ios-26-remaining",
                                  result="passed", device="iPhone 16", runtime="26.5", build="23F77",
                                  sdk="27.2", appearance="light", text_size="large", xcresult=xcresult,
                                  log=self.root / "native.log", fallback_log=self.root / "fallback.log",
                                  output=output, tests=[TEST])
        with patch.object(evidence.subprocess, "run") as command:
            with self.assertRaisesRegex(ValueError, "Passed UI phase is missing required evidence"):
                evidence.collect(args)
        command.assert_called_once()
        manifest = evidence.read_json(output / args.phase / "manifest.json")
        self.assertEqual(manifest["result"], "passed")
        self.assertEqual(set(manifest["missing"]), {"retention-recovered-dialog", "retention-recovered-home"})
        self.assertEqual(manifest["screenshots"], [])

    def test_direct_timetable_requires_the_launched_process_and_logs_only_metadata(self):
        simulator = "00000000-0000-0000-0000-000000000001"
        temp = self.root / "tmp"
        temp.mkdir()
        screens = {"overlap": "--week-overlap-layout", "warnings": "--week-warning-layout"}
        commands = []

        def fake_run(argv, **kwargs):
            self.assertEqual(argv[:2], ["xcrun", "simctl"])
            self.assertIn(simulator, argv)
            command = argv[2]
            commands.append(command)
            stdout = ""
            if command == "get_app_container":
                stdout = str(self.root)
            elif command == "launch":
                screen = next(screen for screen, flag in screens.items() if flag in argv)
                (temp / f"takupoke-week-live-{screen}").write_text("123\n")
                stdout = f"{evidence.APP}: 123"
            elif command == "io":
                Path(argv[-1]).write_bytes(PNG)
            return subprocess.CompletedProcess(argv, 0, stdout=stdout)

        args = argparse.Namespace(direct_simulator=simulator, capture_scratch=self.root, commit=COMMIT,
                                  run_id=123, attempt=2, phase="ios-27-direct-week", device="iPhone 16",
                                  runtime="27.0", build="24A111", sdk="27.2", appearance="light", text_size="large",
                                  output=self.root / "direct")
        output = io.StringIO()
        with patch.object(evidence.subprocess, "run", side_effect=fake_run), redirect_stdout(output):
            evidence.collect_direct(args)
        self.assertEqual(commands, ["get_app_container", "launch", "io", "terminate"] * 2)
        manifest = evidence.read_json(args.output / "manifest.json")
        self.assertEqual(manifest["result"], "capture-only")
        self.assertEqual(manifest["missing"], [])
        self.assertEqual(len(manifest["screenshots"]), 2)
        [line] = output.getvalue().splitlines()
        self.assertTrue(line.startswith("TAKUPOKE_WEEK_LIVE "))
        self.assertEqual(json.loads(line.removeprefix("TAKUPOKE_WEEK_LIVE ")), manifest)
        for record in manifest["screenshots"]:
            self.assertEqual(record, {"id": record["id"], "file": record["id"] + ".png", "width": 300,
                                      "height": 600, "bytes": len(PNG), "sha256": hashlib.sha256(PNG).hexdigest()})
            self.assertEqual((args.output / record["file"]).read_bytes(), PNG)

        def wrong_process(argv, **kwargs):
            result = fake_run(argv, **kwargs)
            if argv[2] == "launch":
                result.stdout = f"{evidence.APP}: 456"
            return result

        commands.clear()
        with patch.object(evidence.subprocess, "run", side_effect=wrong_process), \
                patch.object(evidence.time, "monotonic", side_effect=[0, 0, 46]), patch.object(evidence.time, "sleep"):
            with self.assertRaisesRegex(ValueError, "did not appear"):
                evidence.capture_direct_screen(simulator, self.root, "overlap", (screens["overlap"],))
        self.assertEqual(commands, ["get_app_container", "launch", "terminate"])

    def test_required_both_explicit_distinct_receipts(self):
        digest = "c" * 64
        payload = f"{COMMIT} 123.2 {digest}"
        good = "Codex approved " + payload, "User approved " + payload
        review.require_review_receipts(COMMIT, 123, 2, digest, *good)
        for codex, user in (("", good[1]), (good[0], ""), good[::-1], (good[0], good[1][:-1])):
            with self.subTest(codex=codex, user=user), self.assertRaises(ValueError):
                review.require_review_receipts(COMMIT, 123, 2, digest, codex, user)
        with patch.object(review, "review_digest") as lookup, self.assertRaises(ValueError):
            review.require_release_review(COMMIT, {})
        lookup.assert_not_called()


if __name__ == "__main__":
    unittest.main()
