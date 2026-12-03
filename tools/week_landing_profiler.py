"""Attach Time Profiler to the owned fixture and report only the first landing windows."""

import ctypes
from collections import Counter
from datetime import datetime
import json
import math
from pathlib import Path
import re
import signal
import subprocess
import sys
import time
import uuid
import xml.etree.ElementTree as ET

from notification_service_trace import BUNDLE, observe_command

MOTION_REPORT = "TAKUPOKE_WEEK_MOTION ["
STAGES = ("contact", "release", "horizontal-arrival", "configuration-begin", "configuration-end")
EVENT = re.compile(
    r"^CI_SIMULATOR_EVENT pid=(\d+) seq=(\d+) time=(\d+(?:\.\d+)?) uptime=(\d+(?:\.\d+)?) "
    r"stage=week-motion-([a-z-]+)$", re.M)
READY = re.compile(r"^TAKUPOKE_LIFECYCLE pid=(\d+) time=\d+(?:\.\d+)? stage=fixture-ready$", re.M)
PROFILE_TABLE = '/trace-toc/run[@number="1"]/data/table[@schema="time-profile"]'
MAIN_THREAD = re.compile(
    r"Main Thread (?:\((0x[0-9a-fA-F]+)\)|(0x[0-9a-fA-F]+)) \([^()\r\n]+, pid: ([1-9][0-9]*)\)")
FIXTURE_READY_LIMIT = 8 * 60
NANOSECONDS = 1_000_000_000
FRAMEWORKS = {
    "SwiftUI": "SwiftUI", "SwiftUICore": "SwiftUI", "AttributeGraph": "AttributeGraph",
    "UIKitCore": "UIKit", "AXRuntime": "Accessibility", "Accessibility": "Accessibility",
    "QuartzCore": "QuartzCore", "CoreGraphics": "CoreGraphics", "CoreText": "CoreText",
}
APP_CALLS = {
    "WeekColumnsLayout": "WeekColumnsLayout", "WeekPagesLayout": "WeekPagesLayout",
    "WeekPagesCanvas": "WeekPagesCanvas", "WeekPageMotion": "WeekPageMotion",
    "WeekGridAccessibility": "WeekGridAccessibility", "WeekPullObserver": "WeekPullObserver",
    "TimetableWeekControls": "TimetableWeekControls", "TimetableWeekEventCoverage": "TimetableWeekEventCoverage",
    "TimetableWeekNotices": "TimetableWeekNotices", "FixtureWeekMotionRecorder": "FixtureWeekMotionRecorder",
}


class ProfileError(ValueError):
    """A fixed public-stage identifier. Raw trace and tool output stay local."""


def require(condition, stage):
    if not condition:
        raise ProfileError(stage)


def watch_until(process, limit, query, stage, *, interval=0.1):
    deadline = time.monotonic() + limit
    while process.poll() is None and time.monotonic() < deadline:
        value = query()
        if value:
            return value
        time.sleep(interval)
    raise ProfileError(stage)


def owned_container(simulator, kind):
    result = observe_command(["xcrun", "simctl", "get_app_container", simulator, BUNDLE, kind],
                             5, max_bytes=4096)
    path = Path(result.stdout.strip())
    if result.returncode == 0 and path.is_absolute() and path.is_dir():
        return path


def owns_process(pid, executable):
    result = observe_command(["ps", "-ww", "-p", str(pid), "-o", "comm="], 5, max_bytes=4096)
    return result.returncode == 0 and result.stdout.strip() == str(executable)


def owned_target(test, simulator):
    deadline = time.monotonic() + FIXTURE_READY_LIMIT
    data = watch_until(test, FIXTURE_READY_LIMIT, lambda: owned_container(simulator, "data"),
                       "owned-data-container-unavailable", interval=1)
    lifecycle = data / "tmp" / "takupoke-fictional-launch-owned.log"

    def ready_pid():
        if lifecycle.is_symlink() or not lifecycle.is_file() or lifecycle.stat().st_size > 65536:
            return None
        pids = {int(pid) for pid in READY.findall(lifecycle.read_text(encoding="utf-8"))}
        require(len(pids) <= 1, "multiple-ready-fixture-processes")
        return next(iter(pids), None)

    pid = watch_until(test, deadline - time.monotonic(), ready_pid, "fixture-ready-pid-unavailable")
    app = owned_container(simulator, "app")
    require(app is not None and app.name == "Takupoke.app", "owned-app-bundle-unavailable")
    executable = app / "Takupoke"
    require(owns_process(pid, executable), "owned-app-process-mismatch")
    return pid, executable, data


