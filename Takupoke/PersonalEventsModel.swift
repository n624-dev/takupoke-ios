import Combine
import EventKit
import Foundation
import UIKit

struct PersonalCalendar: Identifiable, Hashable, Sendable {
    let id: String
    let title: String
    /// The account that holds the calendar, such as iCloud.
    let account: String
    /// Two accounts can have the same name.
    let accountID: String
    var color: PersonalEventColor? = nil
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
            PersonalCalendar(id: calendar.calendarIdentifier, title: calendar.title, account: calendar.source?.title ?? "",
                             accountID: calendar.source?.sourceIdentifier ?? "", color: Self.color(calendar))
        }
        .sorted { ($0.account, $0.accountID, $0.title, $0.id) < ($1.account, $1.accountID, $1.title, $1.id) }
    }

    private static func color(_ calendar: EKCalendar?) -> PersonalEventColor? {
        guard let source = calendar?.cgColor else { return nil }
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0
        guard UIColor(cgColor: source).getRed(&red, green: &green, blue: &blue, alpha: nil) else { return nil }
        return PersonalEventColor(red: red, green: green, blue: blue)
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
                             calendarTitle: value.calendar?.title ?? "", location: location.isEmpty ? nil : location, span: span,
                             color: color(value.calendar))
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
    /// The events of each day of the loaded weeks.
    @Published private(set) var days: [SchoolDate: [PersonalEventDay.Item]] = [:]
    @Published private(set) var requesting = false
    @Published private(set) var enabled: Bool
    @Published private(set) var chosen: Set<String>
    @Published var showsInTimetable: Bool { didSet { defaults.set(showsInTimetable, forKey: PersonalEventSettings.showsInTimetableKey) } }
    @Published var showsOnHome: Bool { didSet { defaults.set(showsOnHome, forKey: PersonalEventSettings.showsOnHomeKey) } }

    private let source: any PersonalEventSource
    private let defaults: UserDefaults
    /// The weeks each screen shows (several windows can show different weeks), with the weeks beside them.
    private var shown: [UUID: Set<SchoolDate>] = [:]
    private var loadedWeeks: Set<SchoolDate> = []
    /// The calendars behind `days`.
    private var readCalendars: Set<String> = []
    private var loading: Task<Void, Never>?
    /// Set until a refresh has read the calendars, also when paging replaces that refresh.
    private var calendarsOutdated = true
    /// The current attempt to turn the link on; an older request must not finish a newer one.
    private var attempt: UUID?
    private var observers: [NSObjectProtocol] = []

    init(source: any PersonalEventSource, defaults: UserDefaults = .standard) {
        self.source = source
        self.defaults = defaults
        enabled = defaults.bool(forKey: PersonalEventSettings.enabledKey)
        chosen = PersonalEventSettings.calendars(defaults.string(forKey: PersonalEventSettings.calendarsKey) ?? "")
        showsInTimetable = defaults.object(forKey: PersonalEventSettings.showsInTimetableKey) as? Bool ?? true
        showsOnHome = defaults.bool(forKey: PersonalEventSettings.showsOnHomeKey)
        // The calendars change in other apps, and the permission in the Settings app.
        observers = [Notification.Name.EKEventStoreChanged, UIApplication.didBecomeActiveNotification].map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.refresh() }
            }
        }
    }

    deinit { observers.forEach(NotificationCenter.default.removeObserver) }

    var active: Bool { enabled && access == .allowed && !chosen.isEmpty }

    func items(on day: SchoolDate) -> [PersonalEventDay.Item] { active ? days[day] ?? [] : [] }

    /// What the timetable shows of one week. A prepared week page is built again only when this changes.
    func timetableRevision(of week: SchoolDate) -> [String] {
        guard active else { return [] }
        let items = (0..<7).compactMap { week.addingDays($0) }.flatMap { day in days[day]?.map { (day, $0) } ?? [] }
        guard !items.isEmpty else { return [] }
        return [String(showsInTimetable)] + items.flatMap { day, item in
            [day.iso8601, item.event.id, item.event.title, item.minutes.map { "\($0)" } ?? "", item.event.color.map { "\($0)" } ?? ""]
        }
    }

    /// Asks for the permission the first time the link is turned on; without it the link stays off.
    func setEnabled(_ value: Bool) {
        attempt = nil
        requesting = false
        guard value else {
            save(enabled: false)
            refresh()
            return
        }
        let current = UUID()
        attempt = current
        requesting = true
        Task {
            var result = await source.access()
            guard attempt == current else { return }
            if result == .notDetermined {
                result = await source.requestAccess()
                guard attempt == current else { return }
            }
            attempt = nil
            requesting = false
            access = result
            save(enabled: result == .allowed)
            refresh()
        }
    }

    func choose(_ calendar: PersonalCalendar, _ included: Bool) {
        if included { chosen.insert(calendar.id) } else {
            chosen.remove(calendar.id)
            clearEvents()  // Its events must not stay on screen while the others load again.
        }
        defaults.set(PersonalEventSettings.encode(chosen), forKey: PersonalEventSettings.calendarsKey)
        refresh()
    }

    /// A screen shows the week of `day`; the timetable also prepares the weeks beside it for paging.
    func show(_ day: SchoolDate, on screen: UUID) {
        shown[screen] = Set([-7, 0, 7].compactMap { day.monday.addingDays($0) })
        load(again: false)
    }

    func hide(_ screen: UUID) { shown[screen] = nil }

    /// Reads the permission, the calendars and every shown week again.
    func refresh() { load(again: true) }

    private func load(again: Bool) {
        let needed = shown.values.reduce(into: Set<SchoolDate>()) { $0.formUnion($1) }
        if !again && needed.isSubset(of: loadedWeeks) { return }
        loading?.cancel()
        guard enabled else {
            // Every publication redraws the timetable, also while paging with the link off.
            if !calendars.isEmpty { calendars = [] }
            clearEvents()
            loading = Task {
                let current = await source.access()
                if !Task.isCancelled && access != current { access = current }
            }
            return
        }
        if again { loadedWeeks = []; calendarsOutdated = true }
        var ids = chosen
        loading = Task {
            var current = await source.access()
            guard !Task.isCancelled else { return }
            if access != current { access = current }
            guard current == .allowed else {
                if !calendars.isEmpty { calendars = [] }
                clearEvents()
                return
            }
            if calendarsOutdated {
                let available = await source.calendars()
                guard !Task.isCancelled else { return }
                calendarsOutdated = false
                if calendars != available { calendars = available }
            }
            // A calendar deleted in another app takes its events with it at once.
            let existing = ids.intersection(calendars.map(\.id))
            if existing != ids && existing != readCalendars { clearEvents() }
            ids = existing
            var result = days.filter { loadedWeeks.contains($0.key.monday) && needed.contains($0.key.monday) }
            var weeks = loadedWeeks.intersection(needed)
            for week in needed.subtracting(weeks).sorted() where !ids.isEmpty {
                guard let start = week.dateInJapan(), let end = week.addingDays(7)?.dateInJapan() else { continue }
                // All-day events use the device's zone; a day on each side covers every offset.
                let events = await source.events(in: ids, from: start.addingTimeInterval(-86_400), to: end.addingTimeInterval(86_400))
                guard !Task.isCancelled else { return }
                for day in (0..<7).compactMap({ week.addingDays($0) }) { result[day] = PersonalEventDay.items(events, on: day) }
                weeks.insert(week)
            }
            // The permission can be removed while the weeks load.
            current = await source.access()
            guard !Task.isCancelled else { return }
            guard current == .allowed else {
                if access != current { access = current }
                if !calendars.isEmpty { calendars = [] }
                clearEvents()
                return
            }
            loadedWeeks = weeks
            readCalendars = ids
            if days != result { days = result }
        }
    }

    private func clearEvents() {
        loadedWeeks = []
        if !days.isEmpty { days = [:] }
    }

    private func save(enabled value: Bool) {
        enabled = value
        defaults.set(value, forKey: PersonalEventSettings.enabledKey)
    }
}
