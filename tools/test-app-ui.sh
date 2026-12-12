#!/usr/bin/env bash
set -euo pipefail
source tools/simulator-ci-trace.sh
scratch_dir="$(mktemp -d "${TMPDIR:-/tmp}/takupoke-app-tests.XXXXXX")"
simulator_id=""
runtime=""
hang_watch_pid=""
hang_stop_path=""
silent_watch_pid=""
silent_stop_path=""
# Phases that failed; later phases still run so every selected case has a result.
ui_failed_phases=""
last_phase_failed=0
host_failure_collected=0
evidence_dir="${TKPK_UI_EVIDENCE_DIR:-}"
if [[ "${TKPK_UI_EVIDENCE:-0}" == "1" ]]; then
    evidence_dir="$RUNNER_TEMP/takupoke-warning-evidence-owned"
fi
# A paired job (2026-12-12) runs its Japanese shard and then the English probe of the same
# tests with one build and device; each pass keeps its own evidence directory and logs.
pass_language="${TKPK_UI_LANGUAGE:-ja}"
pass_probe="${TKPK_UI_PROBE_CASE:-all}"
pass_dir="$scratch_dir/pass-$pass_language"
english_probe="${TKPK_UI_ENGLISH_PROBE:-}"
english_evidence_dir=""
case "$english_probe" in
    "") ;;
    localization-errors-A|localization-errors-B|localization-errors-W1|localization-errors-W2)
        if [[ "$pass_language" != ja || "$pass_probe" != all || "${TKPK_UI_RELAUNCH_PROBE:-0}" != 0 ||
              -z "${TKPK_UI_SHARD:-}" || "$english_probe" != "localization-errors-$TKPK_UI_SHARD" ]]; then
            printf '%s\n' 'An English pass follows only the Japanese run of the same shard' >&2
            rm -rf "$scratch_dir"
            exit 2
        fi
        if [[ -n "$evidence_dir" ]]; then english_evidence_dir="$RUNNER_TEMP/takupoke-warning-evidence-owned-en"; fi
        ;;
    *) printf '%s\n' 'Invalid English pass selection' >&2; rm -rf "$scratch_dir"; exit 2 ;;