class RecordingStarted:
    """xctrace posts this Darwin notification on the Mac, independently of its output."""

    def __init__(self):
        self.library = ctypes.CDLL("/usr/lib/libSystem.B.dylib")
        self.token = ctypes.c_int()
        self.name = "jp.n624.takupoke.ci.week-profile." + uuid.uuid4().hex
        status = self.library.notify_register_check(self.name.encode(), ctypes.byref(self.token))
        require(status == 0, "recording-notification-registration-failed")

    def received(self):
        changed = ctypes.c_int()
        status = self.library.notify_check(self.token, ctypes.byref(changed))
        require(status == 0, "recording-notification-check-failed")
        return changed.value != 0

    def close(self):
        self.library.notify_cancel(self.token)


def xctrace_export(trace, args, max_bytes):
    export = observe_command(["xcrun", "xctrace", "export", "--input", str(trace), *args],
                             60, max_bytes=max_bytes)
    require(export.returncode == 0 and 0 < len(export.stdout.encode("utf-8")) <= max_bytes,
            "trace-export-unavailable-or-limited")
    try:
        return ET.fromstring(export.stdout)
    except ET.ParseError as error:
        raise ProfileError("trace-export-xml-invalid") from error


def trace_bounds(toc, pid):
    info = toc.find("./run[@number='1']/info")
    require(info is not None, "trace-recording-info-missing")
    targets = info.findall("./target/process")
    require(len(targets) == 1 and targets[0].get("pid") == str(pid), "trace-target-pid-mismatch")
    start = datetime.fromisoformat(info.findtext("./summary/start-date"))
    duration = float(info.findtext("./summary/duration"))
    require(start.utcoffset() is not None and math.isfinite(duration) and duration > 0, "trace-clock-unavailable")
    return start.timestamp(), duration


def landing_windows(records, events, pid, trace_start, duration):
    times = {stage: {} for stage in STAGES}
    for found_pid, seq, wall, uptime, stage in EVENT.findall(events):
        if int(found_pid) == pid and stage in times:
            times[stage][int(seq)] = (float(wall), float(uptime))
    marks = {stage: sorted(entries.items()) for stage, entries in times.items()}
    require(len(records) in (1, 2) and all(len(marks[stage]) == len(records) for stage in STAGES[:3]),
            "profile-motion-records-or-stages-missing")
    windows = []
    for index, record in enumerate(records):
        contact_seq, (contact, _) = marks["contact"][index]
        release_seq, (release, release_uptime) = marks["release"][index]
        arrival_seq, (arrival, arrival_uptime) = marks["horizontal-arrival"][index]
        require(contact_seq < release_seq < arrival_seq, "motion-stage-sequence-invalid")
        measured_arrival = record["arrived"]
        require(abs(release + measured_arrival - arrival) < 0.002 and
                abs(release_uptime + measured_arrival - arrival_uptime) < 0.002, "motion-clock-mismatch")
        next_contact = marks["contact"][index + 1][0] if index + 1 < len(records) else math.inf
        configuration = []
        for stage in STAGES[3:]:
            actual = next((wall for seq, (wall, _) in marks[stage] if arrival_seq < seq < next_contact), None)
            measured = next((point["t"] for point in record["checkpoints"] if point["name"] == stage), None)
            require(actual is not None and measured is not None and abs(release + measured - actual) < 0.002,
                    "motion-configuration-clock-mismatch")
            configuration.append(measured)
        frames = record["samples"]
        first = next((frame for frame in frames if measured_arrival <= frame["t"] < record["finished"]), None)
        require(first is not None and not record["missingGeometryFrames"], "motion-geometry-samples-unavailable")
        offset = release - trace_start
        boundaries = [offset + value for value in (measured_arrival, *configuration, first["t"])]
        require(0 < contact - trace_start < boundaries[0] <= boundaries[1] <= boundaries[2] <= boundaries[3] <= duration
                and boundaries[0] < boundaries[3],
                "first-landing-window-not-covered")
        windows.append(boundaries)
    return windows


