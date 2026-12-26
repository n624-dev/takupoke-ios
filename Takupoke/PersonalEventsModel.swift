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

/// #254: read-only access to the calendars. Nothing is written to them or sent.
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
                             color: color(value.calendar), name: title.isEmpty ? "" : nil)
    }
}

/// What the widgets' snapshot takes from the calendars (#264).
struct WidgetPersonalEvents: Equatable, Sendable {
    let days: [SchoolDate: [PersonalEventDay.Item]]
    let style: PersonalEventExactStyle
    let priority: PersonalEventWidgetPriority
}

/// The settings of personal events and the events of the weeks on screen, kept in memory. They come from the device's
/// calendars and from those registered in the app (#265). The widgets' snapshot holds some of them in a file, while
/// they are shown there.
@MainActor
final class PersonalEventsModel: ObservableObject {
    /// UI tests set this before the first use of `shared`.
    static var makeSource: () -> any PersonalEventSource = { EventKitPersonalEventSource() }
    static let shared = PersonalEventsModel(source: makeSource(), registered: RegisteredCalendarsModel(library: RegisteredCalendarsModel.makeLibrary()))

    @Published private(set) var access = PersonalEventsAccess.notDetermined
    @Published private(set) var calendars: [PersonalCalendar] = []
    /// The events of each day of the loaded weeks.
    @Published private(set) var days: [SchoolDate: [PersonalEventDay.Item]] = [:]
    @Published private(set) var requesting = false
    @Published private(set) var enabled: Bool
    @Published private(set) var chosen: Set<String>
    /// Whether a calendar registered in the app is shown, known before its file has been read.
    @Published private(set) var showsRegistered: Bool
    /// False when the registered calendars hold more events in the shown weeks than the app lists.
    @Published private(set) var registeredComplete = true
    @Published var showsInTimetable: Bool { didSet { defaults.set(showsInTimetable, forKey: PersonalEventSettings.showsInTimetableKey) } }
    @Published var showsOnHome: Bool { didSet { defaults.set(showsOnHome, forKey: PersonalEventSettings.showsOnHomeKey) } }
    @Published var showsInWidgets: Bool {
        didSet {
            defaults.set(showsInWidgets, forKey: PersonalEventSettings.showsInWidgetsKey)
            if showsInWidgets { updateWidgets() } else { removeWidgetEvents() }
        }
    }
    /// One choice for the app's timetable and the week widget.
    @Published var exactStyle: PersonalEventExactStyle {
        didSet { defaults.set(exactStyle.rawValue, forKey: PersonalEventSettings.exactStyleKey); updateWidgets() }
    }
    @Published var widgetPriority: PersonalEventWidgetPriority {
        didSet { defaults.set(widgetPriority.rawValue, forKey: PersonalEventSettings.widgetPriorityKey); updateWidgets() }
    }

    let registered: RegisteredCalendarsModel
    private let source: any PersonalEventSource
    private let defaults: UserDefaults
    /// The weeks each screen shows (several windows can show different weeks), with the weeks beside them.
    private var shown: [UUID: Set<SchoolDate>] = [:]
    private var loadedWeeks: Set<SchoolDate> = []
    /// The weeks in `days`, which stay there while a refresh reads them again.
    private var heldWeeks: Set<SchoolDate> = []
    /// The weeks of the widgets' snapshot.
    private var widgetWeeks: Set<SchoolDate> = []
    /// Snapshots that wait for `loading` and then read the result themselves.
    private var waitingSnapshots = 0
    /// Whether the snapshot has been cleared since it last took events.
    private var widgetEventsRemoved = false
    /// False until the permission has been read once.
    private var accessKnown = false
    /// The calendars behind `days`.
    private var readCalendars: Set<String> = []
    private var loading: Task<Void, Never>?
    /// The weeks which remain after `loading`.
    private var loadingWeeks: Set<SchoolDate> = []
    /// Set until a refresh has read the calendars, also when paging replaces that refresh.
    private var calendarsOutdated = true
    /// The current attempt to turn the link on; an older request must not finish a newer one.
    private var attempt: UUID?
    private var observers: [NSObjectProtocol] = []