esac
device_used=0
notifications_used=0
stage() { printf 'TAKUPOKE_RUNNER stage=%s\n' "$1" >&2; }
start_silent_watch() {
    silent_stop_path="$scratch_dir/silent-observer.stop"
    rm -f "$silent_stop_path"
    python3 -B tools/watch_silent_log.py --log "$1" --stop "$silent_stop_path" --label "$2" &
    silent_watch_pid=$!
}
stop_silent_watch() {
    if [[ -n "${silent_watch_pid:-}" ]]; then
        : > "$silent_stop_path"
        wait "$silent_watch_pid" || true
        silent_watch_pid=""
    fi
}
summarize_failure() {
    local status="$1" logs=() log
    for log in "$scratch_dir"/*.log "$scratch_dir"/pass-*/*.log; do
        # suite.log repeats the phase logs.
        if [[ -f "$log" && "$(basename "$log")" != suite.log ]]; then logs+=("$log"); fi
    done
    python3 -B tools/ci_failure_summary.py --label "App UI iOS ${ios_major:-?} ${TKPK_UI_PROBE_CASE:-shard ${shard:-?}}" \
        --exit-status "$status" ${logs[@]+"${logs[@]}"} || true
}
stop_hang_watch() {
    if [[ -n "$hang_watch_pid" ]]; then
        : > "$hang_stop_path"
        wait "$hang_watch_pid" || true
        hang_watch_pid=""
        hang_stop_path=""
    fi
}
shutdown_simulator() {
    local shutdown_status=0
    xcrun simctl shutdown "$simulator_id" || shutdown_status=$?
    if [[ "$shutdown_status" == "0" ]]; then return 0; fi
    # simctl returns 149 when an owned device has already shut down. Confirm
    # that exact target state; never rescue an unknown state or another error.
    if [[ "$shutdown_status" == "149" ]] &&
        python3 -B tools/notification_service_trace.py --confirm-shutdown "$simulator_id" "$runtime"; then
        return 0
    fi
    return "$shutdown_status"
}
collect_launch_trace() {
    python3 -B - "$simulator_id" <<'PY_TRACE'
from pathlib import Path
import re, subprocess, sys
sys.path.insert(0, "tools")
from manual_ui_diagnostics import input_trace_lines
try:
    result = subprocess.run(["xcrun", "simctl", "get_app_container", sys.argv[1], "jp.n624.takupoke.app-checks", "data"],
                            capture_output=True, text=True, timeout=10)
    if result.returncode == 0:
        owned = Path(result.stdout.strip()) / "tmp/takupoke-fictional-launch-owned.log"
        if not owned.is_symlink() and owned.is_file() and owned.stat().st_size <= 65536:
            pattern = re.compile(r"TAKUPOKE_LIFECYCLE pid=\d+ time=\d+(?:\.\d+)? stage=(?:init-enter|seed-enter|seed-complete|scene-construction|content-appeared|root-task-enter|application-ready|fixture-ready|fixture-ready-timeout|notification-settings-enter|notification-settings-complete|notification-settings-cancelled|notification-settings-not-requested|notification-on-binding|notification-off-binding|notification-native-request|notification-native-callback|notification-auth-request|notification-auth-callback|notification-auth-returned|notification-auth-error|notification-auth-granted|notification-auth-denied|browser-prewarm-requested|browser-controller-created|browser-load-success|browser-load-failure|browser-finish-received|retention-recovery-action|retention-dialog-on|retention-dialog-off|year-input-observer-installed|year-edit-began|year-edit-ended|year-edit-changed|year-keyboard-will-show|year-keyboard-did-show|year-keyboard-will-hide|year-keyboard-did-hide)")
            switch = re.compile(r"TAKUPOKE_AI_SWITCH pid=\d+ time=\d+(?:\.\d+)? phase=(?:before|after) requested=[01] stored=[01]")
            for line in owned.read_text(encoding="utf-8").splitlines():
                if pattern.fullmatch(line) or switch.fullmatch(line): print(line)
            for line in input_trace_lines(owned): print(line)
        else:
            print("TAKUPOKE_LIFECYCLE capture-missing-or-limited")
    else:
        print("TAKUPOKE_LIFECYCLE capture-unavailable")
except (OSError, ValueError, subprocess.TimeoutExpired):
    print("TAKUPOKE_LIFECYCLE capture-unavailable")
PY_TRACE
}
collect_host_failure() {
    if [[ "$host_failure_collected" == "0" ]]; then
        host_failure_collected=1
        python3 -B tools/notification_service_trace.py --boot-failure "$simulator_id" || true
    fi
}
collect_app_warning_evidence() {
    local bundle="$1" log="$2" fallback="$3" phase="$4" result="$5"
    shift 5
    python3 -B tools/ui_warning_evidence.py --xcresult "$bundle" --log "$log" --fallback-log "$fallback" \
        --language "$pass_language" --output "$evidence_dir" --phase "ios-$ios_major-$phase" \
        --commit "$GITHUB_SHA" --run-id "$GITHUB_RUN_ID" --attempt "$GITHUB_RUN_ATTEMPT" \
        --device "$device_name" --runtime "$runtime_version" --build "$runtime_build" --sdk "$evidence_sdk" \
        --appearance "$appearance" --text-size "${content_size:-$initial_text_size}" --result "$result" "$@"
}
cleanup() {
    local task_exit_status=$?
    stage cleanup-enter
    stop_silent_watch
    if [[ -n "${runtime_preparation_pid:-}" ]]; then
        # Interrupted during the parallel preparation: stop it (timed_command ends its group).
        kill -TERM "$runtime_preparation_pid" 2>/dev/null || true
        wait "$runtime_preparation_pid" 2>/dev/null || true
        cat "$scratch_dir/runtime-preparation.log" 2>/dev/null || true
    fi
    # First, while a cancelled job still has time: the observed failure in short form.
    # A subshell keeps any summary error (e.g. bash 3.2 set -u) from aborting simulator cleanup.
    if [[ "$task_exit_status" != "0" ]]; then (summarize_failure "$task_exit_status") || true; fi
    local prior_failure_capture="$simulator_ci_failure_screen_attempted"
    local fallback_log="$scratch_dir/runner-failure.log"
    capture_failed_simulator_screen "$task_exit_status" "$simulator_id" "$scratch_dir" > "$fallback_log"
    print_simulator_ci_output "$fallback_log"
    if [[ -n "$evidence_dir" && "$prior_failure_capture" == 0 && "$simulator_ci_failure_screen_attempted" == 1 &&
          -n "${runtime_version:-}" && -n "${evidence_sdk:-}" ]]; then
        collect_app_warning_evidence "$scratch_dir/RunnerFailureResults.xcresult" "$scratch_dir/runner-diagnostics.log" \
            "$fallback_log" runner-failure failed || true
    fi
    stop_hang_watch
    if [[ -n "$simulator_id" ]]; then
        if [[ "$task_exit_status" != "0" ]]; then
            # N231: guest diagnostics can time out; retain the owned host context first.
            collect_host_failure
            python3 -B tools/notification_service_trace.py --runtime "$simulator_id" "$runtime" || true
            python3 -B tools/notification_service_trace.py --accessibility "$simulator_id" || true
        fi
        if [[ "$task_exit_status" != "0" || "${TKPK_UI_PROBE_CASE:-all}" == "notifications" ]]; then
            python3 -B tools/notification_service_trace.py "$simulator_id" || true
        fi
        collect_launch_trace || true
        stop_simulator_ci_trace
        stage cleanup-shutdown-enter
        python3 -B tools/timed_command.py --timeout 60 --cleanup-grace 5 \
            "App simulator shutdown" xcrun simctl shutdown "$simulator_id" >/dev/null 2>&1 || true
        stage cleanup-delete-enter
        python3 -B tools/timed_command.py --timeout 60 --cleanup-grace 5 \
            "App simulator delete" xcrun simctl delete "$simulator_id" >/dev/null 2>&1 || true
    fi
    rm -rf "$scratch_dir"
    stage cleanup-complete
    return "$task_exit_status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
# 2026-12-12: on iOS 26 the runtime download and import (3-4 minutes) run while the app and
# tests are generated, resolved and built for the generic Simulator. The build needs no runtime;
# the device is created and booted only after the import has finished.
prebuilt=0
if [[ "${TKPK_IOS26_RUNTIME_IN_PARALLEL:-0}" == 1 && "${TKPK_TEST_IOS:-}" == 26 ]]; then
    stage parallel-runtime-enter
    python3 -B tools/timed_command.py --timeout 900 --cleanup-grace 30 "Prepare exact iOS 26.5 in parallel" \
        python3 -B tools/prepare-ios26-runtime.py --hold-export > "$scratch_dir/runtime-preparation.log" 2>&1 &
    runtime_preparation_pid=$!
    ios_major=26
    project_dir="$scratch_dir/ios-26"
    mkdir -p "$project_dir"
    small_se=0
    if [[ "${TKPK_UI_TEST_DEVICE:-iPhone 16}" == "iPhone SE (3rd generation)" ]]; then small_se=1; fi
    prebuild_status=0
    {
        TKPK_VOICEOVER_AUTOMATION=0 TKPK_UI_SMALL_SE="$small_se" \
            python3 -B tools/timed_command.py "App test project iOS 26" \
            python3 -B tools/app_test_project.py "$project_dir" &&
        bash tools/resolve-xcode-packages.sh "$project_dir/AppChecks.xcodeproj" AppChecks "$scratch_dir" &&
        python3 -B tools/timed_command.py "App UI build iOS 26" \
            xcodebuild -project "$project_dir/AppChecks.xcodeproj" -scheme AppChecks \
            -destination "generic/platform=iOS Simulator" -derivedDataPath "$scratch_dir/DerivedData" \
            -clonedSourcePackagesDirPath "$scratch_dir/SourcePackages" -packageCachePath "$scratch_dir/PackageCache" \
            -disablePackageRepositoryCache -onlyUsePackageVersionsFromResolvedFile -disableAutomaticPackageResolution \
            CODE_SIGNING_ALLOWED=NO ARCHS=arm64 ONLY_ACTIVE_ARCH=NO build-for-testing
    } || prebuild_status=$?
    runtime_status=0
    wait "$runtime_preparation_pid" || runtime_status=$?
    runtime_preparation_pid=""
    cat "$scratch_dir/runtime-preparation.log"
    if [[ "$prebuild_status" != 0 || "$runtime_status" != 0 ]]; then
        printf 'TAKUPOKE_PARALLEL_PREPARATION build=%s runtime=%s\n' "$prebuild_status" "$runtime_status" >&2
        exit 1
    fi
    prebuilt=1
    prebuilt_small_se="$small_se"
    stage parallel-runtime-complete
fi
stage runtime-list-enter
xcrun simctl list -j > "$scratch_dir/simulators.json"
stage runtime-list-complete
if [[ "${TKPK_UI_PROBE_CASE:-all}" == "event-cache-input" ]]; then
    python3 -B - <<'PY_KEYBOARD'
import json, subprocess
for domain in ("com.apple.iphonesimulator", "com.apple.DeviceHub"):
    try:
        result = subprocess.run(["defaults", "read", domain, "ConnectHardwareKeyboard"],
                                capture_output=True, text=True, timeout=5)
        value = result.stdout.strip()
        state = value if result.returncode == 0 and value in ("0", "1") else "unavailable"
    except (OSError, subprocess.TimeoutExpired):
        state = "unavailable"
    print("TAKUPOKE_HOST_KEYBOARD " + json.dumps({"domain": domain, "connected": state}), flush=True)
PY_KEYBOARD
fi
shard="${TKPK_UI_SHARD:-all}"
selection_args=(--shard "$shard")
case "${TKPK_UI_RELAUNCH_PROBE:-0}" in
    0) ;;
    1) selection_args+=(--relaunch-probe) ;;
    *) exit 2 ;;
