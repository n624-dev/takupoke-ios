"""Run isolated commands with live logs and process-group cleanup."""
import os
from pathlib import Path
import signal
import subprocess
import sys
import threading
import time


def run_commands(commands, cleanup_grace=15, timeout=None):
    """Run commands together; stop all at the first failure, or when `timeout` seconds pass (exit 124)."""
    processes = []
    readers = []
    started = time.monotonic()
    previous = {}
    output_lock = threading.Lock()
    interruption = None
    cleaning = False

    def forward(name, stream):
        for line in stream:
            with output_lock:
                print(f"[{name}] {line}", end="", flush=True)
        stream.close()

    def interrupted(signum, _frame):
        nonlocal interruption
        if interruption is not None:
            return
        interruption = 128 + signum
        if not cleaning:
            raise SystemExit(interruption)

    try:
        for sig in (signal.SIGINT, signal.SIGTERM):
            previous[sig] = signal.signal(sig, interrupted)
        for name, command in commands:
            process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                       start_new_session=True, text=True, errors="replace")
            processes.append((name, process))
            print(f"Started: {name}", flush=True)
            reader = threading.Thread(target=forward, args=(name, process.stdout), daemon=True)
            readers.append(reader)
            reader.start()
        pending = list(processes)
        while pending:
            if timeout is not None and time.monotonic() - started > timeout:
                names = ", ".join(name for name, _ in pending)
                print(f"Timed out: {names}, limit={timeout:.0f}s, elapsed={time.monotonic() - started:.1f}s", flush=True)
                return 124
            for entry in pending[:]:
                name, process = entry
                code = process.poll()
                if code is None:
                    continue
                pending.remove(entry)
                print(f"Finished: {name}, exit={code}, elapsed={time.monotonic() - started:.1f}s", flush=True)
                if code:
                    return code if code > 0 else 128 - code
            if pending:
                time.sleep(0.2)
        return 0
    finally:
        cleaning = True
        try:
            # Observe each owned group even if its leader has already exited.
            for _, process in processes:
                try:
                    os.killpg(process.pid, signal.SIGTERM)
                except ProcessLookupError:
                    pass
            deadline = time.monotonic() + cleanup_grace
            for _, process in processes:
                while True:
                    process.poll()
                    try:
                        os.killpg(process.pid, 0)
                    except ProcessLookupError:
                        break
                    if time.monotonic() >= deadline:
                        try:
                            os.killpg(process.pid, signal.SIGKILL)
                        except ProcessLookupError:
                            pass
                        break
                    time.sleep(.05)
                process.wait()
            for reader in readers:
                reader.join(timeout=3)
        finally:
            for sig, handler in previous.items():
                signal.signal(sig, handler)
        if interruption is not None:
            raise SystemExit(interruption)


# 2026-12-20 user decision: the native picker checks stop after this limit. On an overloaded runner
# they stopped for the rest of the job (40-90 minutes) instead of failing.
PICKER_TIMEOUT = 25 * 60


def picker_waiver_text(commit):
    return f"User waived {commit} Picker UI"


def picker_waived(commit, approval):
    """Whether the user's exact approval lets this build continue after the picker checks failed.

    2026-12-20 user decision: like the UI test waivers (release_waiver.py), the checks still run;
    only a failure or timeout is accepted, and only with the exact text for this commit."""
    if not approval:
        return False
    if not commit or approval != picker_waiver_text(commit):
        raise SystemExit("The picker waiver needs the user's exact approval: " + picker_waiver_text(commit or "<commit>"))
    return True


def picker_skip_text(commit):
    return f"User skipped {commit} Picker UI"


def picker_skipped(commit, approval):
    """Whether the user's exact approval skips the picker checks for this build.

    2026-12-20 user decision: on overloaded runners the whole runner stalled during these checks
    (even the 25-minute limit did not fire), so the user can skip them for one commit."""
    if not approval:
        return False
    if not commit or approval != picker_skip_text(commit):
        raise SystemExit("Skipping the picker checks needs the user's exact approval: "
                         + picker_skip_text(commit or "<commit>"))
    return True


if __name__ == "__main__":
    scratch = str(Path(sys.argv[1]).resolve())
    commit = os.environ.get("TKPK_COMMIT", "")
    waived = picker_waived(commit, os.environ.get("TKPK_PICKER_WAIVER", ""))
    skipped = picker_skipped(commit, os.environ.get("TKPK_PICKER_SKIP", ""))
    status = 0
    if skipped:
        print("Picker UI skipped under the user's approval: " + picker_skip_text(commit), flush=True)
    else:
        # The Files view service and accessibility snapshots need the runner while
        # the picker is live. Do not compete with host Swift compilation here.
        status = run_commands([("Picker UI", ["bash", "tools/test-picker-ui.sh"])], timeout=PICKER_TIMEOUT)
    if status and not waived:
        sys.exit(status)
    if status:
        print(f"Picker UI did not pass (exit={status}); continuing under the user's waiver: "
              + picker_waiver_text(commit), flush=True)
    status = run_commands([("Host tests and iPhone build", ["bash", "tools/build-ios-app.sh", scratch])])
    if status:
        sys.exit(status)
