import Foundation

enum SpecialScheduleKind: String, Codable, CaseIterable, Identifiable {
    case exam, examReturn

    var id: String { rawValue }
    var title: String {
        self == .exam ? NSLocalizedString("試験時間割", comment: "Title of the exam timetable document.")
            : NSLocalizedString("試験返却時間割", comment: "Title of the exam return timetable document.")
    }
}

struct SpecialScheduleLesson: Codable, Equatable {
    let date: String
    let className: String
    let period: Int
    let spanStart: Int
    let spanEnd: Int
    let timeRange: String?
    let lines: [String]
    let page: Int
    var sourceClassName: String? = nil
    /// The classroom given only in the remarks under the table; nil when the cell has a room of its own.
    var noteRoom: String? = nil

    var subject: String { lines.first ?? "" }
    var teacher: String { lines.count > 1 ? lines[1] : "" }
    /// As printed in the lesson's own cell.
    var cellRoom: String { lines.count > 2 ? lines[2] : "" }
    var room: String { cellRoom.isEmpty ? noteRoom ?? "" : cellRoom }
}

/// Scope comes from each parsed table, including its empty slots. Keeping class
/// and date membership together prevents a union from inventing cross-page scope.
struct SpecialScheduleScope: Codable, Equatable {
    let page: Int
    let classes: [String]
    let dates: [String]
}

struct RecoveredExamClockEvidence: Codable, Equatable {
    let acceptance: RecoveryAcceptance
    let times: [String: String]

    func matches(_ adopted: RecoveryAdopted) -> Bool {
        acceptance == adopted.acceptance || acceptance == adopted.previousAcceptance
    }
}

struct SpecialScheduleAnalysis: Codable, Equatable {
    static let parserVersion = 41
    var version = parserVersion
    let kind: SpecialScheduleKind
    let sourceDigest: String
    let sourceName: String
    let parsedAt: Date
    let schoolYear: Int
    let coveredDates: [String]
    let coveredClasses: [String]
    let periodTimes: [Int: String]
    var lessons: [SpecialScheduleLesson]
    var recovery: RecoveryAdopted? = nil
    var dedicatedTimeDate: String? = nil

    var scopes: [SpecialScheduleScope]? = nil
    var strictComparisonCoverage: Bool? = nil

    /// Verified chart entries keyed by the full period range, e.g. "2-3".
    /// Nil denotes an older stored analysis without independent chart evidence.
    var consecutiveTimes: [String: String]? = nil
    var recoveredExamClockEvidence: RecoveredExamClockEvidence? = nil
    /// The notes under the table that explain its short room names.
    var legend: RoomLegend? = nil

    var hasValidConsecutiveTimes: Bool {
        if let evidence = recoveredExamClockEvidence {
            guard kind == .exam, consecutiveTimes == nil,
                  let recovery, evidence.matches(recovery) else { return false }
        }
        let count = kind == .exam ? 6 : 8
        return (consecutiveTimes ?? recoveredExamClockEvidence?.times ?? [:]).allSatisfy { key, clock in
            let parts = key.split(separator: "-", omittingEmptySubsequences: false)
            guard parts.count == 2, let first = Int(parts[0]), let last = Int(parts[1]),
                  first >= 1, first < last, last <= count, key == "\(first)-\(last)",
                  clock.range(of: "^(?:[01][0-9]|2[0-3]):[0-5][0-9]〜(?:[01][0-9]|2[0-3]):[0-5][0-9]$",
                              options: .regularExpression) != nil else { return false }
            return clock.prefix(5) < clock.suffix(5)
        }
    }