esac
if [[ "${TKPK_UI_PROBE_CASE:-all}" != "all" ]]; then
    selection_args+=(--probe-case "$TKPK_UI_PROBE_CASE")
fi
device_name="${TKPK_UI_TEST_DEVICE:-iPhone 16}"
appearance="${TKPK_UI_TEST_APPEARANCE:-light}"
initial_text_size="${TKPK_UI_TEST_TEXT_SIZE:-large}"
if [[ -n "$evidence_dir" ]]; then
    [[ "$(git rev-parse HEAD)" == "$GITHUB_SHA" ]]
    evidence_sdk="$(xcrun --sdk iphonesimulator --show-sdk-version)"
fi
python3 - "$scratch_dir/simulators.json" "${TKPK_TEST_IOS:-}" "$device_name" > "$scratch_dir/destinations" <<'PY'
import json, os, sys
def supporting(candidates, device):
    # A version can be installed more than once (e.g. a device-specific iOS 27.2 build).
    # Prefer the runtime that lists this device type; report what each candidate supports.
    for r in candidates:
        names = sorted(d.get('name', '?') for d in r.get('supportedDeviceTypes', []) if d.get('productFamily') == 'iPhone')
        listed = any(d.get('identifier') == device['identifier'] for d in r.get('supportedDeviceTypes', []))
        print('TAKUPOKE_RUNTIME_CANDIDATE ' + json.dumps({'identifier': r['identifier'], 'version': r['version'],
              'build': r.get('buildversion'), 'device': device['name'], 'supportsDevice': listed,
              'iPhones': names}), file=sys.stderr)
    known = [r for r in candidates if 'supportedDeviceTypes' in r]
    usable = [r for r in known if any(d.get('identifier') == device['identifier'] for d in r['supportedDeviceTypes'])]
    if known and not usable:
        raise SystemExit(f"No installed iOS {candidates[0]['version']} runtime supports {device['name']}")
    return usable or candidates
