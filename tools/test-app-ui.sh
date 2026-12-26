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
# Deferred retry of failed cases at the end of the job (tools/ui_retry.py, 2026-12-15).
ui_retry_mode=0
simulator_ready_epoch=0
last_phase_failed=0
host_failure_collected=0
evidence_dir="${TKPK_UI_EVIDENCE_DIR:-}"
if [[ "${TKPK_UI_EVIDENCE:-0}" == "1" ]]; then
    evidence_dir="$RUNNER_TEMP/takupoke-warning-evidence-owned"
fi
evidence_root="$evidence_dir"
# 2026-12-20 (CI stage 2): TKPK_UI_PARTS="artifact=probe ..." runs several probes in order on one
# build and simulator (tools/localization_test_matrix.py BUNDLES). Each part writes its evidence
# under its own artifact name; without it the job runs the single TKPK_UI_PROBE_CASE as before.
part_artifacts=()
part_probes=()
if [[ -n "${TKPK_UI_PARTS:-}" ]]; then
    for part in $TKPK_UI_PARTS; do
        if [[ ! "$part" =~ ^localization-(26|27)-[A-Za-z0-9-]+=[A-Za-z0-9-]+$ ]]; then
            echo "Invalid UI part: $part" >&2
            rm -rf "$scratch_dir"
            exit 2
        fi
        part_artifacts+=("${part%%=*}")
        part_probes+=("${part#*=}")
    done
    # Parts run on one destination only, and at least one part is named.
    if [[ "${#part_probes[@]}" == 0 || -z "${TKPK_TEST_IOS:-}" ]]; then
        echo "TKPK_UI_PARTS needs at least one part and TKPK_TEST_IOS" >&2
        rm -rf "$scratch_dir"
        exit 2
    fi
    export TKPK_UI_PROBE_CASE="${part_probes[0]}"
    evidence_dir="${evidence_root:+$evidence_root/${part_artifacts[0]}}"
else
    part_artifacts=("")
    part_probes=("${TKPK_UI_PROBE_CASE:-all}")
