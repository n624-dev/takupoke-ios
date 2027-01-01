"""Choose how much of the release workflow a run needs (2026-12-19 user decision).

* full: every job. A publishing dispatch needs a full run of the tested commit
  (release_gate.py requires the "Full suite" job that only runs here).
* selected: the UI tests that a change can affect, on both iOS 26 and 27.
* none: documentation and Linux-only tooling; the Linux checks still run.

A manual dispatch is full unless it asks for "auto" or names checks in "tests" (2026-12-21 user
request: run chosen checks on their own). "tests" takes comma-separated release UI test names
and APP_AREAS names, and "widget" for a build of the app with its widget extension, which the UI
test jobs leave out; it replaces the diff, never schedules "Full suite", and refuses names no
release job runs. Pushes and pull requests choose from the
diff. Anything that cannot be traced to specific tests (shared fixtures, runners, the project,
helpers outside a test function) runs the full suite.

App code (2026-12-19 user decision "画面ごとに絞る"): every file and folder under Takupoke/ belongs
to exactly one entry of APP_AREAS. A feature area runs every release test of its UI check files and
its named extra tests on both iOS versions; the "shared" area (storage, app shell, resources) and
any file the table does not list run the full suite. The full run before publishing still catches
a screen this table misses.
"""
import argparse
import json
import re
import subprocess
from pathlib import Path

import localization_test_matrix
from ui_test_manifest import MANUAL_CASES, MANUAL_GROUPS, SHARDS, manual_matrix_entry, probe_groups

ROOT = Path(__file__).resolve().parents[1]
ZERO = "0" * 40

# Files that never reach a simulator job. The Linux "Distribution tests" job checks them.
DOCUMENT_PREFIXES = ("docs/",)
LINUX_ONLY = {
    "tools/ci_scope.py", "tools/release_gate.py", "tools/publish.py", "tools/release_waiver.py",
    "tools/test_catalog.py", "tools/test_catalog_inventory.py", "tests/test-catalog.json",
    # Read only by tools/release.py when publishing; tests/test_distribution.py validates it.
    "distribution/release-notes.txt",
}
LINUX_ONLY_PATTERNS = (re.compile(r"tests/test_[\w-]+\.py"), re.compile(r"[^/]+\.md"),
                       re.compile(r"tools/ocr-[\w-]+/.*"),
                       re.compile(r"\.github/workflows/(?!ios-release\.yml$|ios-localization\.yml$)[\w-]+\.yml"))
# UI check files: an edit inside one test function selects only that test.
CHECK_FILE = re.compile(r"tests/ui/(?:ApplicationChecks|ManualAssistanceChecks)(?:\+\w+)?\.swift")

