"""2026-12-15 user decisions: one in-job retry per failed case, and iOS 27 failures covered by iOS 26."""
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
sys.path.insert(0, str(ROOT / "tests"))
import release_gate as gate
import release_waiver as waiver
import ui_test_manifest as manifest
from test_release_waiver import COMMIT, FILES, GateWaiverTests, case, log

W2_27 = "Application iOS 27 UI W2"
W2_26 = "Application iOS 26 UI W2"
SCREENS_27 = "native-localization / Native iOS / localization-27-screens-en"
SCREENS_26 = "native-localization / Native iOS / localization-26-screens-en"


def passing(name, *, failing=(), skipped=()):
    """A complete log of a job's manifest selection with the given failures (no retry)."""
    tests = sorted(waiver.job_tests(name))
    results = [(test, "failed" if test in failing else "skipped" if test in skipped else "passed") for test in tests]
    return log(results, selected=[tests])


class RetryResultTests(unittest.TestCase):
    def test_a_failure_followed_by_its_retry_is_one_run(self):
        final, retried = manifest.retry_results([("testA", "failed"), ("testA", "passed"), ("testB", "passed")],
                                                ["testA", "testB"])
        self.assertEqual(final, {"testA": ["passed"], "testB": ["passed"]})
        self.assertEqual(retried, ["testA"])
        final, retried = manifest.retry_results([("testA", "failed"), ("testA", "failed")], ["testA"])
        self.assertEqual((final, retried), ({"testA": ["failed"]}, ["testA"]))

    def test_missing_extra_and_unexpected_runs_are_rejected(self):
        for results, expected in (
                ([("testA", "passed"), ("testA", "passed")], ["testA"]),
                ([("testA", "failed"), ("testA", "passed"), ("testA", "passed")], ["testA"]),
                ([("testA", "passed")], ["testA", "testB"]),
                ([("testA", "passed"), ("testC", "passed")], ["testA"]),
                ([("testA", "failed"), ("testA", "failed"), ("testA", "passed")], ["testA"])):
            with self.subTest(results=results), self.assertRaises(ValueError):
                manifest.retry_results(results, expected)

    def test_repeated_selection_keeps_each_run_and_its_retry(self):
        size = manifest.SYSTEM_SIZE_TEST
        results = [(size, "passed"), (size, "failed"), (size, "passed"), (size, "passed"), (size, "passed")]
        final, retried = manifest.retry_results(results, [size] * 4)
        self.assertEqual(final[size], ["passed"] * 4)
        self.assertEqual(retried, [size])
        with self.assertRaises(ValueError):
            manifest.retry_results(results[:-1], [size] * 4)

    def test_verification_reports_retries_and_rejects_a_second_failure(self):
        text = case("testA", "failed") + case("testA", "passed") + case("testB", "passed")
        manifest.validate_results(text, ["testA", "testB"], 27)
        with self.assertRaises(ValueError):
            manifest.validate_results(case("testA", "failed") + case("testA", "failed"), ["testA"], 27)

    def test_waiver_parsing_counts_a_passed_retry_as_passed(self):
        text = log([("testA", "failed"), ("testA", "passed"), (FILES, "failed"), (FILES, "failed")],
                   selected=[["testA", FILES]])
        self.assertEqual(waiver.failed_tests(text, {FILES}), [FILES])
        text = log([("testA", "failed"), ("testA", "failed"), (FILES, "failed"), (FILES, "failed")],
                   selected=[["testA", FILES]])
        with self.assertRaisesRegex(ValueError, "Failures outside the waived tests: testA"):
            waiver.failed_tests(text, {FILES})


