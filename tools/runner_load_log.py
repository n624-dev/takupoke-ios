"""Print the runner's load and memory once a minute while a UI job's simulator runs (numbers only).

2026-12-15 user decision: failures are compared with the load at that moment instead of adding
diagnostics one at a time. One short line per minute; nothing is stored.
"""
import re
import signal
import subprocess
import sys
import time

PAGE = re.compile(r"page size of (\d+) bytes")
PAGES = re.compile(r"^(Pages free|Pages occupied by compressor):\s+(\d+)\.$", re.M)
SWAP = re.compile(r"used = ([\d.]+)M")


def read(args):
    try:
        return subprocess.run(args, capture_output=True, text=True, timeout=10).stdout
    except (OSError, subprocess.TimeoutExpired):
        return ""


def sample():
    load = read(["sysctl", "-n", "vm.loadavg"]).strip("{} \n").split()
    vm = read(["vm_stat"])
    page = int(match[1]) if (match := PAGE.search(vm)) else 16384
    pages = {key: int(value) * page // 1048576 for key, value in PAGES.findall(vm)}
    swap = SWAP.search(read(["sysctl", "-n", "vm.swapusage"]))
    processes = sum(1 for line in read(["ps", "-A", "-o", "pid="]).splitlines() if line.strip())
    return (f"TAKUPOKE_RUNNER_LOAD t={time.strftime('%H:%M:%S')} load={','.join(load[:3]) or '?'} "
            f"freeMB={pages.get('Pages free', '?')} compressedMB={pages.get('Pages occupied by compressor', '?')} "
            f"swapUsedMB={swap[1] if swap else '?'} processes={processes}")


def main(interval):
    stopping = []
    signal.signal(signal.SIGTERM, lambda *_: stopping.append(True))
    signal.signal(signal.SIGINT, lambda *_: stopping.append(True))
    while not stopping:
        print(sample(), flush=True)
        deadline = time.monotonic() + interval
        while not stopping and time.monotonic() < deadline:
            time.sleep(1)


if __name__ == "__main__":
    main(float(sys.argv[1]) if len(sys.argv) > 1 else 60)
