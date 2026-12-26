"""Bounded spindump excerpts for failed UI launches, without paths."""
import argparse
import io
import json
from pathlib import Path
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import xctest_spindump_excerpt as module
import ui_warning_evidence as evidence

SPINDUMP = """Date/Time:        2026-12-07 05:35:00 +0000
OS Version:       iOS 26.5 (fictional)
Path:             /private/var/fictional/hidden
Duration:         10.00s

Process:          Takupoke [35163]
Path:             /Users/runner/fictional/Takupoke.app/Takupoke
  Thread 0x1 DispatchQueue "com.apple.main-thread"(1) 10 samples (1-10) priority 47
  10  start + 10 (dyld + 100) [0x1]
    10  FictionalApp.launch + 4 (Takupoke + 20) [0x2]

Process:          unrelated-daemon [10]
  Thread 0x2 10 samples
  10  private_work + 1 (private + 1) [0x3]

Process:          SpringBoard [55]
  Thread 0x3 10 samples
  10  FBSceneManager.wait + 1 (FrontBoard + 1) [0x4]
"""


class SpindumpExcerptTests(unittest.TestCase):
    def test_keeps_header_and_watched_processes_without_paths(self):
        lines = module.excerpt(SPINDUMP)
        text = "\n".join(lines)
        self.assertTrue(all(line.startswith(module.PREFIX) for line in lines))
        self.assertIn("OS Version:       iOS 26.5 (fictional)", text)
        self.assertIn("Process:          Takupoke [35163]", text)
        self.assertIn("FictionalApp.launch", text)
        self.assertIn("FBSceneManager.wait", text)
        self.assertNotIn("unrelated-daemon", text)
        self.assertNotIn("private_work", text)
        self.assertNotIn("/Users/", text)
        self.assertNotIn("/private/", text)
        self.assertNotIn("Path:", text)

    def test_deep_app_frames_are_ranked_once_per_symbol(self):
        # 47800801613: the app main thread was busy for the whole 5 s, but the first 60 lines
        # only reached unsymbolized system frames.
        body = ("Process:          Takupoke [1]\n" + "".join(f"  {300 - i}  ??? [0x{i:x}] 1-3\n" for i in range(70))
                + "  250  FictionalReview.validate() + 4 (FictionalReview.swift:12 in Takupoke.debug.dylib + 9) [0x1] 1-250\n"
                + "  120  FictionalReview.validate() + 4 (FictionalReview.swift:12 in Takupoke.debug.dylib + 9) [0x1] 1-120\n"
                + "  200  FictionalRow.body.getter + 1 (FictionalRow.swift:3 in Takupoke.debug.dylib + 1) [0x2] 1-200\n"
                + "  999  private_symbol + 1 (UnrelatedLibrary + 1) [0x3] 1-999\n")
        lines = [line[len(module.PREFIX):] for line in module.excerpt(body)]
        tail = lines[lines.index("app frames by samples:"):]
        self.assertEqual(tail, [
            "app frames by samples:",
            "  250  FictionalReview.validate() + 4 (FictionalReview.swift:12 in Takupoke.debug.dylib + 9)",
            "  200  FictionalRow.body.getter + 1 (FictionalRow.swift:3 in Takupoke.debug.dylib + 1)"])
        self.assertNotIn("private_symbol", "\n".join(lines))

    def test_large_blocks_and_reports_are_bounded(self):
        body = "Process:          Takupoke [1]\n" + "".join(f"  {i} frame_{i}\n" for i in range(500))
        lines = module.excerpt(body)
        self.assertEqual(len(lines), module.BLOCK_LIMIT + 1)
        self.assertIn("more lines of this process", lines[-1])
        many = "".join(f"Process:          SpringBoard [{p}]\n" + "".join(f"  {i} f\n" for i in range(59))
                       for p in range(20))
        self.assertEqual(len(module.excerpt(many)), module.TOTAL_LIMIT + 1)

    def test_export_prints_only_named_spindump_text_attachments(self):
        with tempfile.TemporaryDirectory(prefix="takupoke-spindump-") as directory:
            root = Path(directory)
            (root / "dump.txt").write_text(SPINDUMP, encoding="utf-8")
            (root / "other.txt").write_text("Process: Takupoke [1]\n", encoding="utf-8")
            manifest = [{"testIdentifier": "ApplicationChecks/testFictional()", "attachments": [
                {"suggestedHumanReadableName": "Spindump_0_FICTIONAL.txt", "exportedFileName": "dump.txt"},
                {"suggestedHumanReadableName": "Complete Issue Description.txt", "exportedFileName": "other.txt"},
                {"suggestedHumanReadableName": "Spindump_1.txt", "exportedFileName": "../escape.txt"}]}]
            output = []
            printed = module.print_from_export(root, manifest, emit=lambda text, flush: output.append(text))
        self.assertEqual(printed, 1)
        self.assertEqual(output[0], module.PREFIX + "begin ApplicationChecks/testFictional()")
        self.assertIn("FictionalApp.launch", output[1])
        self.assertEqual(output[2], module.PREFIX + "end")

    def test_failed_evidence_collection_prints_spindump_and_keeps_its_result(self):
        with tempfile.TemporaryDirectory(prefix="takupoke-spindump-collect-") as directory:
            root = Path(directory)
            xcresult = root / "owned.xcresult"
            xcresult.mkdir()
            (root / "native.log").write_text("")
            (root / "fallback.log").write_text("")

            def export(command, *, check, timeout):
                destination = Path(command[command.index("--output-path") + 1])
                (destination / "dump.txt").write_text(SPINDUMP, encoding="utf-8")
                (destination / "manifest.json").write_text(json.dumps([{
                    "testIdentifier": "ApplicationChecks/testFictional()", "attachments": [
                        {"suggestedHumanReadableName": "Spindump_0.txt", "exportedFileName": "dump.txt"}]}]))

            args = argparse.Namespace(commit="a" * 40, run_id=1, attempt=1, phase="ios-26-remaining",
                                      result="failed", device="iPhone 16", runtime="26.5", build="23F77",
                                      sdk="27.2", appearance="light", text_size="large", xcresult=xcresult,
                                      log=root / "native.log", fallback_log=root / "fallback.log",
                                      output=root / "out", tests=["testFictional"], language="ja")
            output = io.StringIO()
            with patch.object(evidence.subprocess, "run", side_effect=export), redirect_stdout(output):
                # No failure screenshot exists in this fixture, so collection still reports that.
                with self.assertRaisesRegex(ValueError, "Failure screenshot was unavailable"):
                    evidence.collect(args)
        self.assertIn(module.PREFIX + "begin ApplicationChecks/testFictional()", output.getvalue())
        self.assertIn("FictionalApp.launch", output.getvalue())

    def test_passed_collection_prints_the_spindump_of_a_case_that_needed_its_retry(self):
        # 51789628060: three query timeouts passed their retry, and the only record of where the app was
        # stopped was removed unread. A phase without a spindump prints nothing.
        for name, printed in (("Spindump_0.txt", True), ("Screen Recording.mp4", False)):
            with self.subTest(name=name), tempfile.TemporaryDirectory() as directory:
                root = Path(directory)
                (root / "owned.xcresult").mkdir()

                def export(command, *, check, timeout):
                    destination = Path(command[command.index("--output-path") + 1])
                    (destination / "dump.txt").write_text(SPINDUMP, encoding="utf-8")
                    (destination / "manifest.json").write_text(json.dumps([{
                        "testIdentifier": "ApplicationChecks/testFictional()", "attachments": [
                            {"suggestedHumanReadableName": name, "exportedFileName": "dump.txt"}]}]))

                args = argparse.Namespace(commit="a" * 40, run_id=1, attempt=1, phase="ios-26-remaining",
                                          result="passed", device="iPhone 16", runtime="26.5", build="23F77",
                                          sdk="27.2", appearance="light", text_size="large",
                                          xcresult=root / "owned.xcresult", log=root / "n.log",
                                          fallback_log=root / "f.log", output=root / "out",
                                          tests=["testFictional"], language="ja")
                output = io.StringIO()
                with patch.object(evidence.subprocess, "run", side_effect=export), redirect_stdout(output):
                    evidence.collect(args)
                self.assertEqual(module.PREFIX in output.getvalue(), printed)
                self.assertEqual("FictionalApp.launch" in output.getvalue(), printed)

    def test_a_result_without_evidence_collection_prints_its_spindump_and_never_fails(self):
        def export(command, *, check, timeout):
            destination = Path(command[command.index("--output-path") + 1])
            (destination / "dump.txt").write_text(SPINDUMP, encoding="utf-8")
            (destination / "manifest.json").write_text(json.dumps([{
                "testIdentifier": "ApplicationChecks/testFictional()", "attachments": [
                    {"suggestedHumanReadableName": "Spindump_0.txt", "exportedFileName": "dump.txt"}]}]))

        for effect, expected in ((export, "FictionalApp.launch"), (OSError("fictional"), "unavailable: OSError")):
            with self.subTest(expected=expected), tempfile.TemporaryDirectory() as directory:
                bundle = Path(directory) / "owned.xcresult"
                output = []
                with patch.object(module.subprocess, "run", side_effect=effect):
                    module.print_from_result(bundle, emit=lambda text, flush: output.append(text))
                    self.assertEqual(output, [], "A missing bundle prints nothing")
                    bundle.mkdir()
                    module.print_from_result(bundle, emit=lambda text, flush: output.append(text))
                self.assertIn(expected, "\n".join(output))
                self.assertEqual(list(Path(directory).iterdir()), [bundle])


if __name__ == "__main__":
    unittest.main()
