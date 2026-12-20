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
SCREENS_26 = "native-localization / Native iOS / localization-26-screens-en+notification-background-en+errors-permission"
MANUAL_27, MANUAL_26 = "Manual correction iOS 27 / ", "Manual correction iOS 26 / "


def passing(name, *, failing=(), skipped=()):
    """A complete log of a job's manifest selection; each failure fails its in-job retry too."""
    tests = sorted(waiver.job_tests(name))
    results = []
    for test in tests:
        status = "failed" if test in failing else "skipped" if test in skipped else "passed"
        results += [(test, status)] * (2 if status == "failed" else 1)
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
        # Retries follow every first run: two failed runs, both retried, pair in order (reviewed 2026-12-15).
        final, _ = manifest.retry_results([(size, "failed"), (size, "failed"), (size, "passed"), (size, "passed"),
                                           (size, "passed"), (size, "failed")], [size] * 4)
        self.assertEqual(final[size], ["passed", "failed", "passed", "passed"])
        # An unretried failure stays a failure; a partial retry or a retry of a passed run is rejected.
        self.assertEqual(manifest.retry_results(results[:-1], [size] * 4)[0][size],
                         ["passed", "failed", "passed", "passed"])
        for bad in ([(size, "failed"), (size, "failed"), (size, "passed")],
                    [(size, "passed"), (size, "passed"), (size, "passed")]):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                manifest.retry_results(bad, [size] * 2)

    def test_verification_reports_retries_and_rejects_a_second_failure(self):
        text = case("testA", "failed") + case("testA", "passed") + case("testB", "passed")
        manifest.validate_results(text, ["testA", "testB"], 27)
        with self.assertRaises(ValueError):
            manifest.validate_results(case("testA", "failed") + case("testA", "failed"), ["testA"], 27)

    def test_a_deferred_retry_at_the_end_of_the_job_is_paired_with_its_failure(self):
        retry = "TAKUPOKE_UI_RETRY_SELECTED phase=p0 -only-testing:PickerTapChecks/ApplicationChecks/" + FILES + "\n"
        text = log([(FILES, "failed"), ("testA", "passed")], selected=[["testA", FILES]],
                   extra=retry + case(FILES, "failed"))
        self.assertEqual(waiver.failed_tests(text, {FILES}), [FILES])
        text = log([(FILES, "failed"), ("testA", "passed")], selected=[["testA", FILES]],
                   extra=retry + case(FILES, "passed") + case("testA", "failed"))
        # A passed case never runs again; an extra result is rejected.
        with self.assertRaisesRegex(ValueError, "lacks its exact result"):
            waiver.failed_tests(text, {FILES})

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

    def twin(self, name, conclusion="success"):
        return {"name": name, "status": "completed", "conclusion": conclusion}

    def test_only_tests_passed_by_a_successful_twin_are_covered(self):
        self.assertEqual(waiver.twin_passed(W2_27, self.twin(W2_26), passing(W2_26)), waiver.job_tests(W2_27))
        self.assertEqual(waiver.twin_passed(W2_27, self.twin(W2_26, "failure"), passing(W2_26)), frozenset())
        # English iOS 27 screens add VoiceOver, which the iOS 26 twin does not select.
        covered = waiver.twin_passed(SCREENS_27, self.twin(SCREENS_26), passing(SCREENS_26))
        self.assertNotIn(manifest.VOICEOVER_TEST, covered)
        with self.assertRaises(ValueError):
            waiver.twin_passed(W2_27, self.twin("Application iOS 26 UI W1"), passing("Application iOS 26 UI W1"))

    def test_a_skipped_ios26_result_never_covers(self):
        voiceover = manifest.VOICEOVER_TEST
        shard = next(name for name, tests in manifest.SHARDS.items() if voiceover in tests)
        ios27, ios26 = f"Application iOS 27 UI {shard}", f"Application iOS 26 UI {shard}"
        covered = waiver.twin_passed(ios27, self.twin(ios26), passing(ios26, skipped=(voiceover,)))
        self.assertNotIn(voiceover, covered)

    def test_manual_twins_read_their_own_suite(self):
        test = manifest.MANUAL_CASES[0]
        line = f"Test Case '-[PickerTapChecks.ManualAssistanceChecks {test}]' passed (1.0 seconds).\n"
        self.assertEqual(waiver.twin_passed(MANUAL_27 + test, self.twin(MANUAL_26 + test), line), {test})


