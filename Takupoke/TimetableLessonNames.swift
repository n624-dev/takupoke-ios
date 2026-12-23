import Foundation

/// Names for one lesson, after parallel lessons have been separated.
/// Timetable PDF parsing may collapse a repeated halfwidth voicing mark in room;
/// the unmodified cell text remains available in PDFLesson.sourceText.
struct TimetableLessonNames: Codable, Equatable, Sendable {
    let subject: String
    let teacher: String
    let room: String
    let subjectFullName: String?
    let teacherFullName: String?
    let roomFullName: String?

    init(subject: String, teacher: String = "", room: String = "",
         subjectFullName: String? = nil, teacherFullName: String? = nil, roomFullName: String? = nil) {
        self.subject = subject
        self.teacher = teacher
        self.room = room
        self.subjectFullName = subjectFullName
        self.teacherFullName = teacherFullName
        self.roomFullName = roomFullName
    }

    // Match the Web timetable's choice of source names in cells and full names in details.
    // The persisted strings retain parentheses and whitespace even when a cell hides them.
    var cellSubject: String { Self.trim(subject) }
    var cellTeacher: String { Self.cellMetadata(teacher) }
    var cellRoom: String { Self.cellMetadata(room) }
    var detailSubject: String { Self.detail(subjectFullName, fallback: subject) }
    var detailTeacher: String { Self.detail(teacherFullName, fallback: teacher) }
    var detailRoom: String { Self.detail(roomFullName, fallback: room) }