# Feature areas of the app (Takupoke/<entry>). Patterns are full matches against the entry name.
# "checks": UI check files whose release tests run; "tests": further tests by name, such as the
# localized routes through the area's screens. Any app change also runs the Swift package tests
# (the "Native PDF and recovery tests" job runs `swift test` over every unit test).
APP_AREAS = {
    "shared": dict(files=(
        r"ApplicationData\.swift", r"ContentView\.swift", r"TakupokeApp\.swift", r"LocalMaterialDatabase(\+\w+)?\.swift",
        r"LegacyDatabaseMigration\.swift", r"SchoolDataRetention\.swift", r"SchoolDate\.swift",
        r"JapaneseDateDisplay\.swift", r"MainColor\.swift", r"LoadingRow\.swift", r"BoundedHTTPResponse\.swift",
        r"BoundedXML\.swift", r"CancellationLinkedTask\.swift", r"BackgroundRefresh(?:Status)?\.swift", r"Info\.plist",
        r"InfoPlist\.xcstrings", r"Localizable\.xcstrings", r"Assets\.xcassets", r"AppIcon\.icon",
        r"PrivacyInfo\.xcprivacy", r"StatusPresentation\.swift", r"StatusRow\.swift",
        # #237: one check run is shown on the status screen and every file detail screen.
        r"FileCheckRun\.swift", r"FileCheckCenter\.swift",
        # #250: the widget snapshot is written by the app shell and its App Group is a signing change.
        r"WidgetSnapshot(Builder)?\.swift", r"NextLessonWidgetText\.swift", r"Takupoke\.entitlements",
        # #252: size-class and fold decisions shared by the timetable and the links.
        r"AdaptiveLayout(\+\w+)?\.swift"),
        checks=(), tests=()),
    "timetable": dict(files=(
        r"Timetable(?!Times)\w*(\+\w+)?\.swift", r"Home\w*\.swift",
        # The full names and the art elective change what the timetable shows.
        r"SchoolNames\.swift", r"RoomLegend\.swift", r"ArtElective\.swift",
        # #254: the user's calendar events over the timetable, with their settings.
        r"PersonalEvents\w*\.swift"),
        checks=("ApplicationChecks+Timetable.swift", "ApplicationChecks+WeekAppearance.swift"),
        tests=()),
    "lesson-times": dict(files=(r"TimetableTimes\w*\.swift",),
        checks=("ApplicationChecks+Timetable.swift",),
        tests=("testTimetableTimesRevisionFailureKeepsSavedTimes",)),
    # #253: syllabus data (distributed like lesson times), the Learning tab and the lesson-detail syllabus section.
    "syllabus": dict(files=(r"Syllabus\w*\.swift", r"LearningView\.swift", r"SavedRevisionFile\.swift"),
        checks=("ApplicationChecks+Timetable.swift", "ApplicationChecks+Settings.swift"),
        tests=()),
    "changes": dict(files=(r"Change\w*(\+\w+)?\.swift", r"XLSXReader(\+\w+)?\.swift"),
        checks=("ApplicationChecks+Changes.swift",),
        tests=("testChangedRoomInHomeWeekAndList", "testChangedDataProducesOneLocalNotification")),
    "countdown-notifications": dict(files=(
        r"Countdown\w*\.swift", r"ScheduleNotification\w*\.swift", r"NotificationSettingsView\.swift"),
        checks=("ApplicationChecks+Notifications.swift", "ApplicationChecks+CountdownWarnings.swift",
                "ApplicationChecks+NotificationAcceptance.swift"),
        tests=("testCountdownShowsProgressFromAnnouncementAndRestoresEditedLabel",
               "testCountdownRegistersFollowsCalendarAndKeepsSourceWarningsConsistent")),
    "school-events": dict(files=(r"SchoolEvents\w*\.swift",),
        checks=("ApplicationChecks+Events.swift",),
        tests=("testSchoolEventsFirstFetchFailureAndRecovery", "testSchoolEventsCachedFetchFailurePreservesResult",
               "testSchoolEventsCancellationKeepsRetryAvailable", "testSchoolEventsSaveFailureAllowsRetry",
               "testSchoolEventsSourceUnverifiedPreservesResult", "testTimetableCommonClocksAndEventOnlyWeekScale")),
    "service-status": dict(files=(r"ServiceStatus\w*\.swift", r"AppStatusView\.swift"),
        checks=("ApplicationChecks+ServiceWarnings.swift",),
        # The VoiceOver check also reads a day of the service history (#260).
        tests=("testStatusScreenUsesPublicResourcesAndDataRoutes",
               "testStatusDayDetailsSwitchDaysAndUseASheetForLargeText", "testVoiceOverReadsTimetableCard")),
    "settings-account": dict(files=(
        r"SettingsView\.swift", r"AccountData\w*\.swift", r"Link\w*\.swift", r"SafariLinkView\.swift",
        r"Mapping\w*(\+\w+)?\.swift", r"AboutView\.swift", r"LegalDocumentView\.swift", r"LegalDocuments",
        r"OpenSourceLicensesView\.swift", r"LicenseDocuments", r"UsageHelpView\.swift"),
        checks=("ApplicationChecks+Settings.swift",),
        tests=("testMergedCardsFromAllSources", "testMainTabsStayReadableInPortraitAndLandscape")),
    "materials": dict(files=(
        r"Material\w*(\+\w+)?\.swift", r"SelectedFile\w*\.swift", r"GuidedDocumentPicker\.swift",
        r"SavedPDF\w*\.swift", r"WebPDFDownloader\.swift", r"FilePipeline\.swift", r"FileRefreshDiagnostics\.swift",
        r"PipelineWorkspace\.swift", r"SetupView\.swift", r"ScopedMaterialSelection\.swift"),
        checks=("ApplicationChecks+Settings.swift",),
        tests=("testSetupAndMaterialsCancelTheNativeFilePicker", "testSetupOpensTheFileListAndContinuesWhereItWasLeft",
               "testAuxiliaryReadFailuresKeepLessonsAndWarnUntilFilesRecover",
               "testFirstFailedSpecialDocumentsWarnOnHomeAndWeekAndOpenTheirDetails")),
    "pdf-recovery": dict(files=(
        r"PDF\w*(\+\w+)?\.swift", r"Recovery\w*\.swift", r"RecoveryPromptResources", r"\w+RecoveryProvider\.swift",
        r"LocalRecoveryModelManager\.swift", r"SpecialSchedule\w*(\+\w+)?\.swift"),
        checks=("ApplicationChecks+Recovery.swift", "ManualAssistanceChecks+Cases.swift"),
        tests=("testFirstFailedSpecialDocumentsWarnOnHomeAndWeekAndOpenTheirDetails", "testMergedCardsFromAllSources",
               "testUnopenableSavedPDFShowsRecoveryGuidance")),
}
APP_ROOT = "Takupoke/"
# A name for a dispatch's "tests": the "Widget build" job, which full runs start too.
WIDGET_BUILD = "widget"

