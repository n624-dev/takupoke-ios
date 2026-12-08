"""Report what is running while an owned runner log stays silent.

It only observes: it never stops, retries or signals a process. A report lists
the developer-tool processes (executable name only, no arguments) and the
booted simulators, so a stall such as a long xcodebuild startup is visible in
the job log even if the job deadline later cancels the step.
"""
import argparse
import os
from pathlib import Path
import subprocess
import sys
import time

WATCHED = ("xcodebuild", "xctest", "testmanagerd", "simctl", "CoreSimulator", "launchd_sim", "SimulatorTrampoline",
           "-Runner", "XCTRunner", "Takupoke", "app-checks", "DTServiceHub", "SpringBoard", "backboardd")
PROCESS_LIMIT = 40
STOP_POLL = 0.5


def processes(run=subprocess.run):
    try:
        output = run(["ps", "-axo", "pid=,ppid=,etime=,stat=,comm="], capture_output=True, text=True,
                     timeout=10).stdout
    except (OSError, subprocess.SubprocessError) as error:
        return [f"ps unavailable: {type(error).__name__}"]
    rows = []
    for line in output.splitlines():
        parts = line.split(None, 4)
        if len(parts) != 5:
            continue
        name = os.path.basename(parts[4].strip())
        if any(token in name for token in WATCHED):
            rows.append(f"pid={parts[0]} ppid={parts[1]} elapsed={parts[2]} state={parts[3]} name={name}")
    return rows[:PROCESS_LIMIT] or ["no developer-tool process found"]


def booted(run=subprocess.run):
    try:
        output = run(["xcrun", "simctl", "list", "devices", "booted"], capture_output=True, text=True,
                     timeout=20).stdout
    except (OSError, subprocess.SubprocessError) as error:
        return [f"simctl unavailable: {type(error).__name__}"]
    return [line.strip() for line in output.splitlines() if "(Booted)" in line][:10] or ["no booted simulator"]


def watch(log, stop, label, quiet, interval=15, clock=time.monotonic, sleep=time.sleep,
          size=lambda path: path.stat().st_size if path.exists() else -1, emit=print, run=subprocess.run):
    last_size = size(log)
    changed = clock()
    reported = None
    while not stop.exists():
        current = size(log)
        now = clock()
        if current != last_size:
            last_size, changed, reported = current, now, None
        elif now - changed >= quiet and (reported is None or now - reported >= quiet):
            reported = now
            lines = [f"label={label} silent={now - changed:.0f}s"] + processes(run) + booted(run)
            emit("\n".join("TAKUPOKE_SILENT_LOG " + line for line in lines), flush=True)
        # Check the log every interval, but answer the runner's stop request promptly.
        waited = 0.0
        while waited < interval and not stop.exists():
            step = min(STOP_POLL, interval - waited)
            sleep(step)
            waited += step


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--log", type=Path, required=True)
    parser.add_argument("--stop", type=Path, required=True)
    parser.add_argument("--label", required=True)
    parser.add_argument("--quiet-seconds", type=float, default=300)
    args = parser.parse_args(argv)
    if args.quiet_seconds <= 0:
        parser.error("--quiet-seconds must be positive")
    try:
        watch(args.log, args.stop, args.label, args.quiet_seconds)
    except Exception as error:  # Observation must never affect the runner result.
        print(f"TAKUPOKE_SILENT_LOG unavailable: {type(error).__name__}", file=sys.stderr, flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
