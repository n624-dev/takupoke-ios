import EventKit
import Foundation

struct PersonalCalendar: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    /// The account that holds the calendar, such as iCloud.
    let account: String
}

enum PersonalEventsAccess: Sendable { case notDetermined, allowed, denied }

/// Reads the user's calendars. UI tests replace it with fictional calendars.
protocol PersonalEventSource: Sendable {
    func access() async -> PersonalEventsAccess
    func requestAccess() async -> PersonalEventsAccess
    func calendars() async -> [PersonalCalendar]
    func events(in calendars: Set<String>, from start: Date, to end: Date) async -> [PersonalEvent]
}

/// #254: read-only access to the calendars. Nothing is written to them, saved or sent.
actor EventKitPersonalEventSource: PersonalEventSource {
    private var store = EKEventStore()

    func access() -> PersonalEventsAccess {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: return .allowed
        case .notDetermined: return .notDetermined
        default: return .denied  // Write-only access cannot read events.
        }
    }

    func requestAccess() async -> PersonalEventsAccess {
        _ = try? await store.requestFullAccessToEvents()
        // A store made before the permission keeps returning no calendars.
        store = EKEventStore()
        return access()
    }

    func calendars() -> [PersonalCalendar] {
        guard access() == .allowed else { return [] }
        return store.calendars(for: .event).map { calendar in
            PersonalCalendar(id: calendar.calendarIdentifier, title: calendar.title, account: calendar.source?.title ?? "")
        }
        .sorted { ($0.account, $0.title, $0.id) < ($1.account, $1.title, $1.id) }
    }

    func events(in calendars: Set<String>, from start: Date, to end: Date) -> [PersonalEvent] {
        guard access() == .allowed else { return [] }
        let chosen = store.calendars(for: .event).filter { calendars.contains($0.calendarIdentifier) }
        // An empty list would mean every calendar to EventKit.
        guard !chosen.isEmpty else { return [] }
        return store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: chosen)).compactMap(Self.event)
    }

    private static func event(_ value: EKEvent) -> PersonalEvent? {
        guard let start = value.startDate, let end = value.endDate, start <= end else { return nil }
        let span: PersonalEvent.Span
        if value.isAllDay {
            // All-day events have no time zone: EventKit gives their dates in the device's zone.
            func day(_ date: Date) -> SchoolDate? {
                let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
                return SchoolDate(year: parts.year ?? 0, month: parts.month ?? 0, day: parts.day ?? 0)
            }
            // The end is the last moment of the last day, or midnight after it.
            guard let first = day(start), let last = day(max(start, end.addingTimeInterval(-1))) else { return nil }
            span = .allDay(first: first, last: last)
        } else {
            span = .timed(start: start, end: end)
        }
        let title = (value.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let location = (value.location ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        // Repeated events share an identifier; the start tells them apart.
        return PersonalEvent(id: "\(value.calendarItemIdentifier)|\(start.timeIntervalSinceReferenceDate)",
                             title: title.isEmpty ? String(localized: "（タイトルなし）", comment: "Shown for a calendar event without a title.") : title,
                             calendarTitle: value.calendar?.title ?? "", location: location.isEmpty ? nil : location, span: span)
    }
}

/// The calendar link's settings and the events of the weeks on screen, kept in memory only.
@MainActor
final class PersonalEventsModel: ObservableObject {
    /// UI tests set this before the first use of `shared`.
    static var makeSource: () -> any PersonalEventSource = { EventKitPersonalEventSource() }
    static let shared = PersonalEventsModel(source: makeSource())

    @Published private(set) var access = PersonalEventsAccess.notDetermined
    @Published private(set) var calendars: [PersonalCalendar] = []
    @Published private(set) var weeks: [SchoolDate: [PersonalEvent]] = [:]
    @Published private(set) var requesting = false
    @Published private(set) var enabled: Bool
    @Published private(set) var chosen: Set<String>
    @Published var showsInTimetable: Bool { didSet { defaults.set(showsInTimetable, forKey: PersonalEventSettings.showsInTimetableKey) } }
    @Published var showsOnHome: Bool { didSet { defaults.set(showsOnHome, forKey: PersonalEventSettings.showsOnHomeKey) } }

    private static let keptWeeks = 12
    private let source: any PersonalEventSource
    private let defaults: UserDefaults
    /// The requested weeks, the most recent last.
    private var wanted: [SchoolDate] = []
    private var generation = 0
    private var observer: NSObjectProtocol?

    init(source: any PersonalEventSource, defaults: UserDefaults = .standard) {
        self.source = source
        self.defaults = defaults
        enabled = defaults.bool(forKey: PersonalEventSettings.enabledKey)
        chosen = PersonalEventSettings.calendars(defaults.string(forKey: PersonalEventSettings.calendarsKey) ?? "")
        showsInTimetable = defaults.object(forKey: PersonalEventSettings.showsInTimetableKey) as? Bool ?? true
        showsOnHome = defaults.bool(forKey: PersonalEventSettings.showsOnHomeKey)
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    deinit { if let observer { NotificationCenter.default.removeObserver(observer) } }

    var active: Bool { enabled && access == .allowed && !chosen.isEmpty }

    func events(around day: SchoolDate) -> [PersonalEvent] { active ? weeks[day.monday] ?? [] : [] }

    /// Asks for the permission the first time the link is turned on; without it the link stays off.
    func setEnabled(_ value: Bool) {
        guard value else {
            requesting = false
            save(enabled: false)
            refresh()
            return
        }
        guard !requesting else { return }
        requesting = true
        Task {
            var result = await source.access()
            if result == .notDetermined { result = await source.requestAccess() }
            guard requesting else { return }  // Turned off meanwhile.
            requesting = false
            access = result
            save(enabled: result == .allowed)
            refresh()
        }
    }

    func choose(_ calendar: PersonalCalendar, _ included: Bool) {
        if included { chosen.insert(calendar.id) } else { chosen.remove(calendar.id) }
        defaults.set(PersonalEventSettings.encode(chosen), forKey: PersonalEventSettings.calendarsKey)
        refresh()
    }

    /// Loads the week of `day` and the weeks beside it, which the timetable prepares for paging.
    func show(_ day: SchoolDate) {
        let added = [-7, 7, 0].compactMap { day.monday.addingDays($0) }
        let missing = added.contains { !wanted.contains($0) }
        wanted.removeAll(where: added.contains)
        wanted += added
        if wanted.count > Self.keptWeeks { wanted.removeFirst(wanted.count - Self.keptWeeks) }
        if missing { refresh() }
    }

    func refresh() {
        generation += 1
        let token = generation
        guard enabled else {
            weeks = [:]; calendars = []
            Task {
                let current = await source.access()
                if token == generation { access = current }
            }
            return
        }
        let requested = wanted, ids = chosen
        Task {
            let current = await source.access()
            let available = current == .allowed ? await source.calendars() : []
            var loaded: [SchoolDate: [PersonalEvent]] = [:]
            if current == .allowed, !ids.isEmpty {
                for week in requested {
                    guard let start = week.dateInJapan(), let end = week.addingDays(7)?.dateInJapan() else { continue }
                    // All-day events use the device's zone; a day on each side covers every offset.
                    loaded[week] = await source.events(in: ids, from: start.addingTimeInterval(-86_400), to: end.addingTimeInterval(86_400))
                }
            }
            guard token == generation else { return }
            access = current
            calendars = available
            weeks = loaded
        }
    }

    private func save(enabled value: Bool) {
        enabled = value
        defaults.set(value, forKey: PersonalEventSettings.enabledKey)
    }
}
