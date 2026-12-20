"""The user's release waiver accepts only exact, Apple-screen test failures."""
from pathlib import Path
import sys
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import release_gate as gate
import release_waiver as waiver

COMMIT = "a" * 40
FILES = "testSetupAndMaterialsCancelTheNativeFilePicker"
SIZE = "testTimetableUsesSystemTextSize"
PREFIX = "-only-testing:PickerTapChecks/ApplicationChecks/"


def case(name, result):
    return f"2026-12-08T01:00:00.0000000Z Test Case '-[PickerTapChecks.ApplicationChecks {name}]' {result} (1.0 seconds).\n"


def log(results, *, selected=None, completed=True, extra=""):
    selected = selected or [[name] for name, _ in results]
    text = "".join(f"TAKUPOKE_UI_SELECTED phase=p{i} " + " ".join(PREFIX + name for name in names) + "\n"
                   for i, names in enumerate(selected))
    text += "".join(case(name, result) for name, result in results) + extra
    return text + ("TAKUPOKE_UI_FAILED_PHASES p0\n" if completed else "")


class WaiverParsingTests(unittest.TestCase):
    def test_empty_request_is_no_waiver(self):
        self.assertEqual(waiver.parse(COMMIT, "", ""), frozenset())

    def test_exact_user_approval_is_required_for_allowed_tests_only(self):
        tests = "testVoiceOverReadsTimetableCard," + FILES
        approval = waiver.approval_text(COMMIT, {FILES, "testVoiceOverReadsTimetableCard"})
        self.assertEqual(approval, f"User waived {COMMIT} {FILES},testVoiceOverReadsTimetableCard")
        self.assertEqual(waiver.parse(COMMIT, tests, approval), {FILES, "testVoiceOverReadsTimetableCard"})
        for tests, approval in (
                (FILES, ""), (FILES, waiver.approval_text("b" * 40, {FILES})), ("", "User waived"),
                (FILES + "," + FILES, waiver.approval_text(COMMIT, {FILES})),
                # Other notification cases stay required.
                ("testCountdownNotificationRouteOpensCurrentDetailAndMissingTargetList",
                 waiver.approval_text(COMMIT, {"testCountdownNotificationRouteOpensCurrentDetailAndMissingTargetList"})),
                ("testPreparedWeeksMoveContinuouslyAndKeepTheirHeadersStable",
                 waiver.approval_text(COMMIT, {"testPreparedWeeksMoveContinuouslyAndKeepTheirHeadersStable"}))):
            with self.subTest(tests=tests, approval=approval):
                with self.assertRaises(ValueError):
                    waiver.parse(COMMIT, tests, approval)
        self.assertNotIn("testCountdownNotificationRouteOpensCurrentDetailAndMissingTargetList", waiver.ALL_WAIVABLE)