s = json.load(open(sys.argv[1]))
runtimes = [r for r in s['runtimes'] if r.get('isAvailable') and r['identifier'].startswith('com.apple.CoreSimulator.SimRuntime.iOS-') and int(r['version'].split('.')[0]) in (26,27)]
if not runtimes: raise SystemExit('No supported iOS simulator runtime installed')
for major in ([int(sys.argv[2])] if sys.argv[2] else (27,26)):
    candidates=[r for r in runtimes if int(r['version'].split('.')[0])==major and (major != 27 or r['version'] == os.environ.get('TKPK_IOS27_RUNTIME', '27.0'))]
    if not candidates:
        if sys.argv[2]: raise SystemExit(f'Required iOS {major} runtime not installed')
        print(f'iOS {major} runtime not installed', file=sys.stderr)
        continue
    devices=[d for d in s['devicetypes'] if d['name']==sys.argv[3]]
    if len(devices) != 1: raise SystemExit('Required Simulator device type is not installed')
    runtime=max(supporting(candidates, devices[0]),key=lambda r:tuple(map(int,r['version'].split('.'))))
    print(devices[0]['identifier'], runtime['identifier'], runtime['version'], runtime['buildversion'])
PY
while read -r device_type runtime runtime_version runtime_build; do
    ios_major="${runtime##*.iOS-}"
    ios_major="${ios_major%%-*}"
    project_dir="$scratch_dir/ios-$ios_major"
    mkdir -p "$project_dir"
    voiceover="0"
    if [[ "$ios_major" == "27" ]]; then voiceover="1"; fi
    small_se=0
    if [[ "$device_type" == com.apple.CoreSimulator.SimDeviceType.iPhone-SE-3rd-generation ]]; then small_se=1; fi
    if [[ "$prebuilt" == 1 && ( "$ios_major" != 26 || "$small_se" != "$prebuilt_small_se" ) ]]; then
        printf '%s\n' 'The parallel build differs from the selected iOS 26 device' >&2
        exit 1
    fi
    if [[ "$prebuilt" != 1 ]]; then
        TKPK_VOICEOVER_AUTOMATION="$voiceover" TKPK_UI_SMALL_SE="$small_se" \
            python3 -B tools/timed_command.py "App test project iOS $ios_major" \
            python3 -B tools/app_test_project.py "$project_dir"
        bash tools/resolve-xcode-packages.sh "$project_dir/AppChecks.xcodeproj" AppChecks "$scratch_dir"
    fi
    create_simulator() {
        stage simulator-create-enter
        simulator_id="$(xcrun simctl create 'Takupoke App Checks' "$device_type" "$runtime")"
        stage simulator-create-complete
        if [[ "$small_se" == 1 ]]; then
            # The build's small-screen branch is tied to this actual owned Simulator and its runtime.
            xcrun simctl list devices -j | python3 -c '
import json, sys
identifier, expected_runtime, device_type = sys.argv[1:]
matches = [(runtime, device) for runtime, devices in json.load(sys.stdin)["devices"].items()
           for device in devices if device.get("udid") == identifier]
if (len(matches) != 1 or matches[0][0] != expected_runtime
        or matches[0][1].get("deviceTypeIdentifier") != device_type or matches[0][1].get("isAvailable") is not True):
    raise SystemExit("The owned Simulator does not match the selected iPhone SE profile")
print("Verified the owned iPhone SE Simulator device type and runtime.")' "$simulator_id" "$runtime" "$device_type"
        fi
        xcode_args=(-project "$project_dir/AppChecks.xcodeproj" -scheme AppChecks
            -destination "platform=iOS Simulator,id=$simulator_id"
            -derivedDataPath "$scratch_dir/DerivedData"
            -clonedSourcePackagesDirPath "$scratch_dir/SourcePackages" -packageCachePath "$scratch_dir/PackageCache"
            -disablePackageRepositoryCache -onlyUsePackageVersionsFromResolvedFile -disableAutomaticPackageResolution
            -parallel-testing-enabled NO -maximum-concurrent-test-simulator-destinations 1
            -collect-test-diagnostics never CODE_SIGNING_ALLOWED=NO ONLY_ACTIVE_ARCH=YES)
    }
    boot_simulator() {
        # Finish compilation before booting the owned Simulator. Its first startup
        # must not compete with our Swift compilation; all runs reuse this build.
        case "${TKPK_UI_PROBE_CASE:-all}" in
            localization-settings|localization-notification-language-change)
                stage simulator-preferred-languages-enter
                xcrun simctl list devices -j > "$scratch_dir/preferred-language-devices.json"
                python3 -B - "$simulator_id" "$runtime" "$scratch_dir/preferred-language-devices.json" <<'PY_LANGUAGES'
