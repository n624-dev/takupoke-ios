"""Publication checks use synthetic Actions responses, never real requests."""
import copy
import os
from pathlib import Path
import subprocess
import sys
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "tools"))
import release_gate as gate
import ui_test_manifest as manifest


class ReleaseGateTests(unittest.TestCase):
    def setUp(self):
        self.context = dict(run_id=123, attempt=2, commit="a" * 40)
        self.run = dict(id=123, run_attempt=2, head_sha="a" * 40, head_branch="main",
                        event="push", repository=dict(full_name=gate.REPOSITORY))
        self.jobs = [dict(name=name, run_id=123, run_attempt=2, head_sha="a" * 40,
                          status="completed", conclusion="success") for name in sorted(gate.REQUIRED)]

    def snapshot(self):
        return gate.check_snapshot(self.run, self.jobs, **self.context)

    def test_all_required_jobs_succeed_while_release_itself_is_running(self):
        self.jobs.append(dict(name="Build and publish AltStore release", status="in_progress"))
        self.assertEqual(self.snapshot(), [])

    def test_all_four_manual_group_checks_reject_borrowed_source_or_attempt(self):
        self.assertEqual(len(manifest.MANUAL_REQUIRED_JOBS),4)
        for name in manifest.MANUAL_REQUIRED_JOBS:
            for key,value in (("run_id",999),("run_attempt",1),("head_sha","b"*40)):
                changed=copy.deepcopy(self.jobs)
                next(job for job in changed if job["name"]==name)[key]=value
                with self.subTest(name=name,key=key),self.assertRaisesRegex(ValueError,"another run"):
                    gate.check_snapshot(self.run,changed,**self.context)

    def test_missing_and_running_jobs_wait(self):
        missing = self.jobs.pop()["name"]
        self.jobs[0].update(status="in_progress", conclusion=None)
        self.assertEqual(self.snapshot(), sorted([missing, self.jobs[0]["name"]]))

    def test_each_required_job_is_individually_required(self):
        for index, job in enumerate(self.jobs):
            with self.subTest(name=job["name"]):
                remaining = self.jobs[:index] + self.jobs[index + 1:]
                self.assertEqual(gate.check_snapshot(self.run, remaining, **self.context), [job["name"]])
                failed = copy.deepcopy(self.jobs)
                failed[index]["conclusion"] = "failure"
                for number, item in enumerate(failed):
                    item.setdefault("id", 1000 + number)
                if gate.ios26_twin(job["name"]) is None and job["name"] != gate.LOCALIZATION_JOB:
                    with self.assertRaisesRegex(ValueError, "did not succeed"):
                        gate.check_snapshot(self.run, failed, **self.context)
                    continue
                # iOS 27 jobs with an iOS 26 twin and the localization summary are judged from logs:
                # without a passing twin result or a waiver they are still rejected.
                self.assertEqual(gate.check_snapshot(self.run, failed, **self.context), [])
                with self.assertRaisesRegex(ValueError, "did not succeed"):
                    gate.require_waived(failed, run_id=self.context["run_id"], attempt=self.context["attempt"],
                                        commit=self.context["commit"], waived=frozenset(), read_log=lambda _: "")

    def test_unsuccessful_completion_is_never_accepted(self):
        for conclusion in ["failure", "cancelled", "timed_out", "skipped", "neutral", None]:
            with self.subTest(conclusion=conclusion):
                self.jobs[0]["conclusion"] = conclusion
                with self.assertRaisesRegex(ValueError, "did not succeed"):
                    self.snapshot()

    def test_run_commit_attempt_branch_repository_and_event_are_checked(self):
        for key, value in [("id", 999), ("run_attempt", 3), ("head_sha", "b" * 40),
                           ("head_branch", "feature"), ("event", "pull_request"),
                           ("repository", {"full_name": "fictional/other"})]:
            with self.subTest(key=key):
                altered = self.run | {key: value}
                with self.assertRaisesRegex(ValueError, "unexpected run"):
                    gate.check_snapshot(altered, self.jobs, **self.context)

    def test_job_metadata_must_match_the_same_attempt_and_commit(self):
        for key, value in [("run_id", 999), ("run_attempt", 1), ("head_sha", "b" * 40)]:
            jobs = copy.deepcopy(self.jobs)
            jobs[0][key] = value
            with self.subTest(key=key), self.assertRaisesRegex(ValueError, "another run"):
                gate.check_snapshot(self.run, jobs, **self.context)

    def test_duplicate_job_is_rejected(self):
        self.jobs.append(self.jobs[0].copy())
        with self.assertRaisesRegex(ValueError, "Duplicate"):
            self.snapshot()

    def test_manual_main_run_is_allowed(self):
        self.run["event"] = "workflow_dispatch"
        self.assertEqual(self.snapshot(), [])

    def reviewed(self, *, run=None, jobs=None, waived=frozenset(), read_log=None):
        calls = []
        run = dict(self.run, path=gate.WORKFLOW_PATH, status="completed") if run is None else run
        jobs = self.jobs if jobs is None else jobs
        def read(path, *, pages=False):
            calls.append((path, pages))
            return [{"jobs": jobs[:1]}, {"jobs": jobs[1:]}] if pages else run
        gate.verify_reviewed_run(123, 2, "a" * 40, read=read, waived=waived,
                                 read_log=read_log or (lambda job_id: self.fail("no log expected")))
        return calls

    def test_reviewed_run_is_read_once_with_its_attempt_jobs_and_all_pages(self):
        calls = self.reviewed()
        self.assertEqual(calls, [(f"repos/{gate.REPOSITORY}/actions/runs/123", False),
                                 (f"repos/{gate.REPOSITORY}/actions/runs/123/attempts/2/jobs?per_page=100", True)])

    def test_reviewed_run_must_be_a_completed_run_of_the_release_workflow(self):
        complete = dict(self.run, path=gate.WORKFLOW_PATH, status="completed")
        for key, value in (("status", "in_progress"), ("path", ".github/workflows/other.yml"),
                           ("head_sha", "b" * 40), ("run_attempt", 3), ("head_branch", "feature")):
            with self.subTest(key=key), self.assertRaises(ValueError):
                self.reviewed(run=complete | {key: value})

    def test_reviewed_run_never_waits_for_missing_or_unfinished_checks(self):
        for change in ("missing", "running"):
            jobs = copy.deepcopy(self.jobs)
            if change == "missing":
                jobs.pop()
            else:
                jobs[0].update(status="in_progress", conclusion=None)
            with self.subTest(change=change), self.assertRaisesRegex(ValueError, "missing or unfinished"):
                self.reviewed(jobs=jobs)

    def test_reviewed_run_failure_needs_the_exact_waiver(self):
        jobs = copy.deepcopy(self.jobs)
        jobs[0]["conclusion"] = "failure"
        with self.assertRaisesRegex(ValueError, "did not succeed"):
            self.reviewed(jobs=jobs)
        with patch.object(gate, "require_waived") as waived:
            self.reviewed(jobs=jobs, waived=frozenset({"testFictional"}))
        waived.assert_called_once()
        self.assertEqual(waived.call_args.kwargs["run_id"], 123)
        self.assertEqual(waived.call_args.kwargs["attempt"], 2)

    def test_api_failure_aborts_instead_of_allowing_publication(self):
        def read(*args, **kwargs):
            raise subprocess.CalledProcessError(1, ["gh", "api"])
        with self.assertRaises(subprocess.CalledProcessError):
            gate.verify_reviewed_run(123, 2, "a" * 40, read=read)

    def test_job_log_allows_escape_sequences_and_falls_back_for_older_gh(self):
        calls = []

        def run(command, **_):
            calls.append(command)
            if "--allow-escape-sequences" in command:
                return subprocess.CompletedProcess(command, 1, "", "unknown flag: --allow-escape-sequences")
            return subprocess.CompletedProcess(command, 0, "\x1b[31mlog\n", "")

        with patch.object(gate.subprocess, "run", side_effect=run):
            self.assertEqual(gate.job_log(7), "\x1b[31mlog\n")
        self.assertEqual(calls[0][-1], "--allow-escape-sequences")
        self.assertNotIn("--allow-escape-sequences", calls[1])

    def test_job_log_failure_is_raised(self):
        failed = subprocess.CompletedProcess([], 1, "", "the response contains terminal escape sequences")
        with patch.object(gate.subprocess, "run", return_value=failed) as run:
            with self.assertRaises(subprocess.CalledProcessError):
                gate.job_log(7)
        self.assertEqual(run.call_count, 1)

    def test_cli_rejects_untrusted_context_without_api_calls(self):
        trusted = {"GITHUB_REPOSITORY": gate.REPOSITORY, "GITHUB_REF": "refs/heads/main",
                   "GITHUB_EVENT_NAME": "workflow_dispatch", "GITHUB_RUN_ID": "900",
                   "GITHUB_SHA": "a" * 40, "TKPK_REVIEW_RUN": "123", "TKPK_REVIEW_ATTEMPT": "2"}
        for change, message in (({}, None), ({"GITHUB_EVENT_NAME": "push"}, "trusted main"),
                                ({"GITHUB_REF": "refs/heads/feature"}, "trusted main"),
                                ({"TKPK_REVIEW_RUN": ""}, "reviewed run"),
                                ({"TKPK_REVIEW_ATTEMPT": "0"}, "reviewed run"),
                                ({"TKPK_REVIEW_RUN": "900"}, "Invalid"),
                                ({"GITHUB_SHA": "A" * 40}, "Invalid")):
            environment = trusted | change
            with self.subTest(change=change), patch.dict(os.environ, environment, clear=True), \
                    patch.object(gate, "verify_reviewed_run") as verify, \
                    patch.object(sys, "argv", ["release_gate.py"]):
                if message is None:
                    gate.main()
                    verify.assert_called_once_with(123, 2, "a" * 40, waived=frozenset())
                else:
                    with self.assertRaisesRegex(ValueError, message):
                        gate.main()
                    verify.assert_not_called()