class WaiverLogTests(unittest.TestCase):
    def test_only_waived_failures_with_every_other_selected_test_passing(self):
        text = log([("testA", "passed"), (FILES, "failed"), (SIZE, "passed"), (SIZE, "passed")],
                   selected=[["testA", FILES], [SIZE], [SIZE]])
        self.assertEqual(waiver.failed_tests(text, {FILES}), [FILES])

    def test_tolerated_warm_launch_timeout_does_not_block_a_waiver(self):
        text = log([("testA", "passed"), (FILES, "failed")],
                   extra="TIMING timeout: Warm app terminate, limit=60s\n")
        self.assertEqual(waiver.failed_tests(text, {FILES}), [FILES])

    def test_unwaivable_shapes_are_rejected(self):
        cases = {
            "other failure": log([("testA", "failed"), (FILES, "failed")]),
            "no failure": log([("testA", "passed")]),
            "phases cut short": log([("testA", "passed"), (FILES, "failed")], completed=False),
            "missing result": log([(FILES, "failed")], selected=[["testA", FILES]]),
            "missing repeat": log([(FILES, "failed"), (SIZE, "passed")], selected=[[FILES], [SIZE], [SIZE]]),
            "unselected result": log([(FILES, "failed"), ("testB", "passed")], selected=[[FILES]]),
            "skipped": log([(FILES, "failed"), ("testA", "skipped")]),
            "runner error": log([(FILES, "failed")], extra="Testing failed:\n\tMach error -308\n"),
            "deadline": log([(FILES, "failed")], extra="TIMING timeout: App UI runner, limit=4200s\n"),
            "warm launch and deadline": log([(FILES, "failed")], extra="TIMING timeout: Warm app launch, limit=300s\n"
                                            "TIMING timeout: App UI runner, limit=4200s\n"),
        }
        for name, text in cases.items():
            with self.subTest(name):
                with self.assertRaises(ValueError):
                    waiver.failed_tests(text, {FILES})

    def test_job_must_fail_only_in_its_ui_test_step(self):
        text = log([("testA", "passed"), (FILES, "failed")])
        steps = [{"name": "Set up job", "conclusion": "success"},
                 {"name": "Exercise the additional warning and recovery routes at standard size", "conclusion": "failure"},
                 {"name": "Retain the fictional screenshots and manifests for direct review", "conclusion": "success"}]
        job = {"name": "Application iOS 27 UI W2", "status": "completed", "conclusion": "failure", "steps": steps}
        self.assertEqual(waiver.waivable_job(job, text, {FILES}), [FILES])
        for changed in ({**job, "conclusion": "cancelled"},
                        {**job, "steps": steps[:2] + [{**steps[2], "conclusion": "failure"}]},
                        {**job, "steps": [{"name": "Prepare exact iOS 26.5 with the shipping SDK", "conclusion": "failure"}]}):
            with self.subTest(job=changed):
                with self.assertRaises(ValueError):
                    waiver.waivable_job(changed, text, {FILES})


