import Foundation

struct CountdownRange: Codable, Equatable {
    let start: SchoolDate
    let end: SchoolDate

    var valid: Bool { start.isValidCalendarDay && end.isValidCalendarDay && start <= end }
}

struct CountdownDates: Codable, Equatable {
    let title: String
    let ranges: [CountdownRange]

    var start: SchoolDate { ranges[0].start }
    var end: SchoolDate { ranges[ranges.count - 1].end }

    var valid: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && title.utf8.count <= 4096 &&
            !ranges.isEmpty && ranges.allSatisfy(\.valid) &&
            zip(ranges, ranges.dropFirst()).allSatisfy { $0.end < $1.start }
    }

    init(title: String, ranges: [CountdownRange]) {
        self.title = title
        self.ranges = ranges
    }

    init?(_ event: SchoolEventsPayload.IdentifiedEvent) {
        let dates = event.ranges.compactMap { range -> CountdownRange? in
            guard let start = SchoolDate(iso8601: range.startDate),
                  let end = SchoolDate(iso8601: range.endDate) else { return nil }
            return .init(start: start, end: end)
        }
        self.init(title: event.title, ranges: dates)
        guard dates.count == event.ranges.count, valid else { return nil }
    }

    func phase(on day: SchoolDate) -> CountdownPhase {
        if day < start { return .upcoming(day.days(until: start)) }
        if day > end { return .finished }
        if start == end { return .today }
        if day == start { return .firstDay }
        if day == end { return .lastDay }
        return .inProgress
    }

    func progress(from origin: SchoolDate?, on day: SchoolDate) -> CountdownProgress {
        guard let origin else { return .hidden }
        guard origin.isValidCalendarDay else { return .invalid }
        let total = origin.days(until: start)
        guard total > 0 else { return .invalid }
        guard day >= origin else { return .hidden }
        return .value(min(1, Double(origin.days(until: day)) / Double(total)))
    }
}

enum CountdownPhase: Equatable {
    case upcoming(Int), today, firstDay, inProgress, lastDay, finished

    var active: Bool {
        switch self {
        case .upcoming, .finished: return false
        default: return true
        }
    }
}

enum CountdownProgress: Equatable { case hidden, invalid, value(Double) }

enum CountdownLookahead: Int, Codable, CaseIterable, Identifiable {
    case always = 0, month = 30, fortnight = 14, week = 7
    var id: Int { rawValue }

    func includes(_ phase: CountdownPhase) -> Bool {
        switch phase {
        case .finished: return false
        case .upcoming(let days): return self == .always || days <= rawValue
        default: return true
        }
    }
}

struct CountdownReminder: Codable, Equatable, Hashable {
    static let maximumDaysBefore = 365_000
    var daysBefore: Int
    var hour: Int
    var minute: Int

    static let defaults = [Self(daysBefore: 7, hour: 20, minute: 0), Self(daysBefore: 1, hour: 20, minute: 0)]

    var valid: Bool { (0...Self.maximumDaysBefore).contains(daysBefore) && (0..<24).contains(hour) && (0..<60).contains(minute) }
    var key: String { "\(daysBefore)-\(hour)-\(minute)" }

    func fireDate(start: SchoolDate) -> Date? {
        guard valid, let day = start.addingDays(-daysBefore) else { return nil }
        return day.dateInJapan(hour: hour, minute: minute)
    }
}

struct CountdownReminderDayEdits {
    private struct Input {
        let text: String
        let days: Int?
    }

    private var inputs: [Int: Input] = [:]

    var hasInvalidInput: Bool { inputs.values.contains { $0.days == nil } }

    func text(at index: Int) -> String? { inputs[index]?.text }

    mutating func enter(_ text: String, at index: Int, locale: Locale = .current) -> Int? {
        let format = IntegerFormatStyle<Int>.number.locale(locale)
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let parsed = try? format.parseStrategy.parse(trimmed)
        let days: Int?
        if let parsed, (0...CountdownReminder.maximumDaysBefore).contains(parsed),
           trimmed.unicodeScalars.allSatisfy({ $0.properties.numericType == .decimal }) ||
           trimmed == parsed.formatted(format) {
            days = parsed
        } else {
            days = nil
        }
        inputs[index] = Input(text: text, days: days)
        return days
    }

    mutating func endEditing(at index: Int) {
        if inputs[index]?.days != nil { inputs.removeValue(forKey: index) }
    }

    mutating func remove(at index: Int) {
        inputs.removeValue(forKey: index)
        inputs = Dictionary(uniqueKeysWithValues: inputs.map { key, input in
            (key > index ? key - 1 : key, input)
        })
    }
}

