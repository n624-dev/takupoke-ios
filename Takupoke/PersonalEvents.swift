import Foundation

/// #254: an event read from the user's calendars. It is shown over the timetable and never sent
/// or used to judge lessons, cancellations or changes. Only the widgets' snapshot saves names, times and colors (#264).
struct PersonalEvent: Identifiable, Hashable {
    enum Span: Hashable {
        /// Calendar days without a time; both ends are included.
        case allDay(first: SchoolDate, last: SchoolDate)
        case timed(start: Date, end: Date)
    }

    let id: String
    let title: String
    let calendarTitle: String
    let location: String?
    let span: Span
    /// The calendar's own color; nil when it has none.
    var color: PersonalEventColor? = nil
    /// The title as the calendar holds it, when `title` shows it differently.
    var name: String? = nil
}

/// A calendar's color as sRGB components, so that events can leave the calendar store's actor.
struct PersonalEventColor: Codable, Hashable, Sendable {
    let red: Double
    let green: Double
    let blue: Double
}

/// The part of the calendar events that belongs to one day.
enum PersonalEventDay {
    struct Item: Hashable {
        let event: PersonalEvent
        /// Minutes from midnight in Japan on this day; nil for an all-day event.
        let minutes: Range<Int>?
    }

    static let dayMinutes = 24 * 60

    /// The part of each event on `day`: all-day events first, then by start, end and title.
    static func items(_ events: [PersonalEvent], on day: SchoolDate) -> [Item] {
        guard let midnight = day.dateInJapan() else { return [] }
        return events.compactMap { event -> Item? in
            switch event.span {
            case .allDay(let first, let last):
                return first <= day && day <= last ? Item(event: event, minutes: nil) : nil
            case .timed(let start, let end):
                guard start <= end else { return nil }
                let lower = Int((start.timeIntervalSince(midnight) / 60).rounded(.down))
                // Seconds of a started minute still belong to the event.
                let upper = Int((end.timeIntervalSince(midnight) / 60).rounded(.up))
                // An event without a length belongs to the minute it starts in.
                guard lower == upper ? (0..<dayMinutes).contains(lower) : lower < dayMinutes && upper > 0 else { return nil }
                return Item(event: event, minutes: max(0, lower)..<min(dayMinutes, upper))
            }
        }
        .sorted { lhs, rhs in
            let left = lhs.minutes.map { ($0.lowerBound, $0.upperBound) } ?? (-1, -1)
            let right = rhs.minutes.map { ($0.lowerBound, $0.upperBound) } ?? (-1, -1)
            return (left.0, left.1, lhs.event.title, lhs.event.id) < (right.0, right.1, rhs.event.title, rhs.event.id)
        }
    }

    /// Whether a timed event overlaps any of the minutes a lesson is in session.
    static func overlaps(_ item: Item, _ lesson: [Range<Int>]) -> Bool {
        guard let event = item.minutes else { return false }
        return lesson.contains { event.isEmpty ? $0.contains(event.lowerBound) : event.overlaps($0) }
    }
}

/// Where the timed events of a shown week are drawn over its lesson rows (user decision, 2026-12-22).
///
/// The rows keep their heights and the lessons their places. Time outside the lessons has no labels: it opens
/// only where an event starts or ends, at 28 points per hour, and time without an event is folded. Every day
/// shares these openings, so events of different days stay in the order of their times.
struct PersonalEventGrid: Equatable {
    struct Lesson {
        /// The rows its card covers.
        let rows: ClosedRange<Int>
        /// The time its card shows, which on exam days can differ from the rows'; nil when it is not confirmed.
        let minutes: Range<Int>?
    }

    struct Day {
        let items: [PersonalEventDay.Item]
        /// The minutes of each row on this day; nil when the row has no known time.
        let periods: [Range<Int>?]
        let lessons: [Lesson]

        func minutes(of row: Int) -> Range<Int>? { periods.indices.contains(row) ? periods[row] : nil }