import json
import plistlib
from pathlib import Path
import sys
from uuid import UUID

# Prepare the owned device before SpringBoard starts. Changing the entire
# device's language in Settings mid-test can disconnect XCTest on iOS 27.
identifier, runtime, inventory = sys.argv[1:]
if str(UUID(identifier)).upper() != identifier.upper():
    raise SystemExit("Invalid owned Simulator UUID")
devices = json.loads(Path(inventory).read_text())["devices"].get(runtime, [])
matches = [device for device in devices if device.get("udid") == identifier]
if len(matches) != 1 or matches[0].get("state") != "Shutdown" or matches[0].get("isAvailable") is not True:
    raise SystemExit("Expected the owned Simulator to be shut down")
default_data = Path.home().resolve() / "Library/Developer/CoreSimulator/Devices" / identifier / "data"
device_data = Path(matches[0].get("dataPath", default_data))
if device_data.name != "data" or device_data.parent.name.upper() != identifier.upper():
    raise SystemExit("Unexpected owned Simulator data directory")
if not device_data.is_dir() or device_data.resolve() != device_data:
    raise SystemExit("Missing owned Simulator data directory")
preferences = device_data / "Library/Preferences"
if preferences.resolve() != preferences:
    raise SystemExit("Invalid owned Simulator preferences directory")
preferences.mkdir(parents=True, exist_ok=True)
path = preferences / ".GlobalPreferences.plist"
if path.is_symlink():
    raise SystemExit("Invalid owned Simulator preferences file")
