import Foundation
#if os(iOS) && canImport(WidgetKit)
import WidgetKit
#endif

/// What the Home Screen and Lock Screen widgets show (#251). The app writes this small JSON into the
/// App Group; the SQLite database is never shared with the extension. Days are school days in Japan
/// time (yyyy-MM-dd). The app writes the days from Monday of the shown week through 13 days after the
/// day it wrote them, so the widgets keep working for a week without opening the app.
struct WidgetSnapshot: Codable, Equatable {
    struct Lesson: Codable, Equatable {
        /// The class name as the app displays it.
        var className: String
        var start: Date
        var end: Date
        /// The same time text as the Home lesson row, or nil when the time is unconfirmed.
        var time: String?
        var startPeriod: Int
        var endPeriod: Int
        var subject: String
        var room: String
        var changed: Bool
        /// The short names on the timetable's cards, for the week widget (nil in an older app's snapshot).
        var cell: Cell? = nil
        /// Shorter spellings to try when `subject` or `room` does not fit a list row's line, the longer first;
        /// nil when there is none, and in an older app's snapshot.
        var otherSubjects: [String]? = nil
        var otherRooms: [String]? = nil

        var subjects: [String] { [subject] + (otherSubjects ?? []) }
        var rooms: [String] { [room] + (otherRooms ?? []) }

        /// The first spellings that fit one line together: the full subject with each room, then each shorter subject.
        func spellings(fitting fits: (_ subject: String, _ room: String) -> Bool) -> (subject: String, room: String)? {
            for subject in subjects {
                for room in rooms where fits(subject, room) { return (subject, room) }
            }
            return nil
        }
    }

    struct Cell: Codable, Equatable {
        var subject: String
        var teacher: String
        var room: String
        /// Spellings to try when `subject` or `room` does not fit one line, in the timetable's order;
        /// nil when there is no other spelling, and in an older app's snapshot.
        var otherSubjects: [String]? = nil
        var otherRooms: [String]? = nil

        var subjects: [String] { [subject] + (otherSubjects ?? []) }
        var rooms: [String] { [room] + (otherRooms ?? []) }
    }

    struct Day: Codable, Equatable {
        var day: String
        /// The day's heading in the week widget, formatted by the app (JapaneseDateDisplay.monthDayWithWeekday).
        var dateText = ""
        /// 「12/22（火）」 for the week widget's narrow columns (nil in an older app's snapshot).
        var shortDateText: String? = nil
        /// Canceled lessons are left out.
        var lessons: [Lesson]
        /// A full-day event title (for example a day without classes), shown when there are no lessons.
        var note: String?
        /// Indexes into `countdowns` of the ones Home shows on this day, in Home's order (CountdownCard.home).
        var countdowns: [Int] = []
        /// A weekday after the last day of the school-data period, kept only so the week widget can show
        /// the week that contains that last day; it has no lessons and no other widget uses it.
        var outsidePeriod = false
    }

    /// A row of the timetable changes list.
    struct Change: Codable, Equatable {
        var day: String
        var dateText: String
        var classes: String
        var period: String
        var summary: String
    }

    struct Event: Codable, Equatable {
        var start: String
        var end: String
        var dateText: String
        var title: String
    }

    /// A countdown shown on Home, at most three.
    struct Countdown: Codable, Equatable {
        var title: String
        var start: String
        var end: String
        /// 「12月26日〜1月4日」 (nil in an older app's snapshot).
        var dateText: String? = nil
    }

    static let currentVersion = 2
    var version = WidgetSnapshot.currentVersion
    var days: [Day]
    /// Changes on or after the day the snapshot was written, in the order of the changes list.
    var changes: [Change] = []
    /// School events that had not ended on the day the snapshot was written, by start date.
    var events: [Event] = []
    var countdowns: [Countdown] = []
    /// The app's language and region when the snapshot was written. Dates, periods and summaries are
    /// formatted with them (JapaneseDateDisplay.locale), so after either changes the widgets ask for the
    /// app to be opened instead of mixing languages or date formats.
    var language: String? = nil

