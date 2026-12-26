#!/usr/bin/env bash
set -euo pipefail
source tools/simulator-ci-trace.sh
# Exact allowlist only; the unset default requires every registered completion.
manual_case="${TKPK_MANUAL_CASE:-}"
# One case, or a group of cases (ui_test_manifest.MANUAL_GROUPS) that shares one build and simulator.
manual_tests=()
only_testing=("-only-testing:PickerTapChecks/ManualAssistanceChecks")
if [[ -n "$manual_case" ]]; then
    while IFS= read -r case_name; do manual_tests+=("$case_name"); done < <(
        python3 -B -c 'import sys; sys.path.insert(0, "tools"); from ui_test_manifest import manual_selection
try: print("\n".join(manual_selection(sys.argv[1])))
except ValueError as error: raise SystemExit(str(error))' "$manual_case") || true
    if [[ "${#manual_tests[@]}" == 0 ]]; then printf '%s\n' 'Invalid manual UI case selection' >&2; exit 2; fi
    only_testing=()
    for case_name in "${manual_tests[@]}"; do
        only_testing+=("-only-testing:PickerTapChecks/ManualAssistanceChecks/$case_name")
    done
fi
# A group writes each case's evidence to its own directory, uploaded as that case's artifact.
grouped_evidence=0
if [[ "${#manual_tests[@]}" -gt 1 || ( -n "$manual_case" && "$manual_case" != "${manual_tests[0]:-}" ) ]]; then
    grouped_evidence=1
fi
scratch_dir="$(mktemp -d "${TMPDIR:-/tmp}/takupoke-manual-ui.XXXXXX")"
simulator_id=""
silent_watch_pid=""
evidence_dir="${TKPK_UI_EVIDENCE_DIR:-}"
if [[ "${TKPK_UI_EVIDENCE:-0}" == "1" ]]; then
    evidence_dir="$RUNNER_TEMP/takupoke-warning-evidence-owned"
fi
diagnostic_started="$(python3 -c 'import time; print(time.time())')"
manual_bundle="$scratch_dir/ManualResults.xcresult"
manual_evidence_log="$scratch_dir/manual-ui.log"
retry_tests=()
spindumps_printed=0
stage() { printf 'TAKUPOKE_MANUAL_RUNNER stage=%s\n' "$1"; }
collect_case_warning_evidence() {
    local result="$1" size="$2" output="$3" case_name="$4" bundle="$manual_bundle" log="$manual_evidence_log"
    # A group's bundle also holds the other cases' screenshots; each case's artifact excludes them.
    local excluded="" name
    if [[ "$grouped_evidence" == 1 ]]; then
        for name in "${manual_tests[@]}"; do
            [[ "$name" == "$case_name" ]] || excluded="${excluded:+$excluded,}$name"
        done
    fi
    # After a passing deferred retry, a retried case is attested by the retry; the others by the first run.
    if [[ -n "${retry_bundle:-}" && " ${retry_tests[*]} " != *" $case_name "* ]]; then
        bundle="$scratch_dir/ManualResults.xcresult"
        log="$scratch_dir/manual-first.log"
    fi
    python3 -B tools/ui_warning_evidence.py --xcresult "$bundle" \
        --log "$log" --fallback-log "$scratch_dir/owned-failure.log" \
        --language "${TKPK_UI_LANGUAGE:-ja}" --output "$output" --phase "ios-$runtime_version-manual" --commit "$GITHUB_SHA" \
        --run-id "$GITHUB_RUN_ID" --attempt "$GITHUB_RUN_ATTEMPT" --device "iPhone 16" \
        --runtime "$runtime_version" --build "$runtime_build" --sdk "$evidence_sdk" \
        --appearance light --text-size "$size" --result "$result" --excluded-tests "$excluded" --no-spindumps "$case_name"
}
collect_manual_warning_evidence() {
    local result="$1" size="$2" case_name status=0 bundle
    # Once per bundle, not per case; also the first run's when the retry attests every case.
    if [[ "$spindumps_printed" == 0 && ( "$result" == failed || -n "${retry_bundle:-}" ) ]]; then
        spindumps_printed=1
        for bundle in "$scratch_dir/ManualResults.xcresult" "$scratch_dir/ManualRetryResults.xcresult"; do
            python3 -B tools/xctest_spindump_excerpt.py "$bundle" || true
        done
    fi
    if [[ "$grouped_evidence" == 0 ]]; then
        collect_case_warning_evidence "$result" "$size" "$evidence_dir" "$manual_case"
        return
    fi
    for case_name in "${manual_tests[@]}"; do
        if [[ "$result" == failed && -d "$evidence_dir/$case_name/ios-$runtime_version-manual" ]]; then continue; fi
        collect_case_warning_evidence "$result" "$size" "$evidence_dir/$case_name" "$case_name" || status=$?
    done
    return "$status"
}
stop_silent_watch() {
    if [[ -n "${silent_watch_pid:-}" ]]; then
        : > "$scratch_dir/silent-observer.stop"
        wait "$silent_watch_pid" || true
        silent_watch_pid=""
    fi
}
cleanup() {
    local original_exit=$?
    stage cleanup-enter
    stop_silent_watch
    # First, while a cancelled job still has time: the observed failure in short form.
    if [[ "$original_exit" != 0 ]]; then
        (python3 -B tools/ci_failure_summary.py --label "Manual UI ${manual_case:-all}" \
            --exit-status "$original_exit" "$scratch_dir/manual-ui.log") || true
    fi
    capture_failed_simulator_screen "$original_exit" "$simulator_id" "$scratch_dir" "$scratch_dir/manual-ui.log" \
        > "$scratch_dir/owned-failure.log"
    print_simulator_ci_output "$scratch_dir/owned-failure.log"
    if [[ "$original_exit" != 0 && -n "$evidence_dir" && -n "${evidence_sdk:-}" && -n "${runtime_version:-}" &&
          ( "$grouped_evidence" == 1 || ! -d "$evidence_dir/ios-$runtime_version-manual" ) ]]; then
        collect_manual_warning_evidence failed large || true
    fi
    # Capture before shutdown/delete, including test failure or interrupted commands.
    # Diagnostics never turn a failed/cancelled run into success.
    if [[ "${TKPK_MANUAL_DIAGNOSTICS:-0}" == 1 ]]; then
        stage cleanup-diagnostics-enter
        python3 -B tools/manual_ui_diagnostics.py "$scratch_dir" "$simulator_id" "$diagnostic_started" "$original_exit" || true
    fi
    if [[ -n "$simulator_id" ]]; then
        stop_simulator_ci_trace
        stage cleanup-shutdown-enter
        python3 -B tools/timed_command.py --timeout 10 --cleanup-grace 3 \
            "Manual simulator shutdown" xcrun simctl shutdown "$simulator_id" >/dev/null 2>&1 || true
        stage cleanup-delete-enter
        python3 -B tools/timed_command.py --timeout 10 --cleanup-grace 3 \
            "Manual simulator delete" xcrun simctl delete "$simulator_id" >/dev/null 2>&1 || true
    fi
    stage cleanup-files-enter
    rm -rf "$scratch_dir"
    stage cleanup-complete
    return "$original_exit"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
stage preparation-enter
python3 -B tools/manual_ui_project.py "$scratch_dir/project"
bash tools/resolve-xcode-packages.sh "$scratch_dir/project/AppChecks.xcodeproj" AppChecks "$scratch_dir"
xcrun simctl list -j > "$scratch_dir/simulators.json"
stage runtime-list-complete
python3 - "$scratch_dir/simulators.json" "${TKPK_TEST_IOS:-26}" > "$scratch_dir/destination" <<'PY'
import json,os,sys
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
s=json.load(open(sys.argv[1],encoding='utf-8')); major=int(sys.argv[2])
runtimes=[r for r in s['runtimes'] if r.get('isAvailable') and r['identifier'].startswith('com.apple.CoreSimulator.SimRuntime.iOS-') and int(r['version'].split('.')[0])==major and (major != 27 or r['version'] == os.environ.get('TKPK_IOS27_RUNTIME', '27.0'))]
if major not in (26,27) or not runtimes:raise SystemExit('Required iOS runtime unavailable')
device=next(d for d in s['devicetypes'] if d['name']=='iPhone 16')
runtime=max(supporting(runtimes, device),key=lambda r:tuple(map(int,r['version'].split('.'))))
print(device['identifier'],runtime['identifier'],runtime['version'],runtime['buildversion'])
PY
read -r device_type runtime runtime_version runtime_build < "$scratch_dir/destination"
if [[ -n "$evidence_dir" ]]; then
    [[ -n "$manual_case" && "$(git rev-parse HEAD)" == "$GITHUB_SHA" ]]
    evidence_sdk="$(xcrun --sdk iphonesimulator --show-sdk-version)"
fi
stage create-enter
simulator_id="$(xcrun simctl create 'Takupoke Manual Checks' "$device_type" "$runtime")"
stage create-complete
diagnostic_args=(-collect-test-diagnostics never)
if [[ "${TKPK_MANUAL_DIAGNOSTICS:-0}" == 1 || -n "$evidence_dir" ]]; then
    # The owned result bundle and bounded collector retain XCTest failures.
    # Xcode's unbounded simulator-process diagnostic collection stalled for
    # 600 seconds even after a completed passing case on this runner.
    diagnostic_args=(-collect-test-diagnostics never -resultBundlePath "$scratch_dir/ManualResults.xcresult")
fi
build_args=(
    -project "$scratch_dir/project/AppChecks.xcodeproj" -scheme AppChecks \
    -destination "platform=iOS Simulator,id=$simulator_id" -derivedDataPath "$scratch_dir/DerivedData" \
    -clonedSourcePackagesDirPath "$scratch_dir/SourcePackages" -packageCachePath "$scratch_dir/PackageCache" \
    -disablePackageRepositoryCache -onlyUsePackageVersionsFromResolvedFile -disableAutomaticPackageResolution \
    -parallel-testing-enabled NO CODE_SIGNING_ALLOWED=NO ONLY_ACTIVE_ARCH=YES
)
# The owned build is reused by every selected case in this job. Other jobs,
# SDKs and generated source configurations never share it.
stage build-enter
python3 -B tools/timed_command.py 'Manual UI build' xcodebuild \
    "${build_args[@]}" build-for-testing
if [[ "${TKPK_CHECK_LOCALIZATION:-0}" == 1 ]]; then
    python3 -B tools/check_localization.py --app "$scratch_dir/DerivedData/Build/Products/Debug-iphonesimulator/Takupoke.app"
fi
stage build-complete
# Complete compilation before the owned simulator's first startup, as in
# the application and picker runners. Reuse this exact successful build.
stage boot-enter
bash tools/boot-simulator-ui.sh "$simulator_id" "$runtime" 'Manual simulator boot'
start_simulator_ci_trace "$simulator_id"
if [[ -n "$evidence_dir" ]]; then
    xcrun simctl ui "$simulator_id" content_size large
    xcrun simctl ui "$simulator_id" appearance light
    [[ "$(xcrun simctl ui "$simulator_id" appearance)" == light ]]
fi
simulator_ready_epoch="$(date +%s)"
stage boot-complete
stage test-enter
python3 -B tools/watch_silent_log.py --log "$scratch_dir/manual-ui.log" --stop "$scratch_dir/silent-observer.stop" \
    --label "Manual UI ${manual_case:-all}" &
silent_watch_pid=$!
manual_status=0
python3 -B tools/timed_command.py 'Manual UI checks without rebuilding' xcodebuild \
    "${build_args[@]}" "${diagnostic_args[@]}" "${only_testing[@]}" test-without-building \
    2>&1 | tee "$scratch_dir/manual-ui.log" | print_simulator_ci_output || manual_status=$?
stop_silent_watch
retry_bundle=""
if [[ "$manual_status" != 0 && "${TKPK_UI_DEFERRED_RETRY:-1}" != 1 ]]; then
    printf 'TAKUPOKE_UI_RETRY_NOT_RUN phase=manual reason=deferred retry disabled\n'
    exit "$manual_status"
fi
if [[ "$manual_status" != 0 ]]; then
    # Deferred retry (2026-12-15 user decision, tools/ui_retry.py): a completed run whose cases
    # only failed runs those cases once more, no earlier than 10 minutes after the boot.
    if [[ "${#manual_tests[@]}" != 0 ]]; then
        retry_selection=("${only_testing[@]}")
    else
        retry_selection=()
        while IFS= read -r case_name; do
            retry_selection+=("-only-testing:PickerTapChecks/ManualAssistanceChecks/$case_name")
        done < <(python3 -B -c 'import sys; sys.path.insert(0, "tools"); from ui_test_manifest import MANUAL_CASES; print("\n".join(MANUAL_CASES))')
    fi
    while IFS= read -r case_name; do retry_tests+=("$case_name"); done < <(
        python3 -B tools/ui_retry.py candidates --log "$scratch_dir/manual-ui.log" --suite ManualAssistanceChecks \
            --ios "${runtime_version%%.*}" --simulator "$simulator_id" --runtime "$runtime" \
            -- "${retry_selection[@]}" 2>/dev/null || true)
    retry_plan="no retryable case"
    if [[ "${#retry_tests[@]}" -gt 0 ]]; then
        retry_plan="$(python3 -B tools/ui_retry.py plan --ready "$simulator_ready_epoch" \
            --deadline "${TKPK_UI_RUNNER_DEADLINE:-0}" --deadline "${TKPK_JOB_DEADLINE:-0}" --suite ManualAssistanceChecks \
            --log "$scratch_dir/manual-ui.log" "${retry_tests[@]}")" || retry_plan="planning failed"
    fi
    if [[ "$retry_plan" != wait\ * ]]; then
        # Only a planned skip names its cases; the release gate lets an iOS 26 twin cover exactly those.
        if [[ "$retry_plan" == skip\ * ]]; then
            printf 'TAKUPOKE_UI_RETRY_SKIPPED tests=%s reason=%s\n' "$(IFS=,; printf '%s' "${retry_tests[*]}")" "${retry_plan#skip }"
        else
            printf 'TAKUPOKE_UI_RETRY_NOT_RUN phase=manual reason=%s\n' "$retry_plan"
        fi
        exit "$manual_status"
    fi
    printf 'TAKUPOKE_UI_RETRY_WAIT phase=manual seconds=%s tests=%s\n' "${retry_plan#wait }" "${retry_tests[*]}"
    sleep "${retry_plan#wait }"
    # A clean install: no authorization or data from the failed run reaches the retry.
    xcrun simctl uninstall "$simulator_id" jp.n624.takupoke.app-checks >/dev/null 2>&1 || true
    retry_args=()
    for case_name in "${retry_tests[@]}"; do retry_args+=("-only-testing:PickerTapChecks/ManualAssistanceChecks/$case_name"); done
    retry_diagnostics=("${diagnostic_args[@]}")
    if [[ "${#diagnostic_args[@]}" -gt 2 ]]; then
        retry_bundle="$scratch_dir/ManualRetryResults.xcresult"
        retry_diagnostics=(-collect-test-diagnostics never -resultBundlePath "$retry_bundle")
    fi
    # Until the retry is verified, any failure (also an interruption) attests the first run.
    cp "$scratch_dir/manual-ui.log" "$scratch_dir/manual-first.log"
    manual_evidence_log="$scratch_dir/manual-first.log"
    printf 'TAKUPOKE_UI_RETRY_SELECTED phase=manual %s\n' "${retry_args[*]}"
    manual_status=0
    python3 -B tools/timed_command.py 'Manual UI deferred retry' xcodebuild \
        "${build_args[@]}" "${retry_diagnostics[@]}" "${retry_args[@]}" test-without-building \
        2>&1 | tee "$scratch_dir/manual-retry.log" | print_simulator_ci_output || manual_status=$?
    cat "$scratch_dir/manual-retry.log" >> "$scratch_dir/manual-ui.log"
    if [[ "$manual_status" != 0 ]]; then
        printf 'TAKUPOKE_UI_RETRY_FAILED phase=manual tests=%s\n' "${retry_tests[*]}"
        exit "$manual_status"
    fi
fi
stage test-complete
stage completion-verification-enter
python3 - "$scratch_dir/manual-ui.log" "$manual_case" "$simulator_id" "$runtime" <<'PY'
from collections import Counter
import re,sys
sys.path.insert(0,'tools')
from ui_test_manifest import MANUAL_CASES,manual_selection,retry_results,validate_execution_identities
log=open(sys.argv[1],encoding='utf-8').read()
expected=set(MANUAL_CASES)
selected=sys.argv[2]
if selected:
    try:expected=set(manual_selection(selected))
    except ValueError:raise SystemExit('Invalid manual UI case selection')
rows=re.findall(r"Test Case '-\[PickerTapChecks\.ManualAssistanceChecks (test\w+)\]' (passed|failed|skipped) \([\d.]+ seconds\)\.",log)
try:final,retried=retry_results(rows,sorted(expected))
except ValueError:raise SystemExit('Manual UI completion mismatch')
for name in retried:print(f"TAKUPOKE_UI_RETRIED {name} outcomes={','.join(final[name])}")
if any(status!='passed' for outcomes in final.values() for status in outcomes):raise SystemExit('Manual UI completion mismatch')
validate_execution_identities(log,expected,sys.argv[3],sys.argv[4],'ManualAssistanceChecks')
print(f'Verified {len(expected)} manual UI XCTest completions.' if not selected else 'Verified selected manual UI XCTest completion: '+selected)
PY
stage completion-verification-complete
if [[ -n "$retry_bundle" ]]; then
    # The verified retry passed: its own bundle and log attest the case.
    manual_bundle="$retry_bundle"
    manual_evidence_log="$scratch_dir/manual-retry.log"
fi
if [[ -n "$evidence_dir" ]]; then collect_manual_warning_evidence passed large; fi