fi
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
    for log in "$scratch_dir"/*.log "$scratch_dir"/part-*/*.log; do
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
        --language "${TKPK_UI_LANGUAGE:-ja}" --output "$evidence_dir" --phase "ios-$ios_major-$phase" \
        --commit "$GITHUB_SHA" --run-id "$GITHUB_RUN_ID" --attempt "$GITHUB_RUN_ATTEMPT" \
        --device "$device_name" --runtime "$runtime_version" --build "$runtime_build" --sdk "$evidence_sdk" \
        --appearance "$appearance" --text-size "${content_size:-$initial_text_size}" --result "$result" \
        --excluded-tests "${evidence_excluded:-}" "$@"
}
cleanup() {
    local task_exit_status=$?
    stage cleanup-enter
    stop_silent_watch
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
    # A deferred phase whose retry never ran (the runner stopped first) keeps its failure evidence,
    # after the simulator diagnostics and cleanup so a short cancellation grace keeps those first.
    if [[ "$task_exit_status" != "0" && -n "$evidence_dir" && -s "$scratch_dir/deferred-retries" &&
          -n "${evidence_sdk:-}" ]] && declare -F collect_deferred_evidence > /dev/null; then
        local pending_phase pending_log pending_size pending_tests pending_selector
        while IFS=$'\t' read -r pending_phase pending_log pending_size pending_tests; do
            if grep -qxF "$pending_phase" "$scratch_dir/deferred-collected" 2>/dev/null; then continue; fi
            local pending_selected=()
            while IFS= read -r pending_selector; do
                case "$pending_selector" in
                    -only-testing:PickerTapChecks/ApplicationChecks/*) pending_selected+=("${pending_selector##*/}") ;;
                esac
            done < "$scratch_dir/deferred-$pending_phase.selectors"
            content_size="$pending_size"
            # A retry interrupted after its own evidence was written must not attest a screen twice.
            rm -rf "${evidence_dir:?}/ios-$ios_major-retry-$pending_phase"
            (collect_deferred_evidence "$pending_phase" "$pending_log" failed "" "${pending_selected[@]}") < /dev/null || true
        done < "$scratch_dir/deferred-retries"
    fi
    rm -rf "$scratch_dir"
    stage cleanup-complete
    return "$task_exit_status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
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
select_part() {
    selection_args=(--shard "$shard")
    case "${TKPK_UI_RELAUNCH_PROBE:-0}" in
        0) ;;
        1) selection_args+=(--relaunch-probe) ;;
        *) exit 2 ;;
    esac
    if [[ -n "${part_artifacts[$1]}" ]]; then
        export TKPK_UI_PROBE_CASE="${part_probes[$1]}"
        evidence_dir="${evidence_root:+$evidence_root/${part_artifacts[$1]}}"
        printf 'TAKUPOKE_UI_PART index=%s artifact=%s probe=%s\n' "$(( $1 + 1 ))" "${part_artifacts[$1]}" "${part_probes[$1]}"
    fi
    if [[ "${TKPK_UI_PROBE_CASE:-all}" != "all" ]]; then
        selection_args+=(--probe-case "$TKPK_UI_PROBE_CASE")
    fi
    system_size_check="$(python3 -B tools/ui_test_manifest.py "${selection_args[@]}" --mode system-size)"
}
select_part 0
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
    # Deferred retries belong to one destination only.
    rm -f "$scratch_dir/deferred-retries" "$scratch_dir/deferred-collected" "$scratch_dir"/deferred-*.selectors
    project_dir="$scratch_dir/ios-$ios_major"
    mkdir -p "$project_dir"
    voiceover="0"
    if [[ "$ios_major" == "27" ]]; then voiceover="1"; fi
    small_se=0
    if [[ "$device_type" == com.apple.CoreSimulator.SimDeviceType.iPhone-SE-3rd-generation ]]; then small_se=1; fi
    TKPK_VOICEOVER_AUTOMATION="$voiceover" TKPK_UI_SMALL_SE="$small_se" \
        python3 -B tools/timed_command.py "App test project iOS $ios_major" \
        python3 -B tools/app_test_project.py "$project_dir"
    bash tools/resolve-xcode-packages.sh "$project_dir/AppChecks.xcodeproj" AppChecks "$scratch_dir"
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
        # Not a .log: the parts of a bundled job share this boot, and each part moves its logs away.
        start_simulator_ci_trace "$simulator_id" "$scratch_dir/simulator-events.trace"
        stage simulator-content-size-enter
        content_size="$initial_text_size"
        xcrun simctl ui "$simulator_id" content_size "$content_size"
        if [[ -n "$evidence_dir" ]]; then
            xcrun simctl ui "$simulator_id" appearance "$appearance"
            [[ "$(xcrun simctl ui "$simulator_id" appearance)" == "$appearance" ]]
        fi
        simulator_ready_epoch="$(date +%s)"
        stage simulator-ready
    }
    # Seconds until the Simulator has been ready long enough for a retry or for the Settings app.
    settle_seconds() {
        python3 -B -c 'import sys, time; sys.path.insert(0, "tools"); import ui_retry
print(max(0, int(float(sys.argv[1]) + ui_retry.RETRY_AFTER_READY_SECONDS - time.time())))' "$simulator_ready_epoch"
    }
    create_simulator
    python3 -B tools/timed_command.py "App UI build iOS $ios_major" \
        xcodebuild "${xcode_args[@]}" build-for-testing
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
        python3 - "$log_path" "$simulator_id" "$runtime" "$ios_major" "$@" <<'PY_OWNED_UI'
from pathlib import Path
import sys
sys.path.insert(0, 'tools')
from ui_test_manifest import validate_execution_identities, validate_results
prefix = '-only-testing:PickerTapChecks/ApplicationChecks/'
arguments = sys.argv[5:]
if any(not (arg.startswith(prefix) or arg == 'test-without-building') for arg in arguments):
    raise SystemExit('Unexpected owned UI selection')