def frame_group(library, symbol):
    if not symbol or symbol.startswith("0x"):
        return None
    if library in ("Takupoke", "Takupoke.debug.dylib"):
        return next((label for name, label in APP_CALLS.items() if name in symbol), "Takupoke")
    if library == "UIKitCore" and "accessibility" in symbol.lower():
        return "Accessibility"
    return FRAMEWORKS.get(library)


def sample_window(data, pid, boundaries):
    table = next((node for node in data.findall("./node")
                  if node.find("./schema[@name='time-profile']") is not None), None)
    require(table is not None, "time-profile-sample-table-missing")
    references = {node.attrib["id"]: node for node in table.iter() if "id" in node.attrib}

    def resolve(node):
        return references.get(node.get("ref"), node) if node is not None else None

    totals = [Counter() for _ in range(3)]
    leaves = [Counter() for _ in range(3)]
    stack_groups = [Counter() for _ in range(3)]
    main_threads = set()
    for row in table.findall("./row"):
        thread = resolve(row.find("thread"))
        process = resolve(row.find("process"))
        label = MAIN_THREAD.fullmatch(thread.get("fmt", "")) if thread is not None else None
        if label is None or label[3] != str(pid) or process is None:
            continue
        sample_pid = resolve(process.find("pid"))
        if sample_pid is None or sample_pid.text != str(pid):
            continue
        thread_id = int(label[1] or label[2], 16)
        tid = resolve(thread.find("tid"))
        if thread_id == 0 or (tid is not None and tid.text != str(thread_id)):
            continue
        sample_time = resolve(row.find("sample-time"))
        stamp = int(sample_time.text) / NANOSECONDS
        if not boundaries[0] <= stamp < boundaries[-1]:
            continue
        main_threads.add(thread_id)
        phase = sum(stamp >= edge for edge in boundaries[1:-1])
        state = resolve(row.find("thread-state"))
        state_label = state.text if state is not None and state.text in ("Running", "Waiting", "Runnable") else "Other"
        totals[phase][state_label] += 1
        stack = resolve(row.find("tagged-backtrace"))
        if state_label != "Running" or stack is None:
            continue
        backtrace = resolve(stack.find("backtrace"))
        groups = []
        for raw in backtrace.findall("frame") if backtrace is not None else ():
            frame = resolve(raw)
            binary = resolve(frame.find("binary"))
            library = binary.get("name", "") if binary is not None else ""
            group = frame_group(library, frame.get("name", ""))
            if group is not None:
                groups.append(group)
        if groups:
            leaves[phase][groups[0]] += 1
            stack_groups[phase].update(set(groups))
    require(len(main_threads) == 1, "owned-main-thread-unavailable")
    require(any(stack_groups), "landing-stack-symbols-unavailable")
    phases = []
    for label, begin, end, states, nearest, groups in zip(
            ("arrival-to-configuration", "configuration", "configuration-to-first-frame"),
            boundaries, boundaries[1:], totals, leaves, stack_groups):
        phases.append({"stage": label, "milliseconds": round((end - begin) * 1000, 3),
                       "sampleStates": dict(states), "leafGroups": dict(nearest), "stackGroups": dict(groups)})
    return main_threads.pop(), {"arrivalToFirstFrameMs": round((boundaries[-1] - boundaries[0]) * 1000, 3),
                                "phases": phases}


def landing_samples(trace, pid, windows, duration):
    summaries = []
    main_threads = set()
    for index, boundaries in enumerate(windows):
        # Export each direction separately so the unmeasured time between pulls cannot fill the export limit.
        require(0 < boundaries[0] < boundaries[-1] <= duration, "invalid-time-profile-export-window")
        begin = math.floor(boundaries[0] * NANOSECONDS)
        end = min(math.ceil(boundaries[-1] * NANOSECONDS), math.floor(duration * NANOSECONDS))
        require(0 <= begin < end, "invalid-time-profile-export-window")
        args = ["--xpath", PROFILE_TABLE, "--time-start", f"{begin}ns", "--time-end", f"{end}ns"]
        thread_id, summary = sample_window(xctrace_export(trace, args, 64 * 1024 * 1024), pid, boundaries)
        main_threads.add(thread_id)
        summaries.append({"directionIndex": index, **summary})
    require(len(main_threads) == 1, "owned-main-thread-unavailable")
    return summaries


