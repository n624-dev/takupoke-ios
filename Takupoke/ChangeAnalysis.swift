import Foundation

// Ported from denpa-schedule-csv (MIT). See LicenseDocuments/denpa-schedule-csv.txt.
struct ScheduleChange: Codable, Equatable {
    var change_date: String
    var class_name: String
    var period: String
    var before_subject: String
    var after_subject: String
    var teacher: String
    var room: String
    var note: String
    var raw_text: String
    var canonical_text: String
    var change_kind: String? = nil

    var readableOriginal: String? = nil
    struct AllTargets: Codable, Equatable {
        let classes: [String]
        let catalogVersion: Int
        var pending: ChangeUnresolvedTargets.Scope? = nil
    }

    var sourceRow: Int? = nil
    var allTargets: AllTargets? = nil
    var explicitTargets: [String]? = nil
    var retainedFrom: ChangeEditionProvenance? = nil
    var retainedPeriods: [Int]? = nil
    var sourceClasses: [String] { allTargets?.classes ?? explicitTargets ?? [displayClassName] }
    var hasMultipleTargets: Bool { allTargets != nil || explicitTargets != nil }
    // Persist only repeat occurrences; single rows retain the original notification fingerprint.
    var notificationOccurrence: Int? = nil

    static func notificationPeriod(_ period: String) -> String {
        let newNotation = period.precomposedStringWithCompatibilityMapping
            .rangeOfCharacter(from: CharacterSet(charactersIn: "・、限")) != nil
        return newNotation ? period : periods(in: period)?.map(String.init).joined(separator: ",") ?? period
    }

    static func sourceRowGroups(_ records: [Self]) -> [[Self]] {
        struct SourceRow: Hashable {
            let position: Int
            let previous: ChangeEditionProvenance?
        }
        var indices = [SourceRow: Int]()
        var groups = [[Self]]()
        for record in records {
            if let row = record.sourceRow, record.hasMultipleTargets {
                let key = SourceRow(position: row, previous: record.retainedFrom)
                if let index = indices[key] {
                    groups[index].append(record)
                    continue
                }
                indices[key] = groups.count
            }
            groups.append([record])
        }
        return groups
    }

    static func distinctSourceRows(_ records: [Self]) -> [Self] {
        sourceRowGroups(records).compactMap(\.first)
    }

    var reasonSource: String? = nil
    var reason: String? = nil
    var remainingNote: String? = nil
    var updated: ChangeTimestamp? = nil
    var personallyEdited: Bool? = nil
    var personalReason: Bool? = nil
    var personalUpdate: Bool? = nil

    var displayDate: String {
        ChangeNormalizer.readableDate(change_date, defaultYear: nil) ?? "月日を確認"
    }

    var originalForDisplay: String {
        if let readableOriginal { return readableOriginal }
        // Older rows only retained a labeled string. Limit conversion to the date field.
        return raw_text.components(separatedBy: " | ").map { field in
            guard field.hasPrefix("月日:") else { return field }
            let value = String(field.dropFirst(3))
            let year = SchoolDate(iso8601: change_date)?.schoolYear
            if ChangeNormalizer.matches(value, #"^[0-9]+(?:\.[0-9]+)?$"#) {
                let options = [false, true].compactMap {
                    ChangeNormalizer.readableDate(value, defaultYear: year, uses1904: $0)
                }
                return "月日:" + (options.contains(displayDate) ? displayDate : "月日を確認")
            }
            let day = value.contains("T") && ChangeTimestamp.parse(value) != nil ? String(value.prefix(10)) : value
            return "月日:" + (ChangeNormalizer.readableDate(day, defaultYear: year) ?? "月日を確認")
        }.joined(separator: " | ")
    }

    // Old successful results remain on disk until an explicit reparse, but their
    // class picker, filtering and labels use the same identity as new results.
    var displayClassName: String { ChangeNormalizer.canonicalClassName(class_name) }

    /// The workbook's 「変更内容」 (#258): 休講・補講・変更・教室変更, or 「-」 for a row without a
    /// classification. Kinds are never made from comparing subjects, teachers or rooms.
    enum Kind: Equatable {
        case cancellation, makeup, change, roomChange, unclassified
    }

    var kind: Kind {
        let value = (change_kind ?? note).precomposedStringWithCompatibilityMapping
            .trimmingCharacters(in: .whitespacesAndNewlines)
        switch value {
        case "休講": return .cancellation
        case "補講": return .makeup
        case "教室変更": return .roomChange
        case "-", "ー", "−", "―", "‐", "－": return .unclassified
        // Older saved results and other wording keep the previous meaning: a change.
        default: return .change
        }
    }

    var isCancellation: Bool { kind == .cancellation }
    var isMakeup: Bool { kind == .makeup }
    var isRoomChange: Bool { kind == .roomChange }

    /// A note that only repeats the kind (the note falls back to 「変更内容」) is not shown again.
    var displayedNote: String {
        let note = remainingNote ?? self.note
        let token = note.precomposedStringWithCompatibilityMapping.trimmingCharacters(in: .whitespacesAndNewlines)
        let kindText = (change_kind ?? "").precomposedStringWithCompatibilityMapping.trimmingCharacters(in: .whitespacesAndNewlines)
        if token == kindText || ["休講", "補講", "変更", "教室変更", "-", "ー", "−", "―", "‐", "－"].contains(token) { return "" }
        return note
    }

    /// The first period number, for ordering a day's changes numerically.
    var firstPeriodNumber: Int { detailPeriods?.min() ?? Int.max }

    var cardKindLabel: String {
        isCancellation ? "休講" : (isMakeup ? "補講" : "変更")
    }

    /// Every period with 「・」 and 「限」 (「5・6限」); a value that cannot be read stays as in the source.
    var displayPeriod: String {
        if let periods = detailPeriods { return periods.sorted().map(String.init).joined(separator: "・") + "限" }
        let value = period.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return "記載なし" }
        return value.range(of: "^[0-9]+$", options: .regularExpression) == nil ? period : "\(value)限"
    }

    /// The affected periods of a single saved change. The display groups
    /// adjacent periods after applying the change to each individual slot.
    var detailPeriods: [Int]? {
        if let retainedPeriods { return retainedPeriods.isEmpty ? nil : retainedPeriods }
        return Self.periods(in: period)
    }

    static func periods(in period: String) -> [Int]? {
        let value = period.precomposedStringWithCompatibilityMapping
            .replacingOccurrences(of: "〜", with: "~")
            .replacingOccurrences(of: "・", with: ",")
            .replacingOccurrences(of: "、", with: ",")
            .filter { !$0.isWhitespace }
        let parts: [String]
        if value.contains(",") {
            parts = value.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
        } else if value.contains("~") {
            let bounds = value.split(separator: "~", omittingEmptySubsequences: false)
            guard bounds.count == 2, let first = Int(bounds[0]), let last = Int(bounds[1]),
                  TimetablePeriods.all.contains(first), TimetablePeriods.all.contains(last), first < last else { return nil }
            return Array(first...last)
        } else {
            parts = [value]
        }
        let periods = parts.compactMap { part -> Int? in
            let number = ChangeNormalizer.replace(part, "(時限|限目|限)$", "")
            guard ChangeNormalizer.matches(number, "^[0-9]+$") else { return nil }
            return Int(number)
        }
        guard periods.count == parts.count, !periods.isEmpty,
              periods.allSatisfy({ TimetablePeriods.all.contains($0) }),
              Set(periods).count == periods.count else { return nil }
        return periods
    }
}