        /// The place of the lessons that start and end at exactly this time, from the top of the first one's rows to
        /// the bottom of the last one's. What lies between them does not matter, but a parallel lesson that goes on
        /// beyond several lessons would be cut by the frame.
        func card(at time: Range<Int>, origins: [CGFloat], heights: [CGFloat]) -> (y: CGFloat, bottom: CGFloat)? {
            guard let first = lessons.filter({ $0.minutes?.lowerBound == time.lowerBound }).map(\.rows.lowerBound).min(),
                  let last = lessons.filter({ $0.minutes?.upperBound == time.upperBound }).map(\.rows.upperBound).max(),
                  lessons.contains(where: { $0.minutes == time }) || !lessons.contains(where: {
                      guard let lesson = $0.minutes else { return false }
                      return lesson.overlaps(time) && (lesson.lowerBound < time.lowerBound || lesson.upperBound > time.upperBound)
                  }),
                  first <= last, heights.indices.contains(first), heights.indices.contains(last) else { return nil }
            return (origins[first], origins[last] + heights[last])
        }
    }

    enum Style: Equatable {
        /// Drawn on top. Events that would cover each other share the width.
        case filled(lane: Int, lanes: Int)
        /// From exactly the start of a lesson to the end of the same or a later one: a frame, so that the lessons stay
        /// readable. Events with the same time are nested.
        case frame(index: Int, count: Int)
        /// While the layer is off: a thin line around the lessons that a frame takes, without its name. Nested like frames.
        case outline(index: Int)
    }

    struct Box: Equatable {
        let item: PersonalEventDay.Item
        let y: CGFloat
        let height: CGFloat
        let style: Style
        var bottom: CGFloat { y + height }
    }

    let rowOrigins: [CGFloat]
    let height: CGFloat
    /// The boxes of each day, in the order of the given days.
    let days: [[Box]]

    static let hourHeight: CGFloat = 28
    /// An event is as high as its time; only one of a few minutes grows to this, to be seen and touched.
    static let minimumHeight: CGFloat = 6
    /// The least of it that is left between two other events.
    private static let leastHeight: CGFloat = 3
    private static let fold: CGFloat = 6
    /// A break shorter than this keeps the ordinary space between two rows.
    private static let openedBreak = 30

    /// A stretch of time outside the lessons, shared by all days.
    private struct Opening {
        let points: [Point]
        let end: CGFloat

        func y(_ minute: Int) -> CGFloat { PersonalEventGrid.y(minute, on: points, startsEvent: true) }

        /// The part between two minutes of one day, whose lessons can end or start at other times than on other days.
        func points(from first: Int, to last: Int) -> [Point] {
            [Point(minute: first, y: y(first))] + points.filter { first < $0.minute && $0.minute < last } + [Point(minute: last, y: y(last))]
        }
    }

    private struct Point: Equatable {
        let minute: Int
        let y: CGFloat
    }

