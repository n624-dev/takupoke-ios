"""Strict localization test jobs shared by the stacked PR and publication workflows."""
import argparse
import json

from review_ui_warning_evidence import LOCALIZED_ARTIFACTS


def matrix():
    jobs = []
    for artifact, (ios, device, language) in LOCALIZED_ARTIFACTS.items():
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
        else:
            probe = f"localization-{route}"
        jobs.append(dict(name=artifact, ios=ios, device=device, language=language, probe=probe, case=case,
                         frontend="gui" if ios == 26 else "headless", appearance=appearance, textSize=size))
    jobs.append(dict(name="localization-27-settings", ios=27, device="iPhone 16", language="ja",
                     probe="localization-settings", case="", frontend="gui", appearance="light", textSize="large"))
    return jobs


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--github-output", type=argparse.FileType("a"), required=True)
    args = parser.parse_args()
    args.github_output.write("matrix=" + json.dumps({"include": matrix()}, separators=(",", ":")) + "\n")


if __name__ == "__main__":
    main()
