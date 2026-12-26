"""Collect only named fictional XCTest screenshots and their review metadata."""
import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
import tempfile
import zlib

from simulator_failure_screenshot import native_failure_screenshot, PNG_END, PNG_START
from ui_test_manifest import TIMETABLE_WARNING_TEST
from xctest_spindump_excerpt import print_from_export as print_spindumps

ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / "tests/ui-warning-evidence.json"
CHECKPOINT_ID = r"[a-z0-9]+(?:-[a-z0-9]+)*"
EXPORT_UUID = r"[0-9A-Fa-f]{8}(?:-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}"
SCREENSHOT = re.compile(rf"takupoke-warning--({CHECKPOINT_ID})(?:--([a-z0-9-]+))?(?:(?:_[0-9]+_{EXPORT_UUID})?\.png)?")
LABEL = re.compile(rf"takupoke-label--({CHECKPOINT_ID})(?:(?:_[0-9]+_{EXPORT_UUID})?\.json)?")
LANGUAGE_PROFILES = {
    "ja": ("ja", "ja", "ja_JP", False),
    "en": ("en", "en", "en_US", False),
    "fr": ("fr", "ja", "fr_FR", False),
    "pseudo": ("en", "en", "en_US", True),
}
MANIFEST_SCHEMA = 3
LANGUAGE_FIELDS = ("requestedLanguage", "appLanguage", "locale", "pseudolocalized")
SMALL_TIMETABLE_PROFILE = "small-dark-timetable"
SMALL_TIMETABLE_CONTEXT = {
    "device": "iPhone SE (3rd generation)", "iOS": "26.5", "sdk": "26.5",
    "appearance": "dark", "systemTextSize": "large",
}
SMALL_TIMETABLE_LANGUAGES = ("ja", "en")


def language_settings(profile):
    return dict(zip(LANGUAGE_FIELDS, LANGUAGE_PROFILES[profile]))


def valid_native_locale(profile, receipt, switched_language=None):
    if not isinstance(receipt, str) or len(receipt) > 128:
        return False
    parts = receipt.split("|")
    if len(parts) != 4:
        return False
    app_language, observed, region, preferred_language = parts
    expected = language_settings(profile)
    if not re.fullmatch(r"[A-Za-z0-9_-]+(?:@[A-Za-z0-9_=;-]+)?", observed):
        return False
    base_locale = observed.split("@", 1)[0].replace("-", "_")
    if switched_language is not None:
        # These cases leave the system in US English and change only the
        # native per-app setting. Foundation may keep the device language
        # in its locale identifier and preferred-language list.
        locales = {"en_US", "ja_US"} if switched_language == "ja" else {"en_US"}
        preferences = {"en", switched_language}
        return (profile == "ja" and switched_language in {"ja", "en"} and app_language == switched_language
                and base_locale in locales and region == "US" and preferred_language in preferences)
    # Foundation's locale language can reflect the Simulator's system
    # language. The bundle selection and requested language are separate.
    allowed_locales = {"fr_FR", "ja_FR", "en_FR"} if profile == "fr" else {expected["locale"]}
    return (app_language == expected["appLanguage"] and base_locale in allowed_locales
            and region == expected["locale"].rsplit("_", 1)[1]
            and preferred_language == expected["requestedLanguage"])


IDENTIFIER = re.compile(r"(?:PickerTapChecks\.)?(?:ApplicationChecks|ManualAssistanceChecks)/(test[A-Za-z0-9_]+)(?:\(\))?")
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
    "status-day-details-sheet": "accessibility-large",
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