APP_JOBS = {"app_27_a": (27, "A"), "app_27_b": (27, "B"), "app_26_a": (26, "A"), "app_26_b": (26, "B")}
WARNING_MATRIX = [
    {"ios": ios, "shard": shard, "frontend": "gui" if ios == 26 else "headless"}
    for ios in (26, 27) for shard in ("W1", "W2")
]
EVIDENCE_MATRIX = [
    {"profile": "small-dark", "ios": 26, "device": "iPhone SE (3rd generation)", "frontend": "gui",
     "appearance": "dark", "text_size": "accessibility-large", "probe": "warning-boundaries"},
    {"profile": "small-dark-timetable", "ios": 26, "device": "iPhone SE (3rd generation)", "frontend": "gui",
     "appearance": "dark", "text_size": "large", "probe": "warning-dark-standard-size"},
    {"profile": "large-light", "ios": 27, "device": "iPhone 16 Pro Max", "frontend": "headless",
     "appearance": "light", "text_size": "extra-extra-extra-large", "probe": "warning-boundaries"},
    {"profile": "ipad-native", "ios": 27, "device": "iPad (A16)", "frontend": "headless",
     "appearance": "light", "text_size": "large", "probe": "warning-ipad-native"},
    {"profile": "duo-inner", "ios": 27, "device": "iPhone Duo", "frontend": "headless",
     "appearance": "light", "text_size": "large", "probe": "warning-duo-inner",
     # XCUIHinge needs Xcode 27.3 and its runtime; the other jobs stay on 27.2 (#252).
     "sdk": "27.3"},
    {"profile": "permission-ios26", "ios": 26, "device": "iPhone 16", "frontend": "gui",
     "appearance": "light", "text_size": "large", "probe": "warning-notification-denial"},
    {"profile": "permission-ios27", "ios": 27, "device": "iPhone 16", "frontend": "headless",
     "appearance": "light", "text_size": "large", "probe": "warning-notification-denial"},
]


class Full(Exception):
    """The change needs the full suite; the message says why."""


def git(*args, root=ROOT):
    return subprocess.check_output(["git", *args], cwd=root, text=True)


def changed_lines(base, path, root=ROOT):
    """Return the new-side line numbers touched in path; a deletion touches the lines on both sides."""
    lines = set()
    for match in re.finditer(r"^@@ -\d+(?:,\d+)? \+(\d+)(?:,(\d+))? @@",
                             git("diff", "-U0", base, "--", path, root=root), re.MULTILINE):
        start, count = int(match[1]), int(match[2] or 1)
        lines.update(range(start, start + count) if count else (start, start + 1))
    return lines


