import Foundation
#if os(iOS) && canImport(WidgetKit)
import WidgetKit
#endif

/// What the Home Screen and Lock Screen widgets show (#251). The app writes this small JSON into the
/// App Group; the SQLite database is never shared with the extension. Days are school days in Japan
/// time (yyyy-MM-dd). The app writes the days from Monday of the shown week through 13 days after the
/// day it wrote them, so the widgets keep working for a week without opening the app. The school events and the
/// countdowns, whose dates are saved, go on after these days until the school-data period ends.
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
        /// The confirmed time as on the timetable's card, only in a snapshot with personal events (#264).
        var minutes: Minutes? = nil
        /// The parts without the breaks between the periods; nil for a lesson without a break, and in an older app's snapshot.
        var parts: [Part]? = nil

        struct Part: Codable, Equatable {
            var start: Date
            var end: Date
        }

        var activeParts: [Part] { parts ?? [Part(start: start, end: end)] }
        /// The part that runs at `date`, or else the next one; nil when the lesson has ended.
        func part(at date: Date) -> Part? { activeParts.first { $0.end > date } }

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

    /// Minutes from midnight in Japan.
    struct Minutes: Codable, Equatable {
        var start: Int
        var end: Int

        init(_ range: Range<Int>) { (start, end) = (range.lowerBound, range.upperBound) }

        var range: Range<Int> { start..<max(start, end) }
    }

    /// An event of the user's calendars on one day (#264). Its place is never written.
    struct Personal: Codable, Equatable {
        var title: String
        /// 「17:00〜18:00」 or 「終日」, formatted by the app.
        var timeText: String
        /// nil for an all-day event.
        var minutes: Minutes?
        /// The calendar's color; nil when it has none.
        var color: PersonalEventColor?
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
        /// Whether something the app warns about on Home could still bring lessons on this day without any: a document
        /// that is missing or does not cover it, or a change which was not confirmed.
        var unconfirmed: Bool? = nil
        /// Indexes into `countdowns` of the ones Home shows on this day, in Home's order (CountdownCard.home).
        var countdowns: [Int] = []
        /// A weekday after the last day of the school-data period, kept only so the week widget can show
        /// the week that contains that last day; it has no lessons and no other widget uses it.
        var outsidePeriod = false
        /// The user's calendar events, all-day ones first; nil unless they are shown in the widgets (#264).
        var personal: [Personal]? = nil
        /// The time of each period on this day, by which the week widget places the events.
        var periods: [Minutes?]? = nil

        var allDayEvents: [Personal] { personal?.filter { $0.minutes == nil } ?? [] }
        var timedEvents: [Personal] { personal?.filter { $0.minutes != nil } ?? [] }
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

    /// The countdowns of Home after `days`, from `day` until the next entry.
    struct LaterCountdowns: Codable, Equatable {
        var day: String
        var countdowns: [Int]
    }

    static let currentVersion = 2
    var version = WidgetSnapshot.currentVersion
    var days: [Day]
    /// Changes on or after the day the snapshot was written, in the order of the changes list.
    var changes: [Change] = []
    /// School events that had not ended on the day the snapshot was written, by start date.
    var events: [Event] = []
    var countdowns: [Countdown] = []
    var laterCountdowns: [LaterCountdowns]? = nil
    /// The last day of the school-data period, after which nothing is shown (nil in an older app's snapshot,
    /// whose lists end with `days`).
    var lastDay: String? = nil
    /// The day the snapshot was written: the changes and events before it are left out (nil in an older app's snapshot).
    var writtenOn: String? = nil
    /// Whether the app has no changes or no school events to show, so that an empty list does not mean that there are none.
    var lacksChanges: Bool? = nil
    var lacksEvents: Bool? = nil
    /// The app's language and region when the snapshot was written. Dates, periods and summaries are
    /// formatted with them (JapaneseDateDisplay.locale), so after either changes the widgets ask for the
    /// app to be opened instead of mixing languages or date formats.
    var language: String? = nil
    /// The user's choices for personal events; nil in a snapshot without them (#264).
    var personalStyle: PersonalEventExactStyle? = nil
    var personalPriority: PersonalEventWidgetPriority? = nil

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

    /// Whether `day` comes after `days` and is still in the school-data period.
    private func isLater(_ day: String) -> Bool {
        guard readable, let lastDay, day <= lastDay, let covered = days.last(where: { !$0.outsidePeriod })?.day else { return false }
        return day > covered
    }

    enum Today: Equatable {
        /// The lessons that have not ended, the current or next one first.
        case lessons([Lesson], inProgress: Bool, showsClass: Bool)
        /// Every lesson of the day has ended.
        case finished
        /// The day has no lessons; `note` is its full-day event title, if any.
        case noLessons(note: String?)
        /// The app shows no lessons either, but warns that this is not certain (`Day.unconfirmed`).
        case unconfirmed(note: String?)
        /// The snapshot does not cover the day; the app has to be opened to refresh it.
        case stale
    }

    /// The next-lesson widget: the current or next lesson of the day and the ones after it.
    func upcoming(at date: Date) -> Today {
        guard let today = entry(for: Self.dayString(date)) else { return .stale }
        if today.lessons.isEmpty {
            return today.unconfirmed == true ? .unconfirmed(note: today.note) : .noLessons(note: today.note)
        }
        // In a break the lesson goes on later, like the next one; a lesson of another class can run meanwhile.
        let remaining = today.lessons.compactMap { lesson in lesson.part(at: date).map { (lesson: lesson, part: $0) } }
            .sorted { ($0.part.start, $0.lesson.start, $0.lesson.end) < ($1.part.start, $1.lesson.start, $1.lesson.end) }
        guard let next = remaining.first else { return .finished }
        return .lessons(remaining.map(\.lesson), inProgress: next.part.start <= date, showsClass: Set(today.lessons.map(\.className)).count > 1)
    }

    /// The today's-timetable widget: every lesson of the day in order, or nil when the day is not covered.
    func today(at date: Date) -> Day? {
        guard var today = entry(for: Self.dayString(date)) else { return nil }
        today.lessons.sort { ($0.start, $0.end, $0.className) < ($1.start, $1.end, $1.className) }
        return today
    }

    /// A row of the today's-timetable widget.
    struct TodayRow: Equatable {
        enum Content: Equatable {
            case lesson(Lesson)
            case personal(Personal)
        }

        let content: Content
        let ended: Bool
    }

    /// The lessons and timed events of `today(at:)` in the order of their times; a lesson comes before an event
    /// that starts with it.
    static func todayRows(_ day: Day, at date: Date) -> [TodayRow] {
        let midnight = Self.date(of: day.day) ?? date
        let lessons = day.lessons.map { (start: $0.start, order: 0, row: TodayRow(content: .lesson($0), ended: $0.end <= date)) }
        let events = day.timedEvents.compactMap { event in
            event.minutes.map { minutes in
                (start: midnight.addingTimeInterval(Double(minutes.start) * 60), order: 1,
                 row: TodayRow(content: .personal(event), ended: midnight.addingTimeInterval(Double(minutes.end) * 60) <= date))
            }
        }
        // Rows at one time keep the order they have.
        return (lessons + events).enumerated().sorted {
            ($0.element.start, $0.element.order, $0.offset) < ($1.element.start, $1.element.order, $1.offset)
        }.map(\.element.row)
    }

    /// The rows to show when only `count` fit, always in the order of time.
    static func shownRows(_ rows: [TodayRow], count: Int, priority: PersonalEventWidgetPriority) -> [Int] {
        guard count < rows.count else { return Array(rows.indices) }
        let upcoming = rows.indices.filter { !rows[$0].ended }, ended = rows.indices.filter { rows[$0].ended }
        switch priority {
        case .earliest:
            return Array(rows.indices.prefix(count))
        case .upcoming:
            // What ended last stays longest.
            return (ended.suffix(max(0, count - upcoming.count)) + upcoming.prefix(count)).sorted()
        case .lessons:
            func isLesson(_ index: Int) -> Bool { if case .lesson = rows[index].content { true } else { false } }
            let lessons = rows.indices.filter(isLesson).prefix(count)
            let free = count - lessons.count
            let events = upcoming.filter { !isLesson($0) }, past = ended.filter { !isLesson($0) }
            return (lessons + past.suffix(max(0, free - events.count)) + events.prefix(free)).sorted()
        }
    }

    func showsClass(on day: Day) -> Bool { Set(day.lessons.map(\.className)).count > 1 }

    /// The week's-timetable widget: Monday to Friday of the shown week, or nil when a day is missing.
    func week(at date: Date) -> [Day]? {
        // After the last day of the school-data period nothing of it is shown, not even its last week.
        guard covers(date), let monday = Self.displayWeekStart(of: Self.dayString(date)) else { return nil }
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

    /// The rows of the week widget and the boxes of its timed events.
    struct WeekLayout {
        /// The top and the height of each period's row.
        let origins: [CGFloat]
        let row: CGFloat
        let height: CGFloat
        /// The boxes of each day, whose events are named by their index in `timedEvents`.
        let boxes: [[PersonalEventGrid.Box]]

        /// The top and height of a card over some periods, with the time that opened between them.
        func card(_ start: Int, _ end: Int) -> (y: CGFloat, height: CGFloat) {
            let first = min(max(1, start), origins.count) - 1, last = min(max(start, end), origins.count) - 1
            return (origins[first], origins[last] + row - origins[first])
        }
    }

    /// The height of a period in the app's timetable, by which its other heights are made smaller here.
    private static let appRowHeight: CGFloat = 72

    /// The app's timetable, made smaller as a whole until it fits (user decision, 2026-12-24): the same boxes at
    /// their times, and time outside the lessons that opens only for events.
    static func weekLayout(_ week: [Day], height: CGFloat, spacing: CGFloat, style: PersonalEventExactStyle) -> WeekLayout {
        let periods = weekPeriodCount(week)
        let full = max(1, (height + spacing) / CGFloat(periods) - spacing)
        guard week.contains(where: { !$0.timedEvents.isEmpty }) else {
            return WeekLayout(origins: (0..<periods).map { CGFloat($0) * (full + spacing) }, row: full,
                              height: CGFloat(periods) * (full + spacing) - spacing, boxes: week.map { _ in [] })
        }
        let days = week.map { eventDay($0, periods: periods) }
        func grid(_ row: CGFloat) -> PersonalEventGrid {
            PersonalEventGrid(days: days, rowHeights: Array(repeating: row, count: periods), spacing: spacing,
                              scale: row / appRowHeight, style: style)
        }
        var low: CGFloat = 1, high = full, fitting = grid(low)
        let whole = grid(full)
        if whole.height <= height + 0.01 { (low, fitting) = (full, whole) } else {
            for _ in 0..<12 {
                let middle = (low + high) / 2, tried = grid(middle)
                if tried.height <= height { (low, fitting) = (middle, tried) } else { high = middle }
            }
        }
        return WeekLayout(origins: fitting.rowOrigins, row: low, height: fitting.height, boxes: fitting.days)
    }

    private static func eventDay(_ day: Day, periods: Int) -> PersonalEventGrid.Day {
        let items = day.timedEvents.enumerated().map { index, event in
            PersonalEventDay.Item(event: PersonalEvent(id: String(index), title: event.title, calendarTitle: "", location: nil,
                                                       span: .timed(start: .distantPast, end: .distantPast), color: event.color),
                                  minutes: event.minutes?.range)
        }
        // As on the app's card, a lesson of two classes has a time only when both have the same.
        var lessons = [(lesson: Lesson, minutes: Range<Int>?)]()
        for lesson in day.lessons where (1...periods).contains(lesson.startPeriod) && lesson.startPeriod <= lesson.endPeriod {
            if let index = lessons.firstIndex(where: { sameCard($0.lesson, lesson) }) {
                if lessons[index].minutes != lesson.minutes?.range { lessons[index].minutes = nil }
            } else { lessons.append((lesson, lesson.minutes?.range)) }
        }
        return PersonalEventGrid.Day(items: items, periods: (0..<periods).map { row in
            guard let times = day.periods, times.indices.contains(row) else { return nil }
            return times[row]?.range
        }, lessons: lessons.map {
            PersonalEventGrid.Lesson(rows: ($0.lesson.startPeriod - 1)...($0.lesson.endPeriod - 1), minutes: $0.minutes)
        })
    }

    /// Lessons that two classes share stand on one card.
    private static func sameCard(_ first: Lesson, _ second: Lesson) -> Bool {
        first.startPeriod == second.startPeriod && first.endPeriod == second.endPeriod && first.subject == second.subject
            && first.room == second.room && first.cell == second.cell && first.changed == second.changed
    }

    /// The cards of a day. A lesson shared by two classes is shown once; lessons at the same periods stand
    /// side by side, and the ones beyond `weekLanes` are counted on the last lane's card they overlap.
    static func weekCards(_ day: Day) -> [WeekCard] {
        var lessons = [Lesson]()
        for lesson in day.lessons.sorted(by: { ($0.startPeriod, $1.endPeriod, $0.className) < ($1.startPeriod, $0.endPeriod, $1.className) })
        where !lessons.contains(where: { sameCard($0, lesson) }) { lessons.append(lesson) }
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

    /// The lists begin on the day they were written. When the device's clock was set back, they can lack something.
    private func listsCover(_ date: Date) -> Bool {
        version == Self.currentVersion && covers(date) && writtenOn.map { $0 <= Self.dayString(date) } != false
    }

    /// The changes widget: changes on or after the day of `date`.
    func upcomingChanges(at date: Date) -> [Change]? {
        guard listsCover(date) else { return nil }
        let today = Self.dayString(date)
        return changes.filter { $0.day >= today }
    }

    /// The school events widget: events that have not ended by the day of `date`.
    func upcomingEvents(at date: Date) -> [Event]? {
        let today = Self.dayString(date), later = isLater(today)
        guard later || listsCover(date) else { return nil }
        let upcoming = events.filter { $0.end >= today }
        // The list is cut to a number of events: after a long time, an empty one does not mean that there are none.
        return later && upcoming.isEmpty ? nil : upcoming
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
        let today = Self.dayString(date)
        guard let shown = entry(for: today)?.countdowns
            ?? (isLater(today) ? laterCountdowns?.last { $0.day <= today }?.countdowns ?? [] : nil) else { return nil }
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
    /// With `events`, also when a personal event of the day of `date` ends; the next day's follow after `reloadDate`.
    func timelineDates(after date: Date, lessons: Bool, events: Bool = false) -> [Date] {
        guard covers(date) || isLater(Self.dayString(date)) else { return [] }
        let midnights = [1, 2].compactMap { Self.day(Self.dayString(date), adding: $0).flatMap(Self.date(of:)) }
        guard let end = midnights.last else { return [] }
        let boundaries = lessons ? days.flatMap { $0.lessons.flatMap { $0.activeParts.flatMap { [$0.start, $0.end] } } } : []
        return Set(boundaries.filter { date < $0 && $0 < end } + (events ? eventEnds(after: date) : []) + midnights).sorted()
    }

    /// The most entries that personal events may add to a timeline.
    static let maximumEventEnds = 12

    /// When the rest of the day's events end. Of too many, some are left out, so that an event can look current a
    /// little longer; the last one always stays.
    private func eventEnds(after date: Date) -> [Date] {
        guard let day = entry(for: Self.dayString(date)), let midnight = Self.date(of: day.day) else { return [] }
        let ends = Set(day.timedEvents.compactMap { $0.minutes.map { midnight.addingTimeInterval(Double($0.end) * 60) } })
            .filter { date < $0 }.sorted()
        guard ends.count > Self.maximumEventEnds else { return ends }
        return (1...Self.maximumEventEnds).map { ends[$0 * ends.count / Self.maximumEventEnds - 1] }
    }

    /// The same snapshot as the app writes while the widgets show no personal events; nil when it has none.
    func withoutPersonalEvents() -> WidgetSnapshot? {
        guard personalStyle != nil || personalPriority != nil || days.contains(where: { $0.personal != nil }) else { return nil }
        var result = self
        result.personalStyle = nil
        result.personalPriority = nil
        for day in result.days.indices {
            result.days[day].personal = nil
            result.days[day].periods = nil
            for lesson in result.days[day].lessons.indices { result.days[day].lessons[lesson].minutes = nil }
        }
        return result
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
    /// A rewrite that was asked for and that no newer file has replaced yet.
    private var rewriting: UUID?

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
                do { try Self.write(data, to: url) }
                catch { return false }
            }
            do { try Self.excludeFromBackup(url) }
            catch {
                // Without the exclusion the file must not stay; the next snapshot tries again.
                try? FileManager.default.removeItem(at: url)
                published = nil
                return true
            }
            published = (url, revision)
            rewriting = nil
            return changed
        }
    }

    /// The widgets read the file while the device is locked, so it is open after the first unlock, unlike the app's other files.
    private static func write(_ data: Data, to url: URL) throws {
        #if os(iOS)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try data.write(to: url, options: [.atomic])
        #endif
    }

    /// Needed after every write, because an atomic one replaces the file.
    private static func excludeFromBackup(_ url: URL) throws {
        #if canImport(Darwin)
        var values = URLResourceValues(), url = url
        values.isExcludedFromBackup = true
        try url.setResourceValues(values)
        #endif
    }

    /// Drops every build that could bring back what `rewrite` is going to take out of the file.
    func beginRewrite() -> UUID {
        lock.withLock {
            let request = UUID()
            generation = UUID()
            published = nil
            rewriting = request
            return request
        }
    }

    /// Takes something out of the file, unless a newer build has replaced it since `beginRewrite`. `edit` returns nil when
    /// there is nothing to take out. A file that cannot be written again is removed instead. True when it changed.
    func rewrite(_ request: UUID, at url: URL?, _ edit: (Data) -> Data?) -> Bool {
        lock.withLock {
            guard rewriting == request else { return false }
            rewriting = nil
            guard let url, let data = try? Data(contentsOf: url), let edited = edit(data) else { return false }
            do {
                try Self.write(edited, to: url)
                try Self.excludeFromBackup(url)
            }
            catch { try? FileManager.default.removeItem(at: url) }
            return true
        }
    }

    /// With `token`, only while nothing newer has been asked for.
    func remove(at url: URL?, generation token: UUID? = nil) -> (success: Bool, changed: Bool) {
        lock.withLock {
            guard token == nil || token == generation else { return (false, false) }
            generation = UUID()
            rewriting = nil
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
