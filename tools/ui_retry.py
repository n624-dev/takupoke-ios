"""Deferred retry of failed UI cases at the end of a job (2026-12-15 user decision).

A fresh Simulator keeps the 3-CPU runner saturated for its first minutes, and failures cluster
right after the Simulator is ready. A failed case is therefore not retried immediately: every
other phase runs first, and the failed cases run once more at the end of the job, no earlier than
RETRY_AFTER_READY_SECONDS after the Simulator became ready. Jobs that pass never wait.

Only a phase whose every selected case reported a result, with test failures and no runner,
Simulator or deadline failure, is retried. Each case is retried at most once and every retry is
reported in the job log.
"""
import argparse
from collections import Counter
import re
import sys
import time

import os

# Diagnostic runs may shorten the wait; the release workflows keep the default.
RETRY_AFTER_READY_SECONDS = int(os.environ.get("TKPK_UI_RETRY_AFTER_READY_SECONDS", "600"))
MAX_RETRY_CASES = 6
# Per retried case: its first duration plus Runner start-up, never less than this.
MIN_CASE_SECONDS = 120
DEADLINE_MARGIN_SECONDS = 300
VOICEOVER_TEST = "testVoiceOverReadsTimetableCard"


def results(log, suite):
    pattern = re.compile(r"Test Case '-\[PickerTapChecks\." + re.escape(suite)
                         + r" (test\w+)\]' (passed|failed|skipped) \(([\d.]+) seconds\)\.")
    return [(match[1], match[2], float(match[3])) for match in pattern.finditer(log)]


def candidates(log, expected, suite, ios):
    """The failed cases of a completed phase, or [] when the phase is not retryable."""
    lines = log.splitlines()
    if any(line.strip() == "Testing failed:" or line.startswith("TIMING timeout:") for line in lines):
        return []
    observed = results(log, suite)
    if Counter(test for test, _, _ in observed) != Counter(expected):
        return []
    failed = []
    for test, status, _ in observed:
        if status == "failed":
            failed.append(test)
        elif status == "skipped" and not (test == VOICEOVER_TEST and ios == 26):
            return []
    return sorted(set(failed))


FRESH_DEVICE_SECONDS = 180


def plan(now, ready, durations, deadline=0, after=RETRY_AFTER_READY_SECONDS, fresh_device=False):
    """Return (wait seconds, None) or (0, reason) when the deferred retry must not run."""
    if not durations:
        return 0, "no retryable case"
    if len(durations) > MAX_RETRY_CASES:
        return 0, f"{len(durations)} failed cases exceed the retry limit of {MAX_RETRY_CASES}"
    wait = max(0, int(ready + after - now))
    needed = wait + sum(max(MIN_CASE_SECONDS, 2 * seconds) for seconds in durations)
    if fresh_device:
        # Phases that need a device without an earlier Runner batch boot a new one and wait again.
        needed += FRESH_DEVICE_SECONDS + after
    if deadline and now + needed > deadline - DEADLINE_MARGIN_SECONDS:
        return 0, f"the retry needs about {needed}s and would pass the runner deadline"
    return wait, None


def main(argv=None):
    parser = argparse.ArgumentParser()
    sub = parser.add_subparsers(dest="command", required=True)
    find = sub.add_parser("candidates")
    find.add_argument("--log", required=True)
    find.add_argument("--suite", default="ApplicationChecks")
    find.add_argument("--ios", type=int, required=True)
    find.add_argument("selectors", nargs="*")
    schedule = sub.add_parser("plan")
    schedule.add_argument("--ready", type=float, required=True)
    schedule.add_argument("--deadline", type=float, default=0)
    schedule.add_argument("--suite", default="ApplicationChecks")
    schedule.add_argument("--fresh-device", type=int, choices=(0, 1), default=0)
    schedule.add_argument("--log", action="append", default=[])
    schedule.add_argument("tests", nargs="*")
    args = parser.parse_args(argv)
    if args.command == "candidates":
        prefix = f"-only-testing:PickerTapChecks/{args.suite}/"
        expected = [item[len(prefix):] for item in args.selectors if item.startswith(prefix)]
        text = open(args.log, encoding="utf-8", errors="replace").read()
        for test in candidates(text, expected, args.suite, args.ios):
            print(test)
        return 0
    durations = {}
    for path in args.log:
        for test, status, seconds in results(open(path, encoding="utf-8", errors="replace").read(), args.suite):
            if status == "failed" and test in args.tests:
                durations[test] = max(durations.get(test, 0), seconds)
    wait, reason = plan(time.time(), args.ready, [durations.get(test, 0) for test in args.tests],
                        args.deadline, fresh_device=bool(args.fresh_device))
    print(f"skip {reason}" if reason else f"wait {wait}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