struct CountdownPreferences: Codable, Equatable {
    static var defaultProgressLabel: String { NSLocalizedString("設定期間の経過率", comment: "Default label for the fraction of the selected countdown period that has elapsed.") }

    var showsOnHome = true
    var lookahead: CountdownLookahead = .always
    var progressStart: SchoolDate?
    var notifications = false
    var reminders = CountdownReminder.defaults
    var progressEnabled: Bool?
    var progressLabel: String?

    var showsProgress: Bool { progressEnabled ?? (progressStart != nil) }
    var displayedProgressLabel: String {
        (progressLabel ?? Self.defaultProgressLabel).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var valid: Bool {
        progressStart?.isValidCalendarDay != false && !reminders.isEmpty &&
            Set(reminders).count == reminders.count && reminders.allSatisfy(\.valid)
    }
}

struct CountdownPublicEvent: Identifiable, Equatable {
    let reference: CountdownEventReference
    let dates: CountdownDates
    let tag: String
    var id: String { reference.key }
}

/// Only the published data is stable. Source evidence, dates and notice plans are evaluated on every update.
final class CountdownEventCache {
    final class Index {
        let events: [CountdownPublicEvent]
        let completeYears: Set<Int>
        let byReference: [CountdownEventReference: CountdownPublicEvent]

        init(_ payloads: [Int: SchoolEventsPayload]) {
            events = payloads.keys.sorted().flatMap { year in
                (payloads[year]?.identifiedEvents ?? []).compactMap { event in
                    CountdownDates(event).map {
                        CountdownPublicEvent(reference: .init(year: year, eventID: event.eventId), dates: $0, tag: event.tag)
                    }
                }
            }.sorted { ($0.dates.start, $0.dates.end, $0.id) < ($1.dates.start, $1.dates.end, $1.id) }
            completeYears = Set(payloads.compactMap { $0.value.identifiedEvents == nil ? nil : $0.key })
            byReference = Dictionary(uniqueKeysWithValues: events.map { ($0.reference, $0) })
        }
    }

    private var payloads = [Int: SchoolEventsPayload]()
    private var cached = Index([:])

    func index(for next: [Int: SchoolEventsPayload]) -> Index {
        if payloads != next {
            cached = Index(next)
            payloads = next
        }
        return cached
    }
}

enum CountdownAnnouncementCoverage: Equatable { case missing, checking, unavailable }

enum CountdownProgressOrigin: Equatable {
    case pending, checking, unavailable, unset
    case announcement(SchoolDate, CountdownEventReference)
    case custom(SchoolDate)

    var date: SchoolDate? {
        switch self {
        case .announcement(let date, _), .custom(let date): return date
        case .pending, .checking, .unavailable, .unset: return nil
        }
    }

    /// The date a person set, not one found in the school events.
    var customDate: SchoolDate? {
        if case .custom(let date) = self { return date }
        return nil
    }

    static func announcement(before exam: SchoolDate, events: [CountdownPublicEvent],
                             completeYears: Set<Int>,
                             unconfirmedYear: (Int) -> CountdownAnnouncementCoverage = { _ in .missing }) -> Self {
        guard let lower = exam.previousMonth(), let last = exam.addingDays(-1) else { return .pending }
        let nearest = events.filter {
            $0.dates.title.trimmingCharacters(in: .whitespacesAndNewlines) == "試験発表" &&
                lower <= $0.dates.start && $0.dates.start < exam
        }.min {
            if $0.dates.start != $1.dates.start { return $0.dates.start > $1.dates.start }
            return ($0.reference.year, $0.reference.eventID) < ($1.reference.year, $1.reference.eventID)
        }
        let firstRelevantYear = nearest?.dates.start.schoolYear ?? lower.schoolYear
        let unresolved = (firstRelevantYear...last.schoolYear).filter { !completeYears.contains($0) }.map(unconfirmedYear)
        if unresolved.contains(.checking) { return .checking }
        if unresolved.contains(.unavailable) { return .unavailable }
        if !unresolved.isEmpty { return .pending }
        return nearest.map { .announcement($0.dates.start, $0.reference) } ?? .unset
    }
}

enum CountdownExamProgressKey: Codable, Hashable {
    case school(CountdownEventReference)
    case classPeriod(scope: String, exam: CountdownEventReference)
    case classDay(scope: String, day: SchoolDate)

    var isPrivate: Bool {
        if case .school = self { return false }
        return true
    }

