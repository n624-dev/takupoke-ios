"""Download the iOS 27.3 simulator runtime, then import it as a separate stage, logging both.

The one-step download received 9.56 GB in about 5 minutes and then showed no activity (50937433454).
A stage ends when its command exits, or as soon as the runtime is usable on this machine.
"""
import json
import os
import re
import signal
import subprocess
import sys
import threading
import time
from pathlib import Path

START = time.time()


def log(text):
    print(f"DUO_RUNTIME t={time.time() - START:.0f}s {text}", flush=True)


def output(command, timeout=60):
    try:
        return subprocess.run(command, capture_output=True, text=True, timeout=timeout).stdout
    except (OSError, subprocess.TimeoutExpired) as error:
        log(f"{command[0:4]} {type(error).__name__}")
        return ""


def received():
    lines = output(["netstat", "-ibn"]).splitlines()
    if not lines:
        return 0
    head = lines[0].split()
    column, total = head.index("Ibytes"), 0
    for line in lines[1:]:
        parts = line.split()
        if "<Link#" in line and not parts[0].startswith("lo"):
            # Interfaces without an address have one column fewer.
            index = column if len(parts) == len(head) else column - 1
            total += int(parts[index]) if parts[index].isdigit() else 0
    return total


def free():
    value = os.statvfs("/System/Volumes/Data")
    return value.f_bavail * value.f_frsize


def usable():
    """The available iOS 27.3 runtime that supports the iPhone Duo, if any."""
    try:
        runtimes = json.loads(output(["xcrun", "simctl", "list", "runtimes", "-j"]))["runtimes"]
    except (ValueError, KeyError):
        return None
    for value in runtimes:
        if value["identifier"].startswith("com.apple.CoreSimulator.SimRuntime.iOS-") and value["version"].split(".")[:2] == ["27", "3"]:
            names = [device["name"] for device in value.get("supportedDeviceTypes", [])]
            log(f"runtime {value['identifier']} build={value['buildversion']} available={value.get('isAvailable')} "
                f"duo={'iPhone Duo' in names} devices={len(names)}")
            if value.get("isAvailable") and "iPhone Duo" in names:
                return value
    return None


def images():
    """The disk images' own states, such as Verifying or Ready."""
    try:
        values = json.loads(output(["xcrun", "simctl", "runtime", "list", "-j"]))
    except ValueError:
        return []
    return sorted(f"{v.get('platformIdentifier', '?').split('.')[-1]} {v.get('version', '?')} {v.get('build', '?')} "
                  f"state={v.get('state')} signature={v.get('signatureState')} kind={v.get('kind')} error={v.get('unusableErrorMessage', '')}"
                  for v in values.values() if v.get("version", "27.3").startswith("27.3") or v.get("state") != "Ready")


def diagnose(process):
    """What the command and the services behind it are waiting for."""
    log("diagnosis of an idle stage")
    print(output(["ps", "-Ao", "pid,ppid,state,etime,%cpu,comm"]).split("\n", 1)[0])
    for line in output(["ps", "-Ao", "pid,ppid,state,etime,%cpu,comm"]).splitlines():
        if re.search(r"xcodebuild|simdiskimaged|mobileassetd|CoreSimulator|cryptexd|diskimages|simctl", line):
            print(line[:200])
    print(output(["/usr/bin/sample", str(process.pid), "3", "-mayDie"], 60)[:6000])
    predicate = 'process == "simdiskimaged" OR process == "xcodebuild" OR process == "cryptexd"'
    print(output(["/usr/bin/log", "show", "--last", "4m", "--style", "compact", "--predicate", predicate], 90)[-8000:], flush=True)


def stop(process):
    for sign in (signal.SIGTERM, signal.SIGKILL):
        try:
            os.killpg(process.pid, sign)
            process.wait(20)
            return
        except ProcessLookupError:
            return
        except subprocess.TimeoutExpired:
            continue