def manual_log(test, *results, reached=True, extra="", others=()):
    """A manual runner log; `others` are the rest of the group's cases, which passed."""
    text = "TAKUPOKE_MANUAL_RUNNER stage=test-enter\n" if reached else ""
    text += "".join(f"Test Case '-[PickerTapChecks.ManualAssistanceChecks {other}]' passed (1.0 seconds).\n"
                    for other in others)
    text += "".join(f"Test Case '-[PickerTapChecks.ManualAssistanceChecks {test}]' {result} (1.0 seconds).\n"
                    for result in results)
    return text + extra


def manual_group(test):
    """The group of a manual case and the group's other cases (ui_test_manifest.MANUAL_GROUPS)."""
    group = next(name for name, cases in manifest.MANUAL_GROUPS.items() if test in cases)
    return group, tuple(case for case in manifest.MANUAL_GROUPS[group] if case != test)


class LocalizedManualTwinTests(unittest.TestCase):
    def test_localized_manual_jobs_use_the_manual_suite_and_step(self):
        test = manifest.MANUAL_CASES[0]
        group, others = manual_group(test)
        ios27 = f"native-localization / Native iOS / localization-27-manual-{group}"
        ios26 = f"native-localization / Native iOS / localization-26-manual-{group}"
        line = f"Test Case '-[PickerTapChecks.ManualAssistanceChecks {test}]' passed (1.0 seconds).\n"
        self.assertEqual(waiver.twin_passed(ios27, {"name": ios26, "status": "completed", "conclusion": "success"},
                                            line), {test})
        job = {"name": ios27, "status": "completed", "conclusion": "failure", "steps": [
            {"name": "Test localized manual correction and recovery", "conclusion": "failure"}]}
        self.assertEqual(waiver.waivable_job(job, manual_log(test, "failed", "failed", others=others), frozenset(),
                                             covered=frozenset({test})), [])
        # Every case of the group needs its result, not only the failed one.
        with self.assertRaisesRegex(ValueError, "lacks its exact result"):
            waiver.waivable_job(job, manual_log(test, "failed", "failed", others=others[1:]), frozenset(),
                                covered=frozenset({test}))