extension TimetableDisplayText {
    /// The workbook's kind name; empty for a 「-」 row, which has no classification (#258).
    static func changeKind(_ change: ScheduleChange) -> String {
        switch change.kind {
        case .cancellation: return NSLocalizedString("休講", comment: "Badge and detail heading for a canceled lesson.")
        case .makeup: return NSLocalizedString("補講", comment: "Badge and detail heading for a make-up lesson.")
        case .change: return NSLocalizedString("変更", comment: "Badge and detail heading for a changed lesson.")
        case .roomChange: return NSLocalizedString("教室変更", comment: "Badge and detail heading for a lesson moved to another room.")
        case .unclassified: return ""
        }
    }

    static func changeDate(_ change: ScheduleChange) -> String {
        let day = SchoolDate(iso8601: change.change_date) ??
            (try? ChangeNormalizer.date(change.change_date, defaultYear: nil)).flatMap(SchoolDate.init(iso8601:))
        guard let day else {
            return NSLocalizedString("月日を確認", comment: "Prompt to check the date when a saved timetable change has no recognized day.")
        }
        return JapaneseDateDisplay.full(day)
    }

    static func changePeriod(_ change: ScheduleChange) -> String {
        if change.period.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && change.retainedPeriods?.isEmpty != false {
            return NSLocalizedString("記載なし", comment: "A field was left blank in the original timetable document.")
        }
        if let periods = change.detailPeriods, JapaneseDateDisplay.isEnglish(JapaneseDateDisplay.locale) {
            return periodListLabel(periods)
        }
        return change.displayPeriod
    }
}

struct ChangeWeekdayConsent: Codable, Equatable {
    var digest: String
    var defaultYear: Int?
    var parserVersion: Int
    func matches(digest: String, defaultYear: Int?) -> Bool {
        self.digest == digest && self.defaultYear == defaultYear && parserVersion == ChangeAnalysis.parserVersion
    }
}

struct ChangeUnresolvedTargets: Codable, Equatable, Identifiable {
    struct Scope: Codable, Equatable {
        enum Reason: String, Codable { case undefinedSchoolYear, undefinedGrade }
        let schoolYear: Int
        let grades: [String]
        let reason: Reason

        var label: String {
            let locale = JapaneseDateDisplay.locale
            let gradeList = grades.joined(separator: JapaneseDateDisplay.isEnglish(locale) ? ", " : "、")
            let year = schoolYear.formatted(.number.grouping(.never).locale(locale))
            switch reason {
            case .undefinedSchoolYear: return String(format: NSLocalizedString("%@年度の対象定義なし（学 年 %@）", comment: "Timetable change review scope when there is no target class definition for the school year."), year, gradeList)
            case .undefinedGrade: return String(format: NSLocalizedString("%@年度の学 年 %@ の対象定義なし", comment: "Timetable change review scope when target classes are undefined for certain year groups."), year, gradeList)
            }
        }

        func includes(_ className: String) -> Bool {
            guard let grade = className.split(separator: "_").first.map(String.init) else { return false }
            return grades.contains(grade)
        }
    }

    let sourceRow: Int
    let date: String
    let period: String
    let scope: Scope
    let confirmed: [String]
    let catalogVersion: Int?
    let original: String
    let readableOriginal: String
    var id: Int { sourceRow }
    var summary: String {
        String(format: NSLocalizedString("%lld行目の「全」・%@", comment: "Preview summary for a timetable change with an unresolved meaning of “all”."), sourceRow, scope.label)
    }

}

extension ChangeUnresolvedTargets {
    static func selectableClasses(in pending: [Self]) -> [String] {
        SchoolClassCatalog.selectable.filter { name in pending.contains { $0.scope.includes(name) } }
    }
}

struct ChangeResolution {
    var records: [ScheduleChange] = []
    var unresolved: [ChangeUnresolvedTargets] = []
    var isEmpty: Bool { records.isEmpty && unresolved.isEmpty }
}

struct PendingChangeCoverage {
    private struct DayGrade: Hashable {
        let date: String
        let grade: String
    }
    private struct Periods {
        var hasUnknown = false
        var confirmed = Set<Int>()
    }
    private let periods: [DayGrade: Periods]

    init(_ targets: [ChangeUnresolvedTargets]) {
        var periods = [DayGrade: Periods]()
        for target in targets {
            let affected = ScheduleChange.periods(in: target.period)
            for grade in target.scope.grades {
                let key = DayGrade(date: target.date, grade: grade)
                if let affected { periods[key, default: Periods()].confirmed.formUnion(affected) }
                else { periods[key, default: Periods()].hasUnknown = true }
            }
        }
        self.periods = periods
    }

    func includes(date: String, className: String, period: String) -> Bool {
        guard let affected = periodsFor(date: date, className: className) else { return false }
        guard !affected.hasUnknown, let slots = ScheduleChange.periods(in: period) else { return true }
        return !affected.confirmed.isDisjoint(with: slots)
    }

    func includes(_ row: ScheduleChange) -> Bool {
        includes(date: row.change_date, className: row.displayClassName, period: row.period)
    }

    func affectedTimetablePeriods(_ row: ScheduleChange) -> [Int]? {
        guard let slots = row.detailPeriods else { return nil }
        guard let affected = periodsFor(date: row.change_date, className: row.displayClassName) else { return [] }
        return affected.hasUnknown ? slots : slots.filter(affected.confirmed.contains)
    }

    func partition(date: String, className: String, period: String) -> (pending: String, confirmed: String)? {
        guard let affected = periodsFor(date: date, className: className), !affected.hasUnknown,
              let slots = ScheduleChange.periods(in: period) else { return nil }
        let pending = slots.filter(affected.confirmed.contains)
        let confirmed = slots.filter { !affected.confirmed.contains($0) }
        guard !pending.isEmpty, !confirmed.isEmpty else { return nil }
        return (pending.map(String.init).joined(separator: ","), confirmed.map(String.init).joined(separator: ","))
    }

    private func periodsFor(date: String, className: String) -> Periods? {
        guard let grade = className.split(separator: "_").first.map(String.init) else { return nil }
        return periods[DayGrade(date: date, grade: grade)]
    }
}

struct RetainedChangeEdition: Codable, Equatable {
    let sourceDigest: String
    let sourceName: String
    let parserVersion: Int
    let defaultYear: Int?
    let parsedAt: Date
    let sourceModifiedAt: Date?
    var personalSourceIdentity: String? = nil
    var sourceSelectionIdentity: String? = nil
    var records: [ScheduleChange]

    var provenance: ChangeEditionProvenance {
        .init(sourceDigest: sourceDigest, sourceName: sourceName, parserVersion: parserVersion,
              defaultYear: defaultYear, parsedAt: parsedAt, sourceModifiedAt: sourceModifiedAt)
    }
}

struct ChangeEditionProvenance: Codable, Hashable {
    let sourceDigest: String
    let sourceName: String
    let parserVersion: Int
    let defaultYear: Int?
    let parsedAt: Date
    let sourceModifiedAt: Date?
}

struct ChangeManualNoticeEvidence: Codable, Equatable {
    struct Subjects: Codable, Equatable {
        let before: String
        let after: String

        init(_ record: ScheduleChange) {
            before = ScheduleUpdateNotice.digest(record.before_subject)
            after = ScheduleUpdateNotice.digest(record.after_subject)
        }
    }

    var personalResults: [String]
    var protectedPreviousResults: [String]
    // Independently verified source values for applied corrections and exclusions.
    var verifiedOriginals: [String: String]
    var verifiedExclusions: [String]
    var verifiedOriginalSubjects: [String: Subjects]? = nil
}