values = plistlib.loads(path.read_bytes()) if path.exists() else {}
values.update(AppleLanguages=["en-US", "ja"], AppleLocale="en_US")
path.write_bytes(plistlib.dumps(values, fmt=plistlib.FMT_BINARY))
PY_LANGUAGES
                stage simulator-preferred-languages-complete
                ;;
        esac
        stage simulator-boot-enter
        bash tools/boot-simulator-ui.sh "$simulator_id" "$runtime" "App simulator boot"
        start_simulator_ci_trace "$simulator_id"
        stage simulator-content-size-enter
        content_size="$initial_text_size"
        xcrun simctl ui "$simulator_id" content_size "$content_size"
        if [[ -n "$evidence_dir" ]]; then
            xcrun simctl ui "$simulator_id" appearance "$appearance"
            [[ "$(xcrun simctl ui "$simulator_id" appearance)" == "$appearance" ]]
        fi
        stage simulator-ready
    }
    create_simulator
    if [[ "$prebuilt" != 1 ]]; then
        python3 -B tools/timed_command.py "App UI build iOS $ios_major" \
            xcodebuild "${xcode_args[@]}" build-for-testing
    fi
    if [[ "${TKPK_CHECK_LOCALIZATION:-0}" == 1 ]]; then
        python3 -B tools/check_localization.py --app "$scratch_dir/DerivedData/Build/Products/Debug-iphonesimulator/Takupoke.app"
    fi
    boot_simulator
    if [[ "${TKPK_UI_WARM_LAUNCH:-0}" == "1" ]]; then
        # Opt-in diagnosis (2026-12-10): the first XCTest launch after boot sometimes waited
        # 1-3 minutes for the app process. Measure one plain launch before the tests; the
        # app requests no permission at launch, and each test still starts from --reset-fixture.
        stage warm-launch-enter
        warm_app="$scratch_dir/DerivedData/Build/Products/Debug-iphonesimulator/Takupoke.app"
        python3 -B tools/timed_command.py --timeout 180 --cleanup-grace 5 "Warm app install" \
            xcrun simctl install "$simulator_id" "$warm_app" || true
        python3 -B tools/timed_command.py --timeout 300 --cleanup-grace 5 "Warm app launch" \
            xcrun simctl launch "$simulator_id" jp.n624.takupoke.app-checks || true
        python3 -B tools/timed_command.py --timeout 60 --cleanup-grace 5 "Warm app terminate" \
            xcrun simctl terminate "$simulator_id" jp.n624.takupoke.app-checks || true
        stage warm-launch-complete
    fi
    capture_week_badges() {
        local container
        container="$(xcrun simctl get_app_container "$simulator_id" jp.n624.takupoke.app-checks data)" || return 1
        python3 -B - "$container/tmp" "$1" "$2" <<'PY_BADGES'
import base64
import hashlib
import json
from pathlib import Path
import sys

root, log = map(Path, sys.argv[1:3])
marker = "TAKUPOKE_WEEK_MOTION "
reports = [line.split(marker, 1)[1] for line in log.read_text(errors="replace").splitlines() if marker in line]
records = json.loads(reports[-1]) if reports else []
if sys.argv[3] == "0" and len(records) != 2:
    raise SystemExit("Expected badge captures for both physical week pulls")
for index, record in enumerate(records):
    badge = record["badge"]
    if "pngSHA256" not in badge and sys.argv[3] != "0":
        continue  # An earlier assertion may have ended the physical pull.
    name = f"week-badge-{index}"
    path = root / f"takupoke-{name}.png"
    data = path.read_bytes()
    digest = hashlib.sha256(data).hexdigest()
    if len(data) != badge["pngBytes"] or digest != badge["pngSHA256"]:
        raise SystemExit("The owned badge image does not match the UI measurement")
    print(f"TAKUPOKE_UI_IMAGE BEGIN {name} {digest} {len(data)}")
    encoded = base64.b64encode(data).decode("ascii")
    chunks = [encoded[i:i+6000] for i in range(0, len(encoded), 6000)]
    for number, chunk in enumerate(chunks):
        print(f"TAKUPOKE_UI_IMAGE DATA {name} {number} {chunk}")
    print(f"TAKUPOKE_UI_IMAGE END {name} {len(chunks)}")
    path.unlink()
PY_BADGES
    }
    verify_ui_phase() {
        local log_path="$1"
        shift
        TKPK_PASS_LANGUAGE="$pass_language" python3 - "$log_path" "$simulator_id" "$runtime" "$ios_major" "$@" <<'PY_OWNED_UI'
from pathlib import Path
import sys
sys.path.insert(0, 'tools')
import os
from ui_test_manifest import validate_execution_identities, validate_results, validate_runner_languages
prefix = '-only-testing:PickerTapChecks/ApplicationChecks/'
arguments = sys.argv[5:]
if any(not (arg.startswith(prefix) or arg == 'test-without-building') for arg in arguments):
    raise SystemExit('Unexpected owned UI selection')
expected = [arg[len(prefix):] for arg in arguments if arg.startswith(prefix)]
if not expected: raise SystemExit('Owned UI selection is empty')
log = Path(sys.argv[1]).read_text(encoding='utf-8', errors='replace')
validate_results(log, expected, int(sys.argv[4]))
validate_execution_identities(log, expected, sys.argv[2], sys.argv[3], 'ApplicationChecks')
validate_runner_languages(log, expected, os.environ['TKPK_PASS_LANGUAGE'])
print('Verified native identity for every selected application UI case.')
PY_OWNED_UI
    }
    check_ui() {
        local log_path="$1"
        local evidence_phase="$2"
        shift 2
        : > "$log_path"
        if [[ "${TKPK_UI_HANG_DIAGNOSTICS:-0}" == "1" ]]; then
            hang_stop_path="$scratch_dir/hang-observer.stop"
            rm -f "$hang_stop_path"
            python3 -B tools/watch_app_hang.py --log "$log_path" --stop "$hang_stop_path" --simulator "$simulator_id" &
            hang_watch_pid=$!
        fi
        local phase_status=0
        device_used=1
        local result_bundle="$pass_dir/$evidence_phase.xcresult"
        local fallback_log="$pass_dir/$evidence_phase-failure.log"
        local phase_args=("$@")
        if [[ -n "$evidence_dir" ]]; then phase_args=(-resultBundlePath "$result_bundle" "$@"); fi
        start_silent_watch "$log_path" "App UI $runtime $evidence_phase"
        TEST_RUNNER_TKPK_UI_LANGUAGE="$pass_language" \
            python3 -B tools/timed_command.py "App UI $runtime shard $shard" xcodebuild "${xcode_args[@]}" "${phase_args[@]}" 2>&1 \
            | tee "$log_path" | print_simulator_ci_output || phase_status=$?
        stop_silent_watch
        if [[ "$phase_status" == "0" ]] && ! verify_ui_phase "$log_path" "$@"; then
            phase_status=1
        fi
        capture_failed_simulator_screen "$phase_status" "$simulator_id" "$scratch_dir" "$log_path" > "$fallback_log"
        print_simulator_ci_output "$fallback_log"
        stop_hang_watch
        if [[ -n "$evidence_dir" ]]; then
            local outcome=passed
            if [[ "$phase_status" != 0 ]]; then outcome=failed; fi
            local tests=()
            local prefix="-only-testing:PickerTapChecks/ApplicationChecks/"
            local selector
            for selector in "$@"; do
                if [[ "$selector" == "$prefix"* ]]; then tests+=("${selector#"$prefix"}"); fi
            done
            if ! collect_app_warning_evidence "$result_bundle" "$log_path" "$fallback_log" "$evidence_phase" \
                                                    "$outcome" "${tests[@]}"; then
                phase_status=1
            fi
        fi
        if [[ "${TKPK_UI_PROBE_CASE:-}" == "week-appearance" || "${TKPK_UI_PROBE_CASE:-}" == "week-motion" ||
              "${TKPK_UI_PROBE_CASE:-}" == "week-navigation-and-yellow" ]] &&
            ! capture_week_badges "$log_path" "$phase_status"; then
            if [[ "$phase_status" == "0" ]]; then phase_status=1; fi
        fi
        last_phase_failed=0
        if [[ "$phase_status" != "0" ]]; then
            collect_host_failure
            # Only the synthetic app runs on this isolated simulator.
            # 48018339785: this read once stayed silent for 20 minutes on iOS 27.2; bound it.
            python3 -B tools/timed_command.py --timeout 60 --cleanup-grace 5 "Fixture initialization log" \
                xcrun simctl spawn "$simulator_id" log show --last 10m --style compact \
                --predicate 'process == "Takupoke" AND eventMessage CONTAINS "Synthetic fixture initialization"' || true
            # Record the failure and continue with the remaining phases; the runner still exits 1.
            last_phase_failed=1
            ui_failed_phases="${ui_failed_phases:+$ui_failed_phases }${english_probe:+$pass_language:}$evidence_phase"
            printf 'TAKUPOKE_UI_PHASE_FAILED phase=%s\n' "$evidence_phase"
        fi

    }
    recreate_simulator() {
        collect_launch_trace
        stop_simulator_ci_trace
        shutdown_simulator
        xcrun simctl delete "$simulator_id"
        simulator_id=""
        create_simulator
        boot_simulator
        device_used=0
        notifications_used=0
    }
    # Reuse the build and owned device. Start the motion measurement before
    # recovery/OCR, with the same gestures and case data. Keep separate input
    # Runner sessions and notification automation last. Never retry a phase.
    run_pass() {
        local pass_args=("$@")
        mkdir -p "$pass_dir"
        printf 'TAKUPOKE_UI_LANGUAGE_PASS BEGIN %s\n' "$pass_language"
        : > "$pass_dir/suite.log"
        python3 -B tools/ui_test_manifest.py "${pass_args[@]}" --mode phases > "$pass_dir/phases"
        while IFS= read -r phase; do
            python3 -B tools/ui_test_manifest.py "${pass_args[@]}" --phase "$phase" \
                --mode selectors > "$pass_dir/selectors"
            selected_checks=()
            while IFS= read -r selector; do selected_checks+=("$selector"); done < "$pass_dir/selectors"
            if [[ "${#selected_checks[@]}" == "0" ]]; then continue; fi
            if [[ "$device_used" == 1 ]] &&
               [[ ( "$ios_major" == "26" && "$phase" == "notifications" ) ||
                  ( "$phase" == "notifications" && "$notifications_used" == 1 ) ||
                  ( "$pass_probe" == "localization-screens-and-voiceover" && "$phase" == "voiceover" ) ]]; then
                # The next Runner has lost its host after a successful UI batch, and a
                # notification phase needs a device that has never answered the permission
                # prompt. Give the untouched phase a clean device without rerunning tests.
                recreate_simulator
            fi
            stage "test-phase-$phase-enter"
            printf 'TAKUPOKE_UI_SELECTED phase=%s %s\n' "$phase" "${selected_checks[*]}"
            check_ui "$pass_dir/$phase.log" "$phase" "${selected_checks[@]}" test-without-building
            if [[ "$phase" == notifications ]]; then notifications_used=1; fi
            if [[ "$last_phase_failed" == "0" ]]; then
                python3 -B tools/ui_test_manifest.py "${pass_args[@]}" --phase "$phase" \
                    --mode verify --ios "$ios_major" --log "$pass_dir/$phase.log"
            fi
            cat "$pass_dir/$phase.log" >> "$pass_dir/suite.log"
            stage "test-phase-$phase-complete"
        done < "$pass_dir/phases"
        if [[ -z "$ui_failed_phases" ]]; then
            python3 -B tools/ui_test_manifest.py "${pass_args[@]}" --mode verify --ios "$ios_major" --log "$pass_dir/suite.log"
        fi
        # Exercise the actual Simulator OS setting as well as live SwiftUI changes.
        if [[ "$(python3 -B tools/ui_test_manifest.py "${pass_args[@]}" --mode system-size)" == "1" ]]; then
            for content_size in extra-small extra-extra-extra-large accessibility-extra-extra-extra-large; do
                stage "text-size-$content_size-enter"
                xcrun simctl ui "$simulator_id" content_size "$content_size"
                app_container="$(xcrun simctl get_app_container "$simulator_id" jp.n624.takupoke.app-checks data)"
                mkdir -p "$app_container/Documents"
                printf '%s' "$content_size" > "$app_container/Documents/expected-text-size.txt"
                printf 'TAKUPOKE_UI_SELECTED phase=%s %s\n' "text-size-$content_size" \
                    -only-testing:PickerTapChecks/ApplicationChecks/testTimetableUsesSystemTextSize
                check_ui "$pass_dir/os-size.log" "text-size-$content_size" -only-testing:PickerTapChecks/ApplicationChecks/testTimetableUsesSystemTextSize test-without-building
                if [[ "$last_phase_failed" == "0" ]]; then
                    python3 -B tools/ui_test_manifest.py --shard "$shard" --mode verify --ios "$ios_major" --log "$pass_dir/os-size.log" --system-size-only
                fi
                stage "text-size-$content_size-complete"
            done
            if [[ -n "$english_probe" && "$pass_language" == ja ]]; then
                # The English pass starts from the job's own text size.
                content_size="$initial_text_size"
                xcrun simctl ui "$simulator_id" content_size "$content_size"
            fi
        fi
        printf 'TAKUPOKE_UI_LANGUAGE_PASS END %s\n' "$pass_language"
    }
    run_pass "${selection_args[@]}"
    if [[ -n "$english_probe" ]]; then
        # Same build, same device; failures of the Japanese pass still leave a complete English result.
        pass_language=en
        pass_probe="$english_probe"
        pass_dir="$scratch_dir/pass-en"
        evidence_dir="$english_evidence_dir"
        run_pass --relaunch-probe --probe-case "$english_probe"
    fi
    if [[ "$pass_probe" == "notifications" ]]; then
        python3 -B tools/notification_service_trace.py "$simulator_id" || true
    fi
    if [[ -n "$ui_failed_phases" ]]; then
        # Every phase has run once. Fail while the owned device still exists, so the
        # cleanup collects the host, runtime and accessibility diagnostics before deleting it.
        printf 'TAKUPOKE_UI_FAILED_PHASES %s\n' "$ui_failed_phases"
        exit 1
    fi
    collect_launch_trace
    stop_simulator_ci_trace
    stage simulator-shutdown-enter
    shutdown_simulator
    stage simulator-delete-enter
    xcrun simctl delete "$simulator_id"
    stage simulator-delete-complete
    simulator_id=""
done < "$scratch_dir/destinations"
