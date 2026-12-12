"""Strict localization test jobs shared by the stacked PR and publication workflows."""
import argparse
import json

from review_ui_warning_evidence import DEDICATED_NATIVE_PROBES, LOCALIZED_ARTIFACTS
from ui_test_manifest import MANUAL_CASES


# The application UI jobs run these English probes after their Japanese shard on the same build and
# device (2026-12-12) and upload the same artifact names, so this workflow no longer repeats them.
PAIRED_WITH_APPLICATION_JOBS = frozenset(f"localization-{ios}-errors-{shard}"
                                         for ios in (26, 27) for shard in ("A", "B", "W1", "W2"))
# Likewise the grouped manual correction jobs run every case in English after Japanese.
PAIRED_WITH_MANUAL_JOBS = frozenset(f"localization-{ios}-manual-{case}" for ios in (26, 27) for case in MANUAL_CASES)


def matrix():
    jobs = []
    for artifact, (ios, device, language) in LOCALIZED_ARTIFACTS.items():
        if artifact in PAIRED_WITH_APPLICATION_JOBS | PAIRED_WITH_MANUAL_JOBS:
            continue
        route = artifact.removeprefix(f"localization-{ios}-")
        case = ""
        appearance, size = "light", "large"
        if route.startswith("manual-"):
            probe = ""
            case = route.removeprefix("manual-")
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
                         appearance=appearance, textSize=size))
    return jobs


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--github-output", type=argparse.FileType("a"), required=True)
    args = parser.parse_args()
    args.github_output.write("matrix=" + json.dumps({"include": matrix()}, separators=(",", ":")) + "\n")


if __name__ == "__main__":
    main()