    static var displayLanguage: String? {
        // Locale.region needs macOS 13; the Swift package still builds the shared code for macOS 12.
        let region: String?
        if #available(macOS 13, *) {
            region = Locale.current.region?.identifier
        } else {
            region = Locale.current.regionCode
        }
        return Bundle.main.preferredLocalizations.first.map { "\($0)-\(region ?? "")" }
    }

    static var japanCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar
    }

    static func dayString(_ date: Date) -> String {
        let parts = japanCalendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }

    static func date(of day: String) -> Date? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return japanCalendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    static func day(_ day: String, adding count: Int) -> String? {
        guard let date = date(of: day), let moved = japanCalendar.date(byAdding: .day, value: count, to: date) else { return nil }
        return dayString(moved)
    }

    /// Monday of the week the timetable shows on `day`: Saturday and Sunday show the next week, like the
    /// timetable tab (SchoolDate.displayWeekStart).
    static func displayWeekStart(of day: String) -> String? {
        guard let date = date(of: day) else { return nil }
        // Calendar weekday: 1 is Sunday. Monday-based: Monday 1 … Sunday 7.
        let weekday = (japanCalendar.component(.weekday, from: date) + 5) % 7 + 1
        return Self.day(day, adding: weekday >= 6 ? 8 - weekday : 1 - weekday)
    }

    private var readable: Bool {
        version == Self.currentVersion && (language == nil || language == Self.displayLanguage)
    }

    private func entry(for day: String) -> Day? {
        guard readable else { return nil }
        return days.first { $0.day == day && !$0.outsidePeriod }
    }

    enum Today: Equatable {
        /// The lessons that have not ended, the current or next one first.
        case lessons([Lesson], inProgress: Bool, showsClass: Bool)
        /// Every lesson of the day has ended.
        case finished
        /// The day has no lessons; `note` is its full-day event title, if any.
        case noLessons(note: String?)
        /// The snapshot does not cover the day; the app has to be opened to refresh it.
        case stale
    }

    /// The next-lesson widget: the current or next lesson of the day and the ones after it.
    func upcoming(at date: Date) -> Today {
        guard let today = entry(for: Self.dayString(date)) else { return .stale }
        if today.lessons.isEmpty { return .noLessons(note: today.note) }
        let ordered = today.lessons.sorted { ($0.start, $0.end) < ($1.start, $1.end) }
        let remaining = ordered.filter { $0.end > date }
        guard let next = remaining.first else { return .finished }
        return .lessons(remaining, inProgress: next.start <= date, showsClass: Set(today.lessons.map(\.className)).count > 1)
    }

    /// The today's-timetable widget: every lesson of the day in order, or nil when the day is not covered.
    func today(at date: Date) -> Day? {
        guard var today = entry(for: Self.dayString(date)) else { return nil }
        today.lessons.sort { ($0.start, $0.end, $0.className) < ($1.start, $1.end, $1.className) }
        return today
    }

    func showsClass(on day: Day) -> Bool { Set(day.lessons.map(\.className)).count > 1 }

    /// The week's-timetable widget: Monday to Friday of the shown week, or nil when a day is missing.
    func week(at date: Date) -> [Day]? {
        guard let monday = Self.displayWeekStart(of: Self.dayString(date)) else { return nil }
        guard readable else { return nil }
        let days = (0..<5).compactMap { offset in Self.day(monday, adding: offset).flatMap { day in self.days.first { $0.day == day } } }
        return days.count == 5 ? days : nil
    }

    /// A card of the week widget: a lesson over its periods, in one of the lanes its overlapping lessons share.
    struct WeekCard: Equatable {
        let lesson: Lesson
        let lane: Int
        let laneCount: Int
        /// Overlapping lessons that found no lane.
        var hidden = 0
    }

    static let weekLanes = 2

    /// The rows of the week widget: at least 8 periods, as in the timetable (#259).
    static func weekPeriodCount(_ week: [Day]) -> Int {
        max(8, week.flatMap { $0.lessons.map(\.endPeriod) }.max() ?? 0)
    }

    /// The cards of a day. A lesson shared by two classes is shown once; lessons at the same periods stand
    /// side by side, and the ones beyond `weekLanes` are counted on the last lane's card they overlap.
    static func weekCards(_ day: Day) -> [WeekCard] {
        var lessons = [Lesson]()
        for lesson in day.lessons.sorted(by: { ($0.startPeriod, $1.endPeriod, $0.className) < ($1.startPeriod, $0.endPeriod, $1.className) })
        where !lessons.contains(where: {
            $0.startPeriod == lesson.startPeriod && $0.endPeriod == lesson.endPeriod && $0.subject == lesson.subject
                && $0.room == lesson.room && $0.cell == lesson.cell && $0.changed == lesson.changed
        }) { lessons.append(lesson) }
        var cards = [WeekCard](), group = [(lesson: Lesson, lane: Int)](), groupEnd = 0
        func close() {
            let count = min(weekLanes, (group.map(\.lane).max() ?? 0) + 1)
            var shown = group.filter { $0.lane < weekLanes }.map { WeekCard(lesson: $0.lesson, lane: $0.lane, laneCount: count) }
            // A lesson has no lane only because a card in the last lane overlaps it; it is counted there.
            for (lesson, lane) in group where lane >= weekLanes {
                if let card = shown.firstIndex(where: { $0.lane == weekLanes - 1 && $0.lesson.startPeriod <= lesson.endPeriod
                    && lesson.startPeriod <= $0.lesson.endPeriod }) { shown[card].hidden += 1 }
            }
            cards += shown
            group = []
        }
        for lesson in lessons {
            if lesson.startPeriod > groupEnd { close() }
            let used = Set(group.filter { $0.lesson.endPeriod >= lesson.startPeriod }.map(\.lane))
            group.append((lesson, (0...).first { !used.contains($0) }!))
            groupEnd = max(groupEnd, lesson.endPeriod)
        }
        close()
        return cards
    }

    /// The changes widget: changes on or after the day of `date`.
    func upcomingChanges(at date: Date) -> [Change]? {
        guard version == Self.currentVersion, covers(date) else { return nil }
        let today = Self.dayString(date)
        return changes.filter { $0.day >= today }
    }

    /// The school events widget: events that have not ended by the day of `date`.
    func upcomingEvents(at date: Date) -> [Event]? {
        guard version == Self.currentVersion, covers(date) else { return nil }
        let today = Self.dayString(date)
        return events.filter { $0.end >= today }
    }

    /// The phase of a countdown on a day, as on Home (Countdown.swift `CountdownPhase`, without `finished`).
    enum CountdownPhase: Equatable {
        /// Whole days until the start (1 or more).
        case before(days: Int)
        /// A one-day countdown on its day.
        case today
        case firstDay
        case inProgress
        case lastDay
    }

    /// The countdown widget: the Home countdowns that have not finished, with their phase on the day of `date`.
    func countdowns(at date: Date) -> [(countdown: Countdown, phase: CountdownPhase)]? {
        guard version == Self.currentVersion, covers(date) else { return nil }
        let today = Self.dayString(date)
        guard let shown = entry(for: today)?.countdowns else { return nil }
        return shown.compactMap { index in
            guard countdowns.indices.contains(index) else { return nil }
            let countdown = countdowns[index]
            if countdown.end < today { return nil }
            if countdown.start > today {
                guard let from = Self.date(of: today), let to = Self.date(of: countdown.start),
                      let days = Self.japanCalendar.dateComponents([.day], from: from, to: to).day else { return nil }
                return (countdown, .before(days: days))
            }
            if countdown.start == countdown.end { return (countdown, .today) }
            if countdown.start == today { return (countdown, .firstDay) }
            if countdown.end == today { return (countdown, .lastDay) }
            return (countdown, .inProgress)
        }
    }

    /// Whether the snapshot was written for a range that includes the day of `date`.
    func covers(_ date: Date) -> Bool { entry(for: Self.dayString(date)) != nil }

    /// The times after `date` at which a widget's content changes, through the end of the next day: each
    /// midnight in Japan and, for a widget that shows the current lesson, each lesson's start and end.
    /// WidgetKit draws the widget for every one of them at once and stops an extension that takes too much
    /// time or memory, so they do not go on to the end of the snapshot; `reloadDate` asks for the next ones.
    func timelineDates(after date: Date, lessons: Bool) -> [Date] {
        guard covers(date) else { return [] }
        let midnights = [1, 2].compactMap { Self.day(Self.dayString(date), adding: $0).flatMap(Self.date(of:)) }
        guard let end = midnights.last else { return [] }
        let boundaries = lessons ? days.flatMap { $0.lessons.flatMap { [$0.start, $0.end] } } : []
        return Set(boundaries.filter { date < $0 && $0 < end } + midnights).sorted()
    }

    /// The next midnight in Japan. The dates above go on for another day, in case WidgetKit comes later.
    static func reloadDate(after date: Date) -> Date {
        day(dayString(date), adding: 1).flatMap(Self.date(of:)) ?? date.addingTimeInterval(86_400)
    }
}