expected = [arg[len(prefix):] for arg in arguments if arg.startswith(prefix)]
if not expected: raise SystemExit('Owned UI selection is empty')
log = Path(sys.argv[1]).read_text(encoding='utf-8', errors='replace')
validate_results(log, expected, int(sys.argv[4]))
validate_execution_identities(log, expected, sys.argv[2], sys.argv[3], 'ApplicationChecks')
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
        local result_bundle="$scratch_dir/$evidence_phase.xcresult"
        local fallback_log="$scratch_dir/$evidence_phase-failure.log"
        local phase_args=("$@")
        if [[ -n "$evidence_dir" ]]; then phase_args=(-resultBundlePath "$result_bundle" "$@"); fi
        start_silent_watch "$log_path" "App UI $runtime $evidence_phase"
        python3 -B tools/timed_command.py "App UI $runtime shard $shard" xcodebuild "${xcode_args[@]}" \
            "${phase_args[@]}" 2>&1 | tee "$log_path" | print_simulator_ci_output || phase_status=$?
        stop_silent_watch
        local deferred=0
        if [[ "$phase_status" == "0" ]] && ! verify_ui_phase "$log_path" "$@"; then
            phase_status=1
        elif [[ "$phase_status" != "0" && "$ui_retry_mode" == "0" && "${TKPK_UI_DEFERRED_RETRY:-1}" == "1" ]]; then
            # Only test failures of a complete phase are retried, at the end of the job.
            local retry_cases
            retry_cases="$(python3 -B tools/ui_retry.py candidates --log "$log_path" --ios "$ios_major" \
                --simulator "$simulator_id" --runtime "$runtime" -- "$@" || true)"
            if [[ -n "$retry_cases" ]]; then
                deferred=1
                printf '%s\t%s\t%s\t%s\n' "$evidence_phase" "$log_path" "${content_size:-$initial_text_size}" \
                    "$(printf '%s ' $retry_cases)" >> "$scratch_dir/deferred-retries"
                printf '%s\n' "$@" > "$scratch_dir/deferred-$evidence_phase.selectors"
                printf 'TAKUPOKE_UI_RETRY_DEFERRED phase=%s tests=%s\n' "$evidence_phase" "$(printf '%s ' $retry_cases)"
            fi
        fi
        capture_failed_simulator_screen "$phase_status" "$simulator_id" "$scratch_dir" "$log_path" > "$fallback_log"
        print_simulator_ci_output "$fallback_log"
        stop_hang_watch
        # A deferred phase's screenshots are collected after its retry; a failed retry keeps
        # the original phase's failure evidence only, so no screen is captured twice.
        if [[ -n "$evidence_dir" && "$deferred" == "0" && ! ( "$ui_retry_mode" == "1" && "$phase_status" != "0" ) ]]; then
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
            ui_failed_phases="${ui_failed_phases:+$ui_failed_phases }$evidence_phase"
            printf 'TAKUPOKE_UI_PHASE_FAILED phase=%s\n' "$evidence_phase"
        fi

    }
    needs_fresh_device() {
        [[ ( "$ios_major" == "26" && "$1" == "notifications" ) ||
           ( "${TKPK_UI_PROBE_CASE:-all}" == "localization-screens-and-voiceover" && "$1" == "voiceover" ) ]]
    }
    collect_deferred_evidence() {
        # $1 phase, $2 log, $3 result, $4 cases attested by the retry instead, $5.. the tests to attest
        local phase="$1" log_path="$2" result="$3" excluded="$4" status=0
        shift 4
        [[ -n "$evidence_dir" ]] || return 0
        printf '%s\n' "$phase" >> "$scratch_dir/deferred-collected"
        if [[ "$result" == passed && "$#" == 0 ]]; then
            # The retry attests every case; only the original bundle still says where the app stopped.
            python3 -B tools/xctest_spindump_excerpt.py "$scratch_dir/$phase.xcresult" || true
            return 0
        fi
        rm -rf "${evidence_dir:?}/ios-$ios_major-$phase"
        evidence_excluded="$excluded"
        collect_app_warning_evidence "$scratch_dir/$phase.xcresult" "$log_path" "$scratch_dir/$phase-failure.log" \
            "$phase" "$result" "$@" || status=$?
        evidence_excluded=""
        return "$status"
    }
    retry_one_phase() {
        local phase="$1" log_path="$2" size="$3" tests="$4"
        local prefix="-only-testing:PickerTapChecks/ApplicationChecks/"
        local selectors=() all_tests=() remaining=() test selector
        for test in $tests; do selectors+=("$prefix$test"); done
        while IFS= read -r selector; do
            if [[ "$selector" == "$prefix"* ]]; then all_tests+=("${selector#"$prefix"}"); fi
        done < "$scratch_dir/deferred-$phase.selectors"
        for test in "${all_tests[@]}"; do
            if [[ " $tests " != *" $test "* ]]; then remaining+=("$test"); fi
        done
        # A clean install: no authorization or data from earlier phases reaches the retry.
        xcrun simctl uninstall "$simulator_id" jp.n624.takupoke.app-checks >/dev/null 2>&1 || true
        content_size="$size"
        xcrun simctl ui "$simulator_id" content_size "$content_size"
        if [[ "$phase" == text-size-* ]]; then
            xcrun simctl install "$simulator_id" "$scratch_dir/DerivedData/Build/Products/Debug-iphonesimulator/Takupoke.app"
            app_container="$(xcrun simctl get_app_container "$simulator_id" jp.n624.takupoke.app-checks data)"
            mkdir -p "$app_container/Documents"
            printf '%s' "$content_size" > "$app_container/Documents/expected-text-size.txt"
        fi
        stage "retry-$phase-enter"
        printf 'TAKUPOKE_UI_RETRY_SELECTED phase=%s %s\n' "$phase" "${selectors[*]}"
        ui_retry_mode=1
        check_ui "$scratch_dir/retry-$phase.log" "retry-$phase" "${selectors[@]}" test-without-building
        ui_retry_mode=0
        local passed="$last_phase_failed"
        if [[ "$passed" == "0" ]]; then
            cat "$log_path" "$scratch_dir/retry-$phase.log" > "$scratch_dir/combined-$phase.log"
            if [[ "$phase" == text-size-* ]]; then
                python3 -B tools/ui_test_manifest.py --shard "$shard" --mode verify --ios "$ios_major" \
                    --log "$scratch_dir/combined-$phase.log" --system-size-only || passed=1
            else
                python3 -B tools/ui_test_manifest.py "${selection_args[@]}" --phase "$phase" --mode verify \
                    --ios "$ios_major" --log "$scratch_dir/combined-$phase.log" || passed=1
            fi
        fi
        # bash 3.2 (macOS) treats an empty array as unbound under set -u.
        if [[ "$passed" == "0" ]] && collect_deferred_evidence "$phase" "$log_path" passed "$(printf '%s,' $tests)" \
            ${remaining[@]+"${remaining[@]}"}; then
            if [[ "$phase" != text-size-* ]]; then cat "$scratch_dir/retry-$phase.log" >> "$scratch_dir/suite.log"; fi
            local kept="" item
            for item in $ui_failed_phases; do [[ "$item" == "$phase" ]] || kept="${kept:+$kept }$item"; done
            ui_failed_phases="$kept"
            printf 'TAKUPOKE_UI_RETRY_PASSED phase=%s tests=%s\n' "$phase" "$tests"
        else
            # Keep only the original phase's evidence so no screen is attested twice.
            if [[ -n "$evidence_dir" ]]; then rm -rf "${evidence_dir:?}/ios-$ios_major-retry-$phase"; fi
            collect_deferred_evidence "$phase" "$log_path" failed "" "${all_tests[@]}" || true
            printf 'TAKUPOKE_UI_RETRY_FAILED phase=%s tests=%s\n' "$phase" "$tests"
        fi
        stage "retry-$phase-complete"
    }
    plan_deferred_retries() {
        # $1 boots before the retries, $2.. the logs and cases
        local boots="$1"
        shift
        python3 -B tools/ui_retry.py plan --ready "$simulator_ready_epoch" \
            --deadline "${TKPK_UI_RUNNER_DEADLINE:-0}" --deadline "${TKPK_JOB_DEADLINE:-0}" --boots "$boots" "$@"
    }
    run_deferred_retries() {
        [[ -s "$scratch_dir/deferred-retries" ]] || return 0
        local phase log_path size tests all=() logs=() fresh=0 restart=0 plan
        while IFS=$'\t' read -r phase log_path size tests; do
            for test in $tests; do all+=("$test"); done
            logs+=(--log "$log_path")
            if needs_fresh_device "$phase"; then
                fresh=1
            elif [[ "$(python3 -B tools/ui_retry.py permission-unanswered --events "$scratch_dir/simulator-events.trace")" == yes ]]; then
                restart=1
            fi
        done < "$scratch_dir/deferred-retries"
        plan="$(plan_deferred_retries "$((fresh + restart))" "${logs[@]}" "${all[@]}")" || plan="planning failed"
        if [[ "$restart" == 1 && "$plan" == skip\ * ]]; then
            # No time for the restart: retry without it, as before.
            restart=0
            plan="$(plan_deferred_retries "$fresh" "${logs[@]}" "${all[@]}")" || plan="planning failed"
        fi
        if [[ "$plan" != wait\ * ]]; then
            # Only a planned skip (too many cases or too close to a deadline) names its cases; the
            # release gate lets an iOS 26 twin cover exactly those unretried failures.
            if [[ "$plan" == skip\ * ]]; then
                printf 'TAKUPOKE_UI_RETRY_SKIPPED tests=%s reason=%s\n' "$(IFS=,; printf '%s' "${all[*]}")" "${plan#skip }"
            else
                printf 'TAKUPOKE_UI_RETRY_NOT_RUN reason=%s\n' "$plan"
            fi
            while IFS=$'\t' read -r phase log_path size tests; do
                local selected=() selector prefix="-only-testing:PickerTapChecks/ApplicationChecks/"
                while IFS= read -r selector; do
                    if [[ "$selector" == "$prefix"* ]]; then selected+=("${selector#"$prefix"}"); fi
                done < "$scratch_dir/deferred-$phase.selectors"
                content_size="$size"
                collect_deferred_evidence "$phase" "$log_path" failed "" "${selected[@]}" < /dev/null || true
            done < "$scratch_dir/deferred-retries"
            return 0
        fi
        local wait="${plan#wait }"
        local round
        for round in same fresh; do
            local entries=()
            while IFS= read -r line; do
                phase="${line%%$'\t'*}"
                if { [[ "$round" == fresh ]] && needs_fresh_device "$phase"; } ||
                   { [[ "$round" == same ]] && ! needs_fresh_device "$phase"; }; then entries+=("$line"); fi
            done < "$scratch_dir/deferred-retries"
            [[ "${#entries[@]}" -gt 0 ]] || continue
            if [[ "$round" == fresh ]]; then
                # These phases need a device without an earlier Runner batch; its boot load is
                # waited out like the first one.
                collect_launch_trace
                stop_simulator_ci_trace
                shutdown_simulator
                xcrun simctl delete "$simulator_id"
                simulator_id=""
                create_simulator
                boot_simulator
            elif [[ "$restart" == 1 ]]; then
                # A permission prompt that iOS shows late outlives the app and covers the retry.
                stage retry-restart-enter
                collect_launch_trace
                stop_simulator_ci_trace
                shutdown_simulator
                boot_simulator
                stage retry-restart-complete
            fi
            wait="$(settle_seconds)"
            printf 'TAKUPOKE_UI_RETRY_WAIT seconds=%s round=%s\n' "$wait" "$round"
            sleep "$wait"
            local entry
            for entry in "${entries[@]}"; do
                IFS=$'\t' read -r phase log_path size tests <<< "$entry"
                retry_one_phase "$phase" "$log_path" "$size" "$tests"
            done
        done
        if [[ -z "$ui_failed_phases" ]]; then
            python3 -B tools/ui_test_manifest.py "${selection_args[@]}" --mode verify --ios "$ios_major" --log "$scratch_dir/suite.log"
        fi
    }
    # Reuse the build and owned device. Start the motion measurement before
    # recovery/OCR, with the same gestures and case data. Keep separate input
    # Runner sessions and notification automation last. A phase is never rerun; only its failed
    # cases are retried once at the end of the job (run_deferred_retries).
    job_failed_phases=""
    # One pass per part (TKPK_UI_PARTS); a single-probe job makes one pass. The body keeps its
    # original indentation so the phase logic stays as it was.
    for part_index in "${!part_probes[@]}"; do
    if [[ "$part_index" -gt 0 ]]; then
        # Keep the previous part's logs and results apart; its phases have the same names.
        previous_part="$scratch_dir/part-$part_index"
        mkdir "$previous_part"
        for item in "$scratch_dir"/*.log "$scratch_dir"/*.xcresult "$scratch_dir"/deferred-* "$scratch_dir/phases" "$scratch_dir/selectors"; do
            if [[ -e "$item" ]]; then mv "$item" "$previous_part/"; fi
        done
        # A clean install: no authorization or data from the previous part reaches this one.
        xcrun simctl uninstall "$simulator_id" jp.n624.takupoke.app-checks >/dev/null 2>&1 || true
        select_part "$part_index"
        ui_failed_phases=""
        # Each part may keep one failure screenshot of its own, as a standalone job would.
        simulator_ci_failure_screen_attempted=0
    fi
    case "${TKPK_UI_PROBE_CASE:-all}" in
        localization-settings|localization-notification-language-change|localization-notification-background|warning-notification-denial)
            # Settings leaves its Apps list empty on a Simulator that has just started: all six runs that
            # began 71-134 s after it was ready failed, all six that began after 423 s or more passed.
            # The system's notification permission prompt behaves the same: in 51789628060 it never came in
            # the four first tries within about three minutes of ready, and came in seconds after ten.
            settle_wait="$(settle_seconds)"
            printf 'TAKUPOKE_UI_SETTLE_WAIT seconds=%s\n' "$settle_wait"
            sleep "$settle_wait"
            ;;
    esac
    : > "$scratch_dir/suite.log"
    python3 -B tools/ui_test_manifest.py "${selection_args[@]}" --mode phases > "$scratch_dir/phases"
    while IFS= read -r phase; do
        python3 -B tools/ui_test_manifest.py "${selection_args[@]}" --phase "$phase" \
            --mode selectors > "$scratch_dir/selectors"
        selected_checks=()
        while IFS= read -r selector; do selected_checks+=("$selector"); done < "$scratch_dir/selectors"
        if [[ "${#selected_checks[@]}" == "0" ]]; then continue; fi
        if [[ -s "$scratch_dir/suite.log" ]] &&
           [[ ( "$ios_major" == "26" && "$phase" == "notifications" ) ||
              ( "${TKPK_UI_PROBE_CASE:-all}" == "localization-screens-and-voiceover" && "$phase" == "voiceover" ) ]]; then
            # The next Runner has lost its host after a successful UI batch.
            # Give the untouched phase a clean device without rerunning tests.
            collect_launch_trace
            stop_simulator_ci_trace
            shutdown_simulator
            xcrun simctl delete "$simulator_id"
            simulator_id=""
            create_simulator
            boot_simulator
        fi
        stage "test-phase-$phase-enter"
        printf 'TAKUPOKE_UI_SELECTED phase=%s %s\n' "$phase" "${selected_checks[*]}"
        check_ui "$scratch_dir/$phase.log" "$phase" "${selected_checks[@]}" test-without-building
        if [[ "$last_phase_failed" == "0" ]]; then
            python3 -B tools/ui_test_manifest.py "${selection_args[@]}" --phase "$phase" \
                --mode verify --ios "$ios_major" --log "$scratch_dir/$phase.log"
        fi
        cat "$scratch_dir/$phase.log" >> "$scratch_dir/suite.log"
        stage "test-phase-$phase-complete"
    done < "$scratch_dir/phases"
    if [[ -z "$ui_failed_phases" ]]; then
        python3 -B tools/ui_test_manifest.py "${selection_args[@]}" --mode verify --ios "$ios_major" --log "$scratch_dir/suite.log"
    fi
    # Exercise the actual Simulator OS setting as well as live SwiftUI changes.
    if [[ "$system_size_check" == "1" ]]; then
        for content_size in extra-small extra-extra-extra-large accessibility-extra-extra-extra-large; do
            stage "text-size-$content_size-enter"
            xcrun simctl ui "$simulator_id" content_size "$content_size"
            app_container="$(xcrun simctl get_app_container "$simulator_id" jp.n624.takupoke.app-checks data)"
            mkdir -p "$app_container/Documents"
            printf '%s' "$content_size" > "$app_container/Documents/expected-text-size.txt"
            printf 'TAKUPOKE_UI_SELECTED phase=%s %s\n' "text-size-$content_size" \
                -only-testing:PickerTapChecks/ApplicationChecks/testTimetableUsesSystemTextSize
            check_ui "$scratch_dir/os-size-$content_size.log" "text-size-$content_size" -only-testing:PickerTapChecks/ApplicationChecks/testTimetableUsesSystemTextSize test-without-building
            if [[ "$last_phase_failed" == "0" ]]; then
                python3 -B tools/ui_test_manifest.py --shard "$shard" --mode verify --ios "$ios_major" --log "$scratch_dir/os-size-$content_size.log" --system-size-only
            fi
            stage "text-size-$content_size-complete"
        done
    fi
    if [[ "${TKPK_UI_PROBE_CASE:-all}" == "notifications" ]]; then
        python3 -B tools/notification_service_trace.py "$simulator_id" || true
    fi
    run_deferred_retries
    if [[ -n "$ui_failed_phases" ]]; then
        job_failed_phases="${job_failed_phases:+$job_failed_phases }${part_artifacts[$part_index]:+${part_artifacts[$part_index]}:}${ui_failed_phases// / ${part_artifacts[$part_index]:+${part_artifacts[$part_index]}:}}"
    fi
    done
    ui_failed_phases="$job_failed_phases"
    # A failed phase of an earlier part already captured its screen; the exit below is no new failure.
    if [[ -n "$ui_failed_phases" ]]; then simulator_ci_failure_screen_attempted=1; fi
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
