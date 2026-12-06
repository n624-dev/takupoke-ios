"""Summarize a failed UI runner from its owned xcodebuild logs.

Prints one collapsible block and GitHub annotations, and appends the same
table to the job summary page when GITHUB_STEP_SUMMARY is set. It only reads
logs that the runner already printed, never changes the exit status and
never turns a failure into success.
"""
import argparse
import os
from pathlib import Path
import re
import sys

CASE = re.compile(r"Test Case '-\[PickerTapChecks\.(\w+) (test\w+)\]' (passed|failed|skipped) \(([\d.]+) seconds\)")
STARTED = re.compile(r"Test Case '-\[PickerTapChecks\.(\w+) (test\w+)\]' started")
ASSERTION = re.compile(r"(?:^|/)([\w+.-]+\.swift):(\d+): error: -\[PickerTapChecks\.\w+ (test\w+)\] : (.*)")
TIMEOUT = re.compile(r"TIMING timeout: (.+)")
STAGE = re.compile(r"TAKUPOKE_(?:RUNNER|MANUAL_RUNNER) stage=(\S+)")
TIMESTAMP = re.compile(r"^﻿?\d{4}-\d\d-\d\dT[\d:.]+Z ")
MESSAGE_LIMIT = 300
LIST_LIMIT = 20
EXIT_MEANING = {0: "success", 1: "failed", 2: "usage error", 65: "xcodebuild test failure",
                70: "xcodebuild internal error", 124: "runner deadline", 130: "interrupted (job cancel or timeout)",
                143: "terminated (job cancel or timeout)"}


def shorten(text, limit=MESSAGE_LIMIT):
    # XCTest appends the whole accessibility tree; the job log already has it.
    for marker in (" - Optional(Attributes:", " - Attributes:", ": Optional(Attributes:", " from input {("):
        if marker in text:
            text = text.split(marker, 1)[0] + marker.rstrip(":({ ") + " …"
    text = " ".join(text.split())
    return text if len(text) <= limit else text[:limit - 1] + "…"


def summarize(texts):
    results, started, failures, timeouts, testing_failed = {}, [], {}, [], []
    stage = None
    for text in texts:
        lines = text.splitlines()
        for index, raw in enumerate(lines):
            line = TIMESTAMP.sub("", raw)
            if match := CASE.search(line):
                results[match[2]] = (match[3], float(match[4]))
            elif match := STARTED.search(line):
                started.append(match[2])
            if match := ASSERTION.search(line):
                failures.setdefault(match[3], f"{match[1]}:{match[2]} {shorten(match[4])}")
            if match := TIMEOUT.search(line):
                timeouts.append(match[1])
            if match := STAGE.search(line):
                stage = match[1]
            if line.strip() == "Testing failed:":
                for follow in lines[index + 1:index + 7]:
                    follow = TIMESTAMP.sub("", follow).strip()
                    if not follow or follow.startswith("**"):
                        break
                    testing_failed.append(shorten(follow))
    failed = [name for name, (status, _) in results.items() if status == "failed"]
    unfinished = [name for name in dict.fromkeys(started) if name not in results]
    passed = sum(1 for status, _ in results.values() if status == "passed")
    return {"passed": passed, "failed": failed, "unfinished": unfinished, "results": results,
            "failures": failures, "timeouts": timeouts, "testing_failed": list(dict.fromkeys(testing_failed)),
            "stage": stage}


def classify(summary, exit_status):
    if summary["failed"]:
        return "test failure"
    if summary["timeouts"] or exit_status in (124, 130, 143):
        return "stopped by a deadline or cancellation" + (" during a test" if summary["unfinished"] else "")
    if summary["testing_failed"]:
        return "runner or simulator error before a test result"
    if summary["unfinished"]:
        return "test started without a result"
    return "failure outside XCTest results"


def escape_annotation(text):
    return text.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")


def cell(text):
    return text.replace("|", "\\|")


def report(summary, label, exit_status):
    kind = classify(summary, exit_status)
    meaning = EXIT_MEANING.get(exit_status, "")
    lines = [f"Runner: {label}", f"Exit status: {exit_status}" + (f" ({meaning})" if meaning else ""),
             f"Classification: {kind}", f"Passed test cases: {summary['passed']}",
             f"Failed test cases: {len(summary['failed'])}"]
    if summary["stage"]:
        lines.append(f"Last runner stage: {summary['stage']}")
    for name in summary["failed"][:LIST_LIMIT]:
        seconds = summary["results"][name][1]
        lines.append(f"FAILED {name} ({seconds:g}s): {summary['failures'].get(name, 'no assertion line found')}")
    for name in summary["unfinished"][:LIST_LIMIT]:
        lines.append(f"UNFINISHED {name}")
    lines += [f"DEADLINE {item}" for item in summary["timeouts"][:LIST_LIMIT]]
    lines += [f"TESTING FAILED {item}" for item in summary["testing_failed"][:LIST_LIMIT]]
    print("::group::TAKUPOKE failure summary", flush=True)
    print("\n".join("TAKUPOKE_FAILURE_SUMMARY " + line for line in lines), flush=True)
    print("::endgroup::", flush=True)
    for name in summary["failed"][:10]:
        print(f"::error title=UI test failed: {name}::{escape_annotation(summary['failures'].get(name, kind))}",
              flush=True)
    if not summary["failed"]:
        detail = (summary["testing_failed"] or summary["timeouts"] or summary["unfinished"] or [kind])[0]
        print(f"::error title={label}: {kind}::{escape_annotation(detail)}", flush=True)
    target = os.environ.get("GITHUB_STEP_SUMMARY")
    if target:
        rows = [f"### {cell(label)}: {cell(kind)}", "",
                f"Exit status {exit_status}{f' ({meaning})' if meaning else ''}; "
                f"passed {summary['passed']}, failed {len(summary['failed'])}"
                + (f"; last stage `{summary['stage']}`" if summary["stage"] else ""), ""]
        if summary["failed"] or summary["unfinished"]:
            rows += ["| Result | Test | Seconds | First assertion |", "| --- | --- | --- | --- |"]
            rows += [f"| failed | `{name}` | {summary['results'][name][1]:g} | "
                     f"{cell(summary['failures'].get(name, ''))} |" for name in summary["failed"][:LIST_LIMIT]]
            rows += [f"| unfinished | `{name}` | | |" for name in summary["unfinished"][:LIST_LIMIT]]
            rows.append("")
        rows += [f"- Deadline: {cell(item)}" for item in summary["timeouts"][:LIST_LIMIT]]
        rows += [f"- Testing failed: {cell(item)}" for item in summary["testing_failed"][:LIST_LIMIT]]
        with open(target, "a", encoding="utf-8") as output:
            output.write("\n".join(rows) + "\n\n")


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--label", required=True)
    parser.add_argument("--exit-status", type=int, required=True)
    parser.add_argument("logs", nargs="*", type=Path)
    args = parser.parse_args(argv)
    texts = []
    for path in args.logs:
        try:
            texts.append(path.read_text(encoding="utf-8", errors="replace"))
        except OSError:
            continue
    try:
        report(summarize(texts), args.label, args.exit_status)
    except Exception as error:  # A summary must never hide the original failure.
        print(f"TAKUPOKE_FAILURE_SUMMARY unavailable: {type(error).__name__}", file=sys.stderr, flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