    /// - Parameters:
    ///   - rowHeights: empty for a week without lessons, where the whole day is one opening.
    ///   - style: whether an event from exactly a lesson's start to a lesson's end is a frame or a box like the others.
    init(days: [Day], rowHeights: [CGFloat], spacing: CGFloat, scale: CGFloat, style exactStyle: PersonalEventExactStyle = .frame) {
        let timed = days.map { $0.items.filter { $0.minutes != nil } }
        let rows = rowHeights.indices
        /// Each day's interval between two rows, or nil when the day has no such interval.
        func opening(_ intervals: [(after: Int, before: Int)?], at top: CGFloat, afterRow: Bool, beforeRow: Bool) -> Opening? {
            var inner = Set<Int>()
            for (items, interval) in zip(timed, intervals) {
                guard let interval else { continue }
                for minutes in items.compactMap(\.minutes) {
                    for minute in [minutes.lowerBound, minutes.upperBound] where interval.after < minute && minute < interval.before {
                        inner.insert(minute)
                    }
                    // An event that takes the whole break needs it open, too.
                    if !minutes.isEmpty, interval.after <= minutes.lowerBound, minutes.upperBound <= interval.before {
                        inner.formUnion([minutes.lowerBound, minutes.upperBound])
                    }
                }
            }
            guard let first = inner.min(), let last = inner.max() else { return nil }
            let lower = afterRow ? min(first, intervals.compactMap { $0?.after }.min() ?? first) : first
            let upper = beforeRow ? max(last, intervals.compactMap { $0?.before }.max() ?? last) : last
            let minutes = inner.union([lower, upper]).sorted()
            let all = timed.joined().compactMap(\.minutes)
            var points = [Point(minute: lower, y: top)]
            for (start, end) in zip(minutes, minutes.dropFirst()) {
                var length = CGFloat(end - start) / 60 * Self.hourHeight
                if !all.contains(where: { $0.lowerBound <= start && end <= $0.upperBound }) {
                    // The space beside a row is part of the fold.
                    let besideRow = (afterRow && start == lower) || (beforeRow && end == upper)
                    length = min(length, besideRow ? Self.fold - 2 : Self.fold)
                }
                points.append(Point(minute: end, y: points[points.count - 1].y + length * scale))
            }
            // An event of a few minutes is taller than its time. Only the space after the opening grows, not the time itself.
            var end = points[points.count - 1].y
            for (items, interval) in zip(timed, intervals) {
                guard let interval else { continue }
                for minutes in items.compactMap(\.minutes)
                where interval.after <= minutes.lowerBound && minutes.upperBound <= upper && (minutes.lowerBound < upper || !beforeRow) {
                    let bottom = Self.y(minutes.lowerBound, on: points, startsEvent: true) + Self.minimumHeight * scale
                    end = max(end, bottom + (beforeRow ? (Self.fold - 2) * scale : 0))
                }
            }
            return Opening(points: points, end: end)
        }

        var origins: [CGFloat] = []
        var y: CGFloat = 0
        var openings: [Int: Opening] = [:]  // By the row they follow; -1 before the first row.
        let endOfDay = PersonalEventDay.dayMinutes + 1
        let clocked = days.map { day in rows.filter { day.periods.indices.contains($0) && day.periods[$0] != nil } }
        func minutes(_ day: Int, _ row: Int) -> Range<Int>? {
            days[day].minutes(of: row)
        }
        let before = days.indices.map { day -> (after: Int, before: Int)? in
            (-1, clocked[day].first.flatMap { minutes(day, $0)?.lowerBound } ?? endOfDay)
        }
        if let opening = opening(before, at: 0, afterRow: false, beforeRow: !rowHeights.isEmpty) {
            openings[-1] = opening
            y = opening.end + (rowHeights.isEmpty ? 0 : spacing)
        }
        for row in rows {
            origins.append(y)
            y += rowHeights[row] + spacing
            let last = row == rows.last
            let intervals = days.indices.map { day -> (after: Int, before: Int)? in
                if last {
                    guard let end = clocked[day].last.flatMap({ minutes(day, $0)?.upperBound }) else { return nil }
                    return (end, endOfDay)
                }
                guard let end = minutes(day, row)?.upperBound, let start = minutes(day, row + 1)?.lowerBound,
                      start - end >= Self.openedBreak else { return nil }
                return (end, start)
            }
            if let opening = opening(intervals, at: y, afterRow: true, beforeRow: !last) {
                openings[row] = opening
                y = opening.end + spacing
            }
        }
        if !rowHeights.isEmpty { y -= spacing }

        self.days = days.indices.map { day in
            var points: [Point] = []
            if let opening = openings[-1], let interval = before[day] {
                let first = opening.points[0].minute, last = opening.points[opening.points.count - 1].minute
                points = rowHeights.isEmpty || first >= interval.before ? opening.points.filter { $0.minute < interval.before }
                    : opening.points(from: first, to: min(last, interval.before))
            }
            for row in clocked[day] {
                guard let time = minutes(day, row), time.lowerBound >= points.last?.minute ?? 0 else { continue }
                points.append(Point(minute: time.lowerBound, y: origins[row]))
                points.append(Point(minute: time.upperBound, y: origins[row] + rowHeights[row]))
                if row != rows.last, let opening = openings[row], let next = minutes(day, row + 1)?.lowerBound,
                   next - time.upperBound >= Self.openedBreak {
                    points += opening.points(from: time.upperBound, to: next)
                }
            }
            if let row = rows.last, let opening = openings[row], let end = points.last?.minute {
                points += opening.points(from: end, to: max(end, opening.points[opening.points.count - 1].minute))
            }
            guard !points.isEmpty else { return [] }
            let placed = timed[day].compactMap { item -> (item: PersonalEventDay.Item, minutes: Range<Int>, y: CGFloat, bottom: CGFloat)? in
                guard let minutes = item.minutes else { return nil }
                let top = Self.y(minutes.lowerBound, on: points, startsEvent: true)
                let end = minutes.isEmpty ? top : max(top, Self.y(minutes.upperBound, on: points, startsEvent: false))
                return (item, minutes, top, max(end, top + Self.minimumHeight * scale))
            }
            // What a short event grows by ends at the next event and goes on above its start instead, down to the
            // event before it, so that only events at the same time share the width.
            .map { box in
                let own = box.minutes.isEmpty ? box.y : Self.y(box.minutes.upperBound, on: points, startsEvent: false)
                guard own - box.y < Self.minimumHeight * scale else { return box }
                let others = timed[day].compactMap(\.minutes).filter { $0 != box.minutes }
                let next = others.filter { $0.lowerBound > box.minutes.lowerBound && $0.lowerBound >= box.minutes.upperBound }
                    .map { Self.y($0.lowerBound, on: points, startsEvent: true) }.min() ?? .infinity
                guard next < box.bottom else { return box }
                let bottom = max(own, next)
                let previous = others.filter { $0.lowerBound < box.minutes.lowerBound && $0.upperBound <= box.minutes.lowerBound }.map {
                    max(Self.y($0.upperBound, on: points, startsEvent: false),
                        min(box.y, Self.y($0.lowerBound, on: points, startsEvent: true) + Self.minimumHeight * scale))
                }.max() ?? 0
                let top = min(box.y, max(previous, bottom - Self.minimumHeight * scale))
                return (item: box.item, minutes: box.minutes, y: top, bottom: max(bottom, top + Self.leastHeight * scale))
            }
            func card(_ time: Range<Int>) -> (y: CGFloat, bottom: CGFloat)? { days[day].card(at: time, origins: origins, heights: rowHeights) }
            var styles = [Style?](repeating: nil, count: placed.count)
            // Events from exactly the start of a lesson to the end of the same or a later one, with nothing else beside
            // them. One that starts or ends at another time is an ordinary box (user decision, 2026-12-24).
            for (_, group) in Dictionary(grouping: placed.indices, by: { placed[$0].minutes }) where exactStyle == .frame {
                let time = placed[group[0]].minutes
                guard card(time) != nil,
                      !placed.contains(where: { $0.minutes != time && $0.minutes.overlaps(time) }) else { continue }
                for (index, member) in group.sorted().enumerated() { styles[member] = .frame(index: index, count: group.count) }
            }
            // The others share the width while their boxes touch the same height.
            let filled = placed.indices.filter { styles[$0] == nil }
                .sorted { (placed[$0].y, placed[$0].bottom, $0) < (placed[$1].y, placed[$1].bottom, $1) }
            var group: [(index: Int, lane: Int)] = [], ends: [CGFloat] = []
            func close() {
                for member in group { styles[member.index] = .filled(lane: member.lane, lanes: ends.count) }
                group = []; ends = []
            }
            for index in filled {
                let box = placed[index]
                if let bottom = ends.max(), box.y >= bottom - 0.1 { close() }
                let lane = ends.firstIndex { $0 <= box.y + 0.1 } ?? ends.count
                if lane == ends.count { ends.append(box.bottom) } else { ends[lane] = box.bottom }
                group.append((index, lane))
            }
            close()
            return zip(placed, styles).map { box, style in
                if let style, case .frame = style, let card = card(box.minutes) {
                    return Box(item: box.item, y: card.y, height: card.bottom - card.y, style: style)
                }
                return Box(item: box.item, y: box.y, height: box.bottom - box.y, style: style ?? .filled(lane: 0, lanes: 1))
            }
        }
        rowOrigins = origins
        height = max(y, self.days.joined().map(\.bottom).max() ?? 0)
    }

