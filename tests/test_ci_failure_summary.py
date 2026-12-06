"""Short failure summaries for UI runner logs, without changing results."""
import io
import os
from pathlib import Path
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import ci_failure_summary as module

FAILED_LOG = """2026-12-05T08:20:58.0000000Z Test Case '-[PickerTapChecks.ApplicationChecks testFictionalPass]' started.
2026-12-05T08:21:10.0000000Z Test Case '-[PickerTapChecks.ApplicationChecks testFictionalPass]' passed (12.000 seconds).
Test Case '-[PickerTapChecks.ApplicationChecks testFictionalFailure]' started.
/Users/runner/work/x/tests/ui/ApplicationChecks+Fictional.swift:42: error: -[PickerTapChecks.ApplicationChecks testFictionalFailure] : failed - Fictional button missing - Optional(Attributes: Application, 0x1, label: 'Takupoke' huge tree)
/Users/runner/work/x/tests/ui/ApplicationChecks+Fictional.swift:50: error: -[PickerTapChecks.ApplicationChecks testFictionalFailure] : second assertion
Test Case '-[PickerTapChecks.ApplicationChecks testFictionalFailure]' failed (77.500 seconds).
TAKUPOKE_RUNNER stage=test-phase-main-complete
"""

RUNNER_LOG = """Testing started
Testing failed:
\tThe operation couldn’t be completed. (Mach error -308 - (ipc/mig) server died)
\tPickerTapChecks-Runner encountered an error (Failed to install or launch the test runner.)

** TEST EXECUTE FAILED **
"""


class FailureSummaryTests(unittest.TestCase):
    def run_summary(self, text, status, *, summary_file=None):
        with tempfile.TemporaryDirectory(prefix="takupoke-summary-") as directory:
            log = Path(directory) / "phase.log"
            log.write_text(text, encoding="utf-8")
            environment = {"GITHUB_STEP_SUMMARY": str(summary_file)} if summary_file else {}
            output = io.StringIO()
            with patch.dict(os.environ, environment, clear=True), redirect_stdout(output):
                code = module.main(["--label", "App UI iOS 27 shard B", "--exit-status", str(status),
                                    str(log), str(Path(directory) / "missing.log")])
            return code, output.getvalue()

    def test_failed_case_reports_first_assertion_without_accessibility_tree(self):
        with tempfile.TemporaryDirectory(prefix="takupoke-summary-page-") as directory:
            page = Path(directory) / "summary.md"
            code, output = self.run_summary(FAILED_LOG, 1, summary_file=page)
            table = page.read_text(encoding="utf-8")
        self.assertEqual(code, 0)
        self.assertIn("TAKUPOKE_FAILURE_SUMMARY Classification: test failure", output)
        self.assertIn("TAKUPOKE_FAILURE_SUMMARY Passed test cases: 1", output)
        self.assertIn("FAILED testFictionalFailure (77.5s): ApplicationChecks+Fictional.swift:42 "
                      "failed - Fictional button missing - Optional(Attributes …", output)
        self.assertNotIn("huge tree", output)
        self.assertNotIn("second assertion", output)
        self.assertIn("Last runner stage: test-phase-main-complete", output)
        self.assertIn("::error title=UI test failed: testFictionalFailure::", output)
        self.assertIn("| failed | `testFictionalFailure` | 77.5 |", table)

    def test_runner_error_before_results_is_classified_and_annotated(self):
        code, output = self.run_summary(RUNNER_LOG, 65)
        self.assertEqual(code, 0)
        self.assertIn("Exit status: 65 (xcodebuild test failure)", output)
        self.assertIn("Classification: runner or simulator error before a test result", output)
        self.assertIn("TESTING FAILED The operation couldn’t be completed. (Mach error -308 - (ipc/mig) server died)",
                      output)
        self.assertIn("::error title=App UI iOS 27 shard B: runner or simulator error before a test result::", output)

    def test_cancelled_run_names_the_unfinished_case(self):
        log = "Test Case '-[PickerTapChecks.ApplicationChecks testFictionalLong]' started.\n    t = 46.19s Tap\n"
        _, output = self.run_summary(log, 130)
        self.assertIn("Classification: stopped by a deadline or cancellation during a test", output)
        self.assertIn("UNFINISHED testFictionalLong", output)

    def test_runner_deadline_marker_is_reported(self):
        _, output = self.run_summary("TIMING timeout: Manual preparation and UI runner, limit=2400s\n", 124)
        self.assertIn("DEADLINE Manual preparation and UI runner, limit=2400s", output)

    def test_annotation_and_table_text_are_escaped(self):
        self.assertEqual(module.escape_annotation("a%b\nc"), "a%25b%0Ac")
        self.assertEqual(module.cell("a|b"), "a\\|b")
        self.assertEqual(len(module.shorten("x" * 1000)), module.MESSAGE_LIMIT)

    def test_summary_errors_never_change_the_exit_status(self):
        output = io.StringIO()
        with patch.object(module, "summarize", side_effect=RuntimeError("private")), \
                patch("sys.stderr", output):
            self.assertEqual(module.main(["--label", "x", "--exit-status", "1"]), 0)
        self.assertEqual(output.getvalue().strip(), "TAKUPOKE_FAILURE_SUMMARY unavailable: RuntimeError")


if __name__ == "__main__":
    unittest.main()
