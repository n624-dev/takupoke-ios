"""Opt-in, read-only sampling of the owned fictional app during a quiet AX query."""
import argparse
import json
import os
from pathlib import Path
import re
import tempfile
import time

from notification_service_trace import BUNDLE, observe_command

LIBRARIES = {"Takupoke", "Takupoke.debug.dylib", "GRDB", "GRDBSQLite", "SwiftUI", "SwiftUICore", "UIKitCore",
             "AttributeGraph", "Foundation", "CoreFoundation", "QuartzCore", "dyld",
             "libdispatch.dylib", "libsystem_kernel.dylib", "libsystem_pthread.dylib",
             "libsystem_platform.dylib", "libswiftCore.dylib", "libswift_Concurrency.dylib",
             "libsqlite3.dylib", "libswiftDispatch.dylib", "libobjc.A.dylib", "libxpc.dylib",
             "libsystem_c.dylib"}
OWNED_EXECUTABLE = re.compile(r"/[^\n]*/Devices/[0-9A-F-]{36}/data/Containers/Bundle/Application/[0-9A-F-]{36}/Takupoke\.app/Takupoke")
SNAPSHOT_PID = re.compile(r"Requesting snapshot of accessibility hierarchy for app with pid ([1-9]\d{0,7})\b")
CASE = re.compile(r"Test Case '-\[PickerTapChecks.ApplicationChecks (test\w+)\]' (started|passed|failed)")
TARGET_CASE = "testChangeRowsRequireSelectionAndConfirmationAndPersistAfterRelaunch"
# 47800801613: the app main thread stayed busy while these change-review queries timed out.
TARGET_CASES = frozenset({TARGET_CASE, "testChangeReviewShowsInvalidItemAndPreviewFailure",
                          "testPartialChangeReviewKeepsConfirmedDraftAndNamesUnresolvedScope"})
# 48941234764: XCTest retried AX queries while an English dialog or the first keyboard kept the
# app busy in other cases. A failed query attempt samples the latest owned process in any case.
RETRY = re.compile(r"\s+t =\s+\d+(?:\.\d+)?s\s.{1,400}\(retry 1\)$")
FRAME = re.compile(r"\s*[+|!: ]*\d+\s+(.+?)\s+\(in ([A-Za-z0-9_.-]+)\)")
PROCESS_STATE = re.compile(r"[A-Za-z+<]{1,8}")
NUMBER = re.compile(r"\d{1,6}(?:\.\d{1,4})?")
CPU_TIME = re.compile(r"[0-9:.]{1,16}")
PROCESS_NAME = re.compile(r"[A-Za-z0-9_.+-]{1,64}")
SAMPLE_TIMEOUT = 30
SYMBOL = re.compile(r"[A-Za-z0-9_.$:<>?&*, ()\[\]+=-]{1,240}")


def main_thread_frames(text):
    """Keep bounded public code symbols, never headers, paths or other threads."""
    active = False
    frames = []
    for line in text.splitlines():
        if "com.apple.main-thread" in line and re.match(r"\s*\d+\s+Thread_", line):
            active = True
            continue
        if active and re.match(r"\s*\d+\s+Thread_", line):
            break
        if not active:
            continue
        match = FRAME.match(line)
        if match and match[2] in LIBRARIES and SYMBOL.fullmatch(match[1]):
            frame = {"library": match[2], "symbol": match[1]}
            if not frames or frame != frames[-1]:
                frames.append(frame)
        if len(frames) == 48:
            break
    return frames


