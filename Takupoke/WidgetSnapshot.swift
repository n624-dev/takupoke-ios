import Foundation
#if os(iOS) && canImport(WidgetKit)
import WidgetKit
#endif

/// Today's lessons shared with the Home Screen widget (#250 prototype). The app writes this small
/// JSON into the App Group; the SQLite database is never shared with the extension.
struct WidgetSnapshot: Codable, Equatable {
    struct Lesson: Codable, Equatable {
        /// The class name as the app displays it.
        var className: String
        var start: Date
        var end: Date
        /// The same time text as the Home lesson row, or nil when the time is unconfirmed.
        var time: String?
        var subject: String
        var room: String
        var changed: Bool
    }

    enum Display: Equatable {
        case lesson(Lesson, inProgress: Bool, showsClass: Bool)
        /// Every lesson of the day has ended.
        case finished
        /// The day has no lessons.
        case noLessons
        /// The snapshot is for another day; the app has to be opened to refresh it.
        case stale
    }

    static let currentVersion = 1
    var version = WidgetSnapshot.currentVersion
    /// The school day (yyyy-MM-dd, Japan time) the lessons belong to.
    var day: String
    /// Canceled lessons are left out.
    var lessons: [Lesson]

    static var japanCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar
    }

    static func dayString(_ date: Date) -> String {
        let parts = japanCalendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
    }

    func display(at date: Date) -> Display {
        guard version == Self.currentVersion, day == Self.dayString(date) else { return .stale }
        if lessons.isEmpty { return .noLessons }
        let ordered = lessons.sorted { ($0.start, $0.end) < ($1.start, $1.end) }
        guard let next = ordered.first(where: { $0.end > date }) else { return .finished }
        return .lesson(next, inProgress: next.start <= date, showsClass: Set(lessons.map(\.className)).count > 1)
    }

    /// The times after `date` at which the widget's content changes: each lesson's start and end,
    /// and the next midnight in Japan, when the snapshot becomes stale.
    func refreshDates(after date: Date) -> [Date] {
        var dates = Set(lessons.flatMap { [$0.start, $0.end] }.filter { $0 > date })
        let calendar = Self.japanCalendar
        if let midnight = calendar.nextDate(after: date, matching: DateComponents(hour: 0, minute: 0, second: 0),
                                            matchingPolicy: .nextTime) {
            dates.insert(midnight)
        }
        return dates.sorted()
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

    static func decode(_ data: Data) -> WidgetSnapshot? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        return try? decoder.decode(WidgetSnapshot.self, from: data)
    }
}

#if os(iOS)
enum WidgetSnapshotStore {
    private static var url: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WidgetAppGroup.identifier(info: Bundle.main.infoDictionary))?
            .appendingPathComponent(WidgetAppGroup.fileName)
    }

    static func load() -> WidgetSnapshot? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return WidgetAppGroup.decode(data)
    }

    /// Writes the snapshot when it changed and asks WidgetKit to reload. Without an App Group
    /// container (an unsigned build) nothing is written.
    static func publish(_ snapshot: WidgetSnapshot) {
        guard let url, let data = try? WidgetAppGroup.encode(snapshot) else { return }
        if (try? Data(contentsOf: url)) == data { return }
        do {
            try data.write(to: url, options: [.atomic])
        } catch {
            return
        }
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}
#endif