    var valid: Bool {
        switch self {
        case .school(let exam): return exam.valid
        case .classPeriod(let scope, let exam): return Self.validScope(scope) && exam.valid
        case .classDay(let scope, let day): return Self.validScope(scope) && day.isValidCalendarDay
        }
    }

    private static func validScope(_ scope: String) -> Bool {
        scope.utf8.count == 64 && scope.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }

    static func forClass(scope: String, day: SchoolDate, events: [CountdownPublicEvent]) -> (Self, SchoolDate) {
        let matches = events.filter { event in
            event.tag == "テスト" && event.dates.ranges.contains { $0.start <= day && day <= $0.end }
        }
        guard matches.count == 1, let match = matches.first else {
            return (.classDay(scope: scope, day: day), day)
        }
        return (.classPeriod(scope: scope, exam: match.reference), match.dates.start)
    }
}

struct CountdownCustomProgress: Codable, Equatable {
    let key: CountdownExamProgressKey
    let date: SchoolDate

    static func valid(_ entries: [Self], isPrivate: Bool) -> Bool {
        entries.allSatisfy { $0.key.valid && $0.key.isPrivate == isPrivate && $0.date.isValidCalendarDay } &&
            Set(entries.map(\.key)).count == entries.count
    }

    static func replacing(_ key: CountdownExamProgressKey, with date: SchoolDate?, in entries: [Self]) -> [Self] {
        var updated = entries.filter { $0.key != key }
        if let date { updated.append(.init(key: key, date: date)) }
        return updated
    }
}

struct CountdownClassProgress: Codable, Equatable {
    let period: SchoolDataPeriod
    var entries: [CountdownCustomProgress] = []
}

struct CountdownExamProgress: Equatable {
    let key: CountdownExamProgressKey
    let goal: SchoolDate
    let origin: CountdownProgressOrigin
}

enum CountdownOriginEdit: Equatable {
    /// `replacing` is the date a person had set when the edit began, if any.
    case change(CountdownExamProgressKey, date: SchoolDate?, replacing: SchoolDate?, useUnlinked: Bool)
    case discardUnlinked
}

struct CountdownEventReference: Codable, Hashable {
    let year: Int
    let eventID: String

    var valid: Bool { (1900...9998).contains(year) && SchoolEventsPayload.validEventID(eventID) }
    var key: String { "\(year):\(eventID)" }
}

struct CountdownRegistration: Codable, Equatable, Identifiable {
    let id: UUID
    var target: Target
    var preferences = CountdownPreferences()

    enum Target: Codable, Equatable {
        case school(CountdownEventReference, lastSaved: CountdownDates, alias: String?)
        case personal(CountdownDates)
    }

    var reference: CountdownEventReference? {
        if case .school(let reference, _, _) = target { return reference }
        return nil
    }

    var valid: Bool {
        guard preferences.valid else { return false }
        switch target {
        case .personal(let dates): return dates.valid && dates.ranges.count == 1
        case .school(let reference, let lastSaved, let alias):
            return reference.valid && lastSaved.valid && lastSaved.ranges.allSatisfy {
                $0.start.schoolYear == reference.year && $0.end.schoolYear == reference.year
            } && alias.map { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.utf8.count <= 4096 } != false
        }
    }
}

extension CountdownRegistration {
    /// Whether an editor opened with `self` may still replace `current`. The saved dates of a school event follow
    /// its source by themselves, so only what a person sets is compared.
    func isSameSetting(as current: Self?) -> Bool {
        guard let current, id == current.id, preferences == current.preferences else { return false }
        switch (target, current.target) {
        case (.personal(let old), .personal(let new)): return old == new
        case (.school(let old, _, let oldAlias), .school(let new, _, let newAlias)): return old == new && oldAlias == newAlias
        default: return false
        }
    }
}

enum CountdownExamMode: String, Codable, CaseIterable, Identifiable {
    case school, selectedClass
    var id: String { rawValue }
    var label: String {
        self == .school ? NSLocalizedString("次の試験期間", comment: "Title of the automatic countdown to the next school-wide exam period.")
            : NSLocalizedString("選択クラスの次の試験日", comment: "Title of the automatic countdown to the next exam date for the selected class.")
    }
}

struct CountdownAutomatic: Codable, Equatable, Identifiable {
    static let identity = UUID(uuidString: "4a725859-effc-456a-9669-43ee2dbd2bf4")!
    var id: UUID { Self.identity }
    var enabled = false
    var mode: CountdownExamMode = .school
    var preferences = CountdownPreferences(lookahead: .week)
    var customOrigins: [CountdownCustomProgress]?
    var unlinkedProgressStart: SchoolDate?

