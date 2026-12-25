"""Verify the reviewed fictional screenshot set for an exact iOS release commit."""
import argparse
from collections import Counter
from datetime import datetime
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import subprocess
import tempfile
import zipfile

from ui_test_manifest import (DARK_STANDARD_SIZE_TESTS, DUO_WARNING_TESTS, IPAD_WARNING_TESTS, LOCALIZATION_PROBES, MANUAL_CASES, SHARDS,
                              TIMETABLE_WARNING_TEST, WARNING_BOUNDARY_TESTS)
from ui_warning_evidence import (CATALOG, FILE_NAME, MANIFEST_SCHEMA, MAX_BYTES, TEXT_SIZE_OVERRIDES, TEXT_SIZES, checkpoints,
                                 SMALL_TIMETABLE_LANGUAGES, SMALL_TIMETABLE_PROFILE, bounded_label, checkpoint_applies,
                                 language_settings, png_dimensions, read_json, valid_native_locale)

REPO = "n624-dev/takupoke-ios"
ARTIFACTS = {
    **{f"ios-{version}-app-{shard}": (version, "iPhone 16") for version in (26, 27) for shard in SHARDS},
    **{f"ios-{version}-manual-{case}": (version, "iPhone 16") for version in (26, 27) for case in MANUAL_CASES},
    "small-dark": (26, "iPhone SE (3rd generation)"),
    "small-dark-timetable": (26, "iPhone SE (3rd generation)"),
    "large-light": (27, "iPhone 16 Pro Max"),
    "ipad-native": (27, "iPad (A16)"),
    "duo-inner": (27, "iPhone Duo"),
    "permission-ios26": (26, "iPhone 16"),
    "permission-ios27": (27, "iPhone 16"),
}
# The iPhone Duo job alone uses Xcode and iOS 27.3 (tools/ci_scope.py).
DEVICE_VERSIONS = {"iPhone Duo": "27.3"}

BACKGROUND_NOTIFICATION_ARTIFACTS = {
    f"localization-{version}-notification-background-{language}": (version, "iPhone 16", language)
    for version in (26, 27) for language in ("ja", "en")
}
SWITCH_LANGUAGE_PROBES = ("localization-settings", "localization-notification-language-change")
SWITCH_LANGUAGE_ARTIFACTS = {probe.replace("localization-", "localization-27-"): (27, "iPhone 16", "ja")
                             for probe in SWITCH_LANGUAGE_PROBES}
DEDICATED_NATIVE_PROBES = {
    **dict.fromkeys(BACKGROUND_NOTIFICATION_ARTIFACTS, "localization-notification-background"),
    **dict(zip(SWITCH_LANGUAGE_ARTIFACTS, SWITCH_LANGUAGE_PROBES)),
}
LOCALIZED_ARTIFACTS = {
    **{f"localization-{version}-screens-{language}": (version, "iPhone 16", language)
       for version in (26, 27) for language in ("ja", "en")},
    **{f"localization-{version}-errors-{partition}": (version, "iPhone 16", "en")
       for version in (26, 27) for partition in ("A", "B", "W1", "W2", "permission")},
    **{f"localization-{version}-manual-{case}": (version, "iPhone 16", "en")
       for version in (26, 27) for case in MANUAL_CASES},
    **{f"localization-27-ipad-{language}": (27, "iPad (A16)", language) for language in ("ja", "en")},
    "localization-27-fallback": (27, "iPhone 16", "fr"),
    "localization-27-pseudolanguage": (27, "iPhone SE (3rd generation)", "pseudo"),
    "localization-26-small-timetable": (26, "iPhone SE (3rd generation)", "en"),
    "localization-27-ipad-warning": (27, "iPad (A16)", "en"),
    **BACKGROUND_NOTIFICATION_ARTIFACTS,
    **SWITCH_LANGUAGE_ARTIFACTS,
}
SMALL_TIMETABLE_ARTIFACTS = {"ja": SMALL_TIMETABLE_PROFILE, "en": "localization-26-small-timetable"}


