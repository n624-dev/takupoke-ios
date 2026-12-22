"""Run the actual list summary and before-name methods without SwiftUI."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

from test_manual_input_lifecycle import block

ROOT = Path(__file__).resolve().parents[1]


class TimetableChangeNameTests(unittest.TestCase):
    def test_home_subject_rendering_uses_formal_name_for_all_content_kinds_without_changing_cell_names(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift required to execute home subject presentation")
        source = (ROOT / "Takupoke/HomeLessonRow.swift").read_text()
        program = '''import Foundation
enum PDFDisplayText { static func continuous(_ value: String) -> String { value } }
struct Row {
    var names: TimetableLessonNames
    var usesRawMetadata: Bool
SUBJECT
    var rendered: String { subjectText }
}
@main struct Probe {
    static func main() {
        for raw in [true, false] {
            let names = TimetableLessonNames(subject: "架空略A", subjectFullName: "架空正式科目A・B")
            precondition(Row(names: names, usesRawMetadata: raw).rendered == "架空正式科目A•B")
            precondition(names.cellSubject == "架空略A" && names.subject == "架空略A")
            let fallback = TimetableLessonNames(subject: "架空未登録C", subjectFullName: " ")
            precondition(Row(names: fallback, usesRawMetadata: raw).rendered == "架空未登録C")
            precondition(Row(names: TimetableLessonNames(subject: ""), usesRawMetadata: raw).rendered == "変更を確認")
        }
    }
}
'''.replace("SUBJECT", block(source, "private var subjectText:"))
        with tempfile.TemporaryDirectory(prefix="home-formal-names-") as scratch:
            path = Path(scratch)
            (path / "probe.swift").write_text(program)
            subprocess.run([compiler, "-swift-version", "5", "-parse-as-library", "-module-cache-path", str(path / "modules"),
                            str(ROOT / "Takupoke/TimetableLessonNames.swift"),
                            str(ROOT / "Takupoke/JapaneseDateDisplay.swift"), str(ROOT / "Takupoke/SchoolDate.swift"), str(path / "probe.swift"), "-o", str(path / "probe")], check=True)
            subprocess.run([str(path / "probe")], check=True)

    def test_list_rows_open_from_their_blank_space(self):
        view = (ROOT / "Takupoke/TimetableView+Changes.swift").read_text()
        label = block(view, "private func changeRowLabel(")
        # Plain buttons only take touches on drawn content (#258 left the row centre blank).
        self.assertIn(".contentShape(Rectangle())", label)
        rows = block(view, "ForEach(days[date] ?? [], id: \\.self) { index in")
        self.assertEqual(rows.count("changeRowLabel("), 1)
        # A row for several classes opens the detail like any other row, in the same colours.
        self.assertNotIn("Menu", rows)
        self.assertIn("selection.additionalAffiliations = group.dropFirst()", rows)

    def test_list_uses_formal_names_for_explicit_and_inferred_subjects_with_source_fallback(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift required to execute production list presentation")
        model = (ROOT / "Takupoke/MappingModels.swift").read_text()
        view = (ROOT / "Takupoke/TimetableView+Changes.swift").read_text()
        self.assertIn("presentation.comparison(for: change).summaryParts", view)
        program = '''import Foundation
enum PDFDisplayText { static func continuous(_ value: String) -> String { value } }
struct ScheduleChange {
    enum Kind: Equatable { case cancellation, makeup, change, roomChange, unclassified }
    var detailPeriods: [Int]? = [1]
    var before_subject = "", after_subject = "", teacher = "", room = ""
    var kind = Kind.change
    var isCancellation: Bool { kind == .cancellation }
    var isMakeup: Bool { kind == .makeup }
    var isRoomChange: Bool { kind == .roomChange }
}
extension TimetableDisplayText {
    static func changeKind(_ change: ScheduleChange) -> String {
        switch change.kind {
        case .cancellation: return "休講"
        case .makeup: return "補講"
        case .change: return "変更"
        case .roomChange: return "教室変更"
        case .unclassified: return ""
        }
    }
}
/// Only the colon form is needed here; the real splitter is covered by MappingRulesTests.
struct MappingRules {
    static let empty = MappingRules()
    func separatingRoomChange(_ source: String) -> TimetableLessonNames {
        let parts = source.split(separator: "：", maxSplits: 1).map(String.init)
        return TimetableLessonNames(subject: parts[0], room: parts.count > 1 ? parts[1] : "")
    }
}
MODELS
@main struct Probe {
    static func main() {
        let mapped = TimetableLessonNames(subject: "架空略A", subjectFullName: "架空正式科目A")
        let base = ChangeBaseCandidate(names: mapped, source: .regular)
        let names = ChangePresentation(before: .init(subject: ""), after: .init(subject: "架空未登録B"))
        let change = ScheduleChange()
        let inferred = ChangeComparison(change: change, names: names, candidates: [1: [base]])
        // #258: the row reads 「kind　before → after」 with formal names.
        precondition(inferred.summary == "変更　架空正式科目A → 架空未登録B", inferred.summary)
        let ambiguous = ChangeComparison(change: change, names: names, candidates: [1: [base, base]]).summary
        precondition(ambiguous == "変更　架空未登録B", ambiguous)
        let explicit = ChangePresentation(before: mapped, after: .init(subject: "架空正式科目A"))
        let same = ChangeComparison(change: change, names: explicit, candidates: [:]).summary
        precondition(same == "変更　架空正式科目A", same)
        var moved = ScheduleChange(after_subject: "架空科目C：架空教室D", kind: .roomChange)
        let room = ChangeComparison(change: moved, names: .source(moved), candidates: [1: [base]]).summary
        precondition(room == "教室変更　架空科目C　教室：架空教室D", room)
        moved.kind = .unclassified
        precondition(ChangeComparison(change: moved, names: .source(moved), candidates: [:]).heading == "授業・行事")
        precondition(base.names.cellSubject == "架空略A")
    }
}
'''.replace("MODELS", "\n".join(block(model, name) for name in
                         ("struct ChangePresentation:", "struct ChangeBaseCandidate:", "struct ChangeComparison {")))
        with tempfile.TemporaryDirectory(prefix="change-list-names-") as scratch:
            path = Path(scratch)
            (path / "probe.swift").write_text(program)
            subprocess.run([compiler, "-swift-version", "5", "-parse-as-library",
                            "-module-cache-path", str(path / "modules"),
                            str(ROOT / "Takupoke/TimetableLessonNames.swift"),
                            str(ROOT / "Takupoke/JapaneseDateDisplay.swift"), str(ROOT / "Takupoke/SchoolDate.swift"),
                            str(path / "probe.swift"), "-o", str(path / "probe")], check=True)
            subprocess.run([str(path / "probe")], check=True)


if __name__ == "__main__":
    unittest.main()
