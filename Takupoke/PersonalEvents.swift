import Foundation

/// #254: an event read from the user's calendars. It is shown over the timetable and never saved,
/// sent, or used to judge lessons, cancellations or changes.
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
}

/// Where the events of one day appear: on the lessons they overlap, or in the strip below the date.
struct PersonalEventDay: Equatable {
    struct Item: Hashable {
        let event: PersonalEvent
        /// Minutes from midnight in Japan on this day; nil when the event covers the whole day.
        let minutes: Range<Int>?
    }

    static let dayMinutes = 24 * 60

    /// Items for each lesson, in the order of the given lessons.
    let onLessons: [[Item]]
    /// All-day events first, then events outside every lesson by their start.
    let strip: [Item]

    /// `lessons` holds the minutes each card is actually in session, without its breaks, so an event
    /// in the lunch break belongs to the strip rather than to the lessons around it.
    init(events: [PersonalEvent], on day: SchoolDate, lessons: [[Range<Int>]]) {
        let items = Self.items(events, on: day)
        onLessons = lessons.map { ranges in
            items.filter { item in item.minutes.map { minutes in ranges.contains { Self.overlaps(minutes, $0) } } ?? false }
        }
        let placed = Set(onLessons.joined())
        strip = items.filter { !placed.contains($0) }
    }

    /// The part of each event on `day`: all-day events first, then by start, end and title.
    static func items(_ events: [PersonalEvent], on day: SchoolDate) -> [Item] {
        events.compactMap { event -> Item? in
            switch event.span {
            case .allDay(let first, let last):
                return first <= day && day <= last ? Item(event: event, minutes: nil) : nil
            case .timed(let start, let end):
                guard let midnight = day.dateInJapan(), start <= end else { return nil }
                let lower = Int((start.timeIntervalSince(midnight) / 60).rounded(.down))
                // Seconds of a started minute still belong to the event.
                let upper = Int((end.timeIntervalSince(midnight) / 60).rounded(.up))
                // An event without a length belongs to the minute it starts in.
                guard lower == upper ? (0..<dayMinutes).contains(lower) : lower < dayMinutes && upper > 0 else { return nil }
                let minutes = max(0, lower)..<min(dayMinutes, upper)
                return Item(event: event, minutes: minutes == 0..<dayMinutes ? nil : minutes)
            }
        }
        .sorted { lhs, rhs in
            let left = lhs.minutes.map { ($0.lowerBound, $0.upperBound) } ?? (-1, -1)
            let right = rhs.minutes.map { ($0.lowerBound, $0.upperBound) } ?? (-1, -1)
            return (left.0, left.1, lhs.event.title, lhs.event.id) < (right.0, right.1, rhs.event.title, rhs.event.id)
        }
    }

    private static func overlaps(_ event: Range<Int>, _ lesson: Range<Int>) -> Bool {
        event.isEmpty ? lesson.contains(event.lowerBound) : event.overlaps(lesson)
    }
}

/// The user's choices for the calendar link. Everything starts off (2026-12-22 user decision: after
/// linking, chosen calendars appear in the timetable only; Home needs its own switch).
enum PersonalEventSettings {
    static let enabledKey = "personalEventsEnabled"
    static let calendarsKey = "personalEventsCalendars"
    static let showsInTimetableKey = "personalEventsInTimetable"
    static let showsOnHomeKey = "personalEventsOnHome"

    static func calendars(_ value: String) -> Set<String> {
        guard let data = value.data(using: .utf8), let ids = try? JSONDecoder().decode([String].self, from: data) else { return [] }
        return Set(ids)
    }

    static func encode(_ calendars: Set<String>) -> String {
        guard let data = try? JSONEncoder().encode(calendars.sorted()) else { return "[]" }
        return String(decoding: data, as: UTF8.self)
    }
}
