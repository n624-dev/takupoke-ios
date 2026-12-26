import Foundation

/// #254: fictional calendars in place of EventKit, so no UI test reads a calendar or shows its prompt.
/// Every day has one all-day event, one over the first lessons, and more in a second calendar, which also has one
/// over exactly all lessons of the day named below. A third one has an
/// all-day event and one longer than the morning lessons. On one day it has the exact time of the first lesson
/// instead, together with two more: on Mondays, or on Thursdays when today, which has its own clock, is a Monday.
actor FixturePersonalEventSource: PersonalEventSource {
    private static let first = PersonalCalendar(id: "fixture-calendar-a", title: "架空カレンダーA", account: "架空アカウントA", accountID: "a",
                                                color: PersonalEventColor(red: 0.6, green: 0.3, blue: 0.8))
    private static let second = PersonalCalendar(id: "fixture-calendar-b", title: "架空カレンダーB", account: "架空アカウントB", accountID: "b",
                                                 color: PersonalEventColor(red: 0.2, green: 0.65, blue: 0.3))
    private static let third = PersonalCalendar(id: "fixture-calendar-c", title: "架空カレンダーC", account: "架空アカウントB", accountID: "b",
                                                color: PersonalEventColor(red: 0.85, green: 0.2, blue: 0.2))
    private var current: PersonalEventsAccess = .notDetermined

    private var refuses: Bool { ProcessInfo.processInfo.arguments.contains("--personal-events-denied") }

    func access() -> PersonalEventsAccess { current }

    func requestAccess() -> PersonalEventsAccess {
        print("FIXTURE_PERSONAL_EVENTS access-requested")
        current = refuses ? .denied : .allowed
        return current
    }

    func calendars() -> [PersonalCalendar] { current == .allowed ? [Self.first, Self.second, Self.third] : [] }

    func events(in calendars: Set<String>, from start: Date, to end: Date) -> [PersonalEvent] {
        guard current == .allowed else { return [] }
        var result: [PersonalEvent] = []
        let exactWeekday = SchoolDate.today().schoolWeekday == 1 ? 4 : 1
        var day = TimetableDaySchedule.schoolDay(at: start)
        while let midnight = day.dateInJapan(), midnight < end, let next = day.addingDays(1) {
            func timed(_ title: String, _ from: Int, _ to: Int, _ calendar: PersonalCalendar, location: String? = nil) -> PersonalEvent {
                PersonalEvent(id: "\(title)|\(day.iso8601)", title: title, calendarTitle: calendar.title, location: location,
                              span: .timed(start: midnight.addingTimeInterval(Double(from) * 60), end: midnight.addingTimeInterval(Double(to) * 60)), color: calendar.color)
            }
            if calendars.contains(Self.first.id) {
                result.append(PersonalEvent(id: "架空終日|\(day.iso8601)", title: "架空終日", calendarTitle: Self.first.title,
                                            location: nil, span: .allDay(first: day, last: day), color: Self.first.color))
                result.append(timed("架空面談", 9 * 60, 10 * 60, Self.first, location: "架空会議室"))
            }
            if calendars.contains(Self.second.id) {
                // Half an hour just after the lessons, five minutes, and an evening event: at no time together.
                result.append(timed("架空通院", 16 * 60, 16 * 60 + 30, Self.second))
                result.append(timed("架空連絡", 18 * 60, 18 * 60 + 5, Self.second))
                result.append(timed("架空夜の予定", 20 * 60, 21 * 60 + 30, Self.second))
                // From the start of the first lesson to the end of the last one.
                if day.schoolWeekday == exactWeekday { result.append(timed("架空実習", 8 * 60 + 50, 16 * 60, Self.second)) }
            }
            if calendars.contains(Self.third.id) {
                result.append(PersonalEvent(id: "架空旅行|\(day.iso8601)", title: "架空旅行", calendarTitle: Self.third.title,
                                            location: nil, span: .allDay(first: day, last: day), color: Self.third.color))
                if day.schoolWeekday == exactWeekday {
                    result.append(timed("架空講習", 8 * 60 + 50, 10 * 60 + 20, Self.third))
                    result.append(timed("架空説明会", 8 * 60 + 50, 10 * 60 + 20, Self.first))
                    result.append(timed("架空見学", 8 * 60 + 50, 10 * 60 + 20, Self.second))
                } else {
                    result.append(timed("架空講習", 8 * 60, 12 * 60 + 30, Self.third))
                }
            }
            day = next
        }
        return result
    }
}

/// #265: a fictional calendar service, with its addresses in memory, so no UI test connects or uses the Keychain.
struct FixtureCalendarFeed: CalendarFeed {
    static func makeLibrary() -> RegisteredCalendarLibrary {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("fixture-personal-calendars-\(UUID().uuidString)", isDirectory: true)
        return RegisteredCalendarLibrary(store: RegisteredCalendarStore(root: root), secrets: FixtureCalendarSecrets(), feed: FixtureCalendarFeed())
    }

    /// Every day has an all-day event and one over the first lessons.
    func download(_ address: URL, saved: SavedCalendar?) async throws -> SavedCalendar {
        print("FIXTURE_PERSONAL_EVENTS calendar-downloaded")
        guard address.lastPathComponent == "fictional.ics" else { throw CalendarSourceFailure.connection }
        let lines = [
            "BEGIN:VCALENDAR", "VERSION:2.0", "X-WR-CALNAME:架空部活動",
            "BEGIN:VEVENT", "UID:a", "SUMMARY:架空部会", "LOCATION:架空部室", "DTSTART;TZID=Asia/Tokyo:20260101T090000", "DTEND;TZID=Asia/Tokyo:20260101T100000", "RRULE:FREQ=DAILY", "END:VEVENT",
            "BEGIN:VEVENT", "UID:b", "SUMMARY:架空合宿", "DTSTART;VALUE=DATE:20260101", "DTEND;VALUE=DATE:20260102", "RRULE:FREQ=DAILY", "END:VEVENT",
            "END:VCALENDAR", ""
        ]
        return SavedCalendar(fetchedAt: Date(), content: Data(lines.joined(separator: "\r\n").utf8), etag: nil, lastModified: nil)
    }

    func read(bookmark: Data) async throws -> (content: Data, renewed: Data?) { throw CalendarSourceFailure.fileMissing }
    func isSameFile(_ first: Data, _ second: Data) -> Bool { false }
}

private final class FixtureCalendarSecrets: CalendarSecrets, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [UUID: String] = [:]

    func address(for id: UUID) throws -> String? { lock.withLock { values[id] } }
    func save(_ address: String, for id: UUID) throws { lock.withLock { values[id] = address } }
    func keepOnly(_ ids: Set<UUID>) throws { lock.withLock { values = values.filter { ids.contains($0.key) } } }
}
