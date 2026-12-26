"""Find dates and times formatted for the screen outside JapaneseDateDisplay (#262).

Every date, time, period and school year shown to the user goes through the common formats in
`Takupoke/JapaneseDateDisplay.swift`. Parsing, API, storage and HTTP header code may still use
Foundation's formatters; each such use is listed below with the reason, by file and pattern.
"""
import argparse
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
SOURCES = ("Takupoke", "TakupokeWidget")
COMMON = "Takupoke/JapaneseDateDisplay.swift"

PATTERNS = {
    "DateFormatter": re.compile(r"\b(?:ISO8601)?DateFormatter\s*\("),
    "RelativeDateTimeFormatter": re.compile(r"\bRelativeDateTimeFormatter\b"),
    "DateComponentsFormatter": re.compile(r"\bDateComponentsFormatter\b"),
    "DateIntervalFormatter": re.compile(r"\bDateIntervalFormatter\b"),
    "Date.FormatStyle": re.compile(r"\bDate\.(?:FormatStyle|VerbatimFormatStyle|IntervalFormatStyle|RelativeFormatStyle|ISO8601FormatStyle)\b"),
    ".dateTime": re.compile(r"(?<!\bJapaneseDateDisplay)\.dateTime\b"),
    "Text date style": re.compile(r"\bstyle:\s*\.(?:date|time|relative|offset|timer)\b"),
    "formatted(date:time:)": re.compile(r"\.formatted\(\s*date:"),
    "formatted(.iso8601/.relative)": re.compile(r"\.formatted\(\s*\.(?:iso8601|relative)"),
    "hand-built 年月日": re.compile(r"\.(?:year|month|day)\)(?:年|月|日)"),
    # A saved ISO date (「2026-12-01」) put into screen text as written: interpolated, verbatim, a
    # ternary branch, or passed straight to a view as its title or value (`Section(day.date)`).
    # A `Date` with a `format:` is the common format, not a raw text.
    "raw saved date": re.compile(
        r"(?:\\\(|verbatim:\s*)[A-Za-z_]+\.(?:startDate|endDate|change_date|date)\b(?!\s*,\s*format:)"
        r"|\?\s*[A-Za-z_]+\.(?:startDate|endDate|change_date|date)\s*:"
        r"|\b(?:Section|Text|Label|LabeledContent)\(\s*[A-Za-z_]+\.(?:startDate|endDate|change_date|date)\s*(?:\)|,(?!\s*format:))"
        r"|\bvalue:\s*[A-Za-z_]+\.(?:startDate|endDate|change_date|date)\s*\)"),
    # A saved clock range (「08:00〜09:00」) shown as written instead of through
    # TimetableDisplayText.clockRange / periodTime, which use 「〜」 in Japanese and 「–」 in English.
    "raw clock range": re.compile(
        r"\b(?:Section|Text|Label|LabeledContent)\(\s*(?:verbatim:\s*)?(?:[A-Za-z_]+\.)?(?:time|timeRange|clock)\s*[),]"
        r"|\bvalue:\s*(?:[A-Za-z_]+\.)?(?:time|timeRange|clock)\s*\)"
        r"|\\\((?:[A-Za-z_]+\.)?(?:time|timeRange|clock)\)"),
}

# (file, pattern) -> why the use is not a screen format.
ALLOWED = {
    ("Takupoke/ChangeNormalizer+Dates.swift", "DateFormatter"): "parses workbook timestamps and stores them in a fixed Japan-time text",
    ("Takupoke/RecoveryValidator.swift", "DateFormatter"): "validates ISO dates in a recovered document",
    ("Takupoke/MappingPackage.swift", "DateFormatter"): "validates the package manifest's ISO 8601 date",
    ("Takupoke/ServiceStatus.swift", "DateFormatter"): "parses the status API's ISO 8601 dates",
    ("Takupoke/SchoolEventsSourceStatus.swift", "DateFormatter"): "parses the events API's ISO 8601 dates",
    ("Takupoke/WebPDFDownloader.swift", "DateFormatter"): "parses the HTTP Last-Modified header",
    ("Takupoke/PDFSchoolParser+Events.swift", "DateFormatter"): "parses dates printed in the events PDF",
    ("Takupoke/PDF239SchoolParser+Events.swift", "DateFormatter"): "parses dates printed in the events PDF",
    ("Takupoke/SpecialScheduleParser+Pages.swift", "hand-built 年月日"): "matches the note printed in the exam PDF",
    ("Takupoke/PDF239SpecialScheduleParser+Pages.swift", "hand-built 年月日"): "matches the note printed in the exam PDF",
    ("Takupoke/RecoveryConversion.swift", "raw saved date"): "builds a lookup key from the lesson date, never shown",
}


def findings(root=ROOT):
    found = []
    for folder in SOURCES:
        for path in sorted((root / folder).rglob("*.swift")):
            relative = path.relative_to(root).as_posix()
            if relative == COMMON:
                continue
            for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
                code = line.split("//", 1)[0]
                for name, pattern in PATTERNS.items():
                    if pattern.search(code) and (relative, name) not in ALLOWED:
                        found.append(f"{relative}:{number}: {name} outside JapaneseDateDisplay; use its common formats (#262)")
    return found


def unused_allowances(root=ROOT):
    unused = []
    for (relative, name), _ in ALLOWED.items():
        path = root / relative
        text = path.read_text(encoding="utf-8") if path.exists() else ""
        if not any(PATTERNS[name].search(line.split("//", 1)[0]) for line in text.splitlines()):
            unused.append(f"{relative}: the {name} allowance is no longer needed")
    return unused


def main(argv=None):
    argparse.ArgumentParser(description=__doc__).parse_args(argv)
    problems = findings() + unused_allowances()
    for problem in problems:
        print(problem, file=sys.stderr)
    if problems:
        return 1
    print("Dates and times on the screen use JapaneseDateDisplay.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