def gh(path, *, pages=False):
    args = ["gh", "api", "--header", "Cache-Control: no-cache"]
    if pages:
        args += ["--paginate", "--slurp"]
    return json.loads(subprocess.check_output(args + [path], text=True, timeout=45))


def evidence_name(group, attempt):
    return f"warning-evidence-{group}-attempt-{attempt}"


def carried_artifacts_allowed(jobs, started_at):
    """Whether screenshots of jobs carried over from an earlier attempt may stand for this attempt.

    Rerunning only the failed jobs keeps the other jobs' results, and their screenshots keep the
    earlier attempt's name (#237, 2026-12-21). GitHub lists a carried job under the new attempt,
    with the new attempt number but its original times, so it ended before the attempt started.
    This holds only when the attempt carried jobs over and every job it ran again succeeded, so
    each rerun job uploaded its own new screenshots."""
    def moment(value):
        try:
            return datetime.fromisoformat(value.replace("Z", "+00:00"))
        except (AttributeError, ValueError):
            return None

    start = moment(started_at)
    if start is None:
        return False
    carried, rerun = [], []
    for job in jobs:
        began, ended = moment(job.get("started_at")), moment(job.get("completed_at"))
        if began is not None and began >= start:
            rerun.append(job)
        elif ended is not None and ended < start and job.get("conclusion") == "success":
            carried.append(job)
        elif job.get("conclusion") != "skipped":
            return False  # Without clear times, only this attempt's own screenshots count.
    return bool(carried) and all(job.get("conclusion") in ("success", "skipped") for job in rerun)


def select_artifacts(pages, groups, attempt, *, carried=False):
    """Picks each group's screenshot artifact: this attempt's, or with `carried` the newest earlier one."""
    found = {}
    for page in pages:
        for item in page["artifacts"]:
            name = item["name"]
            for group in groups:
                prefix = f"warning-evidence-{group}-attempt-"
                if not name.startswith(prefix) or not name[len(prefix):].isdigit():
                    continue
                captured = int(name[len(prefix):])
                if not 0 < captured <= attempt or (captured < attempt and not carried):
                    continue
                if (group, captured) in found:
                    raise ValueError("Duplicate, expired or oversized screenshot evidence: " + name)
                found[group, captured] = item
    selected = {}
    for (group, captured), item in found.items():
        if group not in selected or captured > selected[group][2]:
            selected[group] = (item["name"], item, captured)
    # Only the screenshots that are used need to be intact; an older attempt's may have expired.
    for group, (name, item, captured) in selected.items():
        artifact_id = item["id"]
        if (item.get("expired") is not False or type(artifact_id) is not int or artifact_id <= 0
                or not 0 < item.get("size_in_bytes", 0) <= 96 * 1024 * 1024):
            raise ValueError("Duplicate, expired or oversized screenshot evidence: " + name)
        selected[group] = (name, artifact_id, captured)
    if missing := sorted(evidence_name(group, attempt) for group in groups if group not in selected):
        raise ValueError("Missing screenshot artifacts: " + ", ".join(missing))
    return selected


def validate_run(run, commit, run_id, attempt, waived=frozenset(), failure_allowed=False):
    # A user waiver or an iOS 26 twin (release_waiver.py) admits a failed attempt; its jobs are
    # checked separately.
    concluded = ("success", "failure") if waived or failure_allowed else ("success",)
    if (run.get("id") != run_id or run.get("run_attempt") != attempt or run.get("head_sha") != commit
            or run.get("path") != ".github/workflows/ios-release.yml"
            or run.get("repository", {}).get("full_name") != REPO or run.get("head_branch") != "main"
            or run.get("event") not in ("push", "workflow_dispatch")
            or run.get("status") != "completed" or run.get("conclusion") not in concluded):
        raise ValueError("Review must reference a successful, completed publication-workflow attempt for this main commit")


