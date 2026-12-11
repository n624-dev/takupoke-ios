"""Wait for this run's required checks before publishing the locally built IPA."""
import argparse
import json
import os
import subprocess
import time
from release_waiver import ios26_counterpart, parse as parse_waiver, waivable_job
from ui_test_manifest import ALL_UI_REQUIRED_JOBS

REPOSITORY = "n624-dev/takupoke-ios"
WARNING_EVIDENCE_JOBS = {"Warning evidence / small-dark", "Warning evidence / small-dark-timetable",
                         "Warning evidence / large-light",
                         "Warning evidence / ipad-compatibility", "Warning evidence / permission-ios26",
                         "Warning evidence / permission-ios27"}
LOCALIZATION_JOB = "Localization checks"
NATIVE_LOCALIZATION_PREFIX = "native-localization / "
REQUIRED = (ALL_UI_REQUIRED_JOBS | WARNING_EVIDENCE_JOBS
            | {"Distribution tests", "Native PDF and recovery tests", LOCALIZATION_JOB})


def api(path, *, pages=False):
    args = ["gh", "api", "--header", "Cache-Control: no-cache"]
    if pages:
        args += ["--paginate", "--slurp"]
    return json.loads(subprocess.check_output(args + [path], text=True))


def check_snapshot(run, jobs, *, run_id, attempt, commit, waived=frozenset()):
    if (run.get("id") != run_id or run.get("run_attempt") != attempt
            or run.get("head_sha") != commit or run.get("head_branch") != "main"
            or run.get("repository", {}).get("full_name") != REPOSITORY
            or run.get("event") not in ("push", "workflow_dispatch")):
        raise ValueError("Publication checks belong to an unexpected run or commit")
    found = {}
    for job in jobs:
        name = job.get("name")
        if name not in REQUIRED:
            continue
        if name in found:
            raise ValueError("Duplicate required check: " + name)
        if (job.get("run_id") != run_id or job.get("run_attempt") != attempt
                or job.get("head_sha") != commit):
            raise ValueError("Required check belongs to another run, attempt or commit")
        found[name] = job
        if job.get("status") == "completed" and job.get("conclusion") != "success" and not waived:
            raise ValueError("Required check did not succeed: " + name)
    pending = sorted(name for name in REQUIRED
                     if name not in found or found[name].get("status") != "completed")
    return pending


def job_log(job_id):
    # gh 2.106+ refuses to print escape sequences without this flag; older gh lacks the flag.
    command = ["gh", "api", f"repos/{REPOSITORY}/actions/jobs/{job_id}/logs"]
    result = subprocess.run([*command, "--allow-escape-sequences"], capture_output=True,
                            text=True, errors="replace", timeout=120)
    if result.returncode != 0 and "unknown flag" in result.stderr:
        result = subprocess.run(command, capture_output=True, text=True, errors="replace", timeout=120)
    if result.returncode != 0:
        raise subprocess.CalledProcessError(result.returncode, command, result.stdout, result.stderr)
    return result.stdout


def require_waived(jobs, *, run_id, attempt, commit, waived, read_log=job_log):
    """Accept unsuccessful required checks only as the user's exact waiver allows."""
    by_name = {job.get("name"): job for job in jobs}
    accepted = {}

    def accept(job):
        if (job.get("run_id") != run_id or job.get("run_attempt") != attempt or job.get("head_sha") != commit):
            raise ValueError("A waived check belongs to another run, attempt or commit")
        def counterpart_log(test, name=job["name"]):
            counterpart = by_name.get(ios26_counterpart(name, test) or "")
            return (lambda: read_log(counterpart["id"])) if counterpart else None
        accepted[job["name"]] = waivable_job(job, read_log(job["id"]), waived, counterpart_log=counterpart_log)

    for name in sorted(REQUIRED):
        job = by_name[name]
        if job.get("conclusion") == "success":
            continue
        if name == LOCALIZATION_JOB and job.get("conclusion") == "skipped":
            natives = [item for item in jobs if item.get("name", "").startswith(NATIVE_LOCALIZATION_PREFIX)]
            if not natives:
                raise ValueError("Native localization checks are missing")
            for native in natives:
                if native.get("conclusion") != "success":
                    accept(native)
            continue
        accept(job)
    if not accepted:
        raise ValueError("A waiver was given but every required check succeeded; publish without it")
    for name, tests in sorted(accepted.items()):
        print(f"Waived by the user: {name}: {', '.join(tests)}", flush=True)
    return accepted


def wait_for_checks(run_id, attempt, commit, *, timeout=2400, interval=60,
                    read=api, clock=time.monotonic, sleep=time.sleep, waived=frozenset(), read_log=job_log):
    deadline = clock() + timeout
    previous = None
    while True:
        # Current run metadata also detects a newer rerun attempt.
        run = read(f"repos/{REPOSITORY}/actions/runs/{run_id}")
        pages = read(f"repos/{REPOSITORY}/actions/runs/{run_id}/attempts/{attempt}/jobs?per_page=100",
                     pages=True)
        jobs = [job for page in pages for job in page["jobs"]]
        pending = check_snapshot(run, jobs, run_id=run_id, attempt=attempt, commit=commit, waived=waived)
        if clock() > deadline:
            raise TimeoutError("Required publication checks timed out")
        if not pending:
            if waived and any(job.get("conclusion") != "success" for job in jobs if job.get("name") in REQUIRED):
                require_waived(jobs, run_id=run_id, attempt=attempt, commit=commit, waived=waived, read_log=read_log)
                return
            print("All required checks succeeded for this run, attempt and commit.", flush=True)
            return
        if pending != previous:
            print("Waiting for: " + ", ".join(pending), flush=True)
            previous = pending
        remaining = deadline - clock()
        if remaining <= 0:
            raise TimeoutError("Required publication checks timed out")
        sleep(min(interval, remaining))


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--timeout-seconds", type=int, default=2400)
    args = parser.parse_args()
    if (os.environ.get("GITHUB_REPOSITORY") != REPOSITORY
            or os.environ.get("GITHUB_REF") != "refs/heads/main"
            or os.environ.get("GITHUB_EVENT_NAME") not in ("push", "workflow_dispatch")):
        raise ValueError("Publication gate is restricted to the trusted main workflow")
    run_id = int(os.environ["GITHUB_RUN_ID"])
    attempt = int(os.environ["GITHUB_RUN_ATTEMPT"])
    commit = os.environ["GITHUB_SHA"]
    if run_id <= 0 or attempt <= 0 or len(commit) != 40 or any(c not in "0123456789abcdef" for c in commit):
        raise ValueError("Invalid publication context")
    waived = parse_waiver(commit, os.environ.get("TKPK_WAIVED_TESTS", ""), os.environ.get("TKPK_WAIVER_APPROVAL", ""))
    wait_for_checks(run_id, attempt, commit, timeout=args.timeout_seconds, waived=waived)


if __name__ == "__main__":
    main()
