"""Strict localization test jobs shared by the stacked PR and publication workflows."""
import argparse
import json

from review_ui_warning_evidence import DEDICATED_NATIVE_PROBES, LOCALIZED_ARTIFACTS
from ui_test_manifest import MANUAL_GROUPS, manual_matrix_entry, manual_selection, probe_groups


def matrix():
    jobs = []
    grouped = set()
    for artifact, (ios, device, language) in LOCALIZED_ARTIFACTS.items():
        route = artifact.removeprefix(f"localization-{ios}-")
        case = ""
        appearance, size = "light", "large"
        uploads = dict(case1="", case2="", case3="")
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
    return [job for job in jobs if chosen & set(job_tests(job, groups))]


def job_tests(job, groups=None):
    """The tests one localization job runs."""
    if job["case"]:
        return manual_selection(job["case"])
    return (groups or probe_groups())[job["probe"]]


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