class GateTwinTests(unittest.TestCase):
    FAILED_STEP = {"conclusion": "failure", "steps": [{"name": "Exercise app screens", "conclusion": "failure"}]}

    def jobs(self, **overrides):
        return GateWaiverTests().jobs(**overrides)

    def logs(self, jobs, **by_name):
        return {job["id"]: by_name.get(job["name"], passing(job["name"]) if waiver_selection(job["name"]) else "")
                for job in jobs}

    def gate(self, jobs, logs, waived=frozenset()):
        return gate.require_waived(jobs, run_id=7, attempt=2, commit=COMMIT, waived=waived,
                                   read_log=logs.__getitem__)

    def test_ios27_failures_covered_by_ios26_need_no_waiver(self):
        failing = sorted(waiver.job_tests(W2_27))[:2]
        jobs = self.jobs(**{W2_27: self.FAILED_STEP})
        logs = self.logs(jobs, **{W2_27: passing(W2_27, failing=failing)})
        self.assertEqual(self.gate(jobs, logs), {})
        # A covered failure needs no waiver, so a waiver that nothing needs is refused.
        with self.assertRaisesRegex(ValueError, "no required check needed it"):
            self.gate(jobs, logs, waived={FILES})

    def test_uncovered_ios27_failures_still_need_the_user_waiver(self):
        jobs = self.jobs(**{W2_27: self.FAILED_STEP, W2_26: self.FAILED_STEP})
        logs = self.logs(jobs, **{W2_27: passing(W2_27, failing=(FILES,)), W2_26: passing(W2_26, failing=(FILES,))})
        with self.assertRaisesRegex(ValueError, "did not succeed"):
            self.gate(jobs, logs)
        self.assertEqual(self.gate(jobs, logs, waived={FILES}).get(W2_27), [FILES])

    def test_ios27_only_tests_are_never_covered(self):
        jobs = self.jobs(**{SCREENS_27: {"conclusion": "failure", "steps": [
            {"name": "Test real product UI localization with fictional data", "conclusion": "failure"}]},
            gate.LOCALIZATION_JOB: {"conclusion": "skipped"}})
        jobs.append({"id": 901, "name": SCREENS_27, "run_id": 7, "run_attempt": 2, "head_sha": COMMIT,
                     "status": "completed", "conclusion": "failure", "steps": [
                         {"name": "Test real product UI localization with fictional data", "conclusion": "failure"}]})
        jobs.append({"id": 902, "name": SCREENS_26, "run_id": 7, "run_attempt": 2, "head_sha": COMMIT,
                     "status": "completed", "conclusion": "success"})
        jobs = [job for job in jobs if job["name"] != SCREENS_27 or job["id"] == 901]
        logs = self.logs(jobs, **{SCREENS_27: passing(SCREENS_27, failing=(manifest.VOICEOVER_TEST,))})
        with self.assertRaisesRegex(ValueError, manifest.VOICEOVER_TEST):
            self.gate(jobs, logs)

    def test_a_step_failure_with_all_tests_passed_is_not_covered(self):
        jobs = self.jobs(**{W2_27: {"conclusion": "failure", "steps": [
            {"name": "Exercise app screens", "conclusion": "success"},
            {"name": "Retain the fictional screenshots", "conclusion": "failure"}]}})
        with self.assertRaisesRegex(ValueError, "UI test step alone failed"):
            self.gate(jobs, self.logs(jobs))
        jobs = self.jobs(**{W2_27: self.FAILED_STEP})
        with self.assertRaisesRegex(ValueError, "Failures outside the waived tests"):
            self.gate(jobs, self.logs(jobs))

    def test_cancelled_crashed_or_truncated_ios27_jobs_are_not_covered(self):
        cancelled = self.jobs(**{W2_27: {"conclusion": "cancelled", "steps": [
            {"name": "Exercise app screens", "conclusion": "cancelled"}]}})
        with self.assertRaisesRegex(ValueError, "UI test step alone failed"):
            self.gate(cancelled, self.logs(cancelled, **{W2_27: ""}))
        jobs = self.jobs(**{W2_27: self.FAILED_STEP})
        tests = sorted(waiver.job_tests(W2_27))
        for text, message in (("", "every selected phase ran"),
                              (log([(tests[0], "failed")], selected=[tests]), "lacks its exact result"),
                              (passing(W2_27, failing=tests[:1]).replace("TAKUPOKE_UI_FAILED_PHASES", "X"),
                               "every selected phase ran"),
                              (passing(W2_27, failing=tests[:1]) + "TIMING timeout: App UI runner, limit=1s\n",
                               "runner, simulator or deadline")):
            with self.subTest(message=message), self.assertRaisesRegex(ValueError, message):
                self.gate(jobs, self.logs(jobs, **{W2_27: text}))

    def test_each_failed_run_must_fail_its_own_retry(self):
        size = manifest.SYSTEM_SIZE_TEST
        shard = next(name for name, tests in manifest.SHARDS.items() if size in tests)
        ios27 = f"Application iOS 27 UI {shard}"
        jobs = self.jobs(**{ios27: self.FAILED_STEP})
        tests = sorted(waiver.job_tests(ios27))
        # Both runs failed but only one retry ran: rejected as an incomplete result.
        results = [(test, "passed") for test in tests if test != size] + [
            (size, "failed"), (size, "failed"), (size, "failed")]
        text = log(results, selected=[tests, [size]])
        with self.assertRaisesRegex(ValueError, "lacks its exact result"):
            self.gate(jobs, self.logs(jobs, **{ios27: text}))
        # No retry at all is covered only when the runner logged that it skipped the retry.
        unretried = log([(test, "failed" if test == size else "passed") for test in tests], selected=[tests])
        with self.assertRaisesRegex(ValueError, "without its retry"):
            self.gate(jobs, self.logs(jobs, **{ios27: unretried}))
        skipped = unretried + f"TAKUPOKE_UI_RETRY_SKIPPED tests=testOther,{size} reason=7 failed cases exceed the limit\n"
        self.assertEqual(self.gate(jobs, self.logs(jobs, **{ios27: skipped})), {})
        # A skip for other cases, or a retry that was not run for another reason, covers nothing.
        for line in ("TAKUPOKE_UI_RETRY_SKIPPED tests=testOther reason=deadline\n",
                     "TAKUPOKE_UI_RETRY_NOT_RUN phase=manual reason=no retryable case\n"):
            with self.subTest(line=line), self.assertRaisesRegex(ValueError, "without its retry"):
                self.gate(jobs, self.logs(jobs, **{ios27: unretried + line}))

    def test_a_twin_from_another_attempt_is_rejected(self):
        jobs = self.jobs(**{W2_27: self.FAILED_STEP, W2_26: {"run_attempt": 1}})
        logs = self.logs(jobs, **{W2_27: passing(W2_27, failing=sorted(waiver.job_tests(W2_27))[:1])})
        with self.assertRaisesRegex(ValueError, "another run, attempt or commit"):
            self.gate(jobs, logs)

    def test_ios26_failures_are_never_covered(self):
        jobs = self.jobs(**{W2_26: self.FAILED_STEP})
        logs = self.logs(jobs, **{W2_26: passing(W2_26, failing=sorted(waiver.job_tests(W2_26))[:1])})
        with self.assertRaisesRegex(ValueError, "did not succeed"):
            self.gate(jobs, logs)

    def test_manual_ios27_failures_are_covered_only_after_a_complete_run(self):
        test = manifest.MANUAL_CASES[0]
        group, others = manual_group(test)
        step = {"conclusion": "failure", "steps": [
            {"name": "Exercise one group of manual cases and require their exact completion", "conclusion": "failure"}]}
        jobs = self.jobs(**{MANUAL_27 + group: step})
        self.assertIn(MANUAL_27 + group, {job["name"] for job in jobs})
        passed26 = manual_log(test, "passed", others=others)
        self.assertEqual(self.gate(jobs, self.logs(jobs, **{
            MANUAL_27 + group: manual_log(test, "failed", "failed", others=others), MANUAL_26 + group: passed26})), {})
        for text, message in ((manual_log(test, "failed", others=others), "without its retry"),
                              (manual_log(test, "failed", "failed", "failed", others=others), "lacks its exact result"),
                              (manual_log(test, "failed", "failed", others=others[1:]), "lacks its exact result"),
                              (manual_log(test, reached=False, others=others), "did not reach"),
                              (manual_log(test, others=others,
                                          extra="TIMING timeout: Manual preparation and UI runner, limit=3000s\n"),
                               "runner, simulator or deadline"),
                              (manual_log(test, "failed", "passed", others=others), "Failures outside")):
            with self.subTest(message=message), self.assertRaisesRegex(ValueError, message):
                self.gate(jobs, self.logs(jobs, **{MANUAL_27 + group: text, MANUAL_26 + group: passed26}))
        # Several failed cases of one group are covered when the iOS 26 twin passed each of them.
        both = manual_log(test, "failed", "failed", others=others[1:]) + manual_log(
            others[0], "failed", "failed", reached=False)
        self.assertEqual(self.gate(jobs, self.logs(jobs, **{MANUAL_27 + group: both, MANUAL_26 + group: passed26})), {})
        # A twin that did not succeed covers nothing.
        failed26 = self.jobs(**{MANUAL_27 + group: step, MANUAL_26 + group: step})
        with self.assertRaisesRegex(ValueError, "did not succeed"):
            self.gate(failed26, self.logs(failed26, **{MANUAL_27 + group: both, MANUAL_26 + group: passed26}))


def waiver_selection(name):
    try:
        waiver.job_tests(name)
    except ValueError:
        return False
    return True


if __name__ == "__main__":
    unittest.main()