struct ChangeAnalysis: Codable {
    static let parserVersion = SchoolClassCatalog.xlsxParserVersion
    var sourceModifiedAt: Date? = nil
    var personalEdit: Bool? = nil
    var personalSourceIdentity: String? = nil
    var sourceSelectionIdentity: String? = nil
    var version = parserVersion
    var sourceDigest: String
    var sourceName: String
    var defaultYear: Int?
    var parsedAt: Date
    var records: [ScheduleChange]
    var weekdayConsent: ChangeWeekdayConsent? = nil
    var rowSkipConsent: ChangeRowSkipConsent? = nil
    var unresolvedTargets: [ChangeUnresolvedTargets]? = nil
    var retainedEditions: [RetainedChangeEdition]? = nil
    var undonePersonalNoticeFingerprints: [String]? = nil
    var manualNoticeEvidence: ChangeManualNoticeEvidence? = nil
    // Only a verified editor save can certify explicitly excluded source rows.
    var excludedSourceRowCount: Int? = nil

    var pendingTargets: [ChangeUnresolvedTargets] { unresolvedTargets ?? [] }
    var pendingSelectableClasses: [String] { ChangeUnresolvedTargets.selectableClasses(in: pendingTargets) }
    var isPartial: Bool { !pendingTargets.isEmpty }
    /// Newest first, so an older edition only fills what a newer one leaves open. Earlier versions
    /// reversed the saved order on every analysis; the analysis time restores it.
    var retainedRecords: [RetainedChangeEdition] {
        guard let editions = retainedEditions else { return [] }
        guard zip(editions, editions.dropFirst()).contains(where: { $0.parsedAt < $1.parsedAt }) else { return editions }
        return editions.enumerated().sorted {
            $0.element.parsedAt == $1.element.parsedAt ? $0.offset < $1.offset : $0.element.parsedAt > $1.element.parsedAt
        }.map(\.element)
    }
    var hasOnlyUnresolvedTargets: Bool {
        isPartial && records.isEmpty && retainedRecords.allSatisfy { $0.records.isEmpty }
    }

    var scheduleRecords: [ScheduleChange] {
        guard !retainedRecords.isEmpty else { return records }
        let coverage = PendingChangeCoverage(pendingTargets)
        let retained = retainedRecords.reversed().flatMap { edition in
            edition.records.map { record in
                var previous = record
                previous.retainedFrom = edition.provenance
                if let remaining = coverage.affectedTimetablePeriods(record), remaining != record.detailPeriods {
                    previous.retainedPeriods = remaining
                }
                return previous
            }
        }
        return retained + records
    }

    func pendingTargets(for classes: [String], dates: ClosedRange<SchoolDate>? = nil) -> [ChangeUnresolvedTargets] {
        pendingTargets.filter { target in
            let affectsClass = classes.isEmpty || classes.contains(where: target.scope.includes)
            guard affectsClass else { return false }
            guard let dates else { return true }
            return SchoolDate(iso8601: target.date).map(dates.contains) == true
        }
    }

    var hasValidRecordCount: Bool {
        if !records.isEmpty || isPartial {
            return excludedSourceRowCount == nil && records.count <= ChangeNormalizer.maximumRecords &&
                pendingTargets.count <= ChangeNormalizer.maximumRows &&
                retainedRecords.reduce(0) { $0 + $1.records.count } <= ChangeNormalizer.maximumRecords &&
                (isPartial || retainedRecords.isEmpty)
        }
        guard let excludedSourceRowCount, (1...ChangeNormalizer.maximumRows).contains(excludedSourceRowCount),
              let defaultYear, (1900...9998).contains(defaultYear),
              personalSourceIdentity?.isEmpty == false, weekdayConsent == nil, rowSkipConsent == nil else { return false }
        return true
    }

    func matches(record: MaterialRecord, defaultYear: Int?) -> Bool {
        guard let defaultYear else { return false }
        return personalSourceIdentity == record.personalChangeIdentity(for: defaultYear) &&
        sourceDigest == record.digest && version == Self.parserVersion &&
        self.defaultYear == defaultYear && weekdayConsent == record.source.weekdayConsent &&
        rowSkipConsent == record.source.rowSkipConsent
    }
}

extension ChangeAnalysis {
    init(sourceDigest: String, sourceName: String, defaultYear: Int?, parsedAt: Date, resolution: ChangeResolution) {
        self.init(sourceDigest: sourceDigest, sourceName: sourceName, defaultYear: defaultYear,
            parsedAt: parsedAt, records: resolution.records)
        unresolvedTargets = resolution.unresolved.isEmpty ? nil : resolution.unresolved
    }