class IOS27TwinTests(unittest.TestCase):
    def test_twins_and_manifest_selections(self):
        self.assertEqual(waiver.ios26_twin(W2_27), W2_26)
        self.assertEqual(waiver.ios26_twin("Manual correction iOS 27 / " + manifest.MANUAL_CASES[0]),
                         "Manual correction iOS 26 / " + manifest.MANUAL_CASES[0])
        self.assertEqual(waiver.ios26_twin("Warning evidence / permission-ios27"), "Warning evidence / permission-ios26")
        self.assertIsNone(waiver.ios26_twin(W2_26))
        self.assertIsNone(waiver.ios26_twin("Warning evidence / ipad-compatibility"))
        self.assertEqual(waiver.job_tests(W2_27), frozenset(manifest.SHARDS["W2"]))
        # The English iOS 27 screens add VoiceOver, which its iOS 26 twin does not select.
        self.assertEqual(waiver.job_tests(SCREENS_27) - waiver.job_tests(SCREENS_26), {manifest.VOICEOVER_TEST})
        with self.assertRaises(ValueError):
            waiver.job_tests("Application iOS 27 UI Z")

    def test_failures_that_passed_on_ios26_are_covered(self):
        failing = sorted(waiver.job_tests(W2_27))[:2]
        covered, uncovered = waiver.twin_coverage(W2_27, passing(W2_27, failing=failing), W2_26, passing(W2_26))
        self.assertEqual((covered, uncovered), (failing, []))
        covered, uncovered = waiver.twin_coverage(W2_27, passing(W2_27, failing=failing), W2_26,
                                                  passing(W2_26, failing=failing[:1]))
        self.assertEqual((covered, uncovered), (failing[1:], failing[:1]))

    def test_a_truncated_ios27_log_is_covered_only_by_tests_that_passed_on_ios26(self):
        covered, uncovered = waiver.twin_coverage(W2_27, "", W2_26, passing(W2_26))
        self.assertEqual(set(covered), waiver.job_tests(W2_27))
        self.assertEqual(uncovered, [])
        covered, uncovered = waiver.twin_coverage(SCREENS_27, "", SCREENS_26, passing(SCREENS_26))
        self.assertEqual(uncovered, [manifest.VOICEOVER_TEST])

    def test_a_skipped_ios26_result_never_covers(self):
        voiceover = manifest.VOICEOVER_TEST
        shard = next(name for name, tests in manifest.SHARDS.items() if voiceover in tests)
        ios27, ios26 = f"Application iOS 27 UI {shard}", f"Application iOS 26 UI {shard}"
        covered, uncovered = waiver.twin_coverage(ios27, passing(ios27, failing=(voiceover,)), ios26,
                                                  passing(ios26, skipped=(voiceover,)))
        self.assertEqual(uncovered, [voiceover])

    def test_only_the_real_twin_is_accepted(self):
        with self.assertRaises(ValueError):
            waiver.twin_coverage(W2_27, "", "Application iOS 26 UI W1", passing("Application iOS 26 UI W1"))


class GateTwinTests(unittest.TestCase):
    def jobs(self, **overrides):
        return GateWaiverTests().jobs(**overrides)

    def logs(self, jobs, **by_name):
        return {job["id"]: by_name.get(job["name"], passing(job["name"]) if waiver_selection(job["name"]) else "")
                for job in jobs}

    def test_ios27_failures_covered_by_ios26_need_no_waiver(self):
        failing = sorted(waiver.job_tests(W2_27))[:1]
        jobs = self.jobs(**{W2_27: {"conclusion": "failure", "steps": [
            {"name": "Exercise app screens", "conclusion": "failure"}]}})
        logs = self.logs(jobs, **{W2_27: passing(W2_27, failing=failing)})
        self.assertEqual(gate.require_waived(jobs, run_id=7, attempt=2, commit=COMMIT, waived=frozenset(),
                                             read_log=logs.__getitem__), {})

    def test_uncovered_ios27_failures_still_need_the_user_waiver(self):
        jobs = self.jobs(**{W2_27: {"conclusion": "failure", "steps": [
            {"name": "Exercise app screens", "conclusion": "failure"}]}})
        other = sorted(waiver.job_tests(W2_27) - {FILES})[0]
        logs = self.logs(jobs, **{W2_27: passing(W2_27, failing=(FILES, other)), W2_26: passing(W2_26, failing=(FILES,))})
        with self.assertRaisesRegex(ValueError, "not passed on iOS 26: " + FILES):
            gate.require_waived(jobs, run_id=7, attempt=2, commit=COMMIT, waived=frozenset(),
                                read_log=logs.__getitem__)
        # With the exact waiver the Files failure is waived and the other failure is covered by iOS 26.
        self.assertEqual(gate.require_waived(jobs, run_id=7, attempt=2, commit=COMMIT, waived={FILES},
                                             read_log=logs.__getitem__), {W2_27: [FILES]})

    def test_a_twin_from_another_attempt_is_rejected(self):
        jobs = self.jobs(**{W2_27: {"conclusion": "failure", "steps": [
            {"name": "Exercise app screens", "conclusion": "failure"}]}, W2_26: {"run_attempt": 1}})
        logs = self.logs(jobs, **{W2_27: passing(W2_27, failing=sorted(waiver.job_tests(W2_27))[:1])})
        with self.assertRaisesRegex(ValueError, "another run, attempt or commit"):
            gate.require_waived(jobs, run_id=7, attempt=2, commit=COMMIT, waived=frozenset(),
                                read_log=logs.__getitem__)

    def test_ios26_failures_are_never_covered(self):
        jobs = self.jobs(**{W2_26: {"conclusion": "failure", "steps": [
            {"name": "Exercise app screens", "conclusion": "failure"}]}})
        logs = self.logs(jobs, **{W2_26: passing(W2_26, failing=sorted(waiver.job_tests(W2_26))[:1])})
        with self.assertRaisesRegex(ValueError, "did not succeed"):
            gate.require_waived(jobs, run_id=7, attempt=2, commit=COMMIT, waived=frozenset(),
                                read_log=logs.__getitem__)


def waiver_selection(name):
    try:
        waiver.job_tests(name)
    except ValueError:
        return False
    return True


if __name__ == "__main__":
    unittest.main()