def inspect_archive(path, *, commit, run_id, attempt, major, expected_device="iPhone 16", profile="ja",
                    expected_tests=None, artifact_group=None, waived=frozenset(), covered=frozenset()):
    registered = checkpoints()
    # Tests that failed on iOS 27 and passed in their iOS 26 twin are excused on iOS 27 only.
    waived = frozenset(waived) | (frozenset(covered) if major == 27 else frozenset())
    waived_ids = {identifier for identifier, (test, _) in registered.items() if test in waived}
    expected_language = language_settings(profile)
    small_timetable_artifact = profile in SMALL_TIMETABLE_ARTIFACTS and artifact_group == SMALL_TIMETABLE_ARTIFACTS[profile]
    images = []
    digest = hashlib.sha256()
    with zipfile.ZipFile(path) as bundle:
        paths = {item.filename for item in bundle.infolist() if not item.is_dir()}
        if len(paths) != sum(not item.is_dir() for item in bundle.infolist()) or not paths or len(paths) > 250:
            raise ValueError("Invalid evidence artifact entries")
        for member in paths:
            segments = PurePosixPath(member).parts
            if len(segments) != 2 or any(part in (".", "..") or not FILE_NAME.fullmatch(part) for part in segments):
                raise ValueError("Unexpected member in fictional screenshot artifact")

        accounted, probed = set(), set()
        for name in sorted(paths):
            if not name.endswith("/manifest.json"):
                continue
            if bundle.getinfo(name).file_size > MAX_BYTES:
                raise ValueError("Screenshot manifest is unexpectedly large")
            raw = bundle.read(name)
            manifest = json.loads(raw)
            # Under a user waiver a failed phase is accepted when only waived tests' screens are missing.
            failed_phase = (bool(waived) and manifest.get("result") == "failed"
                            and set(manifest.get("missing", [None])) <= waived_ids)
            if (manifest.get("schemaVersion") != MANIFEST_SCHEMA or any(manifest.get(key) != value for key, value in expected_language.items()) or manifest.get("commit") != commit
                    or manifest.get("runID") != run_id or manifest.get("attempt") != attempt
                    or manifest.get("phase") != str(PurePosixPath(name).parent)
                    or (manifest.get("result") != "passed" and not failed_phase) or manifest.get("exportFailed")
                    or (manifest.get("missing") != [] and not failed_phase)
                    or manifest.get("iOS") != DEVICE_VERSIONS.get(expected_device, {26: "26.5", 27: "27.2"}[major])
                    or manifest.get("device") != expected_device or not manifest.get("runtimeBuild")
                    or manifest.get("sdk") != DEVICE_VERSIONS.get(expected_device, {26: "26.5", 27: "27.2"}[major])
                    or manifest.get("appearance") not in ("light", "dark")
                    or manifest.get("systemTextSize") not in TEXT_SIZES):
                raise ValueError("An evidence manifest is incomplete or belongs to another commit, attempt or environment")
            if expected_tests is not None:
                # An in-job retry writes its own manifest: each names some of the job's tests, no test twice.
                tests = manifest.get("tests")
                if not tests or not set(tests) <= set(expected_tests) or len(set(tests)) != len(tests) or probed & set(tests):
                    raise ValueError("A dedicated screenshot manifest belongs to another native probe")
                probed.update(tests)
            accounted.add(name)
            digest.update(name.encode("utf-8") + b"\0" + hashlib.sha256(raw).digest())
            seen = set()
            for capture in manifest["screenshots"]:
                identifier = capture["id"]
                if failed_phase and identifier == "failure-diagnostic" and capture.get("state") == "test-failure":
                    # The failure image is kept with its phase but is not a reviewed route.
                    member = str(PurePosixPath(name).with_name(capture.get("file", "")))
                    if (member not in paths or member in accounted or bundle.getinfo(member).file_size > MAX_BYTES
                            or capture.get("sha256") != hashlib.sha256(bundle.read(member)).hexdigest()):
                        raise ValueError("Failure diagnostic image missing or altered")
                    accounted.add(member)
                    continue
                if identifier not in registered or identifier in seen:
                    raise ValueError("Unexpected or repeated screenshot checkpoint")
                test, catalog_record = registered[identifier]
                if capture.get("test") != test or test not in manifest["tests"]:
                    raise ValueError("Screenshot not bound to its selected XCTest")
                if "captureProfile" in catalog_record and (
                        not small_timetable_artifact or not checkpoint_applies(catalog_record, manifest, profile)):
                    raise ValueError("Screenshot is outside its required capture profile")
                switched_language = catalog_record.get("nativeAppLanguage")
                if (not bounded_label(capture.get("label"))
                        or not valid_native_locale(profile, capture.get("nativeLocale"), switched_language)
                        or any(capture.get(key) != value for key, value in expected_language.items())):
                    raise ValueError("Screenshot lacks its observed label or belongs to another language environment")
                if any(capture.get(key) != value for key, value in catalog_record.items()):
                    raise ValueError("Screenshot does not match its route catalog entry")
                size = capture["textSize"]
                expected_size = TEXT_SIZE_OVERRIDES.get(identifier, manifest["systemTextSize"])
                if size != expected_size or capture.get("file") != f"{test}--{identifier}--{size}.png":
                    raise ValueError("Screenshot file does not match its checkpoint and size")
                member = str(PurePosixPath(name).with_name(capture["file"]))
                if member not in paths or member in accounted or bundle.getinfo(member).file_size > MAX_BYTES:
                    raise ValueError("Required screenshot PNG missing or oversized")
                data = bundle.read(member)
                element_crop = catalog_record.get("captureKind") == "element-crop"
                if (png_dimensions(data, element_crop=element_crop) != (capture.get("width"), capture.get("height"))
                        or capture.get("sha256") != hashlib.sha256(data).hexdigest()):
                    raise ValueError("Screenshot PNG and manifest disagree")
                seen.add(identifier)
                accounted.add(member)
                images.append((identifier, major, manifest["appearance"], manifest["systemTextSize"], expected_device, profile))
        if accounted != paths:
            raise ValueError("Screenshot artifact contains unexpected files or has no manifest")
    if expected_tests is not None:
        if not set(expected_tests) - waived <= probed:
            raise ValueError("A dedicated screenshot artifact lacks one of its native tests")
        required = {identifier for identifier, (test, entry) in registered.items() if test in expected_tests
                    and test not in waived and ("captureProfile" not in entry or small_timetable_artifact)}
        if {item[0] for item in images} - waived_ids != required:
            raise ValueError("A dedicated screenshot artifact lacks a registered native checkpoint")
    return digest.hexdigest(), images


