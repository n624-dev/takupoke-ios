"""User-approved release waivers for UI tests that depend on Apple's own screens.

Approved by the user on 2026-12-06/08: after a failed job has been rerun on the same
commit, a release may proceed only when the failures are limited to the tests named
here, the user waived exactly those tests for this commit, and every other selected
test in the same job passed. Runner, simulator, timeout and step failures are never
waivable. The two notification-delivery tests are deliberately not waivable.
"""
from collections import Counter
import re

from localization_test_matrix import (job_for_artifact as localization_job_for_artifact,
                                      job_tests as localization_job_tests, matrix as localization_matrix)
from ui_test_manifest import MANUAL_CASES, MANUAL_GROUPS, NOTIFICATION_DENIAL_TEST, SHARDS, manual_selection, probe_groups, retry_results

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
        "native-localization / Native iOS / " + localization_job_for_artifact("localization-26-notification-background-ja"),
        "testNativeLocalizedBackgroundUpdateDeliversOneAndMultipleChanges"),
}
ALL_WAIVABLE = WAIVABLE_TESTS | IOS27_NOTIFICATION_TESTS
TEST_STEPS = ("Exercise ", "Test real product UI", "Test localized manual correction")
SELECTED = re.compile(r"TAKUPOKE_UI_SELECTED phase=\S+ (.+)$")
SELECTOR = re.compile(r"-only-testing:PickerTapChecks/ApplicationChecks/(test\w+)")
CASE = re.compile(r"Test Case '-\[PickerTapChecks\.ApplicationChecks (test\w+)\]' (passed|failed|skipped) \(")
MANUAL_CASE = re.compile(r"Test Case '-\[PickerTapChecks\.ManualAssistanceChecks (test\w+)\]' (passed|failed|skipped) \(")
# A manual job runs one case (older runs) or a group of cases (ui_test_manifest.MANUAL_GROUPS).
MANUAL_JOB = re.compile(r"(?:Manual correction iOS (?:26|27) / |native-localization / Native iOS / localization-(?:26|27)-manual-)(test\w+|group-\d+)")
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


def failed_tests(log, waived, details=None):
    """Return the waived tests that failed, or raise unless only waived tests failed."""
    lines = [TIMESTAMP.sub("", line) for line in log.splitlines()]
    selected = Counter()
    passed, failed, other = Counter(), Counter(), Counter()
    results = []
    completed_all_phases = False
    for line in lines:
        if match := SELECTED.search(line):
            selected.update(SELECTOR.findall(match[1]))
        elif match := CASE.search(line):
            {"passed": passed, "failed": failed}.get(match[2], other)[match[1]] += 1
            results.append((match[1], match[2]))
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
    # A failed case is retried once at the end of the same job (ui_retry.py); the
    # retry's result is that run's outcome. Missing, extra or unretried results stay rejected.
    try:
        outcomes, retried = retry_results(results, list(selected.elements()))
    except ValueError:
        raise ValueError("A selected test lacks its exact result") from None
    if details is not None:
        details["retried"] = set(retried)
        details["retry_skipped"] = skipped_retries(lines)
    final_failed = {name for name, runs in outcomes.items() if "failed" in runs}
    if not final_failed or not final_failed <= waived:
        raise ValueError("Failures outside the waived tests: " + ", ".join(sorted(final_failed - waived)))
    return sorted(final_failed)


SKIPPED_RETRY = re.compile(r"TAKUPOKE_UI_RETRY_SKIPPED tests=(test\w+(?:,test\w+)*) reason=")


def skipped_retries(lines):
    """Cases whose deferred retry the runner skipped for capacity or its deadline (ui_retry.plan)."""
    return {test for line in lines if (match := SKIPPED_RETRY.match(line)) for test in match[1].split(",")}


def manual_failed_tests(log, selection, waived, details=None):
    """The waived failures of a manual correction job that ran its case or group to completion."""
    lines = [TIMESTAMP.sub("", line) for line in log.splitlines()]
    if "TAKUPOKE_MANUAL_RUNNER stage=test-enter" not in lines:
        raise ValueError("The manual runner did not reach its test")
    if any(line.strip() == "Testing failed:" or line.startswith("TIMING timeout:") for line in lines):
        raise ValueError("A runner, simulator or deadline failure is not waivable")
    try:
        cases = manual_selection(selection)
    except ValueError:
        raise ValueError("Unknown manual selection: " + selection) from None
    results = [(match[1], match[2]) for line in lines if (match := MANUAL_CASE.search(line))]
    try:
        outcomes, retried = retry_results(results, sorted(cases))
    except ValueError:
        raise ValueError("A selected test lacks its exact result") from None
    if details is not None:
        details["retried"] = set(retried)
        details["retry_skipped"] = skipped_retries(lines)
    # A case's final outcome is its last run; a case that failed and then passed its retry passed.
    failed = [case for case in cases if outcomes[case][-1] == "failed"]
    if not failed or set(failed) - set(waived) or any(outcomes[case][-1] != "passed" for case in cases if case not in failed):
        raise ValueError("Failures outside the waived tests: "
                         + (",".join(sorted(set(failed) - set(waived))) if failed else
                            "none (" + ",".join(f"{case}={'/'.join(outcomes[case])}" for case in cases) + ")"))
    return failed


