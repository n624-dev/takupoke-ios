"""User-approved release waivers for UI tests that depend on Apple's own screens.

Approved by the user on 2026-12-06/08: after a failed job has been rerun on the same
commit, a release may proceed only when the failures are limited to the tests named
here, the user waived exactly those tests for this commit, and every other selected
test in the same job passed. Runner, simulator, timeout and step failures are never
waivable. The two notification-delivery tests are deliberately not waivable.
"""
from collections import Counter
import re

WAIVABLE_TESTS = frozenset({
    "testSetupAndMaterialsCancelTheNativeFilePicker",  # Files' own Cancel button
    "testNotificationPermissionPromptAndDenial",  # iOS 27 system permission prompt
    "testNativeSettingsLanguageChangeKeepsSavedClass",  # iOS Settings per-app language
    "testVoiceOverReadsTimetableCard",  # English VoiceOver speech
})
# 2026-12-09 (user decision): iOS 27 Simulators never answered the notification authorization
# request, even a provisional one. These cases may be waived on iOS 27 only when their log shows
# the request without any answer and the same case passed on iOS 26 in the same attempt.
IOS27_NOTIFICATION_TESTS = frozenset({
    "testNativeLocalizedBackgroundUpdateDeliversOneAndMultipleChanges",
    "testChangedDataProducesOneLocalNotification",
    "testNotificationWarningAfterAuthorizationErrors",
    "testNativeSettingsLanguageChangeDeliversExistingCountdownOnce",
    "testCountdownCorruptStorageAllowsConfirmedRecoveryAndNewRegistration",
})
# 2026-12-13 (user decision): iOS 27.2 Simulators left the pending notification read unanswered
# for 40+ seconds (diagnosis runs 48993570706, 48995177343). This case needs that read instead of
# the authorization request, so its evidence is a traced pending read without its callback.
IOS27_PENDING_READ_TESTS = frozenset({
    "testCountdownCorruptStorageAllowsConfirmedRecoveryAndNewRegistration",
})
PENDING_READ = re.compile(r"stage=retention-notice-pending-(request|callback)-([0-9a-f]{8})\b")
# The failure itself must be the app's unconfirmed-notices warning (shown when that read timed out).
PENDING_READ_WARNINGS = ("予約済みのカウントダウン通知を確認できません。もう一度お試しください。",
                         "Unable to check scheduled Countdown notifications. Please retry.")
FAILURE = re.compile(r"(\S+\.swift):\d+: error: -\[PickerTapChecks\.ApplicationChecks (test\w+)\]")
# Runs only on iOS 27. Its iOS 26 evidence is the Japanese background delivery case of the same
# attempt (2026-12-09 user decision): delivery itself is verified there.
IOS26_SUBSTITUTES = {
    "testNativeSettingsLanguageChangeDeliversExistingCountdownOnce": (
        "native-localization / Native iOS / localization-26-notification-background-ja",
        "testNativeLocalizedBackgroundUpdateDeliversOneAndMultipleChanges"),
}
ALL_WAIVABLE = WAIVABLE_TESTS | IOS27_NOTIFICATION_TESTS
TEST_STEPS = ("Exercise ", "Test real product UI")
SELECTED = re.compile(r"TAKUPOKE_UI_SELECTED phase=\S+ (.+)$")
SELECTOR = re.compile(r"-only-testing:PickerTapChecks/ApplicationChecks/(test\w+)")
CASE = re.compile(r"Test Case '-\[PickerTapChecks\.ApplicationChecks (test\w+)\]' (passed|failed|skipped) \(")
TIMESTAMP = re.compile(r"^﻿?\d{4}-\d\d-\d\dT[\d:.]+Z ")


def approval_text(commit, tests):
    return f"User waived {commit} {','.join(sorted(tests))}"


def parse(commit, tests, approval):
    """Return the waived tests, or an empty set when no waiver was requested."""
    names = [name.strip() for name in (tests or "").split(",") if name.strip()]
    if not names and not approval:
        return frozenset()
    if not re.fullmatch(r"[0-9a-f]{40}", commit or ""):
        raise ValueError("A waiver needs the exact commit")
    waived = frozenset(names)
    if not names or len(waived) != len(names) or not waived <= ALL_WAIVABLE:
        raise ValueError("Only these tests can be waived: " + ", ".join(sorted(ALL_WAIVABLE)))
    if approval != approval_text(commit, waived):
        raise ValueError("The waiver needs the user's exact approval: " + approval_text(commit, waived))
    return waived