    /// What stays while the layer is off (user decision, 2026-12-23): a thin outline where the layer shows frames. The
    /// rows keep their places. Every event has its own.
    static func outlines(days: [Day], rowHeights: [CGFloat], spacing: CGFloat, scale: CGFloat,
                         style exactStyle: PersonalEventExactStyle = .frame) -> [[Box]] {
        let origins = rowHeights.reduce(into: [CGFloat(0)]) { $0.append($0[$0.count - 1] + $1 + spacing) }
        let shown = PersonalEventGrid(days: days, rowHeights: rowHeights, spacing: spacing, scale: scale, style: exactStyle).days
        return zip(days, shown).map { day, boxes in
            boxes.compactMap { box in
                guard case .frame(let index, _) = box.style, let event = box.item.minutes,
                      let card = day.card(at: event, origins: origins, heights: rowHeights) else { return nil }
                return Box(item: box.item, y: card.y, height: card.bottom - card.y, style: .outline(index: index))
            }
        }
    }

    /// Two rows can meet at one minute: an event starts at the lower row and ends at the upper one.
    private static func y(_ minute: Int, on points: [Point], startsEvent: Bool) -> CGFloat {
        let exact = points.filter { $0.minute == minute }.map(\.y)
        if let value = startsEvent ? exact.max() : exact.min() { return value }
        guard let next = points.firstIndex(where: { $0.minute > minute }) else { return points.last?.y ?? 0 }
        guard next > 0 else { return points[0].y }
        let from = points[next - 1], to = points[next]
        return from.y + (to.y - from.y) * CGFloat(minute - from.minute) / CGFloat(to.minute - from.minute)
    }
}