    var valid: Bool {
        preferences.valid && unlinkedProgressStart?.isValidCalendarDay != false &&
            CountdownCustomProgress.valid(customOrigins ?? [], isPrivate: false)
    }
}

extension CountdownAutomatic {
    /// The progress start dates are saved apart from the rest and never replaced as a whole.
    func isSameSetting(as current: Self) -> Bool {
        enabled == current.enabled && mode == current.mode && preferences == current.preferences
    }
}

struct CountdownLibrary: Codable, Equatable {
    static let currentVersion = 2
    var version = Self.currentVersion
    var registrations: [CountdownRegistration] = []
    var automatic = CountdownAutomatic()
    var classProgressFile: UUID?

    var valid: Bool {
        (version == 1 || version == Self.currentVersion) && automatic.valid && registrations.allSatisfy(\.valid) &&
            registrations.allSatisfy { $0.id != automatic.id } &&
            Set(registrations.map(\.id)).count == registrations.count &&
            Set(registrations.compactMap(\.reference)).count == registrations.compactMap(\.reference).count
    }

    func canMigrateProgress(availability: CountdownAvailability?) -> Bool {
        version == 1 && availability != .loading
    }

    mutating func migrateProgress(to target: CountdownExamProgressKey?) -> CountdownCustomProgress? {
        guard version == 1 else { return nil }
        version = Self.currentVersion
        let previous = automatic.preferences.progressStart
        automatic.preferences.progressEnabled = previous != nil
        automatic.preferences.progressStart = nil
        guard let previous, let target else {
            automatic.unlinkedProgressStart = previous
            return nil
        }
        let item = CountdownCustomProgress(key: target, date: previous)
        if target.isPrivate { return item }
        automatic.customOrigins = [item]
        return nil
    }
}

enum CountdownAvailability: Equatable {
    case available, loading, missingYear, missingEvent, sourcePending, sourceChecking, sourceCheckFailed, sourceDifference
    case noClass, noExam, noDocument, notAnalysed, analysisFailed, expired, previousResult
    case changesUnavailable, changesUnconfirmed

    var label: String? {
        switch self {
        case .available: return nil
        case .loading:
            return NSLocalizedString("資料を確認中", comment: "Countdown status for loading.")
        case .missingYear:
            return NSLocalizedString("行事ID付きの学校行事を取得してください。", comment: "Countdown status for missingYear.")
        case .missingEvent:
            return NSLocalizedString("元の行事を確認できません。対象を選び直してください。", comment: "Countdown status for missingEvent.")
        case .sourcePending:
            return NSLocalizedString("保存済みの版は元PDFとの一致が未確認です。保存済みの日程を使っています。", comment: "Countdown status for sourcePending.")
        case .sourceChecking:
            return NSLocalizedString("元PDFとの一致を確認中です。保存済みの日程を使っています。", comment: "Countdown status for sourceChecking.")
        case .sourceCheckFailed:
            return NSLocalizedString("元PDFとの一致を確認できませんでした。保存済みの日程を使っています。", comment: "Countdown status for sourceCheckFailed.")
        case .sourceDifference:
            return NSLocalizedString("保存済みの版と元PDFに差異があります。日程が変わった可能性があります。", comment: "Countdown status for sourceDifference.")
        case .noClass:
            return NSLocalizedString("時間割でクラスを選択してください。", comment: "Countdown status for noClass.")
        case .noExam:
            return NSLocalizedString("保存済みの資料に該当する試験がありません。", comment: "Countdown status for noExam.")
        case .noDocument:
            return NSLocalizedString("試験時間割は未取得です。", comment: "Countdown status for noDocument.")
        case .notAnalysed:
            return NSLocalizedString("試験時間割は未解析です。", comment: "Countdown status for notAnalysed.")
        case .analysisFailed:
            return NSLocalizedString("試験時間割を解析できませんでした。", comment: "Countdown status for analysisFailed.")
        case .expired:
            return NSLocalizedString("試験時間割の保存期間が終了しました。", comment: "Countdown status for expired.")
        case .previousResult:
            return NSLocalizedString("試験時間割は前回の正常な解析結果です。", comment: "Countdown status for previousResult.")
        case .changesUnavailable:
            return NSLocalizedString("時間割変更を読み込めません。試験時間割の日程を使っています。", comment: "Countdown status for changesUnavailable.")
        case .changesUnconfirmed:
            return NSLocalizedString("時間割変更の最新の内容は未確認です。保存済みの日程を使っています。", comment: "Countdown status for changesUnconfirmed.")
        }
    }
    /// Saved dates stay in use while they cannot be confirmed. Only a target that is known to be gone has none.
    var usesSavedDates: Bool {
        switch self {
        case .available, .previousResult, .missingYear, .sourcePending, .sourceChecking, .sourceCheckFailed, .sourceDifference,
             .changesUnavailable, .changesUnconfirmed: return true
        case .loading, .missingEvent, .noClass, .noExam, .noDocument, .notAnalysed, .analysisFailed, .expired: return false
        }
    }
    /// The dates cannot be read now, which does not mean that the exams are gone. Reservations made before stay.
    var keepsReservations: Bool {
        switch self {
        case .loading, .missingYear, .notAnalysed, .analysisFailed, .changesUnavailable, .changesUnconfirmed: return true
        default: return false
        }
    }