def collect(simulator, pid, *, root=None):
    result = {"trigger": "quiet-after-snapshot", "pid": pid, "executableMatches": False}
    app = observe_command(["xcrun", "simctl", "get_app_container", simulator, BUNDLE, "app"], 5,
                          max_bytes=4096)
    bundle = app.stdout.strip()
    # Every recorded attempt before 2026-12-08 stopped here without a reason; keep the exit code only.
    result["appContainerExit"] = app.returncode
    container = app.returncode == 0 and Path(bundle).is_absolute() and Path(bundle).name == "Takupoke.app"
    executable = observe_command(["ps", "-ww", "-p", str(pid), "-o", "comm="], 5, max_bytes=4096)
    command = executable.stdout.strip() if executable.returncode == 0 else ""
    # The installed test app inside this owned simulator, when simctl cannot answer in time.
    installed = OWNED_EXECUTABLE.fullmatch(command) is not None and f"/Devices/{simulator}/data/" in command
    if not (container and command == str(Path(bundle) / "Takupoke") or not container and installed):
        result["status"] = "process-mismatch-or-exited" if container or command else "owned-app-unavailable"
        return result
    result["executableMatches"] = True
    # Whether the app itself or the whole machine stalled (49101609792: deliveries stopped for
    # minutes and a 5 s sample never finished). Only fixed-format numbers and process states.
    state = observe_command(["ps", "-o", "stat=,%cpu=,time=", "-p", str(pid)], 5, max_bytes=256)
    fields = state.stdout.split() if state.returncode == 0 else []
    if len(fields) == 3 and PROCESS_STATE.fullmatch(fields[0]) and NUMBER.fullmatch(fields[1]) \
            and CPU_TIME.fullmatch(fields[2]):
        result["appState"], result["appCPU"], result["appCPUTime"] = fields[0], float(fields[1]), fields[2]
    load = observe_command(["sysctl", "-n", "vm.loadavg"], 5, max_bytes=256)
    averages = load.stdout.strip().strip("{}").split() if load.returncode == 0 else []
    if len(averages) == 3 and all(NUMBER.fullmatch(value) for value in averages):
        result["loadAverage"] = [float(value) for value in averages]
    # 49104532878: load averages of 360-520 on the runner. Name the busiest processes (base names
    # of executables only, never arguments or paths).
    busy = observe_command(["ps", "-A", "-o", "stat=,%cpu=,comm="], 5, max_bytes=262144)
    top = []
    states = {}
    runnable = {}
    for line in busy.stdout.splitlines() if busy.returncode == 0 else []:
        parts = line.strip().split(None, 2)
        if len(parts) == 3 and PROCESS_STATE.fullmatch(parts[0]) and NUMBER.fullmatch(parts[1]):
            states[parts[0][0]] = states.get(parts[0][0], 0) + 1
            name = parts[2].rsplit("/", 1)[-1]
            if PROCESS_NAME.fullmatch(name):
                top.append((float(parts[1]), name))
                if parts[0][0] == "R":
                    runnable[name] = runnable.get(name, 0) + 1
    if states:
        # R runnable, U uninterruptible (disk or memory wait), S/I sleeping.
        result["processStates"] = dict(sorted(states.items()))
        result["runnable"] = sorted(([name, count] for name, count in runnable.items()),
                                    key=lambda item: (-item[1], item[0]))[:12]
    swap = observe_command(["sysctl", "-n", "vm.swapusage"], 5, max_bytes=256)
    used = re.search(r"used = (\d{1,9}(?:\.\d{1,2})?)M", swap.stdout) if swap.returncode == 0 else None
    if used:
        result["swapUsedMB"] = float(used[1])
    pages = observe_command(["vm_stat"], 5, max_bytes=8192)
    if pages.returncode == 0:
        for key, label in (("Pageins", "pageins"), ("Pageouts", "pageouts"), ("Swapins", "swapins"),
                           ("Swapouts", "swapouts"), ("Pages free", "pagesFree"), ("Pages stored in compressor", "pagesCompressed"),
                           ("Pages purgeable", "pagesPurgeable"), ("File-backed pages", "pagesFileBacked")):
            found = re.search(rf"^{key}:\s+(\d{{1,15}})\.$", pages.stdout, re.M)
            if found:
                result.setdefault("memory", {})[label] = int(found[1])
    if top:
        counts = {}
        for _, name in top:
            counts[name] = counts.get(name, 0) + 1
        result["processCount"] = len(top)
        result["busiest"] = [[name, cpu] for cpu, name in sorted(top, reverse=True)[:10]]
        result["mostNumerous"] = sorted(([name, count] for name, count in counts.items()),
                                        key=lambda item: (-item[1], item[0]))[:8]
    with tempfile.TemporaryDirectory(prefix="takupoke-owned-stack-", dir=root) as directory:
        path = Path(directory) / "sample.txt"
        # A 5 s limit never finished on a stalled runner (sampleExit -1, 150684785751, 49101609792).
        sampled = observe_command(["sample", str(pid), "1", "10", "-file", str(path)], SAMPLE_TIMEOUT,
                                  max_bytes=65536)
        result["sampleExit"] = sampled.returncode
        if sampled.returncode != 0 or not path.is_file() or path.is_symlink():
            result["status"] = "sample-unavailable"
            return result
        if path.stat().st_size > 4 * 1024 * 1024:
            result["status"] = "sample-limited"
            return result
        try:
            result["frames"] = main_thread_frames(path.read_text(encoding="utf-8"))
            result["status"] = "sampled" if result["frames"] else "no-recognized-main-thread"
        except (OSError, UnicodeError):
            result["status"] = "sample-unreadable"
    return result


def watch(log, stop, simulator, *, quiet=20, interval=.5, parent=None, sample=None):
    parent = os.getppid() if parent is None else parent
    offset = 0
    tail = b""
    last_change = time.monotonic()
    pid = None
    latest = None
    active = False
    sampled = set()
    retried = 0
    while not stop.exists() and os.getppid() == parent:
        if log.is_file() and not log.is_symlink():
            with log.open("rb") as stream:
                stream.seek(offset)
                chunk = stream.read(1024 * 1024)
            if chunk:
                offset += len(chunk)
                last_change = time.monotonic()
                lines = (tail + chunk).split(b"\n")
                tail = lines.pop()[-8192:]
                for line in lines:
                    if len(line) > 8192:
                        continue
                    text = line.decode("utf-8", errors="replace")
                    case = CASE.search(text)
                    if case:
                        active = case[1] in TARGET_CASES and case[2] == "started"
                        pid = latest = None
                    match = SNAPSHOT_PID.search(text)
                    if match:
                        latest = int(match[1])
                        if active:
                            pid = latest
                    if latest is not None and retried < 2 and RETRY.match(text) and not stop.exists():
                        retried += 1
                        result = collect(simulator, latest, root=log.parent) if sample is None else sample(simulator, latest)
                        result["trigger"] = "query-retry"
                        print("TAKUPOKE_APP_STACK " + json.dumps(result), flush=True)
        elapsed = time.monotonic() - last_change
        if active and pid is not None and pid not in sampled and len(sampled)<2 and elapsed >= quiet and not stop.exists():
            sampled.add(pid)
            result = collect(simulator, pid, root=log.parent) if sample is None else sample(simulator, pid)
            result["quietSeconds"] = round(elapsed, 3)
            print("TAKUPOKE_APP_STACK " + json.dumps(result), flush=True)
        time.sleep(interval)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--log", type=Path, required=True)
    parser.add_argument("--stop", type=Path, required=True)
    parser.add_argument("--simulator", required=True)
    args = parser.parse_args()
    try:
        watch(args.log, args.stop, args.simulator)
    except (OSError, ValueError):
        print('TAKUPOKE_APP_STACK {"status":"observer-unavailable"}', flush=True)