def failed_tests(log, waived):
    """Return the waived tests that failed, or raise unless only waived tests failed."""
    lines = [TIMESTAMP.sub("", line) for line in log.splitlines()]
    selected = Counter()
    passed, failed, other = Counter(), Counter(), Counter()
    completed_all_phases = False
    for line in lines:
        if match := SELECTED.search(line):
            selected.update(SELECTOR.findall(match[1]))
        elif match := CASE.search(line):
            {"passed": passed, "failed": failed}.get(match[2], other)[match[1]] += 1
        if line.startswith("TAKUPOKE_UI_FAILED_PHASES "):
            completed_all_phases = True
        # The optional warm launch before the tests tolerates its own timeouts (|| true);
        # every other runner, simulator or deadline failure stays unwaivable.
        if line.strip() == "Testing failed:" or (line.startswith("TIMING timeout:")
                                                  and not line.startswith("TIMING timeout: Warm app ")):
            raise ValueError("A runner, simulator or deadline failure is not waivable")
    if not completed_all_phases or not selected:
        raise ValueError("The runner did not report that every selected phase ran")
    if other or set(failed) - set(selected) or set(passed) - set(selected):
        raise ValueError("Unexpected or skipped test results")
    if not failed or not set(failed) <= waived:
        raise ValueError("Failures outside the waived tests: " + ", ".join(sorted(set(failed) - waived)))
    for name, count in selected.items():
        if passed[name] + failed[name] != count or (name not in waived and failed[name]):
            raise ValueError("A selected test lacks its exact result: " + name)
    return sorted(failed)


def ios26_counterpart(name, test=None):
    """The iOS 26 job holding the iOS 26 evidence for an iOS 27 job (and test), or None."""
    if test in IOS26_SUBSTITUTES and name.startswith("native-localization / Native iOS / localization-27-"):
        return IOS26_SUBSTITUTES[test][0]
    for ios27, ios26 in (("Application iOS 27 UI ", "Application iOS 26 UI "),
                         ("native-localization / Native iOS / localization-27-",
                          "native-localization / Native iOS / localization-26-")):
        if name.startswith(ios27):
            return ios26 + name[len(ios27):]
    return None


def case_section(log, name):
    lines = [TIMESTAMP.sub("", line) for line in log.splitlines()]
    start = f"Test Case '-[PickerTapChecks.ApplicationChecks {name}]' started"
    sections, current = [], None
    for line in lines:
        if line.startswith(start):
            current = []
        elif current is not None:
            if CASE.search(line) and name in line:
                sections.append("\n".join(current))
                current = None
            else:
                current.append(line)
    return sections


def unanswered_pending_read(section):
    failures = FAILURE.findall(section)
    if not failures or any(not path.endswith("/ApplicationChecks+Notifications.swift") for path, _ in failures):
        return False
    if not any(warning in section for warning in PENDING_READ_WARNINGS):
        return False
    reads = {}
    for phase, read in PENDING_READ.findall(section):
        reads.setdefault(read, set()).add(phase)
    return any(phases == {"request"} for phases in reads.values())


def require_unanswered_ios27_notification_request(job, log, name, counterpart_log):
    if ios26_counterpart(job.get("name", ""), name) is None:
        raise ValueError(f"{name} can be waived only on an iOS 27 job with an iOS 26 counterpart")
    sections = case_section(log, name)
    if name in IOS27_PENDING_READ_TESTS:
        if not sections or not all(unanswered_pending_read(section) for section in sections):
            raise ValueError(f"{name} failed for another reason than an unanswered iOS 27 pending notification read")
    elif not sections or any("stage=notification-auth-request" not in section
                             or "stage=notification-auth-callback" in section for section in sections):
        raise ValueError(f"{name} failed for another reason than an unanswered iOS 27 authorization request")
    if counterpart_log is None:
        raise ValueError(f"{name} has no iOS 26 result in this attempt")
    evidence = IOS26_SUBSTITUTES.get(name, (None, name))[1]
    results = [match[2] for match in CASE.finditer(counterpart_log) if match[1] == evidence]
    if not results or any(result != "passed" for result in results):
        raise ValueError(f"{name} did not pass on iOS 26 in this attempt")


def waivable_job(job, log, waived, counterpart_log=None):
    """A completed job whose only failing step is its UI test step, failed only by waived tests."""
    steps = job.get("steps") or []
    bad = [step for step in steps if step.get("conclusion") not in ("success", "skipped")]
    if (job.get("status") != "completed" or job.get("conclusion") != "failure" or len(bad) != 1
            or bad[0].get("conclusion") != "failure" or not bad[0].get("name", "").startswith(TEST_STEPS)):
        raise ValueError("Only a completed job whose UI test step alone failed can be waived: " + job.get("name", "?"))
    failed = failed_tests(log, waived)
    for name in set(failed) & IOS27_NOTIFICATION_TESTS:
        reader = counterpart_log(name) if counterpart_log else None
        require_unanswered_ios27_notification_request(job, log, name, reader() if reader else None)
    return failed