    static func classExamInputIssue(in state: MaterialLibraryState, ready: Bool, failed: Bool,
                                    schoolYear: Int?, rejectedExamRecovery: Bool = false, renewing: Bool = false) -> Self? {
        if rejectedExamRecovery { return .analysisFailed }
        guard ready else { return failed ? .changesUnavailable : .loading }
        guard let source = state.record(for: .changes) else {
            return state.attempts[MaterialKind.changes.rawValue]?.failedToAcquire == true ? .changesUnavailable : nil
        }
        return state.changeAnalysis?.matches(record: source, defaultYear: schoolYear) == true
            ? nil : renewing ? .loading : .changesUnconfirmed
    }
}

/// What a notification says when its date is known not to be certain.
enum CountdownCaveat: String {
    case dateMayHaveChanged, changesUnconfirmed

    var notificationText: String {
        switch self {
        case .dateMayHaveChanged: return "日程が変わった可能性があります。アプリで確認してください。"
        case .changesUnconfirmed: return "時間割変更は未確認です。アプリで確認してください。"
        }
    }
}

struct CountdownCard: Identifiable, Equatable {
    let id: UUID
    let title: String
    let dates: CountdownDates?
    let preferences: CountdownPreferences
    let availability: CountdownAvailability
    var reference: CountdownEventReference?
    var expiry: Date?
    var classSubjects: [String] = []
    var evidence: String = ""
    var classScope: String?
    var examProgress: CountdownExamProgress?
    /// The exam timetable was replaced by a file whose dates are not known yet.
    var sourceReplaced = false

    var caveat: CountdownCaveat? {
        if sourceReplaced || availability == .sourceDifference { return .dateMayHaveChanged }
        return availability == .changesUnavailable || availability == .changesUnconfirmed ? .changesUnconfirmed : nil
    }
    var targetKey: String { reference?.key ?? (expiry == nil ? id.uuidString : evidence) }
    var noticeTarget: CountdownNoticeTarget { .init(id: id, key: targetKey) }
    var isPrivate: Bool { expiry != nil }

    func progress(on day: SchoolDate) -> CountdownProgress {
        guard preferences.showsProgress, let dates else { return .hidden }
        let origin = id == CountdownAutomatic.identity ? examProgress?.origin.date : preferences.progressStart
        return dates.progress(from: origin, on: day)
    }

    func isFinished(on today: SchoolDate) -> Bool {
        availability.usesSavedDates && dates?.phase(on: today) == .finished
    }

    static func sorted(_ cards: [Self], today: SchoolDate) -> [Self] {
        cards.sorted { lhs, rhs in
            guard let left = lhs.dates, let right = rhs.dates else {
                if (lhs.dates == nil) != (rhs.dates == nil) { return lhs.dates != nil }
                return lhs.id.uuidString < rhs.id.uuidString
            }
            let leftPhase = left.phase(on: today), rightPhase = right.phase(on: today)
            if leftPhase.active != rightPhase.active { return leftPhase.active }
            if left.start != right.start { return left.start < right.start }
            if left.end != right.end { return left.end < right.end }
            return (lhs.targetKey, lhs.id.uuidString) < (rhs.targetKey, rhs.id.uuidString)
        }
    }

    static func home(_ cards: [Self], today: SchoolDate) -> [Self] {
        Array(sorted(cards.filter { card in
            guard card.preferences.showsOnHome, card.availability.usesSavedDates, let dates = card.dates else { return false }
            return card.preferences.lookahead.includes(dates.phase(on: today))
        }, today: today).prefix(3))
    }
}

struct CountdownAutomaticCards {
    let ordered: [CountdownCard]
    let displayed: CountdownCard?
    let notificationTargets: [CountdownCard]