class OwnerOverrideTests(unittest.TestCase):
    """2026-12-16 owner decision: publish a tested run's source without the check and review gates."""

    def setUp(self):
        self.source, self.commit = "a" * 40, "b" * 40
        self.override = f"Owner override {self.source} 123.2"
        self.run = dict(id=123, run_attempt=2, head_sha=self.source, head_branch="main", status="completed",
                        path=gate.WORKFLOW_PATH, repository=dict(full_name=gate.REPOSITORY))
        self.files = [dict(filename="tools/release_gate.py"), dict(filename="docs/distribution.md")]
        self.jobs = [dict(name="Application iOS 26 UI B", conclusion="failure")]

    def read(self, path, *, pages=False):
        if path.endswith("/runs/123"):
            return self.run
        if "/compare/" in path:
            self.assertTrue(path.endswith(f"/compare/{self.source}...{self.commit}"))
            return dict(status="ahead", behind_by=0, files=self.files)
        self.assertTrue(pages)
        self.assertEqual(path, f"repos/{gate.REPOSITORY}/actions/runs/123/attempts/2/jobs?per_page=30")
        return [dict(jobs=self.jobs)]

    def verify(self, override=None, commit=None):
        return gate.verify_owner_override(123, 2, commit or self.commit, override or self.override, read=self.read)

    def test_failed_checks_are_reported_but_accepted_for_a_tooling_only_descendant(self):
        with patch("builtins.print") as printed:
            self.assertEqual(self.verify(), self.source)
        self.assertIn("Application iOS 26 UI B: failure", str(printed.call_args_list))
        self.assertEqual(self.verify(commit=self.source), self.source)

    def test_text_must_name_the_exact_tested_commit_run_and_attempt(self):
        for text in ("", "Owner override", f"Owner override {self.source} 123.1",
                     f"Owner override {self.source} 124.2", f"owner override {self.source} 123.2",
                     f"Owner override {'A' * 40} 123.2", self.override + " "):
            with self.subTest(text=text), self.assertRaisesRegex(ValueError, "must be"):
                gate.verify_owner_override(123, 2, self.commit, text, read=self.read)
        with self.assertRaisesRegex(ValueError, "latest attempt"):
            self.verify(override=f"Owner override {self.commit} 123.2")

    def test_run_must_be_the_completed_latest_main_attempt_of_the_release_workflow(self):
        for key, value in (("status", "in_progress"), ("path", "x.yml"), ("head_branch", "feature"),
                           ("run_attempt", 3), ("repository", dict(full_name="other/repo"))):
            self.setUp()
            self.run[key] = value
            with self.subTest(key=key), self.assertRaisesRegex(ValueError, "latest attempt"):
                self.verify()

    def test_app_source_changes_after_the_tested_run_are_refused(self):
        for files in ([dict(filename="Takupoke/App.swift")],
                      [dict(filename="tools/publish.py", previous_filename="tools/build-ios.sh")],
                      [dict(filename="docs/a.md")] * 300):
            self.files = files
            with self.subTest(files=files[:1]), self.assertRaises(ValueError):
                self.verify()

    def test_cli_uses_the_override_instead_of_the_checks_and_refuses_a_waiver_with_it(self):
        trusted = {"GITHUB_REPOSITORY": gate.REPOSITORY, "GITHUB_REF": "refs/heads/main",
                   "GITHUB_EVENT_NAME": "workflow_dispatch", "GITHUB_RUN_ID": "900",
                   "GITHUB_SHA": self.commit, "TKPK_REVIEW_RUN": "123", "TKPK_REVIEW_ATTEMPT": "2",
                   "TKPK_OWNER_OVERRIDE": self.override}
        with patch.dict(os.environ, trusted, clear=True), patch.object(gate, "verify_reviewed_run") as checks, \
                patch.object(gate, "verify_owner_override") as owner:
            gate.main()
        owner.assert_called_once_with(123, 2, self.commit, self.override)
        checks.assert_not_called()
        with patch.dict(os.environ, trusted | {"TKPK_WAIVED_TESTS": "x"}, clear=True), \
                patch.object(gate, "verify_owner_override") as owner, self.assertRaisesRegex(ValueError, "waiver"):
            gate.main()
        owner.assert_not_called()


if __name__ == "__main__":
    unittest.main()