    /// `headings` are the `ChangeNormalizer.headingKey` values of this file.
    /// The originals are found by `ChangeNormalizer.originalKey`. Different rows can share a key, so their cells,
    /// whose columns belong to `originalHeaders`, decide.
    mutating func retainLastKnown(from previous: ChangeAnalysis?, undoneTargetRows: Set<Int> = [],
                                 undoneOriginals: [String: [ChangeNormalizer.OriginalRows]] = [:],
                                 settledOriginals: [String: [ChangeNormalizer.OriginalRows]] = [:],
                                 excludedRows: Set<Int> = [],
                                 excludedOriginals: [String: [ChangeNormalizer.OriginalRows]] = [:], originalHeaders: [String] = [],
                                 headings: Set<String> = [],
                                 check: () throws -> Void) throws {
        guard isPartial, let previous else { return }
        let coverage = PendingChangeCoverage(pendingTargets)
        var undone = Set(previous.sourceDigest == sourceDigest ? previous.undonePersonalNoticeFingerprints ?? [] : [])
        var editions = previous.retainedRecords
        editions.insert(RetainedChangeEdition(sourceDigest: previous.sourceDigest, sourceName: previous.sourceName,
            parserVersion: previous.version, defaultYear: previous.defaultYear, parsedAt: previous.parsedAt,
            sourceModifiedAt: previous.sourceModifiedAt, personalSourceIdentity: previous.personalSourceIdentity,
            sourceSelectionIdentity: previous.sourceSelectionIdentity, records: previous.records), at: 0)
        typealias Identity = ScheduleNotificationSnapshot.Change
        // The identity keeps duplicate occurrences separate and can follow a row
        // across file versions. Older evidence can only fill a still-pending period.
        var seenPeriods = [Identity: Set<Int>]()
        var seenUndated = Set<Identity>()
        let currentIdentities = Set(records.map(Identity.from))
        let currentFingerprints = Set(currentIdentities.map(\.fingerprint))
        // A correction that was withdrawn and made again is no longer withdrawn.
        undone.subtract(currentFingerprints)
        let headings = headings.union(ChangeNormalizer.knownHeadings)
        var keys = [String: String]()
        func key(_ record: ScheduleChange) -> String {
            if let known = keys[record.raw_text] { return known }
            let key = ChangeNormalizer.originalKey(record.raw_text, headings: headings)
            keys[record.raw_text] = key
            return key
        }
        var acceptedRows = [Int: String]()
        for record in records {
            try check()
            if let row = record.sourceRow { acceptedRows[row] = key(record) }
        }
        for target in pendingTargets { acceptedRows[target.sourceRow] = nil }
        let retained = try editions.compactMap { edition -> RetainedChangeEdition? in
            var copy = edition
            var originalRows = [String: Set<Int>]()
            for record in edition.records {
                try check()
                if let row = record.sourceRow { originalRows[record.raw_text, default: []].insert(row) }
            }
            copy.records = try edition.records.compactMap { record in
                try check()
                guard coverage.includes(record) else { return nil }
                // The current parser read the same file and left this row open. An earlier parser's answer for it
                // can be the mistake that was corrected since. The user's own corrections do not depend on the parser.
                if edition.sourceDigest == sourceDigest, edition.parserVersion < version, record.personallyEdited != true { return nil }
                let identity = Identity.from(record)
                let matchesRow = edition.sourceDigest == sourceDigest && record.sourceRow.map {
                    excludedRows.contains($0) || (record.personallyEdited == true && undoneTargetRows.contains($0))
                } == true
                let original = key(record)
                let uniqueOriginal = originalRows[record.raw_text]?.count == 1
                // Every identical row was withdrawn or has a new result, so it does not matter which one this came from.
                func same(in originals: [String: [ChangeNormalizer.OriginalRows]]) -> ChangeNormalizer.OriginalRows? {
                    originals[original]?.first { ChangeNormalizer.isOriginal(record.raw_text, cells: $0.cells, headers: originalHeaders) }
                }
                func covered(_ originals: [String: [ChangeNormalizer.OriginalRows]]) -> Bool {
                    guard let rows = originalRows[record.raw_text]?.count, let current = same(in: originals) else { return false }
                    return rows <= current.count
                }
                let withdrawnOriginal = covered(undoneOriginals)
                let samePersonalOriginal = withdrawnOriginal && record.personallyEdited == true && personalSourceIdentity != nil &&
                    edition.personalSourceIdentity == personalSourceIdentity
                // Within one file the row number already tells which row was excluded.
                let sameExcludedOriginal = edition.sourceDigest != sourceDigest && uniqueOriginal && sourceSelectionIdentity != nil &&
                    (edition.sourceSelectionIdentity ?? edition.personalSourceIdentity) == sourceSelectionIdentity &&
                    same(in: excludedOriginals) != nil
                let sameSettledOriginal = covered(settledOriginals) && sourceSelectionIdentity != nil &&
                    (edition.sourceSelectionIdentity ?? edition.personalSourceIdentity) == sourceSelectionIdentity
                if matchesRow || samePersonalOriginal || sameExcludedOriginal || sameSettledOriginal {
                    if !currentFingerprints.contains(identity.fingerprint) { undone.insert(identity.fingerprint) }
                    return nil
                }
                // The same row of the same file has a new result, even if identical rows are now counted differently.
                if edition.sourceDigest == sourceDigest, let row = record.sourceRow, acceptedRows[row] == original { return nil }
                guard !undone.contains(identity.fingerprint), !currentIdentities.contains(identity) else { return nil }
                guard let affected = coverage.affectedTimetablePeriods(record) else {
                    return record.retainedPeriods == nil && seenUndated.insert(identity).inserted ? record : nil
                }
                let unseen = affected.filter { !seenPeriods[identity, default: []].contains($0) }
                guard !unseen.isEmpty else { return nil }
                seenPeriods[identity, default: []].formUnion(unseen)
                var retained = record
                retained.retainedPeriods = unseen == ScheduleChange.periods(in: record.period) ? nil : unseen
                return retained
            }
            return copy.records.isEmpty ? nil : copy
        }
        guard retained.reduce(0, { $0 + $1.records.count }) <= ChangeNormalizer.maximumRecords else {
            throw ChangeParseError(code: .limit)
        }
        retainedEditions = retained.isEmpty ? nil : retained
        undonePersonalNoticeFingerprints = undone.isEmpty ? nil : undone.sorted()
    }
}

extension MaterialRecord {
    func personalChangeIdentity(for year: Int?) -> String? {
        guard let year, source.personalChanges?.year == year else { return nil }
        return source.selectionID ?? storedName
    }
}

struct ChangeRowSkipConsent: Codable, Equatable {
    var sourceIdentity: String
    var digest: String
    var defaultYear: Int?
    var parserVersion: Int
    var rows: [Int]

    /// The user's decision belongs to the original rows, not an app release.
    /// Reuse still requires a fresh read and validation by the current parser.
    func identifies(sourceIdentity: String, digest: String, defaultYear: Int?) -> Bool {
        self.sourceIdentity == sourceIdentity && self.digest == digest && self.defaultYear == defaultYear &&
        (1...ChangeAnalysis.parserVersion).contains(parserVersion) &&
        !rows.isEmpty && rows == Array(Set(rows)).sorted() &&
        rows.allSatisfy { (1...ChangeNormalizer.maximumRows).contains($0) }
    }

    func matches(sourceIdentity: String, digest: String, defaultYear: Int?) -> Bool {
        parserVersion == ChangeAnalysis.parserVersion &&
        identifies(sourceIdentity: sourceIdentity, digest: digest, defaultYear: defaultYear)
    }
}

struct ChangeReviewField: Equatable {
    var title: String
    var value: String
}

struct ChangeReviewRow: Equatable, Identifiable {
    var id: Int
    var warning: ChangeParseError
    var fields: [ChangeReviewField]
    var canSkip: Bool { warning.code == .weekdayMismatch || warning.code == .weekdayOnly }
}

struct ChangeReviewGroup: Identifiable {
    var rows: [ChangeReviewRow]
    var id: Int { rows[0].id }
    var rowIDs: Set<Int> { Set(rows.map(\.id)) }
    var rangeLabel: String { Self.rangeLabel(rows.map(\.id)) }
    var accessibilityID: String {
        rows.count == 1 ? "change-skip-row-\(id)" : "change-skip-group-\(id)-\(rows.last!.id)"
    }

    static func group(_ rows: [ChangeReviewRow]) -> [Self] {
        var groups: [Self] = []
        for row in rows {
            if let previous = groups.last?.rows.last,
               previous.id < Int.max, row.id == previous.id+1,
               placeholder(previous), placeholder(row), previous.fields == row.fields,
               previous.warning.printedWeekday == row.warning.printedWeekday {
                groups[groups.count-1].rows.append(row)
            } else { groups.append(Self(rows:[row])) }
        }
        return groups
    }

    private static func placeholder(_ row: ChangeReviewRow) -> Bool {
        row.warning.code == .weekdayOnly && row.fields.count <= 1 &&
        row.fields.allSatisfy { ["曜日", "曜"].contains(ChangeNormalizer.token($0.title)) }
    }

    static func rangeLabel(_ rowIDs: [Int]) -> String {
        let sorted = Set(rowIDs).sorted()
        guard let first = sorted.first else { return "" }
        var ranges: [String] = [], start = first, end = first
        func appendRange() {
            let label = start == end
                ? String(format: NSLocalizedString("%lld行目", comment: "A single row number in a workbook."), start)
                : String(format: NSLocalizedString("%lld〜%lld行目", comment: "The first and last row numbers of an inclusive workbook range."), start, end)
            ranges.append(label)
        }
        for row in sorted.dropFirst() {
            if end < Int.max, row == end+1 { end = row }
            else { appendRange(); start = row; end = row }
        }
        appendRange()
        return ranges.joined(separator: NSLocalizedString("、", comment: "Separator for a list of workbook row numbers or other items."))
    }
}

struct ChangeParseAttempt: Codable {
    var date: Date
    var sourceDigest: String?
    var defaultYear: Int?
    var failure: ChangeParseError?
    var parserVersion: Int? = nil

    func matches(digest: String, defaultYear: Int?) -> Bool {
        guard let defaultYear, (1900...9998).contains(defaultYear) else { return false }
        return sourceDigest == digest && self.defaultYear == defaultYear && parserVersion == ChangeAnalysis.parserVersion
    }

