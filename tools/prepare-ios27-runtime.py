"""Prepare the exact iOS 27 runtime on the shipping toolchain in a disposable hosted runner.

The release workflow keeps iOS 27.0. A focused comparison may select 27.2 with
TKPK_IOS27_RUNTIME (2026-12-08: iOS 27.0 simulators never showed the notification prompt).
The iPhone Duo job uses 27.3 (2026-12-22): only that runtime lets XCTest open the hinge, and the hosted
image does not include it. With -exportPath the download and its installation finish in about 3 minutes;
without it xcodebuild stayed at "Installing..." (50937433454).
"""
import json, os, subprocess, tempfile
from pathlib import Path
runtime = os.environ.get("TKPK_IOS27_RUNTIME", "27.0")
if runtime not in ("27.0", "27.2", "27.3"):
    raise SystemExit("Unsupported iOS 27 runtime " + runtime)
expected_runtime = tuple(map(int, runtime.split(".")))
expected_sdk = os.environ.get("TKPK_EXPECTED_IOS_SDK", "27.0")
if expected_sdk not in ("27.0", "27.1", "27.2", "27.3"):
    raise SystemExit("Unsupported explicit comparison SDK")
actual_sdk = subprocess.run(["xcrun", "--sdk", "iphonesimulator", "--show-sdk-version"],
                            check=True, capture_output=True, text=True, timeout=30).stdout.strip()
if actual_sdk != expected_sdk:
    raise SystemExit("iOS 27.0 comparison requires the exact requested SDK " + expected_sdk)

def available27():
    result = subprocess.run(["xcrun", "simctl", "list", "runtimes", "-j"],
                            check=True, capture_output=True, text=True, timeout=30)
    registered = [r for r in json.loads(result.stdout)["runtimes"]
            if r["identifier"].startswith("com.apple.CoreSimulator.SimRuntime.iOS-")
            and r["version"] == runtime]
    return [tuple(map(int, r["version"].split("."))) for r in registered
            if r.get("isAvailable")], bool(registered)
versions, registered = available27()
if not versions:
    if registered:
        raise SystemExit("Registered iOS 27 runtime is unavailable; refusing replacement")
    with tempfile.TemporaryDirectory(prefix="takupoke-runtime-owned-", dir=os.environ["RUNNER_TEMP"]) as owned:
        subprocess.run(["xcodebuild", "-downloadPlatform", "iOS", "-buildVersion", runtime,
                        *(["-architectureVariant", "arm64"] if runtime == "27.3" else []),
                        "-exportPath", owned], check=True, timeout=900 if runtime == "27.3" else 600)
        versions, _ = available27()
        if not versions:
            images = list(Path(owned).glob("*.dmg"))
            if len(images) != 1 or images[0].is_symlink() or not images[0].is_file():
                raise SystemExit("Comparison requires installed runtime or one exported image")
            subprocess.run(["xcodebuild", "-importPlatform", str(images[0])], check=True, timeout=180)
    versions, _ = available27()
if not versions or max(versions) != expected_runtime:
    raise SystemExit(f"Comparison requires unchanged iOS {runtime} runtime")
print(f"Comparison runtime: iOS {runtime}")