def check_coverage(images, waived=frozenset(), covered=frozenset()):
    images = set(images)
    required = set(read_json(CATALOG)["requiredCheckpoints"])
    registered = checkpoints()
    absent = required - registered.keys()
    ipad = {identifier for identifier, (test, _) in registered.items() if test in IPAD_WARNING_TESTS}
    duo = {identifier for identifier, (test, _) in registered.items() if test in DUO_WARNING_TESTS}
    exceptions = {
        test: (version, environment, size, device, language)
        for group, version, environment, size, device, language in (
            ("localization-fallback", 27, "light", "large", "iPhone 16", "fr"),
            ("localization-pseudolanguage", 27, "light", "accessibility-large", "iPhone SE (3rd generation)", "pseudo"),
            ("localization-settings", 27, "light", "large", "iPhone 16", "ja"),
            ("localization-notification-language-change", 27, "light", "large", "iPhone 16", "ja"),
        )
        for test in LOCALIZATION_PROBES[group]
    }
    ipad.update(identifier for identifier, (test, _) in registered.items()
                         if test in LOCALIZATION_PROBES["localization-ipad"])
    standard = required - absent - ipad - duo - {identifier for identifier, (test, entry) in registered.items()
                                                        if test in exceptions or "captureProfile" in entry}
    missing = sorted(f"{identifier}/{language}/iOS {major}" for identifier in standard
                     for language in ("ja", "en") for major in (26, 27)
                     if (identifier, major, "light", "large", "iPhone 16", language) not in images)
    missing += sorted(f"{identifier}/{language}/iPad" for identifier in ipad
                      for language in ("ja", "en")
                      if (identifier, 27, "light", "large", "iPad (A16)", language) not in images)
    # The Duo job runs in Japanese only; the same pane is checked in both languages on iPad.
    missing += sorted(f"{identifier}/ja/iPhone Duo inner display" for identifier in duo
                      if (identifier, 27, "light", "large", "iPhone Duo", "ja") not in images)
    missing += sorted(f"{identifier}/{exceptions[test][-1]}" for identifier, (test, _) in registered.items()
                      if test in exceptions and (identifier, *exceptions[test]) not in images)
    for profile, appearance, size, cases in (
        ("small-dark", "dark", "accessibility-large", WARNING_BOUNDARY_TESTS),
        ("large-light", "light", "extra-extra-extra-large", WARNING_BOUNDARY_TESTS),
        (SMALL_TIMETABLE_PROFILE, "dark", "large", DARK_STANDARD_SIZE_TESTS),
    ):
        os_version, device = ARTIFACTS[profile]
        for identifier, (test, _) in registered.items():
            # The English dark job checks only the week warnings.
            languages = SMALL_TIMETABLE_LANGUAGES if profile == SMALL_TIMETABLE_PROFILE and test == TIMETABLE_WARNING_TEST else ("ja",)
            for language in languages:
                if test in cases and (identifier, os_version, appearance, size, device, language) not in images:
                    missing.append(f"{identifier}/{profile}/{language}")
    unreviewed = sorted(item for item in missing if registered.get(item.split("/", 1)[0], ("",))[0] in waived)
    if unreviewed:
        print("Not reviewed under the user's waiver: " + ", ".join(unreviewed), flush=True)
    twin_only = sorted(item for item in missing if item not in unreviewed and item.endswith("/iOS 27")
                       and registered.get(item.split("/", 1)[0], ("",))[0] in covered)
    if twin_only:
        print("Not reviewed on iOS 27 (failed there, passed in its iOS 26 twin): " + ", ".join(twin_only), flush=True)
    missing = [item for item in missing if item not in unreviewed and item not in twin_only]
    if absent or missing:
        raise ValueError("Screenshot verification is incomplete. Missing route or native capture: "
                         + ", ".join(sorted(absent) + missing))