    static func needsAnalysis(digest: String, defaultYear: Int?, analysis: ChangeAnalysis?, attempt: ChangeParseAttempt?, weekdayConsent: ChangeWeekdayConsent? = nil, rowSkipConsent: ChangeRowSkipConsent? = nil, personalSourceIdentity: String? = nil) -> Bool {
        // An invalid configured year must be corrected before acquisition/parse.
        guard let defaultYear, (1900...9998).contains(defaultYear) else { return false }
        if analysis?.sourceDigest == digest, analysis?.version == ChangeAnalysis.parserVersion,
           analysis?.defaultYear == defaultYear, analysis?.personalSourceIdentity == personalSourceIdentity, analysis?.weekdayConsent == weekdayConsent,
           analysis?.rowSkipConsent == rowSkipConsent { return false }
        if attempt?.sourceDigest == digest, attempt?.defaultYear == defaultYear,
           attempt?.parserVersion == ChangeAnalysis.parserVersion, let failure = attempt?.failure,
           failure.code != .cancelled && failure.code != .storage,
           // With personal corrections, the person has to confirm this file first and reading it again gives the same answer.
           // Without them, only the confirmation itself was out of date.
           failure.code != .staleConfirmation || personalSourceIdentity != nil { return false }
        return true
    }
}

// Deliberately separate from the persisted, successful ChangeAnalysis.
struct ChangePreview {
    var sourceName: String
    var defaultYear: Int?
    var records: [ScheduleChange]
    var warnings: [ChangeParseError]
    var unresolvedTargets: [ChangeUnresolvedTargets] = []
    var sourceIdentity: String? = nil
    var sourceDigest: String? = nil
    var parserVersion: Int = ChangeAnalysis.parserVersion
    var reviewRows: [ChangeReviewRow] = []
    var excludedRows: Set<Int> = []
    var editor: ChangeWorkbookReview? = nil
    var usesDateDerivedWeekdays = false
    var reviewGroups: [ChangeReviewGroup] { ChangeReviewGroup.group(reviewRows) }
    var canCorrectWeekdays: Bool { sourceIdentity != nil && sourceDigest != nil && !warnings.isEmpty && warnings.allSatisfy(\.canCorrectWeekday) }
    var canSkipRows: Bool { sourceIdentity != nil && sourceDigest != nil && reviewRows.contains(where: \.canSkip) }
}

struct ChangeParseError: Error, Codable, LocalizedError, Equatable {
    enum Code: String, Codable {
        case invalidArchive, limit, invalidXML, missingSheet, unsupported, headers
        case date, defaultYear, year, classes, unknownAll, empty, cancelled, storage, staleConfirmation
        case formula, formulaCache, weekdayMismatch, weekdayOnly, mergedCells, dateSystem, cellType, conflictingColumns
    }
    var code: Code
    var row: Int? = nil
    var printedWeekday: String? = nil
    var calculatedWeekday: String? = nil
    var column: Int? = nil
    var competingColumn: Int? = nil
    var unresolvedScope: ChangeUnresolvedTargets.Scope? = nil
    var canCorrectWeekday: Bool { code == .weekdayMismatch && printedWeekday.map(ChangeNormalizer.knownWeekday) == true && calculatedWeekday != nil }
    var permitsPreview: Bool { code == .formulaCache || code == .weekdayMismatch || code == .weekdayOnly }
    var errorDescription: String? {
        let detail: String
        switch code {
        case .invalidArchive: detail = NSLocalizedString("XLSXの構造を読み取れません。破損・暗号化されたファイルは解析できません。", comment: "User-facing error and correction instructions for a timetable changes workbook.")
        case .limit: detail = NSLocalizedString("ファイルが解析可能なサイズ・行数・件数の上限を超えています。", comment: "User-facing error and correction instructions for a timetable changes workbook.")
        case .invalidXML: detail = NSLocalizedString("XLSX内の表の構造が不正です。", comment: "User-facing error and correction instructions for a timetable changes workbook.")
        case .missingSheet: detail = NSLocalizedString("「時間割変更」シートが見つからないか、重複しています。", comment: "User-facing error and correction instructions for a timetable changes workbook.")
        case .unsupported: detail = NSLocalizedString("このXLSXには未対応の構造や外部参照が含まれています。", comment: "User-facing error and correction instructions for a timetable changes workbook.")
        case .formula: detail = NSLocalizedString("見出し、または曜日以外の列に数式があります。この箇所の数式は解析できません。", comment: "User-facing error and correction instructions for a timetable changes workbook.")
        case .formulaCache: detail = NSLocalizedString("曜日の計算結果が保存されていません。内容を確認して修正できます。", comment: "User-facing error and correction instructions for a timetable changes workbook.")
        case .weekdayMismatch: detail = NSLocalizedString("曜日と月日が一致しないか、曜日の表記を確認できません。内容を確認して修正できます。", comment: "User-facing error and correction instructions for a timetable changes workbook.")
        case .weekdayOnly: detail = NSLocalizedString("曜日以外の値がない行があります。内容を確認して、その行を除外できます。", comment: "User-facing error and correction instructions for a timetable changes workbook.")
        case .mergedCells: detail = NSLocalizedString("見出しや表の行に結合セルがあります。結合された値は推測して補えません。", comment: "User-facing error and correction instructions for a timetable changes workbook.")
        case .dateSystem: detail = NSLocalizedString("ブックの日付システムを確認できません。", comment: "User-facing error and correction instructions for a timetable changes workbook.")
        case .cellType: detail = NSLocalizedString("表に未対応のセル形式やExcelのエラー値があります。", comment: "User-facing error and correction instructions for a timetable changes workbook.")
        case .headers: detail = NSLocalizedString("必要な見出し（学 年・学科・クラス・月日）がないか、見出しが重複しています。", comment: "User-facing error and correction instructions for a timetable changes workbook.")
        case .date: detail = NSLocalizedString("日付を確定できません。年なし日付の場合は補完する年を指定してください。", comment: "User-facing error and correction instructions for a timetable changes workbook.")
        case .defaultYear: detail = NSLocalizedString("西暦1900〜9998の学校年度を入力してください。", comment: "User-facing error and correction instructions for a timetable changes workbook.")
        case .year: detail = NSLocalizedString("学年の指定を読み取れません。", comment: "User-facing error and correction instructions for a timetable changes workbook.")
        case .classes: detail = NSLocalizedString("クラスの指定を読み取れません。", comment: "User-facing error and correction instructions for a timetable changes workbook.")
        case .unknownAll:
            if let unresolvedScope { detail = String.localizedStringWithFormat(NSLocalizedString("「全」の一部または全部を確認してください。%@。", comment: "Workbook warning with the unresolved target-class scope."), unresolvedScope.label) }
            else { detail = NSLocalizedString("「全」の対象クラスを確認し、この行に入力してください。", comment: "User-facing error and correction instructions for a timetable changes workbook.") }
        case .conflictingColumns: detail = NSLocalizedString("同じ項目の列に異なる値があります。元の記載を確認し、使う値を入力してください。", comment: "User-facing error and correction instructions for a timetable changes workbook.")
        case .empty: detail = NSLocalizedString("時間割変更の行がありません。空の結果では前回の解析結果を置き換えません。", comment: "User-facing error and correction instructions for a timetable changes workbook.")
        case .cancelled: detail = NSLocalizedString("解析を中止しました。", comment: "User-facing error and correction instructions for a timetable changes workbook.")
        case .staleConfirmation: detail = NSLocalizedString("資料・補完年度・確認内容が変わりました。現在の資料を解析して、内容を確認し直してください。", comment: "User-facing error and correction instructions for a timetable changes workbook.")
        case .storage: detail = NSLocalizedString("解析結果を保存できません。", comment: "User-facing error and correction instructions for a timetable changes workbook.")
        }
        guard let row else { return detail }
        return String(format: NSLocalizedString("%lld行目：%@", comment: "The workbook row number and the explanation of its error."), row, detail)
    }
}

