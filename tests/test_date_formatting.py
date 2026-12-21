"""The static check that keeps screen dates in JapaneseDateDisplay (#262)."""
from pathlib import Path
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import check_date_formatting as check


class DateFormattingCheckTests(unittest.TestCase):
    def test_the_app_uses_only_the_common_formats(self):
        self.assertEqual(check.findings(), [])
        self.assertEqual(check.unused_allowances(), [])

    def test_formatting_outside_the_common_formats_is_found(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "Takupoke").mkdir()
            (root / "TakupokeWidget").mkdir()
            (root / "Takupoke/JapaneseDateDisplay.swift").write_text("let f = DateFormatter()\n", encoding="utf-8")
            (root / "Takupoke/FictionalView.swift").write_text(
                "Text(date, style: .date)\n"
                "Text(date, format: .dateTime.year())\n"
                "let a = date.formatted(date: .abbreviated, time: .shortened)\n"
                "let b = \"\\(day.month)月\\(day.day)日\"\n"
                "// let c = DateFormatter() in a comment is ignored\n"
                "Text(date, format: JapaneseDateDisplay.timestamp)\n"
                "Text(verbatim: same ? event.startDate : \"\\(event.startDate)〜\\(event.endDate)\")\n"
                "Text(verbatim: JapaneseDateDisplay.period(iso8601: event.startDate, event.endDate))\n"
                "let end = ok ? event.endDate.flatMap(SchoolDate.init(iso8601:)) : nil\n"
                "Section(day.date) {\n"
                "LabeledContent(\"日付\", value: change.change_date)\n"
                "Text(saved.date, format: JapaneseDateDisplay.timestamp)\n"
                "Section(JapaneseDateDisplay.full(iso8601: day.date)) {\n"
                "if let time = lesson.timeRange { Text(time) }\n"
                "LabeledContent(\"時刻\", value: time)\n"
                "let s = \"\\(lesson.subject) / \\(time)\"\n"
                "Text(TimetableDisplayText.clockRange(time))\n", encoding="utf-8")
            (root / "TakupokeWidget/FictionalWidget.swift").write_text(
                "let r = RelativeDateTimeFormatter()\nlet i = ISO8601DateFormatter()\n", encoding="utf-8")
            found = check.findings(root)
        self.assertEqual([item.split(":")[0] + ":" + item.split(":")[1] for item in found], [
            "Takupoke/FictionalView.swift:1", "Takupoke/FictionalView.swift:2", "Takupoke/FictionalView.swift:3",
            "Takupoke/FictionalView.swift:4", "Takupoke/FictionalView.swift:7", "Takupoke/FictionalView.swift:10",
            "Takupoke/FictionalView.swift:11", "Takupoke/FictionalView.swift:14", "Takupoke/FictionalView.swift:15",
            "Takupoke/FictionalView.swift:16", "TakupokeWidget/FictionalWidget.swift:1", "TakupokeWidget/FictionalWidget.swift:2"])


if __name__ == "__main__":
    unittest.main()
