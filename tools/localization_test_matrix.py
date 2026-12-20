"""Strict localization test jobs shared by the stacked PR and publication workflows."""
import argparse
import json

from review_ui_warning_evidence import DEDICATED_NATIVE_PROBES, LOCALIZED_ARTIFACTS
from ui_test_manifest import MANUAL_GROUPS, manual_matrix_entry, manual_selection, probe_groups

# 2026-12-20 (user decision, CI stage 2): short jobs with the same OS, language, device and display
# settings run one after another on one build and simulator (tools/test-app-ui.sh TKPK_UI_PARTS),
# which saves about 5 minutes of build and boot per merged job. Each part still uploads its own
# artifact under its own name. Parts must not need anything set before the simulator boots unless
# all of them need the same (localization-settings and -notification-language-change both set the
# preferred languages), and each part's probe runs only the "remaining" phase.
BUNDLES = (
    ("localization-26-screens-en", "localization-26-notification-background-en", "localization-26-errors-permission"),
    ("localization-26-screens-ja", "localization-26-notification-background-ja"),
    ("localization-27-settings", "localization-27-notification-language-change"),
    ("localization-27-ipad-en", "localization-27-ipad-warning"),
)
PART_SLOTS = 3
SHARED = ("ios", "device", "language", "frontend", "appearance", "textSize")


def bundle_name(artifacts):
    ios = artifacts[0].split("-")[1]
    return f"localization-{ios}-" + "+".join(artifact.removeprefix(f"localization-{ios}-") for artifact in artifacts)


def with_parts(job, parts):
    """Matrix fields naming the parts (artifact and probe) one job runs in order."""
    job = dict(job, parts=" ".join(f"{artifact}={probe}" for artifact, probe in parts),
               probe=parts[0][1] if parts else job["probe"])
    for index in range(1, PART_SLOTS + 1):
        job[f"part{index}"] = parts[index - 1][0] if index <= len(parts) else ""
    return job


def job_parts(job):
    return [tuple(part.split("=", 1)) for part in job["parts"].split()]


def matrix():
    jobs = artifact_jobs()
    by_name = {job["name"]: job for job in jobs}
    bundled = {artifact: artifacts for artifacts in BUNDLES for artifact in artifacts}
    assert all(len(artifacts) <= PART_SLOTS for artifacts in BUNDLES)
    result = []
    for job in jobs:
        if job["case"]:
            result.append(with_parts(job, []))
        elif job["name"] not in bundled:
            result.append(with_parts(job, [(job["name"], job["probe"])]))
        elif job["name"] == bundled[job["name"]][0]:
            members = [by_name[artifact] for artifact in bundled[job["name"]]]
            if any(member[key] != job[key] for member in members for key in SHARED):
                raise ValueError(f"Bundled localization jobs differ in their device setup: {job['name']}")
            result.append(with_parts(dict(job, name=bundle_name(bundled[job["name"]])),
                                     [(member["name"], member["probe"]) for member in members]))
    return result


def artifact_jobs():
    """One job per localized artifact (manual cases grouped), before short jobs are bundled."""
    jobs = []
    grouped = set()
    for artifact, (ios, device, language) in LOCALIZED_ARTIFACTS.items():
        route = artifact.removeprefix(f"localization-{ios}-")
        case = ""
        appearance, size = "light", "large"
        uploads = {key: "" for key in manual_matrix_entry(next(iter(MANUAL_GROUPS))) if key != "group"}
        if route.startswith("manual-"):
            # One job per group of cases (ui_test_manifest.MANUAL_GROUPS, 2026-12-20); each case
            # still uploads its own artifact, named after the case.
            single = route.removeprefix("manual-")
            group = next(name for name, cases in MANUAL_GROUPS.items() if single in cases)
            if (ios, group) in grouped:
                continue
            grouped.add((ios, group))
            artifact, probe, case = f"localization-{ios}-manual-{group}", "", group
            uploads = {key: value for key, value in manual_matrix_entry(group).items() if key != "group"}
        elif route.startswith("screens-"):
            probe = "localization-screens-and-voiceover" if ios == 27 and language == "en" else "localization-screens"
        elif route.startswith("ipad-") and route != "ipad-warning":
            probe = "localization-ipad"
        elif route in ("fallback", "pseudolanguage"):
            probe = f"localization-{route}"
            if route == "pseudolanguage":
                size = "accessibility-large"
        elif route == "errors-permission":
            probe = "warning-notification-denial"
        elif route == "small-timetable":
            probe, appearance = "warning-timetable-boundary", "dark"
        elif route == "ipad-warning":
            probe = "warning-ipad-compatibility"
        elif artifact in DEDICATED_NATIVE_PROBES:
            probe = DEDICATED_NATIVE_PROBES[artifact]
        else:
            probe = f"localization-{route}"
        jobs.append(dict(name=artifact, ios=ios, device=device, language=language, probe=probe, case=case,
                         frontend="gui" if ios == 26 or artifact in DEDICATED_NATIVE_PROBES else "headless",
                         appearance=appearance, textSize=size, **uploads))
    return jobs


def selected(jobs, only_tests):
    """Keep the jobs that run a test chosen by tools/ci_scope.py; empty keeps every job."""
    if not only_tests:
        return jobs
    chosen, groups = set(only_tests.split(",")), probe_groups()
    kept = []
    for job in jobs:
        if job["case"]:
            if chosen & set(job_tests(job, groups)):
                kept.append(job)
            continue
        # A bundled part without a chosen test is left out (its runner would refuse an empty selection).
        parts = [part for part in job_parts(job) if chosen & set(groups[part[1]])]
        if parts:
            kept.append(with_parts(job, parts))
    return kept


def job_tests(job, groups=None):
    """The tests one localization job runs."""
    if job["case"]:
        return manual_selection(job["case"])
    groups = groups or probe_groups()
    return tuple(test for _, probe in job_parts(job) for test in groups[probe])


def job_for_artifact(artifact):
    """The name of the full-suite job that runs (and uploads) a localized artifact, or None."""
    for job in matrix():
        if artifact in [name for name, _ in job_parts(job)] or job["name"] == artifact:
            return job["name"]
    return None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--github-output", type=argparse.FileType("a"), required=True)
    parser.add_argument("--only-tests", default="")
    args = parser.parse_args()
    jobs = selected(matrix(), args.only_tests)
    args.github_output.write("matrix=" + json.dumps({"include": jobs}, separators=(",", ":")) + "\n")
    args.github_output.write(f"any={'true' if jobs else 'false'}\n")


if __name__ == "__main__":
    main()