def code_only(text):
    """Blank out comments and string literal contents (line breaks kept) so braces count reliably."""
    result, index, length = [], 0, len(text)
    while index < length:
        if text.startswith("//", index):
            end = text.find("\n", index)
            index = length if end < 0 else end
        elif text.startswith("/*", index):
            end = text.find("*/", index + 2)
            end = length if end < 0 else end + 2
            result.append(re.sub(r"[^\n]", " ", text[index:end]))
            index = end
        elif text.startswith('"""', index):
            end = text.find('"""', index + 3)
            end = length if end < 0 else end + 3
            result.append('"' + re.sub(r"[^\n]", " ", text[index + 1:end - 1]) + '"')
            index = end
        elif text[index] == '"':
            end = index + 1
            while end < length and text[end] not in '"\n':
                end += 2 if text[end] == "\\" else 1
            end = min(end + 1, length)
            result.append('"' + " " * max(end - index - 2, 0) + '"')
            index = end
        else:
            result.append(text[index])
            index += 1
    return "".join(result)


def functions(text):
    """Yield (name, first line, last line) for each func, including nested ones, by brace depth."""
    lines = code_only(text).splitlines()
    declaration = re.compile(r"^\s*(?:@\w+(?:\([^)]*\))?\s+)*(?:(?:private|fileprivate|internal|public|static|"
                             r"final|override|nonisolated|mutating|class)\s+)*func\s+(\w+)")
    index = 0
    while index < len(lines):
        match = declaration.match(lines[index])
        if not match or "{" not in "".join(lines[index:index + 8]):
            index += 1
            continue
        depth, end, opened = 0, index, False
        for end in range(index, len(lines)):
            depth += lines[end].count("{") - lines[end].count("}")
            opened = opened or "{" in lines[end]
            if opened and depth <= 0:
                break
        else:
            raise Full(f"unbalanced braces after line {index + 1}")
        yield match[1], index + 1, end + 1
        index += 1  # Nested functions are yielded too; the innermost one owns a line.


def check_functions(root):
    """Map every function in the UI check files to (file, first line, last line, body)."""
    found = {}
    for path in sorted(root.glob("tests/ui/*.swift")):
        relative = str(path.relative_to(root))
        if not CHECK_FILE.fullmatch(relative):
            continue
        lines = path.read_text(encoding="utf-8").splitlines()
        for name, first, last in functions("\n".join(lines)):
            found.setdefault(name, []).append((relative, first, last, "\n".join(lines[first:last])))
    return found


def check_file_tests(root, base, path, catalogue=None):
    """Tests whose own body changed, or that call a changed helper (directly or through helpers).

    A change outside every function (types, properties, imports) needs the full suite.
    """
    if not (root / path).exists():
        raise Full(f"{path} was removed")
    catalogue = catalogue if catalogue is not None else check_functions(root)
    spans = [(name, first, last) for name, places in catalogue.items()
             for file, first, last, _ in places if file == path]
    changed = set()
    for line in changed_lines(base, path, root):
        owners = [(last - first, name) for name, first, last in spans if first <= line <= last]
        if not owners:
            raise Full(f"{path}:{line} is outside a function")
        changed.add(min(owners)[1])  # The innermost function owns the line.
    selected = set()
    for name in sorted(changed):
        tests = reaching_tests(catalogue, name)
        # setUp/tearDown and helpers used only from initialisers or closures reach no test by name.
        if not tests:
            raise Full(f"{path}: {name} is not reached from a named test")
        selected |= tests
    return selected


def reaching_tests(catalogue, name):
    """Tests that are name, or call it directly or through other functions of the check files."""
    affected = {name}
    while True:
        callers = {other for other, places in catalogue.items() if other not in affected
                   for *_, body in places if any(re.search(rf"\b{re.escape(helper)}\b", body) for helper in affected)}
        if not callers:
            return {test for test in affected if test.startswith("test")}
        affected |= callers


