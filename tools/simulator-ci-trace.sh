# Sourced by UI runners. This observer owns only its process and device log stream.
simulator_ci_trace_pid=""
runner_load_log_pid=""
simulator_ci_failure_screen_attempted=0

print_simulator_ci_output() {
    if [[ -n "${evidence_dir:-}" ]]; then
        # Keep the original capture in the owned log for the artifact
        # collector. Public logs must not retain a second copy of the PNG.
        awk '/^TAKUPOKE_UI_IMAGE (BEGIN|DATA|END) simulator-failure / {next} {print; fflush()}' "$@"
    else
        cat "$@"
    fi
}

capture_failed_simulator_screen() {
    local status="$1" device="$2" scratch="$3" test_log="${4:-}"
    # The enclosing timer publishes this marker before sending TERM on a deadline.
    if [[ "$status" == 143 && -n "${evidence_dir:-}" && -f "${TKPK_UI_TIMEOUT_MARKER:-}" ]]; then
        status=124
    fi
    if [[ "$status" != 0 && "$status" != 130 && "$status" != 143 &&
          -n "$device" && "$simulator_ci_failure_screen_attempted" == 0 ]]; then
        simulator_ci_failure_screen_attempted=1
        if [[ -f "$test_log" ]] && python3 -B tools/simulator_failure_screenshot.py --verify-log "$test_log"; then
            return 0
        fi
        python3 -B tools/simulator_failure_screenshot.py "$device" "$scratch" || true
    fi
}

start_simulator_ci_trace() {
    # $2 also receives the events, for decisions the runner makes from them. The job log alone gets
    # them otherwise: they never pass through a phase's own xcodebuild log.
    python3 -B tools/simulator_ci_trace.py "$1" ${2:+--events "$2"} &
    simulator_ci_trace_pid=$!
    # Runner load and memory once a minute while the simulator runs (2026-12-15 user decision).
    python3 -B tools/runner_load_log.py 60 &
    runner_load_log_pid=$!
}

stop_simulator_ci_trace() {
    if [[ -n "$simulator_ci_trace_pid" ]]; then
        kill -TERM "$simulator_ci_trace_pid" 2>/dev/null || true
        wait "$simulator_ci_trace_pid" || true
        simulator_ci_trace_pid=""
    fi
    if [[ -n "${runner_load_log_pid:-}" ]]; then
        kill -TERM "$runner_load_log_pid" 2>/dev/null || true
        wait "$runner_load_log_pid" || true
        runner_load_log_pid=""
    fi
}
