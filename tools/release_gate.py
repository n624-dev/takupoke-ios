"""Publish only after a completed run of this workflow passed every required check for this commit.

The publishing dispatch does not repeat the checks: it reuses the reviewed run (TKPK_REVIEW_RUN and
TKPK_REVIEW_ATTEMPT), which must be the latest attempt of a completed main run of the same workflow
file at the same commit, so it tested exactly the source being published.

TKPK_OWNER_OVERRIDE (2026-12-16 owner decision) is the owner's exception: the exact text
"Owner override <tested commit> <run>.<attempt>" publishes that run's tested source without the
required-check and screenshot-review gates, from a later main commit that changes only release tooling.
"""
import json
import os
import re
import subprocess
from release_waiver import failed_tests, ios26_counterpart, ios26_twin, manual_failed_tests, MANUAL_JOB, parse as parse_waiver, twin_passed, waivable_job
from ui_test_manifest import ALL_UI_REQUIRED_JOBS

REPOSITORY = "n624-dev/takupoke-ios"
WARNING_EVIDENCE_JOBS = {"Warning evidence / small-dark", "Warning evidence / small-dark-timetable",
                         "Warning evidence / large-light",
                         "Warning evidence / ipad-native", "Warning evidence / duo-inner",
                         "Warning evidence / permission-ios26",
                         "Warning evidence / permission-ios27"}
LOCALIZATION_JOB = "Localization checks"
NATIVE_LOCALIZATION_PREFIX = "native-localization / "
# "Full suite" runs only when tools/ci_scope.py scheduled every check (2026-12-19 user decision),
# so a run that tested only the checks a change could affect cannot be published.
FULL_SUITE_JOB = "Full suite"
REQUIRED = (ALL_UI_REQUIRED_JOBS | WARNING_EVIDENCE_JOBS
            | {"Distribution tests", "Native PDF and recovery tests", LOCALIZATION_JOB, FULL_SUITE_JOB})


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
        # iOS 27 jobs with an iOS 26 twin and the localization summary are judged by require_waived.
        if (job.get("status") == "completed" and job.get("conclusion") != "success" and not waived
                and ios26_twin(name) is None and name != LOCALIZATION_JOB):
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


def require_waived(jobs, *, run_id, attempt, commit, waived, read_log=job_log, covered_out=None):
    """Accept unsuccessful required checks only as the user's exact waiver allows."""
    by_name = {job.get("name"): job for job in jobs}
    accepted = {}

    covered_by_twin = {}

    def accept(job):
        if (job.get("run_id") != run_id or job.get("run_attempt") != attempt or job.get("head_sha") != commit):
            raise ValueError("A waived check belongs to another run, attempt or commit")
        def counterpart_log(test, name=job["name"]):
            counterpart = by_name.get(ios26_counterpart(name, test) or "")
            return (lambda: read_log(counterpart["id"])) if counterpart else None
        log = read_log(job["id"])
        covered = frozenset()
        twin = by_name.get(ios26_twin(job["name"]) or "")
        if twin is not None:
            if twin.get("run_id") != run_id or twin.get("run_attempt") != attempt or twin.get("head_sha") != commit:
                raise ValueError("The iOS 26 twin belongs to another run, attempt or commit: " + twin.get("name", "?"))
            covered = twin_passed(job["name"], twin, read_log(twin["id"]))
        if not waived and not covered:
            raise ValueError("Required check did not succeed: " + job["name"])
        # The iOS 27 job must still have run every selected case with only its UI test step failing;
        # a runner, simulator, timeout or other step failure is never covered by the twin.
        tests = waivable_job(job, log, waived, counterpart_log=counterpart_log, covered=covered)
        manual = MANUAL_JOB.fullmatch(job["name"])
        allowed = frozenset(waived) | covered
        details = {}
        failed = (manual_failed_tests(log, manual[1], allowed, details) if manual
                  else failed_tests(log, allowed, details))
        twin_failures = sorted(set(failed) & covered)
        # A covered failure must also have failed its deferred retry, unless the runner logged
        # that it skipped this case's retry (too many cases or too close to a deadline, ui_retry.py).
        if unretried := [t for t in twin_failures
                         if t not in details["retried"] and t not in details["retry_skipped"]]:
            raise ValueError(f"{job['name']}: a failure without its retry is not covered: " + ", ".join(unretried))
        if twin_failures:
            covered_by_twin[job["name"]] = twin_failures
        if tests:
            accepted[job["name"]] = tests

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
    if waived and not accepted:
        raise ValueError("A waiver was given but no required check needed it; publish without it")
    if covered_out is not None:
        covered_out.update(covered_by_twin)
    for name, tests in sorted(covered_by_twin.items()):
        print(f"iOS 27 failure covered by its iOS 26 twin: {name}: {', '.join(tests)}", flush=True)
    for name, tests in sorted(accepted.items()):
        print(f"Waived by the user: {name}: {', '.join(tests)}", flush=True)
    return accepted


WORKFLOW_PATH = ".github/workflows/ios-release.yml"


