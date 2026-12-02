"""Collect only named fictional XCTest screenshots and their review metadata."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tempfile
import time
import zlib

from simulator_failure_screenshot import DEVICE_ID, native_image, PNG_END, PNG_START

ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / "tests/ui-warning-evidence.json"
COMPACT_PREVIEW_TEST = "testCompactWeekWarningPreview"
APP = "jp.n624.takupoke.app-checks"
CHECKPOINT_ID = r"[a-z0-9]+(?:-[a-z0-9]+)*"
EXPORT_UUID = r"[0-9A-Fa-f]{8}(?:-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}"
SCREENSHOT = re.compile(rf"takupoke-warning--({CHECKPOINT_ID})(?:--([a-z0-9-]+))?(?:(?:_[0-9]+_{EXPORT_UUID})?\.png)?")
IDENTIFIER = re.compile(r"(?:PickerTapChecks\.)?(?:ApplicationChecks|ManualAssistanceChecks)/(test[A-Za-z0-9_]+)(?:\(\))?")
FAILED_CASE = re.compile(r"Test Case '-\[PickerTapChecks\.(?:ApplicationChecks|ManualAssistanceChecks) (test\w+)\]' (?:failed|started)")
FILE_NAME = re.compile(r"[\w.-]{1,200}", re.ASCII)
TEXT_SIZES = {
    "extra-small", "small", "medium", "large", "extra-large", "extra-extra-large",
    "extra-extra-extra-large", "accessibility-medium", "accessibility-large",
    "accessibility-extra-large", "accessibility-extra-extra-large",
    "accessibility-extra-extra-extra-large",
}
TEXT_SIZE_OVERRIDES = {
    "home-file-change-previous-enlarged": "accessibility-large",
    "home-file-exam-previous-enlarged": "accessibility-large",
    "week-multi-source-enlarged": "extra-extra-extra-large",
    "week-narrow-header-accessibility": "accessibility-extra-extra-extra-large",
    "week-warning-collapsed-accessibility": "accessibility-extra-extra-extra-large",
    "week-warning-collapsed-accessibility-crop": "accessibility-extra-extra-extra-large",
    "week-warning-expanded-accessibility": "accessibility-extra-extra-extra-large",
    "week-warning-expanded-accessibility-crop": "accessibility-extra-extra-extra-large",
}
MAX_BYTES = 8 * 1024 * 1024


def read_json(path):
    return json.loads(path.read_text(encoding="utf-8"))


def checkpoints(catalog_path=CATALOG, *, compact_preview=False):
    captures = read_json(catalog_path)["compactWeekPreview" if compact_preview else "captures"]
    by_id = {}
    for test, entries in captures.items():
        if not IDENTIFIER.fullmatch("ApplicationChecks/" + test):
            raise ValueError("Invalid evidence test name")
        for entry in entries:
            identifier = entry["id"]
            if not re.fullmatch(CHECKPOINT_ID, identifier) or identifier in by_id:
                raise ValueError("Invalid or duplicate evidence checkpoint: " + identifier)
            by_id[identifier] = test, entry
    return by_id


def png_dimensions(data, *, element_crop=False):
    if (len(data) < 45 or len(data) > MAX_BYTES
            or not data.startswith(PNG_START + b"\0\0\0\x0dIHDR") or not data.endswith(PNG_END)):
        raise ValueError("Screenshot is not a bounded PNG")
    width = int.from_bytes(data[16:20], "big")
    height = int.from_bytes(data[20:24], "big")
    minimum_height = 32 if element_crop else 200
    if not (200 <= width <= 5000 and minimum_height <= height <= 5000):
        raise ValueError("Screenshot has invalid dimensions")
    offset = len(PNG_START)
    has_image_data = False
    while offset <= len(data) - 12:
        length = int.from_bytes(data[offset:offset + 4], "big")
        end = offset + length + 12
        if end > len(data) or zlib.crc32(data[offset + 4:end - 4]) != int.from_bytes(data[end - 4:end], "big"):
            break
        kind = data[offset + 4:offset + 8]
        if kind == b"IDAT" and length:
            has_image_data = True
        if kind == b"IEND" and has_image_data and end == len(data):
            return width, height
        offset = end
    raise ValueError("Screenshot has damaged or missing PNG image data")


def image_bytes(path):
    if path.is_symlink() or not path.is_file():
        raise ValueError("Owned screenshot is missing")
    with path.open("rb") as stream:
        return stream.read(MAX_BYTES + 1)


def write_image(output, test, settings, data):
    width, height = png_dimensions(data, element_crop=settings.get("captureKind") == "element-crop")
    identifier, size = settings["id"], settings["textSize"]
    file_name = f"{test}--{identifier}--{size}.png"
    with (output / file_name).open("xb") as stream:
        stream.write(data)
    return {**settings, "test": test, "file": file_name, "sha256": hashlib.sha256(data).hexdigest(),
            "width": width, "height": height}


def export_checkpoints(export_dir, output, selected, registered, text_size):
    screenshots = []
    seen = set()
    for group in read_json(export_dir / "manifest.json"):
        test = IDENTIFIER.fullmatch(group.get("testIdentifier", ""))
        for attachment in group.get("attachments", []):
            name = attachment.get("suggestedHumanReadableName", "")
            if not name.startswith("takupoke-warning--"):
                continue
            captured = SCREENSHOT.fullmatch(name)
            if captured is None or test is None:
                raise ValueError("Malformed named evidence attachment")
            identifier, override = captured.groups()
            case_name = test[1]
            if identifier not in registered or registered[identifier][0] != case_name or case_name not in selected:
                raise ValueError("Unregistered evidence for a selected test: " + identifier)
            if identifier in seen:
                raise ValueError("Duplicate evidence in this test environment: " + identifier)
            seen.add(identifier)
            exported = attachment.get("exportedFileName", "")
            if not FILE_NAME.fullmatch(exported) or not exported.lower().endswith(".png"):
                raise ValueError("Evidence attachment is not an owned PNG")
            if override != TEXT_SIZE_OVERRIDES.get(identifier):
                raise ValueError("Unexpected Dynamic Type override for screenshot: " + identifier)
            contents = image_bytes(export_dir / exported)
            record = {**registered[identifier][1], "textSize": override or text_size}
            screenshots.append(write_image(output, case_name, record, contents))
    return screenshots


def collect(args):
    if not re.fullmatch(r"[0-9a-f]{40}", args.commit):
        raise ValueError("Screenshot evidence requires an exact source commit")
    if not re.fullmatch(r"[0-9A-Za-z][0-9A-Za-z.-]{0,60}", args.phase):
        raise ValueError("Invalid screenshot evidence phase")
    if args.result == "passed":
        if not args.tests:
            raise ValueError("Passed UI phase has no selected native test")
        if not args.xcresult.is_dir():
            raise ValueError("Passed UI phase has no native XCTest result bundle")
    if not (args.run_id > 0 and args.attempt > 0 and args.device and args.build and args.runtime and args.sdk):
        raise ValueError("Screenshot evidence requires an actual Simulator and CI identity")
    selected = set(args.tests)
    compact_preview = getattr(args, "compact_week_preview", False)
    if compact_preview and (not selected <= {COMPACT_PREVIEW_TEST} or args.runtime != "27.0" or args.sdk != "27.2"):
        raise ValueError("The compact timetable preview requires its owned iOS 27.0 XCTest selection")
    if compact_preview and args.result == "passed" and not selected:
        raise ValueError("The compact timetable preview requires the native XCTest completion")
    registered = checkpoints(compact_preview=compact_preview)
    expected = {identifier for identifier, (case_name, _) in registered.items() if case_name in selected}
    output = args.output / args.phase
    output.mkdir(parents=True)
    records = []
    export_error = None
    try:
        if args.xcresult.is_dir():
            with tempfile.TemporaryDirectory(dir=args.xcresult.parent, prefix="owned-attachments-") as directory:
                export_dir = Path(directory)
                subprocess.run(["xcrun", "xcresulttool", "export", "attachments", "--path", str(args.xcresult),
                                "--output-path", str(export_dir)], check=True, timeout=120)
                if (export_dir / "manifest.json").is_file():
                    records = export_checkpoints(export_dir, output, selected, registered, args.text_size)
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        export_error = error
    missing = sorted(expected - {record["id"] for record in records})
    if args.result == "failed":
        # Reuse the established verified XCTest/host diagnostic without
        # exporting its logs, arbitrary attachments or the result bundle.
        data = next((image for path in (args.log, args.fallback_log)
                     if path.is_file() and (image := native_image(path))), None)
        if data:
            log = args.log.read_text(encoding="utf-8", errors="replace") if args.log.is_file() else ""
            attempts = FAILED_CASE.findall(log)
            diagnostic_case = "xctest" if selected else "simulator-runner"
            if attempts and attempts[-1] in selected:
                diagnostic_case = attempts[-1]
            records.append(write_image(output, diagnostic_case, {
                "screen": "simulator", "state": "test-failure", "id": "failure-diagnostic",
                "position": "current", "textSize": args.text_size,
            }, data))
    manifest = {
        "schemaVersion": 1, "commit": args.commit, "runID": args.run_id, "attempt": args.attempt,
        "phase": args.phase, "result": "capture-only" if compact_preview and args.result == "passed" else args.result,
        "device": args.device, "iOS": args.runtime,
        "runtimeBuild": args.build, "sdk": args.sdk, "appearance": args.appearance,
        "systemTextSize": args.text_size, "tests": sorted(selected), "missing": missing,
        "exportFailed": export_error is not None,
        "screenshots": sorted(records, key=lambda item: item["id"]),
    }
    (output / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, sort_keys=True, indent=2) + "\n",
                                           encoding="utf-8")
    if export_error is not None:
        raise ValueError("Could not export owned XCTest screenshot evidence") from export_error
    if missing and args.result == "passed":
        raise ValueError("Passed UI phase is missing required evidence: " + ", ".join(missing))
    if args.result == "failed" and not any(record["state"] == "test-failure" for record in records):
        raise ValueError("Failure screenshot was unavailable")


def capture_direct_overlap(simulator, scratch):
    def simctl(*command, timeout=30, check=True):
        return subprocess.run(["xcrun", "simctl", *command], capture_output=True, text=True,
                              check=check, timeout=timeout).stdout.strip()

    container = Path(simctl("get_app_container", simulator, APP, "data"))
    marker = container / "tmp" / "takupoke-week-live-overlap"
    marker.unlink(missing_ok=True)
    try:
        receipt = simctl("launch", "--terminate-running-process", simulator, APP, "--reset-fixture",
                         "--week-direct-overlap-preview", "--normal-only", "--week-overlap-layout", timeout=45)
        process = re.fullmatch(re.escape(APP) + r": ([1-9][0-9]*)", receipt)
        if process is None:
            raise ValueError("Invalid Simulator launch receipt")
        expected = (process[1] + "\n").encode("ascii")
        deadline = time.monotonic() + 45
        while time.monotonic() < deadline:
            if not marker.is_symlink() and marker.is_file() and marker.stat().st_size == len(expected):
                if marker.read_bytes() == expected:
                    break
            time.sleep(0.25)
        else:
            raise ValueError("The timetable grid did not appear in the launched foreground scene")
        with tempfile.TemporaryDirectory(prefix="week-live-", dir=scratch) as directory:
            path = Path(directory) / "screen.png"
            simctl("io", simulator, "screenshot", str(path), timeout=15)
            return image_bytes(path)
    finally:
        simctl("terminate", simulator, APP, check=False)


def collect_direct_overlap(args):
    if (not DEVICE_ID.fullmatch(args.direct_overlap_simulator) or not re.fullmatch(r"[0-9a-f]{40}", args.commit)
            or args.phase != "ios-27-direct-overlap" or args.runtime != "27.0" or args.sdk != "27.2"
            or not (args.run_id > 0 and args.attempt > 0 and args.device and args.build)):
        raise ValueError("The overlap preview requires the owned iOS 27.0 Simulator and exact CI source")
    args.output.mkdir()
    data = capture_direct_overlap(args.direct_overlap_simulator, args.capture_scratch)
    width, height = png_dimensions(data)
    name = "week-live-overlap.png"
    (args.output / name).write_bytes(data)
    manifest = {"schemaVersion": 1, "result": "capture-only", "phase": args.phase, "commit": args.commit,
                "runID": args.run_id, "attempt": args.attempt, "device": args.device, "iOS": args.runtime,
                "runtimeBuild": args.build, "sdk": args.sdk, "appearance": args.appearance,
                "systemTextSize": args.text_size, "missing": [],
                "screenshots": [{"id": "week-live-overlap", "file": name, "width": width, "height": height,
                                 "bytes": len(data), "sha256": hashlib.sha256(data).hexdigest()}]}
    metadata = json.dumps(manifest, ensure_ascii=False, sort_keys=True)
    (args.output / "manifest.json").write_text(metadata + "\n", encoding="utf-8")
    print("TAKUPOKE_WEEK_LIVE " + metadata, flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--xcresult", type=Path)
    parser.add_argument("--log", type=Path)
    parser.add_argument("--fallback-log", type=Path)
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--phase", required=True)
    parser.add_argument("--commit", required=True)
    parser.add_argument("--run-id", type=int, required=True)
    parser.add_argument("--attempt", type=int, required=True)
    parser.add_argument("--device", required=True)
    parser.add_argument("--runtime", required=True)
    parser.add_argument("--build", required=True)
    parser.add_argument("--sdk", required=True)
    parser.add_argument("--appearance", choices=("light", "dark"), required=True)
    parser.add_argument("--text-size", choices=sorted(TEXT_SIZES), required=True)
    parser.add_argument("--result", choices=("passed", "failed"))
    parser.add_argument("--compact-week-preview", action="store_true")
    parser.add_argument("--direct-overlap-simulator")
    parser.add_argument("--capture-scratch", type=Path)
    parser.add_argument("tests", nargs="*")
    args = parser.parse_args()
    xctest = (args.xcresult, args.log, args.fallback_log, args.result)
    if args.direct_overlap_simulator:
        if not args.capture_scratch or any(xctest) or args.tests or args.compact_week_preview:
            parser.error("Direct overlap preview requires a scratch directory and no XCTest inputs")
        collect_direct_overlap(args)
    else:
        if args.capture_scratch or not all(xctest):
            parser.error("XCTest evidence requires result and logs")
        collect(args)


if __name__ == "__main__":
    main()