    func independentContinuousClock(on date: String, className: String, periods: ClosedRange<Int>,
                                    matching displayed: SpecialScheduleLesson?) -> String? {
        guard periods.lowerBound < periods.upperBound, applies(date: date, className: className),
              kind == .exam || date == dedicatedTimeDate,
              let clock = (consecutiveTimes ?? recoveredExamClockEvidence?.times)?["\(periods.lowerBound)-\(periods.upperBound)"] else { return nil }
        let sameDay = lessons.filter { $0.date == date && $0.className == className }
        let covered = sameDay.filter { periods.contains($0.period) }
        guard let anchor = displayed ?? covered.first,
              covered.count == periods.count, Set(covered.map(\.period)) == Set(periods) else { return nil }
        func sameLesson(_ lesson: SpecialScheduleLesson) -> Bool {
            lesson.page == anchor.page && (lesson.sourceClassName ?? lesson.className) == (anchor.sourceClassName ?? anchor.className) &&
                lesson.subject == anchor.subject && lesson.teacher == anchor.teacher && lesson.room == anchor.room
        }
        guard covered.allSatisfy({ $0.spanStart == $0.period && $0.spanEnd == $0.period && sameLesson($0) }),
              !sameDay.contains(where: { ($0.period == periods.lowerBound - 1 || $0.period == periods.upperBound + 1) && sameLesson($0) }) else { return nil }
        return clock
    }

    var validStrictComparisonCoverage: Bool {
        let count = kind == .exam ? 6 : 8
        guard strictComparisonCoverage == true, recovery == nil, validScopes,
              let scopes, Set(periodTimes.keys) == Set(1...count) else { return false }
        return Self.strictSlotCount(scopes, periods: count) <= PDFSchoolParser.maximumRecords
    }

    static func strictSlotCount(_ scopes: [SpecialScheduleScope], periods: Int) -> Int {
        scopes.reduce(0) { $0 + $1.classes.count * $1.dates.count * periods }
    }

    func strictComparisonSnapshot(check: () throws -> Void = {}) throws -> RecoveryManualComparison.Snapshot? {
        guard recovery == nil, version == Self.parserVersion else { return nil }
        try check()
        typealias Comparison = RecoveryManualComparison
        var entries: [Comparison.Slot: [Comparison.Lesson]] = [:]
        if strictComparisonCoverage != nil {
            guard validStrictComparisonCoverage, let scopes else { return nil }
            let count = kind == .exam ? 6 : 8
            for scope in scopes {
                for name in scope.classes {
                    for date in scope.dates {
                        try check()
                        for period in 1...count { entries[.init(className: name, day: date, period: period)] = [] }
                    }
                }
            }
        }
        for lesson in lessons {
            try check()
            let slot = Comparison.sourceSlot(className: lesson.className, sourceClassName: lesson.sourceClassName,
                                             day: lesson.date, period: lesson.period)
            entries[slot, default: []].append(.init(subject: lesson.subject, teacher: lesson.teacher, room: lesson.cellRoom,
                spanStart: lesson.spanStart, spanEnd: lesson.spanEnd, time: timeRange(for: lesson)))
        }
        let documentKind: RecoveryDocumentKind = kind == .exam ? .exam : .return
        return .init(scope: .init(kind: documentKind.rawValue, schoolYear: schoolYear, term: nil, classes: coveredClasses,
                                  days: coveredDates, slots: Array(entries.keys)), entries: entries)
    }

    func applies(date: String, className: String) -> Bool {
        func contains(_ classes: [String]) -> Bool {
            classes.contains(className) || (version >= 31 &&
                TimetableSchedule.firstYearDepartments.contains(className) &&
                classes.contains(where: { $0.hasPrefix("1_") }))
        }
        if let scopes { return scopes.contains { $0.dates.contains(date) && contains($0.classes) } }
        return coveredDates.contains(date) && contains(coveredClasses)
    }

    /// Validate acquired scope independently of whether a slot contains a lesson.
    var validScopes: Bool {
        guard let scopes, !scopes.isEmpty, scopes.count <= 12 else { return false }
        var pairs: Set<String> = []
        for scope in scopes {
            guard (1...12).contains(scope.page), !scope.classes.isEmpty, !scope.dates.isEmpty,
                  scope.classes.count <= 64, scope.dates.count <= 31,
                  Set(scope.classes).count == scope.classes.count,
                  Set(scope.dates).count == scope.dates.count else { return false }
            for cls in scope.classes {
                guard cls.range(of: "^(?:[1-5]_(?:[1-3]|[A-Z]{2})|AI_[12])$", options: .regularExpression) != nil else { return false }
                for date in scope.dates {
                    guard let day = SchoolDate(iso8601: date), day.schoolYear == schoolYear,
                          pairs.insert(cls + "/" + date).inserted else { return false }
                }
            }
        }
        return Set(scopes.flatMap(\.classes)) == Set(coveredClasses) &&
            Set(scopes.flatMap(\.dates)) == Set(coveredDates) &&
            lessons.allSatisfy { lesson in
                scopes.contains { $0.page == lesson.page && $0.dates.contains(lesson.date) &&
                    $0.classes.contains(lesson.sourceClassName ?? lesson.className) }
            }
    }