struct ChangeEditBaseline: Equatable {
    let personal: PersonalChangeSettings?
    let weekday: ChangeWeekdayConsent?
    let skipped: ChangeRowSkipConsent?

    init(source: MaterialSource) {
        personal = source.personalChanges
        weekday = source.weekdayConsent
        skipped = source.rowSkipConsent
    }
}

struct ChangeWorkbookReview {
    let id = UUID()
    var baseline: ChangeEditBaseline? = nil
    var sheets: [String]
    var table: ChangeEditTable
    var layout: ChangeColumnLayout
    var requiresLayoutConfirmation: Bool
    var edits: [Int: ChangeRowEdit] = [:]
    var conflicts: Set<Int> = []
    var previous: [ChangeEdits.Entry] = []
    /// The headings `edits` was saved under; the user can change those of the table.
    var openedHeaders: [String]? = nil
}

/// Column indexes are zero-based. Row numbers are the physical one-based XLSX numbers.
struct ChangeRowEdit: Codable, Equatable {
    var values: [Int: String] = [:]
    var excluded = false
    var deriveWeekday = false
    // nil also decodes decisions saved before the weekday control could be turned off explicitly.
    var keepPrintedWeekday: Bool? = nil
    var isEmpty: Bool { values.isEmpty && !excluded && !deriveWeekday && keepPrintedWeekday != true }
    var isExclusionOnly: Bool { excluded && values.isEmpty && !deriveWeekday && keepPrintedWeekday != true }

    mutating func chooseDateDerivedWeekday(_ derive: Bool) {
        deriveWeekday = derive
        keepPrintedWeekday = derive ? nil : true
    }
}

struct ChangeEdits: Codable, Equatable {
    struct Original: Codable, Hashable {
        var values: [String]
        var issues: [Int: ChangeParseError.Code]
        var sources: [Int: String]
        var date1904: Bool? = nil
    }
    struct Entry: Codable, Equatable {
        var row: Int
        var original: Original
        var occurrences: Int
        var edit: ChangeRowEdit
        var valueLabels: [Int: String]? = nil
        var editedSerialUses1904: Bool? = nil
        var dateColumn: Int? = nil
        var dateSchoolYear: Int? = nil
    }
    var sourceIdentity: String
    var digest: String
    var defaultYear: Int
    var sheet: String
    var headers: [String]
    var entries: [Entry]
    var originalHeaders: [String]? = nil
    var headerSources: [Int: String]? = nil
    var reviewedHeaderRow: Int? = nil
    var physicalWidth: Int? = nil
}

/// One action can operate on the listed rows. Row identity is still saved independently.
struct ChangeIssueGroup: Identifiable, Hashable {
    var code: ChangeParseError.Code
    var column: Int
    var rows: [Int]
    var printed = ""
    var formula = false
    var blankField = false
    var optional = false
    enum Saved: Hashable { case excluded, derived, printed, field(String) }
    var saved: Saved? = nil
    struct Carryover: Hashable {
        let original: ChangeEdits.Original
        let offersPriorExclusion: Bool
    }
    var carryover: Carryover? = nil
    var id: String {
        switch saved {
        case .excluded: return "excluded"
        case .derived: return "derived"
        case .printed: return "printed"
        case .field: return "field-\(column)-\(rows[0])"
        case nil: return "\(code.rawValue)-\(column)-\(rows[0])"
        }
    }

    static func savedGroups(_ edits: [Int: ChangeRowEdit]) -> [Self] {
        struct Key: Hashable { var action: Saved; var column: Int }
        var members: [Key: [Int]] = [:], order: [Key] = []
        func append(_ action: Saved, _ column: Int, row: Int) {
            let key = Key(action: action, column: column)
            if members[key] == nil { order.append(key) }
            members[key, default: []].append(row)
        }
        for row in edits.keys.sorted() {
            guard let edit = edits[row] else { continue }
            if edit.excluded { append(.excluded, -1, row: row) }
            if edit.deriveWeekday { append(.derived, -2, row: row) }
            if edit.keepPrintedWeekday == true { append(.printed, -3, row: row) }
            for column in edit.values.keys.sorted() {
                if let value = edit.values[column] { append(.field(value), column, row: row) }
            }
        }
        return order.map { Self(code: .staleConfirmation, column: $0.column, rows: members[$0]!, saved: $0.action) }
    }

    enum Action { case exclude, weekday, value(String), undo }

    func apply(_ action: Action, selecting selected: Set<Int>, headers: [String], edits: inout [Int: ChangeRowEdit]) {
        for row in rows where selected.contains(row) {
            switch action {
            case .undo:
                switch saved {
                case .excluded: edits[row]?.excluded = false
                case .derived: edits[row]?.deriveWeekday = false
                case .printed: edits[row]?.keepPrintedWeekday = nil
                case .field: edits[row]?.values.removeValue(forKey: column)
                case nil: break
                }
            case .exclude: edits[row, default: ChangeRowEdit()].excluded = true
            case .weekday: edits[row, default: ChangeRowEdit()].chooseDateDerivedWeekday(true)
            case .value(let value):
                guard headers.indices.contains(column) else { continue }
                edits[row, default: ChangeRowEdit()].values[column] = value
                let header = ChangeNormalizer.token(headers[column])
                if ["曜", "曜日"].contains(header) {
                    edits[row, default: ChangeRowEdit()].chooseDateDerivedWeekday(false)
                } else if header == "月日", edits[row]?.keepPrintedWeekday != true {
                    edits[row, default: ChangeRowEdit()].deriveWeekday = true
                }
            }
        }
    }

    func confirmExclusions(selecting selected: Set<Int>, table: ChangeEditTable, defaultYear: Int,
                           edits: inout [Int: ChangeRowEdit], conflicts: inout Set<Int>) {
        guard let carryover else { return }
        for row in rows where selected.contains(row) && conflicts.contains(row) {
            guard row > table.headerRow, table.rows.indices.contains(row - 1), edits[row]?.isEmpty != false,
                  table.original(at: row) == carryover.original,
                  table.isOriginalWeekdayOnly(row, defaultYear: defaultYear) else { continue }
            edits[row] = ChangeRowEdit(excluded: true)
            conflicts.remove(row)
        }
    }