def checkpoints(catalog_path=CATALOG):
    captures = read_json(catalog_path)["captures"]
    by_id = {}
    for test, entries in captures.items():
        if not IDENTIFIER.fullmatch("ApplicationChecks/" + test):
            raise ValueError("Invalid evidence test name")
        for entry in entries:
            identifier = entry["id"]
            if not re.fullmatch(CHECKPOINT_ID, identifier) or identifier in by_id:
                raise ValueError("Invalid or duplicate evidence checkpoint: " + identifier)
            if "nativeAppLanguage" in entry and entry["nativeAppLanguage"] not in {"en", "ja"}:
                raise ValueError("Invalid switched app language for evidence checkpoint: " + identifier)
            if "captureProfile" in entry and (entry["captureProfile"] != SMALL_TIMETABLE_PROFILE or test != TIMETABLE_WARNING_TEST):
                raise ValueError("Invalid capture profile for evidence checkpoint: " + identifier)
            by_id[identifier] = test, entry
    return by_id


def checkpoint_applies(entry, context, language):
    if "captureProfile" not in entry:
        return True
    return (entry["captureProfile"] == SMALL_TIMETABLE_PROFILE and language in SMALL_TIMETABLE_LANGUAGES
            and all(context.get(key) == value for key, value in SMALL_TIMETABLE_CONTEXT.items()))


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


def write_image(output, test, settings, data, *, dimensions=None):
    width, height = dimensions or png_dimensions(data, element_crop=settings.get("captureKind") == "element-crop")
    identifier, size = settings["id"], settings["textSize"]
    file_name = f"{test}--{identifier}--{size}.png"
    with (output / file_name).open("xb") as stream:
        stream.write(data)
    return {**settings, "test": test, "file": file_name, "sha256": hashlib.sha256(data).hexdigest(),
            "width": width, "height": height}


def export_checkpoints(export_dir, output, selected, registered, text_size, profile="ja", excluded=frozenset()):
    screenshots = []
    settings = language_settings(profile)
    seen = set()
    for group in read_json(export_dir / "manifest.json"):
        test = IDENTIFIER.fullmatch(group.get("testIdentifier", ""))
        if test is not None and test[1] in excluded:
            # A case attested by its deferred retry's own phase (tools/ui_retry.py); its first,
            # failed run is never attested here.
            continue
        labels = {}
        captures = group.get("attachments", [])
        for attachment in captures:
            name = attachment.get("suggestedHumanReadableName", "")
            if not name.startswith("takupoke-label--"):
                continue
            captured = LABEL.fullmatch(name)
            exported = attachment.get("exportedFileName", "")
            if (captured is None or captured[1] in labels or not FILE_NAME.fullmatch(exported)
                    or not exported.endswith(".json")):
                raise ValueError("Invalid or duplicate observed label attachment")
            record = export_dir / exported
            if record.is_symlink() or not record.is_file() or not 0 < record.stat().st_size <= 32768:
                raise ValueError("Observed label attachment is missing or oversized")
            labels[captured[1]] = read_json(record)
        for attachment in captures:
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
            dimensions = png_dimensions(contents, element_crop=registered[identifier][1].get("captureKind") == "element-crop")
            description = labels.pop(identifier, None)
            record_spec = registered[identifier][1]
            if (not isinstance(description, dict) or set(description) != {"label", "sha256", "nativeLocale"}
                    or not bounded_label(description["label"])
                    or not valid_native_locale(profile, description["nativeLocale"], record_spec.get("nativeAppLanguage"))
                    or description["sha256"] != hashlib.sha256(contents).hexdigest()):
                raise ValueError("Missing or invalid observed label for screenshot: " + identifier)
            record = {**record_spec, **settings,
                      "textSize": override or text_size, "label": description["label"],
                      "nativeLocale": description["nativeLocale"]}
            screenshots.append(write_image(output, case_name, record, contents, dimensions=dimensions))
        if labels:
            raise ValueError("Observed labels have no matching XCTest screenshots")
    return screenshots