def review_digest(commit, run_id, attempt, read=gh, waived=frozenset(), read_log=None):
    base = f"repos/{REPO}/actions"
    run = read(f"{base}/runs/{run_id}")
    validate_run(run, commit, run_id, attempt, waived, failure_allowed=True)
    by_twin = {}
    if run.get("conclusion") != "success":
        from release_gate import REQUIRED, job_log, require_waived
        jobs = [job for page in read(f"{base}/runs/{run_id}/attempts/{attempt}/jobs?per_page=100", pages=True)
                for job in page["jobs"]]
        if any(job.get("conclusion") != "success" for job in jobs if job.get("name") in REQUIRED):
            require_waived(jobs, run_id=run_id, attempt=attempt, commit=commit, waived=waived,
                           read_log=read_log or job_log, covered_out=by_twin)
        elif not waived:
            validate_run(run, commit, run_id, attempt)
    covered = frozenset(test for tests in by_twin.values() for test in tests)
    pages = read(f"{base}/runs/{run_id}/artifacts?per_page=100", pages=True)
    contexts = {group: (*context, "ja", group) for group, context in ARTIFACTS.items()}
    contexts.update({group: (*context, group) for group, context in LOCALIZED_ARTIFACTS.items()})
    dedicated = {group: LOCALIZATION_PROBES[probe] for group, probe in DEDICATED_NATIVE_PROBES.items()}
    dedicated.update({SMALL_TIMETABLE_ARTIFACTS["ja"]: DARK_STANDARD_SIZE_TESTS,
                      SMALL_TIMETABLE_ARTIFACTS["en"]: (TIMETABLE_WARNING_TEST,)})
    carried = attempt > 1 and carried_artifacts_allowed(
        [job for page in read(f"{base}/runs/{run_id}/attempts/{attempt}/jobs?per_page=100", pages=True) for job in page["jobs"]],
        run.get("run_started_at"))
    selected = select_artifacts(pages, contexts, attempt, carried=carried)
    expected = {name: contexts[group] for group, (name, _, _) in selected.items()}
    by_name = {name: artifact_id for name, artifact_id, _ in selected.values()}
    attempts = {name: captured for name, _, captured in selected.values()}
    dedicated_tests = {name: dedicated[group] for group, (name, _, _) in selected.items() if group in dedicated}
    evidence = {}
    images = []
    with tempfile.TemporaryDirectory(prefix="owned-ui-evidence-") as directory:
        path = Path(directory) / "evidence.zip"
        for name, artifact_id in sorted(by_name.items()):
            with path.open("wb") as output:
                subprocess.run(["gh", "api", f"{base}/artifacts/{artifact_id}/zip"], check=True,
                               stdout=output, timeout=60)
            major, device, profile, group = expected[name]
            digest, observed = inspect_archive(path, commit=commit, run_id=run_id, attempt=attempts[name],
                                               major=major, expected_device=device, profile=profile,
                                               expected_tests=dedicated_tests.get(name), artifact_group=group,
                                               waived=waived, covered=covered)
            evidence[name] = digest
            images.extend(observed)
            path.unlink()
    check_coverage(images, waived, covered)
    if duplicates := [entry[0] for entry, count in Counter(images).items() if count > 1]:
        raise ValueError("Ambiguous screenshot evidence: " + ", ".join(sorted(duplicates)))
    return hashlib.sha256(json.dumps(evidence, sort_keys=True).encode("utf-8")).hexdigest()


