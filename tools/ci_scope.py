"""Choose how much of the release workflow a run needs (2026-12-19 user decision).

* full: every job. A publishing dispatch needs a full run of the tested commit
  (release_gate.py requires the "Full suite" job that only runs here).
* selected: the UI tests that a change can affect, on both iOS 26 and 27.
* none: documentation and Linux-only tooling; the Linux checks still run.

A manual dispatch is full unless it asks for "auto". Pushes and pull requests choose from the
diff. Anything that cannot be traced to specific tests (shared fixtures, runners, the project,
helpers outside a test function) runs the full suite.
"""
import argparse
import json
import re
import subprocess
from pathlib import Path

import localization_test_matrix
from ui_test_manifest import MANUAL_CASES, SHARDS, probe_groups

ROOT = Path(__file__).resolve().parents[1]
ZERO = "0" * 40

# Files that never reach a simulator job. The Linux "Distribution tests" job checks them.
DOCUMENT_PREFIXES = ("docs/",)
LINUX_ONLY = {
    "tools/ci_scope.py", "tools/release_gate.py", "tools/publish.py", "tools/release_waiver.py",
    "tools/test_catalog.py", "tools/test_catalog_inventory.py", "tests/test-catalog.json",
}
LINUX_ONLY_PATTERNS = (re.compile(r"tests/test_[\w-]+\.py"), re.compile(r"[^/]+\.md"),
                       re.compile(r"tools/ocr-[\w-]+/.*"),
                       re.compile(r"\.github/workflows/(?!ios-release\.yml$|ios-localization\.yml$)[\w-]+\.yml"))
# UI check files: an edit inside one test function selects only that test.
CHECK_FILE = re.compile(r"tests/ui/(?:ApplicationChecks|ManualAssistanceChecks)(?:\+\w+)?\.swift")

APP_JOBS = {"app_27_a": (27, "A"), "app_27_b": (27, "B"), "app_26_a": (26, "A"), "app_26_b": (26, "B")}
WARNING_MATRIX = [
    {"ios": ios, "shard": shard, "frontend": "gui" if ios == 26 else "headless"}
    for ios in (26, 27) for shard in ("W1", "W2")
]
EVIDENCE_MATRIX = [
    {"profile": "small-dark", "ios": 26, "device": "iPhone SE (3rd generation)", "frontend": "gui",
     "appearance": "dark", "text_size": "accessibility-large", "probe": "warning-boundaries"},
    {"profile": "small-dark-timetable", "ios": 26, "device": "iPhone SE (3rd generation)", "frontend": "gui",
     "appearance": "dark", "text_size": "large", "probe": "warning-timetable-boundary"},
    {"profile": "large-light", "ios": 27, "device": "iPhone 16 Pro Max", "frontend": "headless",
     "appearance": "light", "text_size": "extra-extra-extra-large", "probe": "warning-boundaries"},
    {"profile": "ipad-compatibility", "ios": 27, "device": "iPad (A16)", "frontend": "headless",
     "appearance": "light", "text_size": "large", "probe": "warning-ipad-compatibility"},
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


def classify(root, base, paths):
    """Return (suite, selected tests)."""
    selected = set()
    catalogue = check_functions(root)
    for path in sorted(paths):
        if path.startswith(DOCUMENT_PREFIXES) or path in LINUX_ONLY or any(
                pattern.fullmatch(path) for pattern in LINUX_ONLY_PATTERNS):
            continue
        if CHECK_FILE.fullmatch(path):
            selected |= check_file_tests(root, base, path, catalogue)
        else:
            # App code (2026-12-19 review): the catalogue maps many app files only to performance
            # probes or to no UI check, and the localized routes exercise every screen.
            raise Full(f"{path} is shared by every simulator job")
    runnable = runnable_tests()
    if outside := sorted(selected - runnable):
        raise Full("no release job runs " + ", ".join(outside))
    return ("selected", selected) if selected else ("none", set())


def runnable_tests():
    """Every test some release job can run."""
    groups = probe_groups()
    tests = {test for shard in SHARDS.values() for test in shard} | set(MANUAL_CASES)
    tests |= {test for entry in EVIDENCE_MATRIX for test in groups[entry["probe"]]}
    for job in localization_test_matrix.matrix():
        tests |= {job["case"]} if job["case"] else set(groups[job["probe"]])
    return tests


def entries(selected):
    """Return the workflow outputs for a selected set of tests (None means every test)."""
    groups = probe_groups()

    def wanted(tests):
        return selected is None or bool(set(tests) & selected)

    outputs = {key: wanted(SHARDS[shard]) for key, (_, shard) in APP_JOBS.items()}
    warning = [entry for entry in WARNING_MATRIX if wanted(SHARDS[entry["shard"]])]
    evidence = [entry for entry in EVIDENCE_MATRIX if wanted(groups[entry["probe"]])]
    manual = [case for case in MANUAL_CASES if wanted((case,))]
    return outputs, warning, evidence, manual


def plan(root, event, base, suite):
    reason = ""
    if event == "workflow_dispatch" and suite != "auto":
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
            chosen, selected = classify(root, base, paths)
            reason = f"{len(paths)} changed files"
        except Full as error:
            chosen, selected, reason = "full", None, str(error)
        except subprocess.CalledProcessError:
            chosen, selected, reason = "full", None, "base commit unavailable"
    jobs, warning, evidence, manual = entries(selected) if chosen != "none" else (
        {key: False for key in APP_JOBS}, [], [], [])
    return {
        "suite": chosen,
        "reason": reason,
        "only_tests": "" if selected is None else ",".join(sorted(selected)),
        # Only test files can be selected; app code always runs the full suite with these checks.
        "native_parsing": chosen == "full",
        **jobs,
        "warning": {"include": warning},
        "warning_any": bool(warning),
        "evidence": {"include": evidence},
        "evidence_any": bool(evidence),
        "manual": manual,
        "manual_any": bool(manual),
        "localization": chosen != "none",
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
    parser.add_argument("--github-output", type=argparse.FileType("a"))
    args = parser.parse_args()
    outputs = plan(ROOT, args.event, args.base, args.suite)
    print(f"CI scope: {outputs['suite']} ({outputs['reason']})")
    if outputs["only_tests"]:
        print("Selected UI tests: " + outputs["only_tests"].replace(",", ", "))
    if args.github_output:
        write(outputs, args.github_output)


if __name__ == "__main__":
    main()
