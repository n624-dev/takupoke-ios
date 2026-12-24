"""Deferred retry at the end of a UI job (2026-12-15 user decision)."""
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import ui_retry
import ui_test_manifest as manifest

PREFIX = "-only-testing:PickerTapChecks/ApplicationChecks/"


def result(test, status, seconds=30.0, suite="ApplicationChecks"):
    return f"Test Case '-[PickerTapChecks.{suite} {test}]' {status} ({seconds} seconds).\n"


class CandidateTests(unittest.TestCase):
    def test_only_failed_cases_of_a_complete_phase_are_retried(self):
        log = result("testA", "passed") + result("testB", "failed") + result("testC", "failed")
        self.assertEqual(ui_retry.candidates(log, ["testA", "testB", "testC"], "ApplicationChecks", 27),
                         ["testB", "testC"])

    def test_incomplete_or_runner_failures_are_not_retried(self):
        failed = result("testA", "failed")
        for log, expected in ((failed, ["testA", "testB"]),
                              (failed + result("testB", "passed") + "Testing failed:\n", ["testA", "testB"]),
                              (failed + "TIMING timeout: App UI iOS 27 shard A, limit=1s\n", ["testA"]),
                              (failed + result("testA", "passed"), ["testA"]),
                              (result("testA", "passed"), ["testA"]),
                              (failed + result("testB", "skipped"), ["testA", "testB"])):
            with self.subTest(log=log):
                self.assertEqual(ui_retry.candidates(log, expected, "ApplicationChecks", 27), [])

    def test_the_ios26_voiceover_skip_is_expected(self):
        log = result("testA", "failed") + result(manifest.VOICEOVER_TEST, "skipped")
        self.assertEqual(ui_retry.candidates(log, ["testA", manifest.VOICEOVER_TEST], "ApplicationChecks", 26), ["testA"])
        self.assertEqual(ui_retry.candidates(log, ["testA", manifest.VOICEOVER_TEST], "ApplicationChecks", 27), [])

    def test_the_cli_reads_selectors_and_manual_suite(self):
        path = ROOT / "tests" / ".ui-retry-candidates.log"
        try:
            path.write_text(result("testM", "failed", suite="ManualAssistanceChecks"))
            from contextlib import redirect_stdout
            import io
            output = io.StringIO()
            with redirect_stdout(output):
                ui_retry.main(["candidates", "--log", str(path), "--suite", "ManualAssistanceChecks", "--ios", "27", "--",
                               "-only-testing:PickerTapChecks/ManualAssistanceChecks/testM"])
            self.assertEqual(output.getvalue(), "testM\n")
        finally:
            path.unlink(missing_ok=True)


class PermissionPromptTests(unittest.TestCase):
    REQUEST = "CI_SIMULATOR_EVENT pid=1 stage=notification-auth-request\n"
    ANSWER = "CI_SIMULATOR_EVENT pid=1 stage=notification-auth-callback\n"

    def case(self, test, body, status="failed"):
        return f"Test Case '-[PickerTapChecks.ApplicationChecks {test}]' started.\n" + body + result(test, status)

    def test_only_a_failed_case_with_an_unanswered_request_leaves_a_prompt(self):
        for log, expected in ((self.case("testA", self.REQUEST), True),
                              (self.case("testA", self.REQUEST + self.ANSWER), False),
                              (self.case("testA", self.REQUEST + self.ANSWER + self.REQUEST), True),
                              (self.case("testA", ""), False),
                              # Another case's request does not count for the retried one.
                              (self.case("testB", self.REQUEST, "passed") + self.case("testA", ""), False)):
            with self.subTest(log=log):
                self.assertEqual(ui_retry.permission_unanswered(log, ["testA"], "ApplicationChecks"), expected)


class PlanTests(unittest.TestCase):
    def test_waits_until_ten_minutes_after_the_simulator_was_ready(self):
        self.assertEqual(ui_retry.plan(1000, 900, [30]), (500, None))
        self.assertEqual(ui_retry.plan(5000, 900, [30]), (0, None))

    def test_too_many_cases_or_a_close_deadline_skip_the_retry(self):
        self.assertIsNotNone(ui_retry.plan(5000, 0, [30] * (ui_retry.MAX_RETRY_CASES + 1))[1])
        margin = ui_retry.DEADLINE_MARGIN_SECONDS
        self.assertIsNotNone(ui_retry.plan(5000, 0, [30], deadline=5000 + margin)[1])
        self.assertIsNone(ui_retry.plan(5000, 0, [30], deadline=5000 + margin + 120 + 1)[1])
        # A fresh device boots and waits again.
        self.assertIsNotNone(ui_retry.plan(5000, 0, [30], deadline=5000 + 1000, boots=1)[1])
        one, two = (margin + 120 + boots * (ui_retry.BOOT_SECONDS + ui_retry.RETRY_AFTER_READY_SECONDS)
                    for boots in (1, 2))
        self.assertIsNone(ui_retry.plan(5000, 0, [30], deadline=5000 + one, boots=1)[1])
        self.assertIsNotNone(ui_retry.plan(5000, 0, [30], deadline=5000 + one, boots=2)[1])
        self.assertIsNone(ui_retry.plan(5000, 0, [30], deadline=5000 + two, boots=2)[1])

    def test_retried_results_verify_as_one_run(self):
        log = result("testA", "failed") + result("testB", "passed") + result("testA", "passed")
        manifest.validate_results(log, ["testA", "testB"], 27)
        with self.assertRaises(ValueError):
            manifest.validate_results(result("testA", "failed") + result("testA", "failed"), ["testA"], 27)


