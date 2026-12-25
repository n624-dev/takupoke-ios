#!/usr/bin/env bash
# Draw every widget in every size with fictional data in a small Simulator app, and measure its time and memory.
# Usage: test-widget.sh <output folder>
set -euo pipefail
[[ $# == 1 ]] || exit 2
mkdir -p "$1"
output="$(cd "$1" && pwd)"
scratch_dir="$(mktemp -d "${TMPDIR:-/tmp}/takupoke-widget-check.XXXXXX")"
simulator_id=""
cleanup() {
    local task_exit_status=$?
    if [[ -n "$simulator_id" ]]; then
        xcrun simctl shutdown "$simulator_id" >/dev/null 2>&1 || true
        xcrun simctl delete "$simulator_id" >/dev/null 2>&1 || true
    fi
    rm -rf "$scratch_dir"
    return "$task_exit_status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

app="$scratch_dir/WidgetRenderCheck.app"
identifier=jp.n624.takupoke.widget-checks
mkdir -p "$app"
sources=(TakupokeWidget/NextLessonWidget.swift Takupoke/NextLessonWidgetText.swift Takupoke/WidgetSnapshot.swift
    Takupoke/PersonalEvents.swift Takupoke/SchoolDate.swift)
compiled=(tests/widget/WidgetRenderCheck.swift)
for path in "${sources[@]}"; do
    copy="$scratch_dir/$(basename "$path")"
    cp "$path" "$copy"
    compiled+=("$copy")
done
# The app has its own entry point, and only WidgetKit can set the widget's size.
python3 - "$scratch_dir/NextLessonWidget.swift" <<'PY'
import sys
from pathlib import Path
path = Path(sys.argv[1])
text = path.read_text(encoding="utf-8")
if text.count("\n@main\n") != 1 or "@Environment(\\.widgetFamily)" not in text:
    raise SystemExit("The widget source has an unexpected form")
path.write_text(text.replace("\n@main\n", "\n").replace("\\.widgetFamily", "\\.renderFamily"), encoding="utf-8")
PY
python3 -B tools/timed_command.py "Widget check build" xcrun -sdk iphonesimulator swiftc -swift-version 5 -O -whole-module-optimization \
    -parse-as-library -target arm64-apple-ios26.0-simulator -module-name WidgetRenderCheck \
    "${compiled[@]}" -o "$app/WidgetRenderCheck"
xcrun xcstringstool compile Takupoke/Localizable.xcstrings --output-directory "$app"
python3 - "$app/Info.plist" "$identifier" <<'PY'
import plistlib, sys
info = {"CFBundleIdentifier": sys.argv[2], "CFBundleExecutable": "WidgetRenderCheck", "CFBundleName": "WidgetRenderCheck",
        "CFBundlePackageType": "APPL", "CFBundleVersion": "1", "CFBundleShortVersionString": "1.0",
        "CFBundleDevelopmentRegion": "ja", "CFBundleLocalizations": ["ja", "en"], "MinimumOSVersion": "26.0",
        "CFBundleSupportedPlatforms": ["iPhoneSimulator"], "LSRequiresIPhoneOS": True, "UILaunchScreen": {}, "UIDeviceFamily": [1]}
with open(sys.argv[1], "wb") as file:
    plistlib.dump(info, file)
PY
codesign --force --sign - "$app"

xcrun simctl list -j > "$scratch_dir/simulators.json"
read -r device_type runtime < <(python3 - "$scratch_dir/simulators.json" <<'PY'
import json, sys
s = json.load(open(sys.argv[1]))
device = next(d for d in s["devicetypes"] if d["name"] == "iPhone 16")
# iOS 27.2 is listed twice, once for the iPhone Duo only; the version alone does not tell them apart.
runtimes = [r for r in s["runtimes"] if r.get("isAvailable") and r["identifier"].startswith("com.apple.CoreSimulator.SimRuntime.iOS-")
            and r["version"].split(".")[0] in ("26", "27")
            and any(d["identifier"] == device["identifier"] for d in r.get("supportedDeviceTypes", []))]
if not runtimes:
    raise SystemExit("No iOS 26 or 27 Simulator runtime for the iPhone 16")
runtime = max(runtimes, key=lambda r: tuple(map(int, r["version"].split("."))))
print(device["identifier"], runtime["identifier"])
PY
)
simulator_id="$(xcrun simctl create "Takupoke Widget Checks" "$device_type" "$runtime")"
bash tools/boot-simulator-ui.sh "$simulator_id" "$runtime" "Widget simulator boot"
xcrun simctl install "$simulator_id" "$app"
status=0
for language in ja en; do
    log="$scratch_dir/$language.log"
    # The app ends itself; simctl does not pass on its exit status, so the lines are checked below.
    python3 -B tools/timed_command.py --timeout 600 "Widget drawing $language" \
        xcrun simctl launch --console-pty --terminate-running-process "$simulator_id" "$identifier" \
        -AppleLanguages "($language)" -AppleLocale "${language}_JP" 2>&1 | tee "$log" || status=1
    data="$(xcrun simctl get_app_container "$simulator_id" "$identifier" data)"
    mkdir -p "$output/$language"
    cp "$data"/Documents/widgets/*.png "$output/$language/" || status=1
    rm -rf "$data/Documents/widgets"
    # 26 sizes of the six widgets, 5 of the two widgets that also show personal events,
    # and 3 of the one that then also gives every teacher a line.
    drawn="$(grep -c '^TAKUPOKE_WIDGET_RENDER ok ' "$log" || true)"
    if [[ "$drawn" != 34 ]] || ! grep -q '^TAKUPOKE_WIDGET_COMPLETE passed=true' "$log"; then
        printf 'Widget drawing %s: %s of 34 sizes were drawn within the limits, or an image is missing\n' "$language" "$drawn" >&2
        status=1
    fi
done
exit "$status"