def record(test, simulator, directory):
    pid, executable, data = owned_target(test, simulator)
    trace = directory / "week-landing.trace"
    started = RecordingStarted()
    try:
        # Consume the initial notify_check state before starting the recorder.
        started.received()
        tool_log = directory / "week-profile-xctrace.log"
        with tool_log.open("wb") as output:
            profiler = subprocess.Popen(
                ["xcrun", "xctrace", "record", "--template", "Time Profiler", "--attach", str(pid),
                 "--output", str(trace), "--time-limit", "180s", "--no-prompt",
                 "--notify-tracing-started", started.name], stdout=output, stderr=subprocess.STDOUT)
            try:
                try:
                    watch_until(profiler, 30, started.received, "time-profiler-recording-start-not-observed")
                except ProfileError:
                    # Report only fixed categories. xctrace can include user paths or process names.
                    with tool_log.open("rb") as diagnostics:
                        status = diagnostics.read(16384).lower()
                    if any(x in status for x in (b"not permitted", b"not authorized", b"permission denied")):
                        raise ProfileError("time-profiler-authorization-denied") from None
                    if b"starting recording" in status:
                        raise ProfileError("time-profiler-launch-acknowledged-without-start-notification") from None
                    if profiler.poll() is not None:
                        raise ProfileError("time-profiler-exited-before-recording") from None
                    raise
                require(test.poll() is None and owns_process(pid, executable), "recording-app-process-mismatch")
                marker = data / "tmp" / "takupoke-week-profile-recording"
                with marker.open("x", encoding="utf-8") as file:
                    file.write(str(pid))
                print(f"TAKUPOKE_WEEK_PROFILE recording-confirmed pid={pid}", flush=True)
                test.wait(timeout=180)
            finally:
                if profiler.poll() is None:
                    profiler.send_signal(signal.SIGINT)
                try:
                    profiler.wait(timeout=30)
                except subprocess.TimeoutExpired:
                    profiler.kill()
                    profiler.wait()
                    raise ProfileError("time-profiler-stop-timed-out")
    finally:
        started.close()
    require(profiler.returncode in (0, 130, -signal.SIGINT) and trace.is_dir(), "time-profiler-trace-not-saved")
    return pid, trace


def run(simulator, directory, test_log, command):
    test = subprocess.Popen(command)
    try:
        pid, trace = record(test, simulator, directory)
        start, duration = trace_bounds(xctrace_export(trace, ["--toc"], 1024 * 1024), pid)
        records = []
        for line in test_log.read_text(encoding="utf-8", errors="replace").splitlines():
            if MOTION_REPORT in line:
                candidate = json.loads(line.split("TAKUPOKE_WEEK_MOTION ", 1)[1])
                if len(candidate) >= len(records):
                    records = candidate
        events = (directory / "week-profile-events.log").read_text(encoding="utf-8")
        windows = landing_windows(records, events, pid, start, duration)
        results = landing_samples(trace, pid, windows, duration)
        print("TAKUPOKE_WEEK_PROFILE " + json.dumps({"status": "sampled", "directions": results}, sort_keys=True), flush=True)
        return test.returncode
    except (OSError, ValueError, TypeError, KeyError, AttributeError, subprocess.TimeoutExpired) as error:
        stage = str(error) if isinstance(error, ProfileError) else "time-profiler-data-unavailable"
        print("TAKUPOKE_WEEK_PROFILE " + json.dumps({"status": "unavailable", "stage": stage}), flush=True)
        try:
            return test.wait(timeout=55) or 1
        except subprocess.TimeoutExpired:
            return 1  # The outer timed runner owns and stops the full process group.


if __name__ == "__main__":
    simulator, directory, test_log, *command = sys.argv[1:]
    sys.exit(run(simulator, Path(directory), Path(test_log), command))
