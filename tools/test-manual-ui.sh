#!/usr/bin/env bash
set -euo pipefail
source tools/simulator-ci-trace.sh
# Exact allowlist only; the unset default requires every registered completion.
manual_case="${TKPK_MANUAL_CASE:-}"
case "$manual_case" in
    "") only_testing="-only-testing:PickerTapChecks/ManualAssistanceChecks" ;;
    testOneCorrectionRequiresUncheckedAcknowledgementAndSurvivesBackground|testChangedOriginalCannotSubmitOrReplaceLastGood|testThreeFieldsRequireEachAcknowledgementAndFourRefuses|testSelectedHighConfidenceFieldsRetainInputsRejectFourthAndSurviveRelaunch|testWithdrawnOptionalCorrectionFreesSlotAndStaysOutOfAdoption)
        only_testing="-only-testing:PickerTapChecks/ManualAssistanceChecks/$manual_case" ;;
    *) printf '%s\n' 'Invalid manual UI case selection' >&2; exit 2 ;;
esac
# A grouped job (2026-12-12) runs several cases, each in Japanese and then English, with one build
# and device. Each case and language keeps its own log, result bundle and evidence directory.
manual_cases=()
manual_languages=()
if [[ -n "${TKPK_MANUAL_CASES:-}" ]]; then
    [[ -z "$manual_case" ]] || { printf '%s\n' 'Choose one manual case or a group, not both' >&2; exit 2; }
    read -r -a manual_cases <<< "$TKPK_MANUAL_CASES"
    read -r -a manual_languages <<< "${TKPK_MANUAL_LANGUAGES:-ja en}"
    python3 -B - "${#manual_languages[@]}" "${manual_languages[@]}" "${manual_cases[@]}" <<'PY_GROUP' || exit 2
import sys
sys.path.insert(0, 'tools')
from ui_test_manifest import MANUAL_CASES
count = int(sys.argv[1])
languages, cases = sys.argv[2:2 + count], sys.argv[2 + count:]
if languages not in (["ja"], ["ja", "en"]) or not cases or len(set(cases)) != len(cases) or not set(cases) <= set(MANUAL_CASES):
    raise SystemExit('Invalid manual UI case group')
PY_GROUP
fi
scratch_dir="$(mktemp -d "${TMPDIR:-/tmp}/takupoke-manual-ui.XXXXXX")"
simulator_id=""
silent_watch_pid=""
evidence_dir="${TKPK_UI_EVIDENCE_DIR:-}"
if [[ "${TKPK_UI_EVIDENCE:-0}" == "1" ]]; then
    evidence_dir="$RUNNER_TEMP/takupoke-warning-evidence-owned"