def ios26_counterpart(name, test=None):
    """The iOS 26 job holding the iOS 26 evidence for an iOS 27 job (and test), or None."""
    if test in IOS26_SUBSTITUTES and name.startswith("native-localization / Native iOS / localization-27-"):
        return IOS26_SUBSTITUTES[test][0]
    if name.startswith("Application iOS 27 UI "):
        return "Application iOS 26 UI " + name[len("Application iOS 27 UI "):]
    if name.startswith(NATIVE_LOCALIZATION + "localization-27-"):
        return localization_ios26_job(name)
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


def waivable_job(job, log, waived, counterpart_log=None, covered=frozenset()):
    """A completed job whose only failing step is its UI test step, failed only by waived tests.

    `covered` lists tests of an iOS 27 job that passed in its successful iOS 26 twin (twin_passed); they
    may fail here without a waiver.
    """
    steps = job.get("steps") or []
    bad = [step for step in steps if step.get("conclusion") not in ("success", "skipped")]
    if (job.get("status") != "completed" or job.get("conclusion") != "failure" or len(bad) != 1
            or bad[0].get("conclusion") != "failure" or not bad[0].get("name", "").startswith(TEST_STEPS)):
        raise ValueError("Only a completed job whose UI test step alone failed can be waived: " + job.get("name", "?"))
    allowed = frozenset(waived) | frozenset(covered)
    manual = MANUAL_JOB.fullmatch(job.get("name", ""))
    failed = manual_failed_tests(log, manual[1], allowed) if manual else failed_tests(log, allowed)
    for name in (set(failed) & IOS27_NOTIFICATION_TESTS) - set(covered):
        reader = counterpart_log(name) if counterpart_log else None
        require_unanswered_ios27_notification_request(job, log, name, reader() if reader else None)
    return [name for name in failed if name not in covered]


# 2026-12-15 (user decision): until iOS 27 Simulators are stable, an iOS 27 job that has an iOS 26
# twin running the same tests does not block publication for tests that passed in that twin in the
# same attempt. Tests that run only on iOS 27 (or are skipped on iOS 26, such as VoiceOver) still
# have to pass on iOS 27 or be waived by the user as before. Every covered failure is reported.
IOS27_TWINS = (
    ("Application iOS 27 UI ", "Application iOS 26 UI "),
    ("Manual correction iOS 27 / ", "Manual correction iOS 26 / "),
    ("native-localization / Native iOS / localization-27-", "native-localization / Native iOS / localization-26-"),
    ("Warning evidence / permission-ios27", "Warning evidence / permission-ios26"),
)
NATIVE_LOCALIZATION = "native-localization / Native iOS / "


def localization_ios26_job(name):
    """The iOS 26 localization job running the iOS 26 form of an iOS 27 job's (first) artifact.

    Short jobs are bundled differently on each OS (localization_test_matrix.BUNDLES), so the
    iOS 26 job can run more artifacts than the iOS 27 one; only shared tests are compared.
    """
    entry = {job["name"]: job for job in localization_matrix()}.get(name[len(NATIVE_LOCALIZATION):])
    first = (entry["part1"] or entry["name"]) if entry else name[len(NATIVE_LOCALIZATION):]
    ios26 = "localization-26-" + first.removeprefix("localization-27-")
    return NATIVE_LOCALIZATION + (localization_job_for_artifact(ios26) or ios26)


def ios26_twin(name):
    """The iOS 26 job that runs the same selection as an iOS 27 job, or None."""
    if name.startswith(NATIVE_LOCALIZATION + "localization-27-"):
        return localization_ios26_job(name)
    for ios27, ios26 in IOS27_TWINS:
        if name.startswith(ios27):
            return ios26 + name[len(ios27):]
    return None


def job_tests(name):
    """The UI tests a required job selects, from the manifests (not from its possibly truncated log)."""
    tests = None
    if match := re.fullmatch(r"Application iOS (?:26|27) UI (\w+)", name):
        tests = SHARDS.get(match[1])
    elif match := re.fullmatch(r"Manual correction iOS (?:26|27) / (test\w+|group-\d+)", name):
        tests = MANUAL_GROUPS.get(match[1]) or ((match[1],) if match[1] in MANUAL_CASES else None)
    elif name in ("Warning evidence / permission-ios26", "Warning evidence / permission-ios27"):
        tests = (NOTIFICATION_DENIAL_TEST,)
    elif name.startswith(NATIVE_LOCALIZATION):
        entry = {job["name"]: job for job in localization_matrix()}.get(name[len(NATIVE_LOCALIZATION):])
        if entry:
            tests = localization_job_tests(entry)
    if not tests or any(not re.fullmatch(r"test\w+", test) for test in tests):
        raise ValueError("Unknown test selection for " + name)
    return frozenset(tests)


def twin_passed(name, twin, twin_log):
    """Tests of an iOS 27 job that its successful iOS 26 twin selected and passed (never skipped).

    Only the twin's results are read here. The iOS 27 job itself must still be a completed job whose
    UI test step alone failed, with every selected case reported (waivable_job with `covered`).
    """
    if ios26_twin(name) != twin.get("name"):
        raise ValueError(f"{twin.get('name')} is not the iOS 26 twin of {name}")
    if twin.get("status") != "completed" or twin.get("conclusion") != "success":
        return frozenset()
    pattern = MANUAL_CASE if MANUAL_JOB.fullmatch(name) else CASE
    results = {}
    for line in twin_log.splitlines():
        if match := pattern.search(TIMESTAMP.sub("", line)):
            results.setdefault(match[1], []).append(match[2])
    shared = job_tests(name) & job_tests(twin["name"])
    # A successful twin retried at most once per run, so its final outcome per test is its last result.
    return frozenset(test for test in shared if results.get(test) and results[test][-1] == "passed"
                     and "skipped" not in results[test])