def verify_reviewed_run(run_id, attempt, commit, *, read=api, waived=frozenset(), read_log=job_log):
    """Accept the completed reviewed run only when its required checks passed or the exact waiver covers them."""
    run = read(f"repos/{REPOSITORY}/actions/runs/{run_id}")
    if run.get("path") != WORKFLOW_PATH or run.get("status") != "completed":
        raise ValueError("Publication checks must come from a completed run of the release workflow")
    pages = read(f"repos/{REPOSITORY}/actions/runs/{run_id}/attempts/{attempt}/jobs?per_page=100", pages=True)
    jobs = [job for page in pages for job in page["jobs"]]
    pending = check_snapshot(run, jobs, run_id=run_id, attempt=attempt, commit=commit, waived=waived)
    if pending:
        raise ValueError("Required checks are missing or unfinished in the reviewed run: " + ", ".join(pending))
    if any(job.get("conclusion") != "success" for job in jobs if job.get("name") in REQUIRED):
        require_waived(jobs, run_id=run_id, attempt=attempt, commit=commit, waived=waived, read_log=read_log)
        return
    print(f"All required checks succeeded in run {run_id} attempt {attempt} for {commit}.", flush=True)


# A later main commit may add only these files to the tested commit, so the app source stays identical.
OVERRIDE_FILES = {".github/workflows/ios-release.yml", "tools/release_gate.py", "tools/publish.py",
                  # Sets the version and build numbers, checks the IPA and writes the Source; no app code.
                  "tools/release.py", "tests/test_distribution.py",
                  "tests/test_release_gate.py", "tests/test-catalog.json"}
OVERRIDE_FOLDERS = ("docs/",)


def verify_owner_override(run_id, attempt, commit, override, *, read=api):
    """Accept the owner's exception only for the latest attempt of a completed run of a tooling-only ancestor."""
    match = re.fullmatch(r"Owner override ([0-9a-f]{40}) ([1-9][0-9]*)\.([1-9][0-9]*)", override)
    if not match or int(match[2]) != run_id or int(match[3]) != attempt:
        raise ValueError("The owner override must be: Owner override <tested commit> <run>.<attempt>")
    source = match[1]
    run = read(f"repos/{REPOSITORY}/actions/runs/{run_id}")
    if (run.get("path") != WORKFLOW_PATH or run.get("status") != "completed" or run.get("head_sha") != source
            or run.get("head_branch") != "main" or run.get("run_attempt") != attempt
            or run.get("repository", {}).get("full_name") != REPOSITORY):
        raise ValueError("The owner override needs the latest attempt of a completed main run at the tested commit")
    if source != commit:
        comparison = read(f"repos/{REPOSITORY}/compare/{source}...{commit}")
        files = comparison.get("files", [])
        if comparison.get("status") != "ahead" or comparison.get("behind_by") != 0 or len(files) >= 300:
            raise ValueError("The publishing commit must be a direct descendant of the tested commit")
        names = {name for item in files for name in (item["filename"], item.get("previous_filename")) if name}
        if outside := sorted(name for name in names
                             if name not in OVERRIDE_FILES and not name.startswith(OVERRIDE_FOLDERS)):
            raise ValueError("The owner override cannot publish source changes made after the tested run: "
                             + ", ".join(outside))
    pages = read(f"repos/{REPOSITORY}/actions/runs/{run_id}/attempts/{attempt}/jobs?per_page=30", pages=True)
    jobs = [job for page in pages for job in page["jobs"]]
    for job in sorted(jobs, key=lambda item: item.get("name", "")):
        if job.get("name") in REQUIRED and job.get("conclusion") != "success":
            print(f"Owner override accepts: {job['name']}: {job.get('conclusion')}", flush=True)
    print(f"Owner override: publishing the source of {source} tested in run {run_id} attempt {attempt}.",
          flush=True)
    return source


def positive_integer(value):
    if not value.isdigit() or int(value) <= 0:
        raise ValueError("An exact reviewed run and attempt are required")
    return int(value)


def main():
    if (os.environ.get("GITHUB_REPOSITORY") != REPOSITORY
            or os.environ.get("GITHUB_REF") != "refs/heads/main"
            or os.environ.get("GITHUB_EVENT_NAME") != "workflow_dispatch"):
        raise ValueError("Publication gate is restricted to the trusted main workflow")
    current = positive_integer(os.environ.get("GITHUB_RUN_ID", ""))
    run_id = positive_integer(os.environ.get("TKPK_REVIEW_RUN", ""))
    attempt = positive_integer(os.environ.get("TKPK_REVIEW_ATTEMPT", ""))
    commit = os.environ.get("GITHUB_SHA", "")
    if run_id == current or len(commit) != 40 or any(c not in "0123456789abcdef" for c in commit):
        raise ValueError("Invalid publication context")
    if override := os.environ.get("TKPK_OWNER_OVERRIDE", ""):
        if os.environ.get("TKPK_WAIVED_TESTS") or os.environ.get("TKPK_WAIVER_APPROVAL"):
            raise ValueError("The owner override replaces the waiver; leave the waiver inputs empty")
        verify_owner_override(run_id, attempt, commit, override)
        return
    waived = parse_waiver(commit, os.environ.get("TKPK_WAIVED_TESTS", ""), os.environ.get("TKPK_WAIVER_APPROVAL", ""))
    verify_reviewed_run(run_id, attempt, commit, waived=waived)


if __name__ == "__main__":
    main()
