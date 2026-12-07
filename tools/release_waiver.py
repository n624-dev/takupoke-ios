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
    if not names or len(waived) != len(names) or not waived <= WAIVABLE_TESTS:
        raise ValueError("Only these tests can be waived: " + ", ".join(sorted(WAIVABLE_TESTS)))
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
        if line.strip() == "Testing failed:" or line.startswith("TIMING timeout:"):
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


def waivable_job(job, log, waived):
    """A completed job whose only failing step is its UI test step, failed only by waived tests."""
    steps = job.get("steps") or []
    bad = [step for step in steps if step.get("conclusion") not in ("success", "skipped")]
    if (job.get("status") != "completed" or job.get("conclusion") != "failure" or len(bad) != 1
            or bad[0].get("conclusion") != "failure" or not bad[0].get("name", "").startswith(TEST_STEPS)):
        raise ValueError("Only a completed job whose UI test step alone failed can be waived: " + job.get("name", "?"))
    return failed_tests(log, waived)