/// How an event from exactly a lesson's start to a lesson's end is drawn, in the app's timetable and in the week
/// widget (user decision, 2026-12-24).
enum PersonalEventExactStyle: String, Codable, CaseIterable, Sendable {
    /// A frame with the event's name, so that the lesson stays readable.
    case frame
    /// A box over the lesson, like every other event.
    case filled
}

/// What the today's-timetable widget keeps when a day has more rows than fit (user decision, 2026-12-24).
enum PersonalEventWidgetPriority: String, Codable, CaseIterable, Sendable {
    /// Lessons and events that have ended make room first.
    case upcoming
    /// Events take only the rows that the lessons leave.
    case lessons
    /// The day from its start, as in the list without events.
    case earliest
}

/// The user's choices for personal events. Everything starts off (2026-12-22 user decision: after
/// linking, chosen calendars appear in the timetable only; Home needs its own switch).
enum PersonalEventSettings {
    static let enabledKey = "personalEventsEnabled"
    static let calendarsKey = "personalEventsCalendars"
    /// Whether a calendar registered in the app is shown (#265); the registrations themselves are in a protected file.
    static let showsRegisteredKey = "personalEventsRegistered"
    /// Something of a removed calendar is still on the device.
    static let cleanupKey = "personalEventsCleanup"
    static let showsInTimetableKey = "personalEventsInTimetable"
    static let showsOnHomeKey = "personalEventsOnHome"
    static let showsInWidgetsKey = "personalEventsInWidgets"
    static let exactStyleKey = "personalEventsExactStyle"
    static let widgetPriorityKey = "personalEventsWidgetPriority"

    /// Whether the widgets' snapshot needs the events; nothing reads a calendar for it otherwise.
    static func usesWidgets(_ defaults: UserDefaults) -> Bool {
        guard defaults.bool(forKey: showsInWidgetsKey) else { return false }
        return defaults.bool(forKey: showsRegisteredKey)
            || (defaults.bool(forKey: enabledKey) && !calendars(defaults.string(forKey: calendarsKey) ?? "").isEmpty)
    }

    static func calendars(_ value: String) -> Set<String> {
        guard let data = value.data(using: .utf8), let ids = try? JSONDecoder().decode([String].self, from: data) else { return [] }
        return Set(ids)
    }

    static func encode(_ calendars: Set<String>) -> String {
        guard let data = try? JSONEncoder().encode(calendars.sorted()) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }
}