def app_area(path):
    """The APP_AREAS key of an app file (Takupoke/<entry>[/...]); unknown entries raise Full."""
    entry = path[len(APP_ROOT):].split("/", 1)[0]
    areas = [name for name, area in APP_AREAS.items() if any(re.fullmatch(p, entry) for p in area["files"])]
    if len(areas) != 1:
        raise Full(f"{path} is in {'no' if not areas else 'more than one'} app area")
    return areas[0]


def area_tests(root, name, runnable):
    """Release tests of an app area: its check files' tests and its named tests, on both iOS versions.

    `runnable` excludes the localization jobs: an app area never starts them (2026-12-19 user
    decision); the shared strings and the full run before publishing cover the languages."""
    area = APP_AREAS[name]
    tests = set(area["tests"])
    for check in area["checks"]:
        path = root / "tests/ui" / check
        if not path.exists():
            raise Full(f"app area {name}: tests/ui/{check} is missing")
        tests |= set(re.findall(r"^\s*(?:@\w+\s+)*func\s+(test\w+)\s*\(", path.read_text(encoding="utf-8"), re.MULTILINE))
    if missing := sorted(set(area["tests"]) - runnable):
        raise Full(f"app area {name}: no release job runs " + ", ".join(missing))
    return tests & runnable


def classify(root, base, paths):
    """Return (suite, selected tests, native parsing, tests for the localization jobs)."""
    selected, native_parsing, localized = set(), False, set()
    catalogue = check_functions(root)
    runnable = runnable_tests()
    outside_localization = runnable_tests(localization=False)
    for path in sorted(paths):
        if path.startswith(DOCUMENT_PREFIXES) or path in LINUX_ONLY or any(
                pattern.fullmatch(path) for pattern in LINUX_ONLY_PATTERNS):
            continue
        if CHECK_FILE.fullmatch(path):
            tests = check_file_tests(root, base, path, catalogue)
            if outside := sorted(tests - runnable):
                raise Full("no release job runs " + ", ".join(outside))
            selected |= tests
            localized |= tests
        elif path.startswith(APP_ROOT):
            name = app_area(path)
            if name == "shared":
                raise Full(f"{path} is shared by every screen")
            selected |= area_tests(root, name, outside_localization)
            native_parsing = True  # Every unit test of the app runs in the native job.
        else:
            raise Full(f"{path} is shared by every simulator job")
    if not selected:
        return "none", set(), False, set()
    return "selected", selected, native_parsing, localized


def runnable_tests(localization=True):
    """Every test some release job can run (without `localization`, outside the localization jobs)."""
    groups = probe_groups()
    tests = {test for shard in SHARDS.values() for test in shard} | set(MANUAL_CASES)
    tests |= {test for entry in EVIDENCE_MATRIX for test in groups[entry["probe"]]}
    for job in localization_test_matrix.matrix() if localization else ():
        tests |= set(localization_test_matrix.job_tests(job, groups))
    return tests


def entries(selected):
    """Return the workflow outputs for a selected set of tests (None means every test)."""
    groups = probe_groups()

    def wanted(tests):
        return selected is None or bool(set(tests) & selected)

    outputs = {key: wanted(SHARDS[shard]) for key, (_, shard) in APP_JOBS.items()}
    warning = [entry for entry in WARNING_MATRIX if wanted(SHARDS[entry["shard"]])]
    evidence = [entry for entry in EVIDENCE_MATRIX if wanted(groups[entry["probe"]])]
    manual = [manual_matrix_entry(group) for group, cases in MANUAL_GROUPS.items() if wanted(cases)]
    return outputs, warning, evidence, manual


