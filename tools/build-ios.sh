#!/usr/bin/env bash
set -euo pipefail

# Only our scratch directory is removed. The caller owns the final output directory.
: "${TKPK_VERSION:?Set TKPK_VERSION}"
: "${TKPK_BUILD:?Set TKPK_BUILD}"
: "${TKPK_COMMIT:?Set TKPK_COMMIT}"
output_dir="${1:?Pass an output directory}"
scratch_dir="$(mktemp -d "${TMPDIR:-/tmp}/takupoke-build.XXXXXX")"
trap 'rm -rf "$scratch_dir"' EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
mkdir -p "$output_dir" "$scratch_dir/Payload"
output_dir="$(cd "$output_dir" && pwd)"

xcodebuild -version
python3 -B tools/parallel_build.py "$scratch_dir"

app_path="$scratch_dir/DerivedData/Build/Products/Release-iphoneos/Takupoke.app"
test -f "$app_path/Info.plist"
test -x "$app_path/Takupoke"
python3 -B tools/check_localization.py --app "$app_path"
python3 - "$app_path" <<'PYICON'
import plistlib
import sys
from pathlib import Path
app = Path(sys.argv[1])
with (app / "Info.plist").open("rb") as file:
    info = plistlib.load(file)
assert info["MinimumOSVersion"] == "26.0"
# #252: iPhone (including iPhone Duo) and iPad support every orientation; iPad opens multiple windows.
orientations = ["UIInterfaceOrientationPortrait", "UIInterfaceOrientationPortraitUpsideDown", "UIInterfaceOrientationLandscapeLeft", "UIInterfaceOrientationLandscapeRight"]
assert info["UISupportedInterfaceOrientations"] == orientations
assert info["UISupportedInterfaceOrientations~ipad"] == orientations
assert info["UIDeviceFamily"] == [1, 2]
assert info["UIApplicationSceneManifest"]["UIApplicationSupportsMultipleScenes"] is True
assert info["CFBundleIcons"]["CFBundlePrimaryIcon"]["CFBundleIconName"] == "AppIcon"
assert (app / "Assets.car").is_file()
print("Verified compiled device families, orientations, multiple windows and app icon resources.")
PYICON
# The build has no signing profile; AltStore signs it on the device.
if [[ -e "$app_path/embedded.mobileprovision" ]]; then
    echo 'Unexpected signing profile in unsigned app.' >&2
    exit 1
fi
# #250 prototype: the app and its widget extension share an App Group. AltStore registers the group
# from the entitlements it reads from each executable, so sign both ad hoc with exactly the
# entitlements files (the extension first, inside the app). tools/release.py checks the result.
# Nested code is signed from the inside out: the bundled frameworks (llama.framework, unsigned
# because the build disables signing) first, or the strict verification of the app rejects them.
widget_path="$app_path/PlugIns/TakupokeWidget.appex"
test -f "$widget_path/Info.plist"
test -x "$widget_path/TakupokeWidget"
shopt -s nullglob
for framework in "$app_path"/Frameworks/*.framework; do
    /usr/bin/codesign --force --sign - --timestamp=none "$framework"
    /usr/bin/codesign --verify --strict "$framework"
done
shopt -u nullglob
/usr/bin/codesign --force --sign - --timestamp=none \
    --entitlements TakupokeWidget/TakupokeWidget.entitlements "$widget_path"
/usr/bin/codesign --force --sign - --timestamp=none \
    --entitlements Takupoke/Takupoke.entitlements "$app_path"
/usr/bin/codesign --verify --strict "$widget_path"
/usr/bin/codesign --verify --strict "$app_path"
/usr/bin/ditto "$app_path" "$scratch_dir/Payload/Takupoke.app"
/usr/bin/ditto -c -k --keepParent "$scratch_dir/Payload" "$output_dir/takupoke.ipa"
python3 -B tools/release.py generate \
    --ipa "$output_dir/takupoke.ipa" \
    --output "$output_dir" \
    --version "$TKPK_VERSION" \
    --build "$TKPK_BUILD" \
    --commit "$TKPK_COMMIT"