enum WidgetAppGroup {
    /// The App Group in the app and extension entitlements.
    static let declared = "group.io.github.n624dev.takupoke"
    static let fileName = "widget-snapshot.json"

    /// AltStore registers the group with its own suffix (the signing team) and lists the actual
    /// identifiers under ALTAppGroups in each bundle's Info.plist; without it the declared one is used.
    static func identifier(info: [String: Any]?) -> String {
        let groups = info?["ALTAppGroups"] as? [String] ?? []
        return groups.filter { $0.hasPrefix(declared) }.min { $0.count < $1.count } ?? declared
    }

    static func encode(_ snapshot: WidgetSnapshot) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .secondsSince1970
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(snapshot)
    }

    /// A snapshot of another version (such as the #250 prototype's) reads as nil, which shows as stale.
    static func decode(_ data: Data) -> WidgetSnapshot? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        guard let snapshot = try? decoder.decode(WidgetSnapshot.self, from: data),
              snapshot.version == WidgetSnapshot.currentVersion else { return nil }
        return snapshot
    }
}

/// Only a successful write (or an identical file) records a revision. All mutable
/// state and final file operations share the lock, including synchronous removal.
/// Building and encoding hold no lock, so removal never waits for a build.
final class WidgetSnapshotPublication<Revision: Equatable & Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var generation = UUID()
    private var published: (URL, Revision)?

    @discardableResult
    func invalidate(forgetRevision: Bool = false) -> UUID {
        lock.withLock {
            if forgetRevision { published = nil }
            generation = UUID()
            return generation
        }
    }

    func prepare(_ revision: Revision, at url: URL, generation token: UUID,
                 build: () -> WidgetSnapshot) -> Data? {
        let needed = lock.withLock {
            generation == token && (published?.0 != url || published?.1 != revision ||
                !FileManager.default.fileExists(atPath: url.path))
        }
        guard needed else { return nil }
        return try? WidgetAppGroup.encode(build())
    }

    /// True only when WidgetKit should reload.
    func publish(_ data: Data, revision: Revision, at url: URL, generation token: UUID) -> Bool {
        lock.withLock {
            guard token == generation else { return false }
            let changed = (try? Data(contentsOf: url)) != data
            if changed {
                do { try data.write(to: url, options: [.atomic]) }
                catch { return false }
            }
            published = (url, revision)
            return changed
        }
    }

    func remove(at url: URL?) -> (success: Bool, changed: Bool) {
        lock.withLock {
            generation = UUID()
            published = nil
            guard let url else { return (true, false) }
            do {
                try FileManager.default.removeItem(at: url)
                return (true, true)
            } catch CocoaError.fileNoSuchFile {
                return (true, false)
            } catch {
                return (!FileManager.default.fileExists(atPath: url.path), false)
            }
        }
    }
}

#if os(iOS)
enum WidgetSnapshotStore {
    static var url: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WidgetAppGroup.identifier(info: Bundle.main.infoDictionary))?
            .appendingPathComponent(WidgetAppGroup.fileName)
    }

    /// Whether the App Group container exists (an unsigned or UI-test build has none).
    static var isAvailable: Bool { url != nil }

    static func load() -> WidgetSnapshot? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return WidgetAppGroup.decode(data)
    }

    static func reload() {
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}
#endif