def require_review_receipts(commit, run_id, attempt, digest, codex, user):
    evidence = f"{commit} {run_id}.{attempt} {digest}"
    # The first reviewer is Codex; while Codex is unavailable the user chose Claude (2026-12-10).
    # The workflow input keeps its name. The user's own approval is always required.
    if codex not in ("Codex approved " + evidence, "Claude approved " + evidence) or user != "User approved " + evidence:
        raise ValueError("Exact, separate Codex and user visual-review approvals are required for these screenshots")


def require_release_review(commit, environment=os.environ):
    if not environment.get("TKPK_CODEX_REVIEW") or not environment.get("TKPK_USER_REVIEW"):
        raise ValueError("Both visual approval inputs must be filled explicitly")
    run_id = int(environment["TKPK_REVIEW_RUN"])
    attempt = int(environment["TKPK_REVIEW_ATTEMPT"])
    if min(run_id, attempt) < 1:
        raise ValueError("An exact review run and attempt are required")
    from release_waiver import parse as parse_waiver
    waived = parse_waiver(commit, environment.get("TKPK_WAIVED_TESTS", ""), environment.get("TKPK_WAIVER_APPROVAL", ""))
    digest = review_digest(commit, run_id, attempt, waived=waived)
    require_review_receipts(commit, run_id, attempt, digest,
                            environment["TKPK_CODEX_REVIEW"], environment["TKPK_USER_REVIEW"])
    print("Verified both direct visual-review attestations for screenshot SHA-256 " + digest)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--commit", default=os.environ.get("GITHUB_SHA"))
    parser.add_argument("--run", required=True, type=int)
    parser.add_argument("--attempt", required=True, type=int)
    parser.add_argument("--waived-tests", default="", help="Comma-separated tests the user waived for this commit")
    parser.add_argument("--waiver-approval", default="", help="The user's exact waiver approval text")
    args = parser.parse_args()
    if not args.commit or len(args.commit) != 40 or any(c not in "0123456789abcdef" for c in args.commit):
        parser.error("An exact source commit is required")
    if min(args.run, args.attempt) < 1:
        parser.error("An exact review run and attempt are required")
    from release_waiver import parse as parse_waiver
    waived = parse_waiver(args.commit, args.waived_tests, args.waiver_approval)
    digest = review_digest(args.commit, args.run, args.attempt, waived=waived)
    print("Verified screenshot evidence SHA-256 " + digest)


if __name__ == "__main__":
    main()