    func periodTime(on date: String, period: Int) -> String? {
        guard coveredDates.contains(date) else { return nil }
        if let recovered = recovery?.document.times["\(date):\(period)"] { return recovered }
        if kind == .examReturn {
            // Old sorted date lists cannot prove the original first PDF column.
            guard let dedicatedTimeDate, coveredDates.contains(dedicatedTimeDate) else { return nil }
            if date != dedicatedTimeDate {
                guard (1...TimetableSchedule.normalPeriodTimes.count).contains(period) else { return nil }
                return TimetableSchedule.normalPeriodTimes[period - 1]
            }
        }
        return periodTimes[period]
    }

    /// A retained fragment must use individual verified period clocks. The
    /// original merged range remains available when the whole source cell is shown.
    func displayTime(for lesson: SpecialScheduleLesson, in periods: ClosedRange<Int>) -> String? {
        guard periods.contains(lesson.period), applies(date: lesson.date, className: lesson.className) else { return nil }
        if periods.lowerBound <= lesson.spanStart && periods.upperBound >= lesson.spanEnd { return timeRange(for: lesson) }
        return periodTime(on: lesson.date, period: lesson.period)
    }

    func timeRange(for lesson: SpecialScheduleLesson) -> String? {
        guard applies(date: lesson.date, className: lesson.className) else { return nil }
        if let recorded = lesson.timeRange { return recorded }
        guard let start = periodTime(on: lesson.date, period: lesson.spanStart)?
            .components(separatedBy: "〜").first,
              let end = periodTime(on: lesson.date, period: lesson.spanEnd)?
            .components(separatedBy: "〜").last else { return nil }
        return "\(start)〜\(end)"
    }
}

/// Reads only the two table layouts confirmed in the supplied PDFs. A changed
/// layout fails validation and never replaces the previous successful result.
/// The same full-content export format as the ordinary timetable. The special
/// material kind and parser version travel inside diagnostic.json.
#if DEBUG && TAKUPOKE_INTERNAL_DIAGNOSTICS
enum SpecialScheduleDiagnosticReport {
    static func make(_ diagnostic: PDFFullReadDiagnostic, kind: SpecialScheduleKind,
                     sourceName: String?, succeeded: Bool, failure: PDFParseError?,
                     trace: PDFDiagnosticSnapshot?) -> String? {
        var full = diagnostic
        full.materialKind = kind.rawValue
        full.parserVersion = SpecialScheduleAnalysis.parserVersion
        full.sourceName = sourceName
        full.analysisSucceeded = succeeded
        full.attemptFailure = failure
        full.trace = trace
        return (try? PDFFullDiagnosticEncoding.report(full)) ??
            (try? full.jsonData()).flatMap { String(data: $0, encoding: .utf8) }
                .map { "TAKUPOKE-PDF-FULL-JSON-1\n" + $0 }
    }
}

#endif

extension PDFClassAssignment {
    static func assign(_ lesson: SpecialScheduleLesson) -> SpecialScheduleLesson {
        let origin = lesson.sourceClassName ?? lesson.className
        let target = destination(sourceClass: origin, rawSubject: lesson.subject)
        return SpecialScheduleLesson(date: lesson.date, className: target, period: lesson.period,
            spanStart: lesson.spanStart, spanEnd: lesson.spanEnd, timeRange: lesson.timeRange,
            lines: lesson.lines, page: lesson.page, sourceClassName: target == origin ? nil : origin,
            noteRoom: lesson.noteRoom)
    }
}