def chosen_tests(root, names):
    """Return (selected tests, native parsing, localization tests, widget build) for a dispatch's "tests" input."""
    selected, native_parsing, localized, widget = set(), False, set(), False
    runnable = runnable_tests()
    outside_localization = runnable_tests(localization=False)
    unknown = []
    for name in dict.fromkeys(filter(None, (part.strip() for part in names.split(",")))):
        if name == WIDGET_BUILD:
            widget = True
        elif name in APP_AREAS and name != "shared":
            selected |= area_tests(root, name, outside_localization)
            native_parsing = True
        elif name in runnable:
            selected.add(name)
            localized.add(name)
        else:
            unknown.append(name)
    if unknown:
        raise ValueError("No release job runs " + ", ".join(unknown)
                         + " (use release UI test names or app areas: "
                         + ", ".join(area for area in APP_AREAS if area != "shared") + f", {WIDGET_BUILD})")
    if not selected and not widget:
        raise ValueError("The tests input names no test")
    return selected, native_parsing, localized, widget


def plan(root, event, base, suite, tests=""):
    reason, native, localized, widget = "", False, None, False
    if event == "workflow_dispatch" and tests:  # Only an unset input means "not chosen".
        chosen = "selected"
        try:
            selected, native, localized, widget = chosen_tests(root, tests)
        except Full as error:
            raise ValueError(str(error)) from None
        reason = "manual selection"
    elif event == "workflow_dispatch" and suite != "auto":
        chosen, selected = "full", None
        reason = "manual dispatch"
    else:
        try:
            if event == "workflow_dispatch" and not base:
                # A dispatch asking for "auto" compares its branch with main.
                base = git("merge-base", "HEAD", "origin/main", root=root).strip()
            if not base or base == ZERO:
                raise Full("no base commit to compare")
            git("rev-parse", "--verify", base + "^{commit}", root=root)
            paths = set(filter(None, git("diff", "--name-only", "--no-renames", base, root=root).splitlines()))
            chosen, selected, native, localized = classify(root, base, paths)
            reason = f"{len(paths)} changed files"
        except Full as error:
            chosen, selected, localized, reason = "full", None, None, str(error)
        except subprocess.CalledProcessError:
            chosen, selected, localized, reason = "full", None, None, "base commit unavailable"
    jobs, warning, evidence, manual = entries(selected) if chosen != "none" else (
        {key: False for key in APP_JOBS}, [], [], [])
    return {
        "suite": chosen,
        "reason": reason,
        "only_tests": "" if selected is None else ",".join(sorted(selected)),
        # The Swift package tests (every unit test) run in full runs and for any app change.
        "native_parsing": chosen == "full" or native,
        # The UI test app has no widget extension, and on main only publishing builds it otherwise.
        "widget_build": chosen == "full" or widget,
        **jobs,
        "warning": {"include": warning},
        "warning_any": bool(warning),
        "evidence": {"include": evidence},
        "evidence_any": bool(evidence),
        "manual": manual,
        "manual_any": bool(manual),
        # Only UI test file changes start the localization jobs; app areas never do.
        "localization": chosen == "full" or bool(localized),
        "localization_tests": "" if localized is None else ",".join(sorted(localized)),
        "full": chosen == "full",
    }


def write(outputs, stream):
    for key, value in outputs.items():
        if isinstance(value, bool):
            value = "true" if value else "false"
        elif not isinstance(value, str):
            value = json.dumps(value, separators=(",", ":"))
        if "\n" in value:
            raise ValueError("Multi-line output")
        stream.write(f"{key}={value}\n")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--event", required=True)
    parser.add_argument("--base", default="")
    parser.add_argument("--suite", choices=("full", "auto", ""), default="")
    parser.add_argument("--tests", default="", help="A dispatch's chosen tests and app areas (comma-separated)")
    parser.add_argument("--github-output", type=argparse.FileType("a"))
    args = parser.parse_args()
    try:
        outputs = plan(ROOT, args.event, args.base, args.suite, args.tests)
    except ValueError as error:
        parser.exit(1, f"CI scope: {error}\n")
    print(f"CI scope: {outputs['suite']} ({outputs['reason']})")
    if outputs["only_tests"]:
        print("Selected UI tests: " + outputs["only_tests"].replace(",", ", "))
    if args.github_output:
        write(outputs, args.github_output)


if __name__ == "__main__":
    main()