class IOS27NotificationWaiverTests(unittest.TestCase):
    TEST = "testNativeLocalizedBackgroundUpdateDeliversOneAndMultipleChanges"
    JOB = "native-localization / Native iOS / localization-27-notification-background-ja"

    def job(self):
        return {"name": self.JOB, "status": "completed", "conclusion": "failure",
                "steps": [{"name": "Test real product UI localization with fictional data", "conclusion": "failure"}]}

    def failing(self, *stages):
        body = "".join(f"CI_SIMULATOR_EVENT pid=1 seq={i} stage={stage}\n" for i, stage in enumerate(stages))
        return (f"TAKUPOKE_UI_SELECTED phase=p0 {PREFIX}{self.TEST}\n"
                f"Test Case '-[PickerTapChecks.ApplicationChecks {self.TEST}]' started.\n" + body
                + case(self.TEST, "failed") + "TAKUPOKE_UI_FAILED_PHASES p0\n")

    def test_unanswered_request_with_ios26_pass_is_waivable(self):
        log = self.failing("notification-auth-request", "notification-auth-returned")
        self.assertEqual(waiver.ios26_counterpart(self.JOB),
                         "native-localization / Native iOS / localization-26-screens-ja+notification-background-ja")
        self.assertEqual(waiver.ios26_counterpart("Application iOS 27 UI W1"), "Application iOS 26 UI W1")
        self.assertIsNone(waiver.ios26_counterpart("native-localization / Native iOS / localization-26-errors-A"))
        self.assertEqual(waiver.waivable_job(self.job(), log, {self.TEST},
                                             counterpart_log=lambda _test: lambda: case(self.TEST, "passed")), [self.TEST])

    def test_answered_request_missing_or_failed_ios26_and_ios26_jobs_are_rejected(self):
        unanswered = self.failing("notification-auth-request", "notification-auth-returned")
        cases = {
            "answered": (self.job(), self.failing("notification-auth-request", "notification-auth-callback"),
                         lambda: case(self.TEST, "passed")),
            "never requested": (self.job(), self.failing("application-ready"), lambda: case(self.TEST, "passed")),
            "no iOS 26 job": (self.job(), unanswered, None),
            "iOS 26 failed": (self.job(), unanswered, lambda: case(self.TEST, "failed")),
            "iOS 26 absent": (self.job(), unanswered, lambda: case("testOther", "passed")),
            "iOS 26 job itself": ({**self.job(), "name": "native-localization / Native iOS / localization-26-screens-ja+notification-background-ja"},
                                  unanswered, lambda: case(self.TEST, "passed")),
        }
        for name, (job, log, counterpart) in cases.items():
            with self.subTest(name):
                with self.assertRaises(ValueError):
                    waiver.waivable_job(job, log, {self.TEST},
                                        counterpart_log=(lambda _test, read=counterpart: read) if counterpart else None)

    def test_ios27_only_language_change_uses_the_japanese_ios26_delivery_result(self):
        language = "testNativeSettingsLanguageChangeDeliversExistingCountdownOnce"
        job = {**self.job(), "name": "native-localization / Native iOS / localization-27-settings+notification-language-change"}
        self.assertEqual(waiver.ios26_counterpart(job["name"], language),
                         "native-localization / Native iOS / localization-26-screens-ja+notification-background-ja")
        log = self.failing("notification-auth-request").replace(self.TEST, language)
        self.assertEqual(waiver.waivable_job(job, log, {language},
                                             counterpart_log=lambda _test: lambda: case(self.TEST, "passed")), [language])
        for evidence in (case(self.TEST, "failed"), case(language, "passed")):
            with self.subTest(evidence=evidence):
                with self.assertRaises(ValueError):
                    waiver.waivable_job(job, log, {language}, counterpart_log=lambda _test, e=evidence: lambda: e)

    def test_gate_reads_the_ios26_counterpart_from_the_same_attempt(self):
        jobs = GateWaiverTests().jobs(**{gate.LOCALIZATION_JOB: {"conclusion": "skipped"}})
        jobs += [{**self.job(), "id": 801, "run_id": 7, "run_attempt": 2, "head_sha": COMMIT},
                 {"id": 802, "name": "native-localization / Native iOS / localization-26-screens-ja+notification-background-ja",
                  "run_id": 7, "run_attempt": 2, "head_sha": COMMIT, "status": "completed", "conclusion": "success"}]
        logs = {801: self.failing("notification-auth-request"), 802: case(self.TEST, "passed")}
        with self.assertRaisesRegex(ValueError, "without its retry"):
            gate.require_waived(jobs, run_id=7, attempt=2, commit=COMMIT, waived=frozenset(),
                                read_log=logs.__getitem__)
        logs[801] += case(self.TEST, "failed")
        # The iOS 26 twin passed the same test in this attempt: covered without a waiver (2026-12-15).
        self.assertEqual(gate.require_waived(jobs, run_id=7, attempt=2, commit=COMMIT, waived=frozenset(),
                                             read_log=logs.__getitem__), {})
        with self.assertRaisesRegex(ValueError, "no required check needed it"):
            gate.require_waived(jobs, run_id=7, attempt=2, commit=COMMIT, waived={self.TEST},
                                read_log=logs.__getitem__)
        logs[802] = case(self.TEST, "failed")
        with self.assertRaises(ValueError):
            gate.require_waived(jobs, run_id=7, attempt=2, commit=COMMIT, waived={self.TEST},
                                read_log=logs.__getitem__)