    init(_ ordered: [CountdownCard], fixedReferences: Set<CountdownEventReference> = []) {
        func isAutomatic(_ card: CountdownCard) -> Bool {
            card.reference.map(fixedReferences.contains) != true
        }
        self.ordered = ordered
        displayed = ordered.first.flatMap { isAutomatic($0) ? $0 : nil }
        notificationTargets = ordered.filter(isAutomatic)
    }
}

/// The countdowns of Home on any day while the app is not opened: when one exam is over, the automatic countdown goes on to the next.
struct CountdownDayCards: Equatable {
    var fixed: [CountdownCard] = []
    /// Every target of the automatic countdown.
    var automatic: [CountdownCard] = []

    func home(on day: SchoolDate) -> [CountdownCard] {
        let coming = CountdownCard.sorted(automatic.filter { !$0.isFinished(on: day) }, today: day)
        let current = CountdownAutomaticCards(coming, fixedReferences: Set(fixed.compactMap(\.reference))).displayed
        return CountdownCard.home(fixed + (current.map { [$0] } ?? []), today: day)
    }

    /// What Home shows from `first` through `last`: the first day, and then each day on which it changes.
    func homeChanges(from first: SchoolDate, through last: SchoolDate) -> [(day: SchoolDate, cards: [CountdownCard])] {
        guard !fixed.isEmpty || !automatic.isEmpty else { return [] }
        var result = [(day: SchoolDate, cards: [CountdownCard])]()
        var current: SchoolDate? = first
        while let day = current, day <= last {
            let cards = home(on: day)
            if result.last.map({ $0.cards != cards }) ?? true { result.append((day, cards)) }
            current = day.addingDays(1)
        }
        return result
    }
}

struct CountdownNoticeTarget: Hashable {
    let id: UUID
    let key: String
}

struct CountdownNotice: Equatable {
    static let prefix = "takupoke.countdown."
    static let privatePrefix = prefix + "private."
    let identifier: String
    let target: CountdownNoticeTarget
    let title: String
    let fireAt: Date
    let classScope: String?
    var caveat: CountdownCaveat? = nil
    var targetID: UUID { target.id }
    var targetKey: String { target.key }

    func canReserve(at now: Date) -> Bool {
        fireAt > now
    }

    static func identifier(for target: CountdownNoticeTarget, isPrivate: Bool, reminder: CountdownReminder) -> String {
        let scope = isPrivate ? privatePrefix : prefix + "personal."
        let owner = target.id.uuidString
        let identity = target.id == CountdownAutomatic.identity ? owner + "." + target.key : owner
        return scope + identity + "." + reminder.key
    }

    /// Whether a reservation for an exam of the selected class stays although its date cannot be read now.
    static func keepsClassExam(identifier: String, storedScope: String?, currentScope: String,
                               activeReminderKeys: Set<String>, acceptsLegacy: Bool) -> Bool {
        let automaticClassPrefix = privatePrefix + CountdownAutomatic.identity.uuidString + "."
        guard identifier.hasPrefix(automaticClassPrefix),
              let reminder = identifier.split(separator: ".").last,
              activeReminderKeys.contains(String(reminder)) else { return false }
        return storedScope.map { $0 == currentScope } ?? acceptsLegacy
    }

    static func keepsSchoolExam(identifier: String, activeReminderKeys: Set<String>) -> Bool {
        guard identifier.hasPrefix(prefix + "personal." + CountdownAutomatic.identity.uuidString + "."),
              let reminder = identifier.split(separator: ".").last else { return false }
        return activeReminderKeys.contains(String(reminder))
    }

    /// Targets are unique within a plan. A change of only the availability also requires a new card.
    static func matchesIndex(_ index: [CountdownNoticeTarget: CountdownCard], cards: [CountdownCard]) -> Bool {
        index.count == cards.count && cards.allSatisfy { index[$0.noticeTarget] == $0 }
    }

    static func planned(for cards: [CountdownCard], at now: Date) -> [Self] {
        let today = TimetableDaySchedule.schoolDay(at: now)
        return cards.flatMap { card -> [Self] in
            guard card.preferences.notifications, card.availability.usesSavedDates, let dates = card.dates,
                  dates.phase(on: today) != .finished else { return [] }
            return card.preferences.reminders.compactMap { reminder in
                guard let fireAt = reminder.fireDate(start: dates.start), fireAt > now,
                      card.expiry.map({ fireAt < $0 && now < $0 }) != false else { return nil }
                let target = card.noticeTarget
                return Self(identifier: identifier(for: target, isPrivate: card.isPrivate, reminder: reminder), target: target,
                            title: card.title, fireAt: fireAt, classScope: card.classScope, caveat: card.caveat)
            }
        }.sorted { ($0.fireAt, $0.identifier) < ($1.fireAt, $1.identifier) }
    }