fi
diagnostic_started="$(python3 -c 'import time; print(time.time())')"
stage() { printf 'TAKUPOKE_MANUAL_RUNNER stage=%s\n' "$1"; }
# The single-case mode keeps its original paths; a grouped job points these at each case in turn.
case_dir="$scratch_dir"
current_case="${manual_case:-}"
current_language="${TKPK_UI_LANGUAGE:-ja}"
current_evidence="$evidence_dir"
collect_manual_warning_evidence() {
    local result="$1"
    local size="$2"
    python3 -B tools/ui_warning_evidence.py --xcresult "$case_dir/ManualResults.xcresult" \
        --log "$case_dir/manual-ui.log" --fallback-log "$case_dir/owned-failure.log" \
        --language "$current_language" --output "$current_evidence" --phase "ios-$runtime_version-manual" --commit "$GITHUB_SHA" \
        --run-id "$GITHUB_RUN_ID" --attempt "$GITHUB_RUN_ATTEMPT" --device "iPhone 16" \
        --runtime "$runtime_version" --build "$runtime_build" --sdk "$evidence_sdk" \
        --appearance light --text-size "$size" --result "$result" "$current_case"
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
        (python3 -B tools/ci_failure_summary.py --label "Manual UI ${manual_case:-${current_case:-all}}" \
            --exit-status "$original_exit" "$case_dir/manual-ui.log") || true
    fi
    if [[ -d "$case_dir" ]]; then
        capture_failed_simulator_screen "$original_exit" "$simulator_id" "$scratch_dir" "$case_dir/manual-ui.log" \
            > "$case_dir/owned-failure.log"
        print_simulator_ci_output "$case_dir/owned-failure.log"
    fi
    # A grouped job records each case's evidence itself, including failures.
    if [[ "$original_exit" != 0 && -z "${manual_cases[*]:-}" && -n "$evidence_dir" && -n "${evidence_sdk:-}" &&
          -n "${runtime_version:-}" && ! -d "$evidence_dir/ios-$runtime_version-manual" ]]; then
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
    [[ ( -n "$manual_case" || "${#manual_cases[@]}" != 0 ) && "$(git rev-parse HEAD)" == "$GITHUB_SHA" ]]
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
stage boot-complete
verify_manual_completion() {
    TKPK_PASS_LANGUAGE="$current_language" python3 - "$case_dir/manual-ui.log" "$1" "$simulator_id" "$runtime" <<'PY'
from collections import Counter
import os,re,sys
sys.path.insert(0,'tools')
from ui_test_manifest import MANUAL_CASES,validate_execution_identities,validate_runner_languages
log=open(sys.argv[1],encoding='utf-8').read()
expected=set(MANUAL_CASES)
selected=sys.argv[2]
if selected:
    if selected not in expected:raise SystemExit('Invalid manual UI case selection')
    expected={selected}
rows=re.findall(r"Test Case '-\[PickerTapChecks\.ManualAssistanceChecks (test\w+)\]' (passed|failed|skipped) \([\d.]+ seconds\)\.",log)
if Counter(name for name,_ in rows)!=Counter(expected) or any(status!='passed' for _,status in rows):raise SystemExit('Manual UI completion mismatch')
validate_execution_identities(log,expected,sys.argv[3],sys.argv[4],'ManualAssistanceChecks')
validate_runner_languages(log,sorted(expected),os.environ['TKPK_PASS_LANGUAGE'])
print(f'Verified {len(expected)} manual UI XCTest completions.' if not selected else 'Verified selected manual UI XCTest completion: '+selected)
PY
}
run_manual_tests() {
    local selection="$1"
    python3 -B tools/watch_silent_log.py --log "$case_dir/manual-ui.log" --stop "$scratch_dir/silent-observer.stop" \
        --label "Manual UI ${current_case:-all} ${current_language}" &
    silent_watch_pid=$!
    local case_diagnostic_args=(-collect-test-diagnostics never)
    if [[ "${#diagnostic_args[@]}" != 2 ]]; then
        case_diagnostic_args=(-collect-test-diagnostics never -resultBundlePath "$case_dir/ManualResults.xcresult")
    fi
    local status=0
    TEST_RUNNER_TKPK_UI_LANGUAGE="$current_language" \
        python3 -B tools/timed_command.py 'Manual UI checks without rebuilding' xcodebuild \
        "${build_args[@]}" "${case_diagnostic_args[@]}" "$selection" test-without-building \
        2>&1 | tee "$case_dir/manual-ui.log" | print_simulator_ci_output || status=$?
    stop_silent_watch
    return "$status"
}
if [[ "${#manual_cases[@]}" == 0 ]]; then
    stage test-enter
    run_manual_tests "$only_testing"
    stage test-complete
    stage completion-verification-enter
    verify_manual_completion "$manual_case"
    stage completion-verification-complete
    if [[ -n "$evidence_dir" ]]; then collect_manual_warning_evidence passed large; fi
    exit 0
fi
# Grouped job: every case runs in every language once, even after an earlier failure.
group_failures=()
for current_language in "${manual_languages[@]}"; do
    for current_case in "${manual_cases[@]}"; do
        case_dir="$scratch_dir/case-$current_language-$current_case"
        mkdir -p "$case_dir"
        current_evidence=""
        if [[ -n "$evidence_dir" ]]; then
            if [[ "$current_language" == ja ]]; then
                current_evidence="$RUNNER_TEMP/takupoke-manual-evidence-owned/ios-$runtime_version-manual-$current_case"
            else
                current_evidence="$RUNNER_TEMP/takupoke-manual-evidence-owned/localization-$runtime_version-manual-$current_case"
            fi
        fi
        case_started="$(python3 -c 'import time; print(time.time())')"
        printf 'TAKUPOKE_MANUAL_SELECTED language=%s case=%s\n' "$current_language" "$current_case"
        stage "test-$current_language-$current_case-enter"
        case_status=0
        run_manual_tests "-only-testing:PickerTapChecks/ManualAssistanceChecks/$current_case" || case_status=$?
        if [[ "$case_status" == 0 ]]; then verify_manual_completion "$current_case" || case_status=$?; fi
        if [[ "$case_status" != 0 ]]; then
            group_failures+=("$current_language:$current_case")
            capture_failed_simulator_screen "$case_status" "$simulator_id" "$scratch_dir" "$case_dir/manual-ui.log" \
                > "$case_dir/owned-failure.log"
            print_simulator_ci_output "$case_dir/owned-failure.log"
            if [[ "${TKPK_MANUAL_DIAGNOSTICS:-0}" == 1 ]]; then
                python3 -B tools/manual_ui_diagnostics.py "$case_dir" "$simulator_id" "$case_started" "$case_status" || true
            fi
        fi
        if [[ -n "$current_evidence" ]]; then
            outcome=passed
            if [[ "$case_status" != 0 ]]; then outcome=failed; fi
            collect_manual_warning_evidence "$outcome" large || group_failures+=("$current_language:$current_case:evidence")
        fi
        stage "test-$current_language-$current_case-complete"
    done
done
if [[ "${#group_failures[@]}" != 0 ]]; then
    printf 'TAKUPOKE_MANUAL_FAILED_CASES %s\n' "${group_failures[*]}"
    exit 1
fi
printf 'Verified every grouped manual UI case in %s.\n' "${manual_languages[*]}"