class IOS27PendingReadWaiverTests(unittest.TestCase):
    TEST = "testCountdownCorruptStorageAllowsConfirmedRecoveryAndNewRegistration"
    JOB = "Application iOS 27 UI A"

    def job(self):
        return {"name": self.JOB, "status": "completed", "conclusion": "failure",
                "steps": [{"name": "Exercise app screens", "conclusion": "failure"}]}

    WARNING = "Unable to check scheduled Countdown notifications. Please retry."

    def failure(self, path="tests/ui/ApplicationChecks+Notifications.swift", warning=WARNING):
        return (f"2026-12-12T15:59:50.4360430Z /Users/runner/work/x/{path}:233: error: -[PickerTapChecks.ApplicationChecks "
                f"{self.TEST}] : XCTAssertTrue failed\n  StaticText, 0x1, label: '{warning}'\n")

    def failing(self, *stages, failure=None):
        body = "".join(f"2026-12-12T15:59:37.9684000Z CI_SIMULATOR_EVENT pid=1 seq={i} uptime=1.0 stage={stage}\n"
                       for i, stage in enumerate(stages))
        return (f"TAKUPOKE_UI_SELECTED phase=p0 {PREFIX}{self.TEST}\n"
                f"Test Case '-[PickerTapChecks.ApplicationChecks {self.TEST}]' started.\n" + body
                + (self.failure() if failure is None else failure)
                + case(self.TEST, "failed") + "TAKUPOKE_UI_FAILED_PHASES p0\n")

    def waive(self, log, counterpart=lambda: case(TEST_STORAGE, "passed"), job=None):
        return waiver.waivable_job(job or self.job(), log, {self.TEST},
                                   counterpart_log=(lambda _test: counterpart) if counterpart else None)

    def test_unanswered_pending_read_with_ios26_pass_is_waivable(self):
        log = self.failing("retention-notice-pending-request-0a1b2c3d", "retention-notice-pending-request-11112222",
                           "retention-notice-pending-callback-11112222")
        self.assertEqual(self.waive(log), [self.TEST])

    def test_answered_or_absent_reads_and_missing_ios26_evidence_are_rejected(self):
        unanswered = self.failing("retention-notice-pending-request-0a1b2c3d")
        cases = {
            "answered": (self.failing("retention-notice-pending-request-0a1b2c3d",
                                      "retention-notice-pending-callback-0a1b2c3d"), lambda: case(TEST_STORAGE, "passed"), None),
            "never read": (self.failing("application-ready"), lambda: case(TEST_STORAGE, "passed"), None),
            "authorization only": (self.failing("notification-auth-request"), lambda: case(TEST_STORAGE, "passed"), None),
            "delivered read only": (self.failing("retention-notice-delivered-request-0a1b2c3d"),
                                    lambda: case(TEST_STORAGE, "passed"), None),
            "other failure line": (self.failing("retention-notice-pending-request-0a1b2c3d",
                                                failure=self.failure(path="tests/ui/ApplicationChecks.swift")),
                                   lambda: case(TEST_STORAGE, "passed"), None),
            "no unconfirmed warning": (self.failing("retention-notice-pending-request-0a1b2c3d",
                                                    failure=self.failure(warning="Cancel Notifications")),
                                       lambda: case(TEST_STORAGE, "passed"), None),
            "rerun section answered": (unanswered.replace("TAKUPOKE_UI_FAILED_PHASES p0\n", "") + self.failing(
                "retention-notice-pending-request-0a1b2c3d", "retention-notice-pending-callback-0a1b2c3d").split("\n", 1)[1],
                lambda: case(TEST_STORAGE, "passed"), None),
            "request outside the case": ("CI_SIMULATOR_EVENT pid=1 seq=0 stage=retention-notice-pending-request-0a1b2c3d\n"
                                         + self.failing("application-ready"), lambda: case(TEST_STORAGE, "passed"), None),
            "no iOS 26 job": (unanswered, None, None),
            "iOS 26 failed": (unanswered, lambda: case(TEST_STORAGE, "failed"), None),
            "iOS 26 job itself": (unanswered, lambda: case(TEST_STORAGE, "passed"), {**self.job(), "name": "Application iOS 26 UI A"}),
        }
        for name, (log, counterpart, job) in cases.items():
            with self.subTest(name):
                with self.assertRaises(ValueError):
                    self.waive(log, counterpart, job)

    def test_storage_case_still_requires_the_users_exact_approval(self):
        with self.assertRaises(ValueError):
            waiver.waivable_job(self.job(), self.failing("retention-notice-pending-request-0a1b2c3d"), set(),
                                counterpart_log=lambda _test: lambda: case(TEST_STORAGE, "passed"))
        exact = waiver.approval_text(COMMIT, [self.TEST])
        self.assertEqual(waiver.parse(COMMIT, self.TEST, exact), {self.TEST})
        with self.assertRaises(ValueError):
            waiver.parse(COMMIT, self.TEST, exact.replace(COMMIT, "b" * 40))

    def test_japanese_warning_is_accepted(self):
        log = self.failing("retention-notice-pending-request-0a1b2c3d",
                           failure=self.failure(warning="予約済みのカウントダウン通知を確認できません。もう一度お試しください。"))
        self.assertEqual(self.waive(log), [self.TEST])