    static func displacedReservations(_ planned: [Self], confirmed: Set<String>) -> Set<String> {
        let eligible = Set(planned.map(\.identifier))
        let accepted = confirmed.intersection(eligible)
        let earliest = Set(planned.prefix(accepted.count).map(\.identifier))
        return accepted.subtracting(earliest)
    }
}

struct CountdownStore {
    enum ReadError: Error { case corrupt, unsafeFile, noLongerCorrupt }
    private struct LibraryVersion: Decodable { let version: Int }

    private let path: URL
    private let privateDirectory: URL
    private static let maximumBytes = 2_000_000
    init(root: URL) {
        path = root.appendingPathComponent("Countdown.json")
        privateDirectory = root.appendingPathComponent(SchoolDataRetention.countdownProgressDirectory, isDirectory: true)
    }

    func load() throws -> CountdownLibrary {
        guard let bytes = try storedBytes(at: path) else { return .init() }
        return try decode(bytes)
    }

    /// Preserve the unreadable original before installing an empty library.
    func preserveCorruptFileAndReset() throws {
        guard let bytes = try storedBytes(at: path) else { throw ReadError.noLongerCorrupt }
        do {
            _ = try decode(bytes)
            throw ReadError.noLongerCorrupt
        } catch ReadError.corrupt {}
        let backup = path.deletingLastPathComponent().appendingPathComponent("Countdown-Recovery-\(UUID().uuidString).json")
        try Self.write(bytes, to:backup)
        do {
            guard try storedBytes(at: path) == bytes else { throw ReadError.noLongerCorrupt }
            try save(.init())
        } catch {
            try? FileManager.default.removeItem(at:backup)
            throw error
        }
    }