    static func groups(_ problems: [Int: [ChangeParseError]], table: ChangeEditTable, edits: [Int: ChangeRowEdit] = [:],
                       conflicts: Set<Int> = [], previous: [ChangeEdits.Entry] = []) -> [Self] {
        struct Field: Hashable { let code: ChangeParseError.Code; let column: Int; let blank: Bool }
        var groups: [Self] = []
        var fields: [Field: Int] = [:]
        var carryovers: [ChangeEdits.Original: Int] = [:]
        let previousByOriginal = Dictionary(grouping: previous, by: \.original)
        for row in problems.keys.sorted() {
            for issue in problems[row] ?? [] {
                guard let column = issue.column else { continue }
                let code: ChangeParseError.Code = issue.code == .formulaCache && issue.calculatedWeekday != nil ? .weekdayMismatch : issue.code
                if conflicts.contains(row), code != .weekdayOnly { continue }
                if code == .weekdayOnly {
                    let printed = ChangeNormalizer.text(issue.printedWeekday ?? "")
                    let formula = table.cellIssues[row]?[column] == .formula || table.cellIssues[row]?[column] == .formulaCache
                    if conflicts.contains(row) {
                        guard edits[row]?.isEmpty != false else { continue }
                        let original = table.original(at: row)
                        let candidates = previousByOriginal[original] ?? []
                        guard candidates.allSatisfy({ $0.edit.isExclusionOnly }) else { continue }
                        if let index = carryovers[original] {
                            groups[index].rows.append(row)
                        } else {
                            let prior = !candidates.isEmpty
                                && !original.sources.values.contains { $0.hasPrefix("unresolved-shared/") }
                            carryovers[original] = groups.count
                            groups.append(Self(code: code, column: column, rows: [row], printed: printed,
                                               formula: formula, carryover: Carryover(original: original, offersPriorExclusion: prior)))
                        }
                    } else if let last = groups.last, last.code == code, last.column == column, last.carryover == nil,
                       last.rows.last == row - 1, last.printed == printed, last.formula == formula {
                        groups[groups.count - 1].rows.append(row)
                    } else {
                        groups.append(Self(code: code, column: column, rows: [row], printed: printed, formula: formula))
                    }
                } else {
                    let original = table.rows[row - 1]
                    let value = edits[row]?.values[column] ?? (original.indices.contains(column) ? original[column] : "")
                    let blank = (code == .year || code == .classes) && ChangeNormalizer.text(value).isEmpty
                    let key = Field(code: code, column: column, blank: blank)
                    if let index = fields[key] { groups[index].rows.append(row) }
                    else {
                        fields[key] = groups.count
                        groups.append(Self(code: code, column: column, rows: [row], blankField: blank))
                    }
                }
            }
        }
        return groups
    }
}

struct ChangeEditTable: Equatable {
    var sheet: String
    var headers: [String]
    var rows: [[String]]
    var headerRow: Int
    var cellIssues: [Int: [Int: ChangeParseError.Code]] = [:]
    /// Includes e.g. an unexecuted formula's source, Excel error value or relative merge offsets.
    var cellSources: [Int: [Int: String]] = [:]
    var originalHeaders: [String]? = nil

    var headerSources: [Int: String]? = nil
    var physicalWidth: Int? = nil
    var uses1904 = false
    var numericCells: [Int: Set<Int>] = [:]
    var dateCells: [Int: Set<Int>] = [:]
    var formattedDates: [Int: [Int: Bool]] = [:] // true when the format includes a clock