TEST_STORAGE = IOS27PendingReadWaiverTests.TEST


class GateWaiverTests(unittest.TestCase):
    def jobs(self, **overrides):
        jobs = []
        for index, name in enumerate(sorted(gate.REQUIRED)):
            jobs.append({"id": index + 1, "name": name, "run_id": 7, "run_attempt": 2, "head_sha": COMMIT,
                         "status": "completed", "conclusion": "success"})
        jobs.append({"id": 900, "name": "native-localization / Native iOS / localization-27-errors-W2", "run_id": 7,
                     "run_attempt": 2, "head_sha": COMMIT, "status": "completed", "conclusion": "success"})
        for job in jobs:
            job.update(overrides.get(job["name"], {}))
        return jobs

    def failed(self, name):
        return {"conclusion": "failure", "steps": [{"name": "Exercise app screens", "conclusion": "failure"}]}

    def test_waived_job_and_skipped_localization_are_accepted_from_their_logs(self):
        native = "native-localization / Native iOS / localization-27-errors-W2"
        jobs = self.jobs(**{"Application iOS 27 UI W2": self.failed("w2"),
                            gate.LOCALIZATION_JOB: {"conclusion": "skipped"},
                            native: {"conclusion": "failure", "steps": [
                                {"name": "Test real product UI localization with fictional data", "conclusion": "failure"}]}})
        logs = {job["id"]: log([("testA", "passed"), (FILES, "failed")]) for job in jobs}
        accepted = gate.require_waived(jobs, run_id=7, attempt=2, commit=COMMIT, waived={FILES},
                                       read_log=logs.__getitem__)
        self.assertEqual(set(accepted), {"Application iOS 27 UI W2", native})

    def test_any_unwaivable_failure_still_blocks(self):
        jobs = self.jobs(**{"Application iOS 27 UI W2": self.failed("w2"),
                            "Distribution tests": {"conclusion": "failure", "steps": []}})
        with self.assertRaises(ValueError):
            gate.require_waived(jobs, run_id=7, attempt=2, commit=COMMIT, waived={FILES},
                                read_log=lambda _id: log([(FILES, "failed")]))
        other_attempt = self.jobs(**{"Application iOS 27 UI W2": {**self.failed("w2"), "run_attempt": 1}})
        with self.assertRaises(ValueError):
            gate.require_waived(other_attempt, run_id=7, attempt=2, commit=COMMIT, waived={FILES},
                                read_log=lambda _id: log([(FILES, "failed")]))

    def test_without_waiver_a_failed_check_is_rejected_immediately(self):
        jobs = self.jobs(**{"Application iOS 27 UI W2": self.failed("w2")})
        run = {"id": 7, "run_attempt": 2, "head_sha": COMMIT, "head_branch": "main", "event": "workflow_dispatch",
               "repository": {"full_name": gate.REPOSITORY}}
        # An iOS 27 job with an iOS 26 twin is judged from the logs, not rejected by the snapshot.
        self.assertEqual(gate.check_snapshot(run, jobs, run_id=7, attempt=2, commit=COMMIT), [])
        with self.assertRaisesRegex(ValueError, "did not succeed"):
            gate.require_waived(jobs, run_id=7, attempt=2, commit=COMMIT, waived=frozenset(), read_log=lambda _: "")
        jobs = self.jobs(**{"Application iOS 26 UI W2": self.failed("w2")})
        with self.assertRaisesRegex(ValueError, "did not succeed"):
            gate.check_snapshot(run, jobs, run_id=7, attempt=2, commit=COMMIT)
        self.assertEqual(gate.check_snapshot(run, jobs, run_id=7, attempt=2, commit=COMMIT, waived={FILES}), [])


if __name__ == "__main__":
    unittest.main()