    private func storedBytes(at destination: URL) throws -> Data? {
        let path = URL(fileURLWithPath: destination.path)
        let info: URLResourceValues
        do { info = try path.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey]) }
        catch let error as CocoaError where [.fileNoSuchFile,.fileReadNoSuchFile].contains(error.code) { return nil }
        guard info.isRegularFile == true, info.isSymbolicLink != true,
              let size = info.fileSize, size <= Self.maximumBytes else { throw ReadError.unsafeFile }
        let handle = try FileHandle(forReadingFrom:path)
        defer { try? handle.close() }
        var bytes = Data()
        while let chunk = try handle.read(upToCount:65_536), !chunk.isEmpty {
            guard bytes.count + chunk.count <= Self.maximumBytes else { throw ReadError.unsafeFile }
            bytes.append(chunk)
        }
        return bytes
    }

    private func decode(_ bytes: Data) throws -> CountdownLibrary {
        let supportedVersion = CountdownLibrary().version
        let decoder = JSONDecoder()
        let value: CountdownLibrary
        do { value = try decoder.decode(CountdownLibrary.self, from:bytes) }
        catch is DecodingError {
            if let known = try? decoder.decode(LibraryVersion.self, from:bytes), known.version > supportedVersion {
                throw ReadError.unsafeFile
            }
            throw ReadError.corrupt
        }
        // An installation running an older app must preserve future settings.
        guard value.version == 1 || value.version == supportedVersion else { throw ReadError.unsafeFile }
        guard value.valid else { throw ReadError.corrupt }
        return value
    }

    func save(_ library: CountdownLibrary) throws {
        guard library.version == CountdownLibrary.currentVersion, library.valid else {
            throw CocoaError(.fileWriteInapplicableStringEncoding)
        }
        let bytes = try JSONEncoder().encode(library)
        guard bytes.count <= Self.maximumBytes else { throw CocoaError(.fileWriteOutOfSpace) }
        try Self.write(bytes, to:path)
    }

    func loadClassProgress(file: UUID?, period: SchoolDataPeriod) throws -> CountdownClassProgress {
        guard let file, let bytes = try storedBytes(at: privateURL(file)) else { return .init(period: period) }
        if let stored = try? decodeClassProgress(bytes) {
            return stored.period == period ? stored : .init(period: period)
        }
        guard let fields = try JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              Set(fields.keys) == ["period", "entries"], let rawPeriod = fields["period"],
              let saved = try? JSONDecoder().decode(SchoolDataPeriod.self, from: JSONSerialization.data(withJSONObject: rawPeriod)),
              let rows = fields["entries"] as? [Any] else { throw ReadError.corrupt }
        guard saved == period else { return .init(period: period) }
        let entries = rows.compactMap { row -> CountdownCustomProgress? in
            guard JSONSerialization.isValidJSONObject(row), let bytes = try? JSONSerialization.data(withJSONObject: row),
                  let entry = try? JSONDecoder().decode(CountdownCustomProgress.self, from: bytes),
                  CountdownCustomProgress.valid([entry], isPrivate: true) else { return nil }
            return entry
        }
        let grouped = Dictionary(grouping: entries, by: \.key)
        var seen = Set<CountdownExamProgressKey>()
        let readable = entries.filter { entry in
            grouped[entry.key]?.allSatisfy { $0 == entry } == true && seen.insert(entry.key).inserted
        }
        return CountdownClassProgress(period: period, entries: readable)
    }

    private func decodeClassProgress(_ bytes: Data) throws -> CountdownClassProgress {
        let value = try JSONDecoder().decode(CountdownClassProgress.self, from: bytes)
        guard CountdownCustomProgress.valid(value.entries, isPrivate: true) else { throw ReadError.unsafeFile }
        return value
    }

    func saveMigratingProgress(_ library: CountdownLibrary, to target: CountdownExamProgressKey?,
                               classProgress: CountdownClassProgress?) throws -> CountdownLibrary {
        var migrated = library
        let availableTarget = target?.isPrivate == true && classProgress == nil ? nil : target
        if let entry = migrated.migrateProgress(to: availableTarget), var classProgress {
            classProgress.entries.append(entry)
            do {
                return try save(migrated, with: classProgress)
            } catch {
                // Keep the old personal date available for explicit application
                // when the target's private snapshot cannot be committed.
                migrated = library
                _ = migrated.migrateProgress(to: nil)
            }
        }
        try save(migrated)
        return migrated
    }

    // Publish a new private snapshot by atomically replacing its public pointer.
    // An unsuccessful write leaves the previous pointer and snapshot readable.
    func save(_ library: CountdownLibrary, with progress: CountdownClassProgress) throws -> CountdownLibrary {
        guard CountdownCustomProgress.valid(progress.entries, isPrivate: true) else {
            throw CocoaError(.fileWriteInapplicableStringEncoding)
        }
        var next = library
        next.classProgressFile = progress.entries.isEmpty ? nil : UUID()
        let staged = next.classProgressFile.map(privateURL)
        do {
            if let staged {
                let bytes = try JSONEncoder().encode(progress)
                guard bytes.count <= Self.maximumBytes else { throw CocoaError(.fileWriteOutOfSpace) }
                try FileManager.default.createDirectory(at: privateDirectory, withIntermediateDirectories: true)
                #if os(iOS)
                var directory = privateDirectory
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                try directory.setResourceValues(values)
                try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete],
                                                      ofItemAtPath: directory.path)
                #endif
                try Self.write(bytes, to: staged)
            }
            try save(next)
        } catch {
            if let staged { try? FileManager.default.removeItem(at: staged) }
            throw error
        }
        if let previous = library.classProgressFile {
            let existing = privateURL(previous)
            if let bytes = try? storedBytes(at: existing), (try? decodeClassProgress(bytes)) != nil {
                try? FileManager.default.removeItem(at: existing)
            }
        }
        return next
    }

    private func privateURL(_ file: UUID) -> URL {
        privateDirectory.appendingPathComponent(file.uuidString + ".json")
    }

    func discardUnusedClassProgress(keeping file: UUID?) {
        // Only this store writes UUID-named snapshots in its private directory.
        guard let files = try? FileManager.default.contentsOfDirectory(at: privateDirectory,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey]) else { return }
        for candidate in files where candidate.pathExtension == "json" {
            guard let id = UUID(uuidString: candidate.deletingPathExtension().lastPathComponent), id != file,
                  let info = try? candidate.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey]),
                  info.isRegularFile == true, info.isSymbolicLink != true,
                  let bytes = try? storedBytes(at: candidate), (try? decodeClassProgress(bytes)) != nil else { continue }
            try? FileManager.default.removeItem(at: candidate)
        }
    }

    private static func write(_ bytes: Data, to destination: URL) throws {
        #if os(iOS)
        try bytes.write(to:destination, options:[.atomic,.completeFileProtection])
        #else
        try bytes.write(to:destination, options:.atomic)
        #endif
    }
}