class RunnerScriptTests(unittest.TestCase):
    def test_app_runner_defers_failed_cases_to_the_end(self):
        runner = (ROOT / "tools/test-app-ui.sh").read_text()
        self.assertNotIn("-retry-tests-on-failure", runner)
        self.assertIn('--simulator "$simulator_id" --runtime "$runtime" -- "$@"', runner)
        self.assertIn('"$phase_status" != "0" && "$ui_retry_mode" == "0"', runner)
        self.assertLess(runner.index("    run_deferred_retries\n"), runner.index("TAKUPOKE_UI_FAILED_PHASES"))
        self.assertIn("printf 'TAKUPOKE_UI_RETRY_SELECTED phase=%s %s\\n'", runner)
        self.assertIn('xcrun simctl uninstall "$simulator_id" jp.n624.takupoke.app-checks', runner)
        self.assertIn('--deadline "${TKPK_UI_RUNNER_DEADLINE:-0}" --deadline "${TKPK_JOB_DEADLINE:-0}"', runner)
        # A retry never prints a phase selection, so the release gate's selection counts stay exact.
        retry = runner.split("retry_one_phase() {", 1)[1].split("\n    }\n", 1)[0]
        self.assertNotIn("TAKUPOKE_UI_SELECTED", retry)

    def test_manual_runner_defers_its_retry(self):
        runner = (ROOT / "tools/test-manual-ui.sh").read_text()
        self.assertNotIn("-retry-tests-on-failure", runner)
        self.assertIn('cat "$scratch_dir/manual-retry.log" >> "$scratch_dir/manual-ui.log"', runner)
        self.assertIn('retry_bundle="$scratch_dir/ManualRetryResults.xcresult"', runner)

    def test_the_earliest_deadline_applies(self):
        import io
        from contextlib import redirect_stdout
        output = io.StringIO()
        import time
        now = int(time.time())
        with redirect_stdout(output):
            ui_retry.main(["plan", "--ready", "0", "--deadline", str(now + 86400), "--deadline", str(now + 60),
                           "--deadline", "0", "testA"])
        self.assertTrue(output.getvalue().startswith("skip "), output.getvalue())

    def test_every_ui_job_records_its_own_deadline(self):
        import re
        for name in ("ios-release.yml", "ios-localization.yml"):
            workflow = (ROOT / ".github/workflows" / name).read_text()
            for block in re.split(r"(?m)^(?=  [A-Za-z0-9_-]+:\n)", workflow.split("\njobs:\n", 1)[1]):
                if "bash -n tools/test-app-ui.sh" in block or not re.search(r"tools/test-(app|manual)-ui\.sh", block):
                    continue
                minutes = re.search(r"(?m)^    timeout-minutes: (\d+)$", block)[1]
                self.assertIn(f'echo "TKPK_JOB_DEADLINE=$(( $(date +%s) + {minutes} * 60 ))" >> "$GITHUB_ENV"', block)
                self.assertLess(block.index("Record the job deadline"), block.index("actions/checkout"))

    def test_skips_name_their_cases_and_probes_bound_or_disable_the_retry(self):
        for name in ("test-app-ui.sh", "test-manual-ui.sh"):
            runner = (ROOT / "tools" / name).read_text()
            self.assertIn("printf 'TAKUPOKE_UI_RETRY_SKIPPED tests=%s reason=%s\\n'", runner)
            self.assertIn("TAKUPOKE_UI_RETRY_NOT_RUN", runner)
            self.assertIn('"${TKPK_UI_DEFERRED_RETRY:-1}"', runner)
        workflows = ROOT / ".github/workflows"
        for name in ("application-relaunch-native-probe.yml", "week-appearance-probe.yml"):
            self.assertIn("TKPK_UI_DEFERRED_RETRY: '0'", (workflows / name).read_text())
        self.assertIn('echo "TKPK_JOB_DEADLINE=', (workflows / "manual-input-native-probe.yml").read_text())

    def test_release_runners_receive_their_deadline(self):
        for name in ("ios-release.yml", "ios-localization.yml"):
            workflow = (ROOT / ".github/workflows" / name).read_text()
            for line in workflow.splitlines():
                if 'timed_command.py --timeout' in line and ('"App UI runner"' in line or '"Manual preparation' in line):
                    timeout = line.split("--timeout ", 1)[1].split()[0]
                    self.assertIn(f"TKPK_UI_RUNNER_DEADLINE=$(( $(date +%s) + {timeout} ))", line)


if __name__ == "__main__":
    unittest.main()