def bounded_label(label):
    return isinstance(label, str) and bool(label.strip()) and len(label.encode("utf-8")) <= 4096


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
    excluded = set(filter(None, getattr(args, "excluded_tests", "").split(",")))
    if excluded & selected or any(not re.fullmatch(r"test\w+", test) for test in excluded):
        raise ValueError("Excluded tests must be other XCTest cases of the phase")
    context = {"device": args.device, "iOS": args.runtime, "sdk": args.sdk,
               "appearance": args.appearance, "systemTextSize": args.text_size}
    registered = {identifier: (test, entry) for identifier, (test, entry) in checkpoints().items()
                  if checkpoint_applies(entry, context, args.language)}
    expected = {identifier for identifier, (case_name, _) in registered.items() if case_name in selected}
    output = args.output / args.phase
    output.mkdir(parents=True)
    records = []
    export_error = None
    try:
        if args.xcresult.is_dir():
            attempts = 2 if args.result == "passed" else 1
            for attempt in range(attempts):
                with tempfile.TemporaryDirectory(dir=args.xcresult.parent, prefix="owned-attachments-") as directory:
                    export_dir = Path(directory)
                    try:
                        subprocess.run(["xcrun", "xcresulttool", "export", "attachments", "--path", str(args.xcresult),
                                        "--output-path", str(export_dir)], check=True, timeout=120)
                    except subprocess.TimeoutExpired:
                        if attempt + 1 == attempts:
                            raise
                        print("XCTest attachment export timed out; retrying once in a fresh directory.", flush=True)
                        continue
                    if (export_dir / "manifest.json").is_file() and not getattr(args, "no_spindumps", False):
                        # A launch or idle timeout attaches a spindump; show why before the files are removed.
                        # A phase whose failed case passed its retry arrives here as passed and has one too.
                        try:
                            print_spindumps(export_dir, read_json(export_dir / "manifest.json"))
                        except Exception as error:  # Diagnostics never change the evidence result.
                            print(f"TAKUPOKE_SPINDUMP unavailable: {type(error).__name__}", flush=True)
                    if (export_dir / "manifest.json").is_file():
                        records = export_checkpoints(export_dir, output, selected, registered, args.text_size, args.language,
                                                     excluded=frozenset(excluded))
                    break
    except (OSError, ValueError, subprocess.SubprocessError) as error:
        export_error = error
    missing = sorted(expected - {record["id"] for record in records})
    if args.result == "failed":
        # Reuse the established verified XCTest/host diagnostic without
        # exporting its logs, arbitrary attachments or the result bundle.
        for path, unidentified in ((args.log, "xctest"), (args.fallback_log, "simulator-runner")):
            if not path.is_file() or not (capture := native_failure_screenshot(path)):
                continue
            data, owner = capture
            diagnostic_case = owner if owner in selected else unidentified
            records.append(write_image(output, diagnostic_case, {
                "screen": "simulator", "state": "test-failure", "id": "failure-diagnostic",
                "position": "current", "textSize": args.text_size, **language_settings(args.language),
            }, data))
            break
    manifest = {
        "schemaVersion": MANIFEST_SCHEMA, **language_settings(args.language), "commit": args.commit, "runID": args.run_id, "attempt": args.attempt,
        "phase": args.phase, "result": args.result, **context, "runtimeBuild": args.build,
        "tests": sorted(selected), "missing": missing,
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


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--xcresult", type=Path, required=True)
    parser.add_argument("--log", type=Path, required=True)
    parser.add_argument("--fallback-log", type=Path, required=True)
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
    parser.add_argument("--language", choices=LANGUAGE_PROFILES, required=True)
    parser.add_argument("--result", choices=("passed", "failed"), required=True)
    parser.add_argument("--excluded-tests", default="",
                        help="Comma-separated cases of this phase attested by their deferred retry instead")
    parser.add_argument("--no-spindumps", action="store_true",
                        help="The caller prints the spindumps of this bundle itself")
    parser.add_argument("tests", nargs="*")
    collect(parser.parse_args())


if __name__ == "__main__":
    main()