    var rowIDs: [Int] {
        guard headerRow > 0, headerRow < rows.count else { return [] }
        return ((headerRow + 1)...rows.count).filter { number in
            rows[number - 1].contains { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                || cellIssues[number]?.isEmpty == false || cellSources[number]?.isEmpty == false
        }
    }

    func original(at row: Int) -> ChangeEdits.Original {
        // An omitted trailing XLSX cell and an explicit blank are the same input.
        var values = rows[row - 1]
        while values.last == "" { values.removeLast() }
        let date = headers.firstIndex(where: { ChangeNormalizer.text($0) == "月日" })
        let date1904 = uses1904 && date.map { column in
            values.indices.contains(column) && ChangeNormalizer.matches(ChangeNormalizer.text(values[column]), #"^[0-9]+(?:\.[0-9]+)?$"#)
        } == true
        return ChangeEdits.Original(values: values, issues: cellIssues[row] ?? [:], sources: cellSources[row] ?? [:],
                                    date1904: date1904 ? true : nil)
    }

    func savedEdits(sourceIdentity: String, digest: String, defaultYear: Int,
                    edits: [Int: ChangeRowEdit], check: () throws -> Void = {}) throws -> ChangeEdits? {
        try check()
        let active = edits.filter { !$0.value.isEmpty }
        guard !active.isEmpty else { return nil }
        let ids = rowIDs
        guard !sourceIdentity.isEmpty, !digest.isEmpty, Set(active.keys).isSubset(of: Set(ids)),
              active.values.allSatisfy({ $0.values.allSatisfy { headers.indices.contains($0.key) && $0.value.utf8.count <= 4096 } })
        else { throw ChangeParseError(code: .staleConfirmation) }
        var occurrencesByOriginal: [ChangeEdits.Original: Int] = [:]
        for row in ids {
            try check()
            occurrencesByOriginal[original(at: row), default: 0] += 1
        }
        let dateColumn = headers.firstIndex { ChangeNormalizer.text($0) == "月日" }
        let entries = try active.keys.sorted().compactMap { number -> ChangeEdits.Entry? in
            try check()
            let key = original(at: number)
            guard let occurrences = occurrencesByOriginal[key], let edit = active[number] else { return nil }
            let editedDate = dateColumn.flatMap { edit.values[$0] }
            let editedSerial = editedDate.map { ChangeNormalizer.matches(ChangeNormalizer.text($0), "^[0-9]+(?:\\.[0-9]+)?$") } == true
            return ChangeEdits.Entry(row: number, original: key, occurrences: occurrences, edit: edit,
                valueLabels: Dictionary(uniqueKeysWithValues: edit.values.keys.map { ($0, headers[$0]) }), editedSerialUses1904: editedSerial ? uses1904 : nil, dateColumn: dateColumn, dateSchoolYear: defaultYear)
        }
        return ChangeEdits(sourceIdentity: sourceIdentity, digest: digest, defaultYear: defaultYear,
                           sheet: sheet, headers: headers, entries: entries, originalHeaders: originalHeaders, headerSources: headerSources, reviewedHeaderRow: headerRow, physicalWidth: physicalWidth)
    }

    /// An appended source column may shift fields supplied by the editor. The old
    /// physical prefix must keep its meaning. A virtual field follows its unique
    /// label, and only an identical original row is eligible for those values.
    private func restoredColumns(from saved: ChangeEdits) -> [Int: Int]? {
        let previous = saved.originalHeaders ?? saved.headers
        let current = originalHeaders ?? headers
        let oldSources = saved.headerSources ?? [:]
        let newSources = headerSources ?? [:]
        if previous == current && saved.headers == headers && oldSources == newSources {
            return Dictionary(uniqueKeysWithValues: headers.indices.map { ($0, $0) })
        }
        guard let oldWidth = saved.physicalWidth, let newWidth = physicalWidth,
              oldWidth < newWidth, saved.headers.count >= oldWidth, headers.count >= newWidth,
              current.starts(with: previous), oldSources == newSources.filter({ $0.key < oldWidth }),
              Array(saved.headers.prefix(oldWidth)) == Array(headers.prefix(oldWidth)) else { return nil }
        var mapping = Dictionary(uniqueKeysWithValues: (0..<oldWidth).map { ($0, $0) })
        for column in oldWidth..<saved.headers.count {
            let candidates = headers.indices.filter { $0 >= oldWidth && headers[$0] == saved.headers[column] }
            if candidates.count == 1 { mapping[column] = candidates[0] }
        }
        return mapping
    }

    func restoreDetailed(_ saved: ChangeEdits?, sourceIdentity: String, digest: String, defaultYear: Int)
        -> (edits: [Int: ChangeRowEdit], conflicts: Set<Int>, unmatched: [ChangeEdits.Entry]) {
        guard let saved else { return ([:], [], []) }
        guard saved.sourceIdentity == sourceIdentity, saved.defaultYear == defaultYear,
              saved.sheet == sheet, let columns = restoredColumns(from: saved),
              saved.digest != digest || saved.reviewedHeaderRow == nil || saved.reviewedHeaderRow == headerRow else {
            return ([:], [], saved.entries.map { $0.withDateContext(headers: saved.headers, year: saved.defaultYear) })
        }
        let groups = Dictionary(grouping: rowIDs, by: original(at:))
        let dateColumn = headers.firstIndex { ChangeNormalizer.text($0) == "月日" }
        func epochMatches(_ entry: ChangeEdits.Entry) -> Bool {
            if let originalEpoch = entry.editedSerialUses1904 { return originalEpoch == uses1904 }
            // v10 saved no epoch for a numeric correction of an empty source cell.
            guard saved.digest != digest, let column = dateColumn, let value = entry.edit.values[column],
                  ChangeNormalizer.matches(ChangeNormalizer.text(value), "^[0-9]+(?:\\.[0-9]+)?$") else { return true }
            if entry.original.sources[column]?.hasPrefix("/type/n/") == true {
                return (entry.original.date1904 == true) == uses1904
            }
            return false
        }
        var edits: [Int: ChangeRowEdit] = [:], conflicts = Set<Int>(), unmatched: [ChangeEdits.Entry] = []
        var mappedEntries: [ChangeEdits.Entry] = []
        for previous in saved.entries {
            var entry = previous.withDateContext(headers: saved.headers, year: saved.defaultYear)
            let fields = entry.edit.values
            guard fields.keys.allSatisfy({ columns[$0] != nil }) else {
                unmatched.append(entry)
                continue
            }
            entry.edit.values = Dictionary(uniqueKeysWithValues: fields.map { (columns[$0.key]!, $0.value) })
            entry.valueLabels = Dictionary(uniqueKeysWithValues: entry.edit.values.keys.map { ($0, headers[$0]) })
            mappedEntries.append(entry)
        }
        for (key, previous) in Dictionary(grouping: mappedEntries, by: \.original) {
            guard let numbers = groups[key], let first = previous.first,
                  previous.allSatisfy(epochMatches) else {
                unmatched += previous
                continue
            }
            if saved.digest == digest {
                let candidates = Set(numbers)
                for entry in previous where candidates.contains(entry.row) { edits[entry.row] = entry.edit }
            } else {
                let oldCount = first.occurrences
                let complete = previous.count == oldCount && Set(previous.map(\.row)).count == oldCount
                    && previous.allSatisfy {
                        $0.row > (saved.reviewedHeaderRow ?? 0) && $0.occurrences == oldCount && $0.edit == first.edit
                    }
                // With a complete uniform exclusion, every unchanged weekday-only
                // copy that remains receives the same decision, regardless of its row number.
                let safeSubset = numbers.count < oldCount && first.edit.isExclusionOnly
                    && numbers.allSatisfy { isOriginalWeekdayOnly($0, defaultYear: defaultYear) }
                if complete, !key.sources.values.contains(where: { $0.hasPrefix("unresolved-shared/") }),
                   numbers.count == oldCount || safeSubset {
                    for number in numbers { edits[number] = first.edit }
                } else {
                    conflicts.formUnion(numbers)
                    unmatched += previous
                }
            }
        }
        return (edits, conflicts, unmatched.sorted { $0.row < $1.row })
    }

    func restore(_ saved: ChangeEdits?, sourceIdentity: String, digest: String, defaultYear: Int)
        -> (edits: [Int: ChangeRowEdit], conflicts: Set<Int>) {
        let restored = restoreDetailed(saved, sourceIdentity: sourceIdentity, digest: digest, defaultYear: defaultYear)
        return (restored.edits, restored.conflicts)
    }

    func priorEdit(_ entry: ChangeEdits.Entry, on row: Int, defaultYear: Int) -> ChangeRowEdit? {
        guard row > headerRow, rows.indices.contains(row - 1), original(at: row) == entry.original else { return nil }
        let labels = headers.map(ChangeNormalizer.text)
        let tokens = headers.map(ChangeNormalizer.token)
        var result = entry.edit
        result.values.removeAll()
        for (oldColumn, value) in entry.edit.values {
            guard let savedLabel = entry.valueLabels?[oldColumn] else { return nil }
            let label = ChangeNormalizer.text(savedLabel)
            guard !label.isEmpty, !ChangeNormalizer.matches(label, #"^列[0-9]+$"#) else { return nil }
            let matches = labels.indices.filter { labels[$0] == label }
            guard matches.count == 1, let column = matches.first, result.values[column] == nil else { return nil }
            let token = tokens[column]
            if let field = ChangeNormalizer.OptionalColumn.allCases.first(where: { $0.aliases.contains(token) }),
               tokens.filter(field.aliases.contains).count != 1 { return nil }
            if ["曜日", "曜"].contains(token), tokens.filter({ ["曜日", "曜"].contains($0) }).count != 1 { return nil }
            if label == "月日" {
                guard entry.dateColumn == column, entry.dateSchoolYear == defaultYear else { return nil }
                if ChangeNormalizer.matches(ChangeNormalizer.text(value), #"^[0-9]+(?:\.[0-9]+)?$"#) {
                    let epoch = entry.editedSerialUses1904 ?? (entry.original.sources[column]?.hasPrefix("/type/n/") == true
                        ? entry.original.date1904 == true : nil)
                    guard epoch == uses1904 else { return nil }
                }
            }
            result.values[column] = value
        }
        return result
    }
}

extension ChangeEdits.Entry {
    func withDateContext(headers: [String], year: Int) -> Self {
        var entry = self
        if entry.dateSchoolYear == nil { entry.dateSchoolYear = year }
        if entry.dateColumn == nil {
            entry.dateColumn = headers.firstIndex { ChangeNormalizer.text($0) == "月日" }
        }
        return entry
    }

    func displayValue(column: Int, edited: Bool, dateFallback: String = "月日を確認", displayLocale: Locale? = nil) -> String {
        let value = edited ? edit.values[column] ?? "" :
            (original.values.indices.contains(column) ? original.values[column] : "")
        // Original positions stay with their source row. Virtual edits may move
        // when a later workbook adds a physical column with the same label.
        if edited, let label = valueLabels?[column] {
            guard ChangeNormalizer.text(label) == "月日" else { return value }
        } else {
            guard column == dateColumn || (dateColumn == nil && valueLabels?[column] == "月日") else { return value }
        }
        guard edited || original.issues[column] == nil else { return dateFallback }
        let typed = !edited && original.sources[column]?.hasPrefix("/type/d/") == true
        let epoch = edited ? editedSerialUses1904 ?? (original.date1904 == true) : original.date1904 == true
        return ChangeNormalizer.readableDate(typed ? String(value.prefix(10)) : value,
                                             defaultYear: dateSchoolYear, uses1904: epoch,
                                             displayLocale: edited ? displayLocale : nil) ?? dateFallback
    }
}

extension ChangeEdits {
    /// Old edited records have a joined source string but their saved editor
    /// entries still contain the exact cells and epoch. Rebuild the displayed
    /// original only when those entries agree on the same full source string.
    func readableOriginals() -> [String: String] {
        let labels = originalHeaders ?? headers
        var matches: [String: String] = [:], ambiguous = Set<String>()
        for old in entries {
            let entry = old.withDateContext(headers: headers, year: defaultYear)
            var original: [String] = [], readable: [String] = []
            for (column, value) in entry.original.values.enumerated() where !value.isEmpty {
                let name = labels.indices.contains(column) && !labels[column].isEmpty ? labels[column] : "列\(column + 1)"
                original.append(name + ":" + value)
                readable.append(name + ":" + entry.displayValue(column: column, edited: false))
            }
            let key = original.joined(separator: " | "), display = readable.joined(separator: " | ")
            if let previous = matches[key], previous != display { ambiguous.insert(key) }
            matches[key] = display
        }
        for key in ambiguous { matches.removeValue(forKey: key) }
        return matches
    }
}