def stage(name, command, limit, ready=lambda idle: False):
    """Run one command; True when it succeeded or `ready` became true while it was still running."""
    log(f"{name} begin " + " ".join(command))
    begin, first, disk = time.time(), received(), free()
    process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, start_new_session=True)

    def relay():
        last = ""
        for line in process.stdout:
            for part in filter(None, map(str.strip, re.split(r"[\r\n]+", line))):
                shown = re.sub(r"(\d+)\.\d+%.*", r"\1%", part)
                if shown != last:
                    last = shown
                    log(f"{name}: {part[:300]}")

    reader = threading.Thread(target=relay, daemon=True)
    reader.start()
    count, used, when, idle, diagnosed, states = first, 0.0, begin, 0.0, False, None
    while True:
        try:
            process.wait(10)
            break
        except subprocess.TimeoutExpired:
            pass
        now, bytes_now, used_now = time.time(), received(), (disk - free()) / 1e9
        rate = (bytes_now - count) / (now - when) / 1e6
        idle = idle + now - when if rate < 0.2 and abs(used_now - used) < 0.01 else 0
        log(f"{name} received={(bytes_now - first) / 1e9:.2f}GB rate={rate:.1f}MB/s disk_used={used_now:.1f}GB "
            f"idle={idle:.0f}s load={os.getloadavg()[0]:.0f}")
        count, used, when = bytes_now, used_now, now
        if idle >= 20:
            current = images()
            if current != states:
                states = current
                for value in current:
                    log("image " + value)
            if ready(idle):
                log(f"{name} RESULT ready while the command still runs, after {now - begin:.0f}s")
                stop(process)
                return True
        if idle >= 120 and not diagnosed:
            diagnosed = True
            diagnose(process)
        if now - begin > limit:
            stop(process)
            log(f"{name} RESULT stopped after {limit}s")
            return False
    reader.join(10)
    seconds = time.time() - begin
    log(f"{name} RESULT exit={process.returncode} seconds={seconds:.0f} received={(received() - first) / 1e9:.2f}GB "
        f"average={(received() - first) / seconds / 1e6:.1f}MB/s")
    return process.returncode == 0


def main():
    folder = Path(os.environ["RUNNER_TEMP"]) / "duo-runtime"
    folder.mkdir()

    def exported(idle):
        # Only when nothing has moved for two minutes and the image itself reads as complete. A partial
        # image has no readable trailer, and the import checks Apple's signature again.
        found = sorted(folder.rglob("*.dmg"))
        if idle < 120 or len(found) != 1:
            return False
        whole = subprocess.run(["hdiutil", "imageinfo", str(found[0])], capture_output=True, timeout=120).returncode == 0
        log(f"exported image {found[0].stat().st_size / 1e9:.2f}GB readable={whole}")
        return whole

    downloaded = stage("download", ["xcodebuild", "-downloadPlatform", "iOS", "-buildVersion", "27.3", "-architectureVariant", "arm64",
                                    "-exportPath", str(folder)], 15 * 60, lambda idle: usable() is not None or exported(idle))
    for path in sorted(folder.rglob("*")):
        log(f"exported {path.name} {path.stat().st_size / 1e9:.2f}GB")
    if usable() is None:
        found = sorted(folder.rglob("*.dmg"))
        if not downloaded or len(found) != 1:
            log("RESULT no usable runtime and no exported image")
            return 1
        print(output(["hdiutil", "imageinfo", "-format", str(found[0])], 60))
        # `runtime add` returns after registering the image, so wait for the runtime itself.
        imported = stage("import", ["xcrun", "simctl", "runtime", "add", str(found[0])], 15 * 60, lambda idle: usable() is not None)
        if not imported and usable() is None:
            log("RESULT import failed")
            return 2
        deadline = time.time() + 10 * 60
        while usable() is None and time.time() < deadline:
            for value in images():
                log("image " + value)
            time.sleep(20)
    result = usable()
    log(f"RESULT usable={result is not None}")
    return 0 if result else 3


if __name__ == "__main__":
    sys.exit(main())