    init(source: any PersonalEventSource, registered: RegisteredCalendarsModel, defaults: UserDefaults = .standard) {
        self.source = source
        self.registered = registered
        self.defaults = defaults
        enabled = defaults.bool(forKey: PersonalEventSettings.enabledKey)
        chosen = PersonalEventSettings.calendars(defaults.string(forKey: PersonalEventSettings.calendarsKey) ?? "")
        showsRegistered = defaults.bool(forKey: PersonalEventSettings.showsRegisteredKey)
        showsInTimetable = defaults.object(forKey: PersonalEventSettings.showsInTimetableKey) as? Bool ?? true
        showsOnHome = defaults.bool(forKey: PersonalEventSettings.showsOnHomeKey)
        showsInWidgets = defaults.bool(forKey: PersonalEventSettings.showsInWidgetsKey)
        exactStyle = defaults.string(forKey: PersonalEventSettings.exactStyleKey).flatMap(PersonalEventExactStyle.init) ?? .frame
        widgetPriority = defaults.string(forKey: PersonalEventSettings.widgetPriorityKey).flatMap(PersonalEventWidgetPriority.init) ?? .upcoming
        // The calendars change in other apps, and the permission in the Settings app.
        observers = [Notification.Name.EKEventStoreChanged, UIApplication.didBecomeActiveNotification].map { name in
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.refresh()
                    if name == UIApplication.didBecomeActiveNotification { await self?.refreshRegistered() }
                }
            }
        }
        registered.changed = { [weak self] in self?.registeredChanged(removed: $0) }
        // The app can already be active when the first screen makes this model. A background run reads them itself.
        if UIApplication.shared.applicationState == .active { Task { [weak self] in await self?.refreshRegistered() } }
    }

    deinit { observers.forEach(NotificationCenter.default.removeObserver) }

    /// Whether the user has turned on any source of events.
    var available: Bool { enabled || showsRegistered }
    var active: Bool { showsRegistered || (enabled && access == .allowed && !chosen.isEmpty) }

    func items(on day: SchoolDate) -> [PersonalEventDay.Item] { active ? days[day] ?? [] : [] }

    /// What the timetable shows of one week. A prepared week page is built again only when this changes.
    func timetableRevision(of week: SchoolDate) -> [String] {
        guard active else { return [] }
        let items = (0..<7).compactMap { week.addingDays($0) }.flatMap { day in days[day]?.map { (day, $0) } ?? [] }
        guard !items.isEmpty else { return [] }
        return [String(showsInTimetable), exactStyle.rawValue] + items.flatMap { day, item in
            [day.iso8601, item.event.id, item.event.title, item.minutes.map { "\($0)" } ?? "", item.event.color.map { "\($0)" } ?? ""]
        }
    }

    /// Asks for the permission the first time the link is turned on; without it the link stays off.
    func setEnabled(_ value: Bool) {
        attempt = nil
        requesting = false
        guard value else {
            save(enabled: false)
            clearEvents()  // Those of the registered calendars are read again.
            removeWidgetEvents()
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
            accessKnown = true
            save(enabled: result == .allowed)
            refresh()
            updateWidgets()
        }
    }

    func choose(_ calendar: PersonalCalendar, _ included: Bool) {
        if included { chosen.insert(calendar.id) } else {
            chosen.remove(calendar.id)
            clearEvents()  // Its events must not stay on screen while the others load again.
        }
        defaults.set(PersonalEventSettings.encode(chosen), forKey: PersonalEventSettings.calendarsKey)
        if !included { removeWidgetEvents() }
        refresh()
        updateWidgets()
    }

    /// A screen shows the week of `day`; the timetable also prepares the weeks beside it for paging.
    func show(_ day: SchoolDate, on screen: UUID) {
        shown[screen] = Set([-7, 0, 7].compactMap { day.monday.addingDays($0) })
        load(again: false)
    }

    func hide(_ screen: UUID) { shown[screen] = nil }

    /// Reads the registered calendars whose last reading is 15 minutes ago, and finishes a removal. Nothing is opened otherwise.
    func refreshRegistered() async {
        guard showsRegistered || defaults.bool(forKey: PersonalEventSettings.cleanupKey) else { return }
        await registered.activate()
        if registered.state.isOpen { defaults.set(registered.state.cleanupFailed, forKey: PersonalEventSettings.cleanupKey) }
    }

    private func registeredChanged(removed: Bool) {
        if showsRegistered != registered.showsAny {
            showsRegistered = registered.showsAny
            defaults.set(showsRegistered, forKey: PersonalEventSettings.showsRegisteredKey)
        }
        defaults.set(registered.state.cleanupFailed, forKey: PersonalEventSettings.cleanupKey)
        if removed {
            clearEvents()  // As for a calendar of the device.
            removeWidgetEvents()
        }
        refresh()
        updateWidgets()
    }

    /// Reads the permission, the calendars and every shown week again.
    func refresh() { load(again: true) }

    enum WidgetEvents: Equatable {
        /// The widgets show no personal events.
        case off
        /// The calendars have not been read for these weeks yet.
        case pending
        case events(WidgetPersonalEvents)
    }

    /// The events of the widgets' weeks, given by their Mondays, as far as they have been read.
    func widgetEvents(in weeks: Set<SchoolDate>) -> WidgetEvents {
        let usesDevice = enabled && !chosen.isEmpty && (!accessKnown || access == .allowed)
        guard showsInWidgets, usesDevice || showsRegistered else { return .off }
        guard accessKnown, weeks.isSubset(of: heldWeeks) else { return .pending }
        widgetEventsRemoved = false
        return .events(WidgetPersonalEvents(days: days.filter { weeks.contains($0.key.monday) && !$0.value.isEmpty },
                                            style: exactStyle, priority: widgetPriority))
    }

    /// Reads the widgets' weeks, also when no screen shows them, such as in the background.
    func prepareWidgetEvents(in weeks: Set<SchoolDate>) async {
        widgetWeeks = weeks
        waitingSnapshots += 1
        defer { waitingSnapshots -= 1 }
        load(again: false)
        var waited: Task<Void, Never>?
        while let current = loading, current != waited {
            waited = current
            await current.value
        }
    }

    private func updateWidgets() {
        if available && showsInWidgets { ApplicationData.shared.scheduleWidgetSnapshot() }
    }

    /// Takes the names out of the snapshot at once: the next one may have to wait for school data.
    private func removeWidgetEvents() {
        guard !widgetEventsRemoved else { return }
        widgetEventsRemoved = true
        WidgetSnapshotStore.removePersonalEvents()
        ApplicationData.shared.scheduleWidgetSnapshot()
    }

    private func load(again: Bool) {
        let needed = shown.values.reduce(into: showsInWidgets ? widgetWeeks : []) { $0.formUnion($1) }
        if !again && needed.isSubset(of: loadedWeeks) {
            // Back in the weeks at hand: reading the ones that were left meanwhile would drop these.
            if !needed.isSubset(of: loadingWeeks) { loading?.cancel() }
            return
        }
        loading?.cancel()
        loadingWeeks = needed
        guard available else {
            // Every publication redraws the timetable, also while paging without personal events.
            if !calendars.isEmpty { calendars = [] }
            clearEvents()
            loading = Task {
                let current = await source.access()
                guard !Task.isCancelled else { return }
                accessKnown = true
                if access != current { access = current }
            }
            return
        }
        if again { loadedWeeks = []; calendarsOutdated = true }
        let usesDevice = enabled, usesRegistered = showsRegistered
        var ids = usesDevice ? chosen : []
        loading = Task {
            var current = await source.access()
            guard !Task.isCancelled else { return }
            accessKnown = true
            if access != current { access = current }
            if usesDevice && current != .allowed && !usesRegistered {
                loseAccess()
                return
            }
            let readsDevice = usesDevice && current == .allowed
            if !readsDevice && !calendars.isEmpty { calendars = [] }
            if readsDevice && calendarsOutdated {
                let available = await source.calendars()
                guard !Task.isCancelled else { return }
                calendarsOutdated = false
                if calendars != available { calendars = available }
            }
            // A calendar deleted in another app takes its events with it at once.
            let existing = ids.intersection(calendars.map(\.id))
            // At launch nothing has been read yet, but the widgets' file can still name the events of a deleted calendar.
            if existing != ids && (existing != readCalendars || (existing.isEmpty && heldWeeks.isEmpty)) {
                clearEvents()
                if showsInWidgets { removeWidgetEvents() }
            }
            ids = existing
            var result = days.filter { loadedWeeks.contains($0.key.monday) && needed.contains($0.key.monday) }
            var weeks = loadedWeeks.intersection(needed)
            var complete = weeks.isEmpty || registeredComplete
            for week in needed.subtracting(weeks).sorted() where !ids.isEmpty || usesRegistered {
                guard let start = week.dateInJapan(), let end = week.addingDays(7)?.dateInJapan() else { continue }
                // All-day events use the device's zone; a day on each side covers every offset.
                let events = ids.isEmpty ? [] : await source.events(in: ids, from: start.addingTimeInterval(-86_400), to: end.addingTimeInterval(86_400))
                guard !Task.isCancelled else { return }
                var sources: [[PersonalEvent]] = []
                if usesRegistered, let next = week.addingDays(7) {
                    // Nil before the device is unlocked; the week is then read at the next activation.
                    guard let found = await registered.events(from: week, to: next), !Task.isCancelled else { return }
                    sources = found.sources
                    if !found.complete { complete = false }
                }
                let days = await Self.items(of: events, and: sources, in: week)
                guard !Task.isCancelled else { return }
                result.merge(days) { $1 }
                weeks.insert(week)
            }
            // The permission can be removed while the weeks load.
            current = await source.access()
            guard !Task.isCancelled else { return }
            guard !readsDevice || current == .allowed else {
                if access != current { access = current }
                loseAccess()
                if usesRegistered { load(again: true) }
                return
            }
            // Without a calendar there is nothing to read.
            let held = ids.isEmpty && !usesRegistered ? needed : weeks
            let changesWidgets = widgetWeeks.contains { week in
                heldWeeks.contains(week) != held.contains(week)
                    || (0..<7).contains { offset in week.addingDays(offset).map { (days[$0] ?? []) != (result[$0] ?? []) } ?? false }
            }
            loadedWeeks = weeks
            heldWeeks = held
            readCalendars = ids
            if registeredComplete != complete { registeredComplete = complete }
            if days != result { days = result }
            if changesWidgets && waitingSnapshots == 0 { updateWidgets() }
        }
    }

    /// Away from the main thread, because a calendar can hold thousands of events.
    private nonisolated static func items(of device: [PersonalEvent], and registered: [[PersonalEvent]], in week: SchoolDate) async -> [SchoolDate: [PersonalEventDay.Item]] {
        let events = PersonalEvent.merged(device: device, registered: registered)
        return (0..<7).compactMap { week.addingDays($0) }.reduce(into: [:]) { $0[$1] = PersonalEventDay.items(events, on: $1) }
    }

    private func loseAccess() {
        if !calendars.isEmpty { calendars = [] }
        clearEvents()
        if showsInWidgets { removeWidgetEvents() }
    }

    private func clearEvents() {
        loadedWeeks = []
        heldWeeks = []
        if !days.isEmpty { days = [:] }
    }

    private func save(enabled value: Bool) {
        enabled = value
        defaults.set(value, forKey: PersonalEventSettings.enabledKey)
    }
}