    private static func trim(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func detail(_ fullName: String?, fallback: String) -> String {
        let fullName = trim(fullName ?? "")
        return fullName.isEmpty ? trim(fallback) : fullName
    }

    private static func cellMetadata(_ value: String) -> String {
        trim(value.replacingOccurrences(of: "[()（）]", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\\s{2,}", with: " ", options: .regularExpression))
    }
}

enum TimetableDisplayText {
    static func cellSubject(_ value: String) -> String {
        value.replacingOccurrences(of: "・", with: "•")
    }

    static func cardLine(_ value: String) -> String {
        value.replacingOccurrences(of: "\n", with: " ")
    }

    /// VoiceOver receives complete names, independently of the card's visual
    /// abbreviation and truncation. Keep each field's meaning explicit.
    static func lessonAccessibilityLabel(names: TimetableLessonNames, time: String?,
                                         kind: String? = nil, previous: Bool = false,
                                         inProgress: Bool = false) -> String {
        var parts: [String] = []
        if let kind, !kind.isEmpty { parts.append(kind) }
        if !names.detailSubject.isEmpty { parts.append(String(format: NSLocalizedString("科目、%@", comment: "VoiceOver for a lesson subject. Argument is the original subject name."), continuous(names.detailSubject))) }
        if let time, !time.isEmpty {
            parts.append(String(format: NSLocalizedString("時刻、%@", comment: "VoiceOver for 24-hour lesson times."), clockRange(time)))
        } else { parts.append(NSLocalizedString("時刻未確認", comment: "Unverified lesson time in timetable and Home.")) }
        if !names.detailTeacher.isEmpty { parts.append(String(format: NSLocalizedString("教員、%@", comment: "VoiceOver for a teacher field. Argument is the original name."), continuous(names.detailTeacher))) }
        if !names.detailRoom.isEmpty { parts.append(String(format: NSLocalizedString("教室、%@", comment: "VoiceOver for a room field. Argument is the original room name."), continuous(names.detailRoom))) }
        if previous { parts.append(NSLocalizedString("前回結果", comment: "Badge or VoiceOver description indicating a retained prior timetable change.")) }
        if inProgress { parts.append(NSLocalizedString("授業中", comment: "Badge or VoiceOver description indicating the lesson is active now.")) }
        return parts.joined(separator: voiceOverSeparator)
    }

    /// Choose the first spelling that fits one line. If none does, keep the
    /// last short spelling intact so the card can grow instead of truncating it.
    static func changeCardSubject(_ source: String, short: String?, fitsOneLine: (String) -> Bool) -> String {
        let spellings = changeCardSpellings(source, short: short)
        return spellings.first(where: fitsOneLine) ?? spellings[spellings.count - 1]
    }

    /// The spellings in the order they are tried; the last one is used when none fits one line.
    static func changeCardSpellings(_ source: String, short: String?) -> [String] {
        let original = cardLine(continuous(source))
        let shortFull = short.map { cardLine(continuous($0)) }
        return distinct([original, halfwidthKana(original)] + (shortFull.map { [$0, halfwidthKana($0)] } ?? [original]))
    }

    /// The room as written, then with half-width katakana for a card it does not fit.
    static func roomSpellings(_ source: String) -> [String] {
        distinct([continuous(source), PDFDisplayText.continuous(halfwidthKana(source))].map(cardLine))
    }

    /// The card's short names in both widths, or without any the full name with half-width katakana; nil without either.
    static func shorterSpellings(than full: String, short: [String]) -> [String]? {
        let halfwidth = halfwidthKana(full)
        var values: [String] = []
        for value in short.flatMap({ [$0, halfwidthKana($0)] })
        where !value.isEmpty && value != full && value != halfwidth && !values.contains(value) { values.append(value) }
        if values.isEmpty && halfwidth != full { values = [halfwidth] }
        return values.isEmpty ? nil : values
    }

    /// Leaves out a spelling equal to the one before it.
    private static func distinct(_ values: [String]) -> [String] {
        values.reduce(into: []) { if $0.last != $1 { $0.append($1) } }
    }

    private static var voiceOverSeparator: String {
        JapaneseDateDisplay.isEnglish(JapaneseDateDisplay.locale) ? ", " : "、"
    }

    static func periodLabel(_ first: Int, _ last: Int? = nil) -> String {
        if let last, first != last {
            return String(format: NSLocalizedString("%lld〜%lld限", comment: "Inclusive range of timetable periods. Arguments are first and last period."), first, last)
        }
        return String(format: NSLocalizedString("%lld限", comment: "A single numbered timetable period."), first)
    }

    static func periodListLabel(_ periods: [Int]) -> String {
        guard let first = periods.first, let last = periods.last else { return "" }
        let locale = JapaneseDateDisplay.locale
        let english = JapaneseDateDisplay.isEnglish(locale)
        if english && first <= last && Array(first...last) == periods { return periodLabel(first, last) }
        let numbers = periods.map { $0.formatted(.number.locale(locale)) }.joined(separator: english ? ", " : "・")
        return String(format: NSLocalizedString("%@限",
            comment: "Nonconsecutive timetable periods. Argument is a list of period numbers."), numbers)
    }

    static func clockRange(_ value: String) -> String {
        periodTime(value).replacingOccurrences(of: "\n", with: "")
    }

    static func periodTime(_ value: String) -> String {
        guard let separator = value.range(of: "[〜～~]", options: .regularExpression) else { return value }
        let start = String(value[..<separator.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        let end = String(value[separator.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        let rangeMark = JapaneseDateDisplay.isEnglish(JapaneseDateDisplay.locale) ? "–" : "〜"
        return "\(start)\n\(rangeMark)\n\(end)"
    }

    static func className(_ value: String) -> String {
        kana(value).replacingOccurrences(of: "_", with: "-")
    }

    static func classNames(_ values: [String]) -> String {
        values.map(className).joined(separator: NSLocalizedString("・", comment: "Separator between original class identifiers."))
    }

    /// Convert halfwidth katakana only when presenting timetable data. Source
    /// names stay unchanged so exact mapping rules still match PDF aliases.
    static func kana(_ value: String) -> String {
        var result = ""
        var halfwidthRun = ""
        for scalar in value.unicodeScalars {
            if (0xFF61...0xFF9F).contains(scalar.value) {
                halfwidthRun.append(String(scalar))
            } else {
                if !halfwidthRun.isEmpty {
                    result += halfwidthRun.precomposedStringWithCompatibilityMapping
                    halfwidthRun = ""
                }
                result.append(String(scalar))
            }
        }
        if !halfwidthRun.isEmpty {
            result += halfwidthRun.precomposedStringWithCompatibilityMapping
        }
        return result
    }

    /// Use compact katakana only for a room label that does not fit a card.
    static func halfwidthKana(_ value: String) -> String {
        var result = ""
        var katakana = ""
        func appendRun() {
            if !katakana.isEmpty {
                result += katakana.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? katakana
                katakana = ""
            }
        }
        for scalar in value.unicodeScalars {
            if (0x30A0...0x30FF).contains(scalar.value) {
                katakana.append(String(scalar))
            } else {
                appendRun()
                result.append(String(scalar))
            }
        }
        appendRun()
        return result
    }

    static func continuous(_ value: String) -> String {
        kana(PDFDisplayText.continuous(value))
    }
}
