import Foundation

/// #265: a calendar that the user registered in the app, by its shared address or as an .ics file.
struct RegisteredCalendar: Codable, Identifiable, Equatable, Sendable {
    static let maximumName = 60
    /// The color that the calendar names itself.
    static let ownColor = "calendar"

    let id: UUID
    var name: String
    /// The address's host or the file's name. The address itself is only in the Keychain, because anyone who
    /// knows it can read the calendar.
    var source: String
    /// The original file; nil for an address.
    var bookmark: Data?
    var color: String
    /// A hidden calendar is neither shown nor read.
    var shown = true

    var isFile: Bool { bookmark != nil }

    static let colors: [(key: String, rgb: UInt32)] = [
        ("teal", 0x0D9488), ("blue", 0x2563EB), ("purple", 0x9333EA), ("pink", 0xDB2777),
        ("orange", 0xEA580C), ("green", 0x16A34A), ("yellow", 0xCA8A04), ("red", 0xDC2626)]

    static func color(_ key: String) -> PersonalEventColor? {
        colors.first { $0.key == key }.map {
            PersonalEventColor(red: Double($0.rgb >> 16) / 255, green: Double($0.rgb >> 8 & 255) / 255, blue: Double($0.rgb & 255) / 255)
        }
    }

    /// The first color that no other calendar uses.
    static func nextColor(after calendars: [Self]) -> String {
        colors.first { color in !calendars.contains { $0.color == color.key } }?.key ?? colors[0].key
    }

    /// A name of one line, or nil when nothing is left of it.
    static func name(_ text: String) -> String? {
        let line = String(String.UnicodeScalarView(text.unicodeScalars.map { $0.properties.generalCategory == .control ? " " : $0 }))
        let name = String(line.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maximumName)).trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }

    /// Whether a new reading is due: 15 minutes after the last one (user decision, 2026-12-26).
    static func isDue(last: Date?, now: Date) -> Bool {
        guard let last else { return true }
        return now < last || now.timeIntervalSince(last) >= 15 * 60
    }
}

/// Reads a shared address as calendar services show it.
enum CalendarAddress {
    enum Failure: LocalizedError, Equatable {
        case empty, invalid, notSecure, credentials

        var errorDescription: String? {
            switch self {
            case .empty: return NSLocalizedString("カレンダーのURLを入力してください。", comment: "Error for a calendar address that the user entered.")
            case .invalid: return NSLocalizedString("URLの形式を確認してください。", comment: "Error for a calendar address that the user entered.")
            case .notSecure: return NSLocalizedString("「https://」で始まるURLを入力してください。", comment: "Error for a calendar address that the user entered.")
            case .credentials: return NSLocalizedString("ユーザー名やパスワードを含むURLは使えません。", comment: "Error for a calendar address that the user entered.")
            }
        }
    }

    static let maximumLength = 4096

    static func read(_ text: String) throws -> URL {
        var text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw Failure.empty }
        // A webcal address is the same address over HTTPS.
        for scheme in ["webcal://", "webcals://"] where text.lowercased().hasPrefix(scheme) { text = "https://" + text.dropFirst(scheme.count) }
        guard text.utf8.count <= maximumLength, var parts = URLComponents(string: text), let scheme = parts.scheme else { throw Failure.invalid }
        guard scheme.lowercased() == "https" else { throw Failure.notSecure }
        guard let host = parts.host, !host.isEmpty else { throw Failure.invalid }
        guard parts.user == nil, parts.password == nil else { throw Failure.credentials }
        parts.fragment = nil
        guard let url = parts.url else { throw Failure.invalid }
        return url
    }
}

/// Why a registered calendar could not be read. No message contains its address.
enum CalendarSourceFailure: LocalizedError, Equatable {
    case redirect, forbidden, notFound, service, tooSlow, connection, addressUnavailable, addressLost, fileMissing, fileUnreadable, storage, duplicate

    var errorDescription: String? {
        switch self {
        case .redirect: return NSLocalizedString("URLの転送先を開けません。カレンダーのURLを確認してください。", comment: "Error while reading a registered calendar.")
        case .forbidden: return NSLocalizedString("カレンダーを読む権限がありません。共有の設定とURLを確認してください。", comment: "Error while reading a registered calendar.")
        case .notFound: return NSLocalizedString("カレンダーが見つかりません。共有が止められたか、URLが変わった可能性があります。", comment: "Error while reading a registered calendar.")
        case .service: return NSLocalizedString("カレンダーのサービスから取得できませんでした。しばらく待ってから、もう一度お試しください。", comment: "Error while reading a registered calendar.")
        case .tooSlow: return NSLocalizedString("カレンダーの取得が時間内に終わりませんでした。通信状況を確認してください。", comment: "Error while reading a registered calendar.")
        case .connection: return NSLocalizedString("カレンダーに接続できませんでした。通信状況を確認してください。", comment: "Error while reading a registered calendar.")
        case .addressUnavailable: return NSLocalizedString("保存したURLを読み取れませんでした。端末のロックを解除してから、もう一度お試しください。", comment: "Error while reading a registered calendar.")
        case .addressLost: return NSLocalizedString("保存したURLを読み取れません。このカレンダーを削除して、もう一度追加してください。", comment: "Error while reading a registered calendar.")
        case .fileMissing: return NSLocalizedString("カレンダーのファイルが見つかりません。移動や削除をしていないか確認してください。", comment: "Error while reading a registered calendar.")
        case .fileUnreadable: return NSLocalizedString("カレンダーのファイルを読み取れません。「ファイル」アプリで開けるか確認してください。", comment: "Error while reading a registered calendar.")
        case .storage: return NSLocalizedString("カレンダーを保存できませんでした。もう一度お試しください。", comment: "Error while reading a registered calendar.")
        case .duplicate: return NSLocalizedString("このカレンダーは登録済みです。", comment: "Error while adding a calendar.")
        }
    }

    init?(status: Int) {
        switch status {
        case 200, 304: return nil
        case 300..<400: self = .redirect
        case 401, 403: self = .forbidden
        case 404, 410: self = .notFound
        default: self = .service
        }
    }
}

/// What was last read of one calendar.
struct SavedCalendar: Codable, Equatable, Sendable {
    var fetchedAt: Date
    var content: Data
    var etag: String?
    var lastModified: String?
}

/// Where the addresses are kept.
protocol CalendarSecrets: Sendable {
    func address(for id: UUID) throws -> String?
    func save(_ address: String, for id: UUID) throws
    /// Deletes every other address.
    func keepOnly(_ ids: Set<UUID>) throws
}

/// The registrations and what was read of each calendar. These are the user's own and outlast the school data.
struct RegisteredCalendarStore: Sendable {
    enum Failure: Error { case invalid }
    private struct Registrations: Codable { var version = 1; let calendars: [RegisteredCalendar] }

    private let root: URL
    private var registrations: URL { root.appendingPathComponent("calendars.json") }

    init(root: URL) { self.root = root }

    /// An error means that the registrations exist but cannot be read; they are not changed then.
    func load() throws -> [RegisteredCalendar] {
        let data: Data
        do { data = try Data(contentsOf: registrations) } catch {
            if !FileManager.default.fileExists(atPath: registrations.path) { return [] }
            throw error
        }
        let saved = try JSONDecoder().decode(Registrations.self, from: data)
        guard saved.version == 1, Set(saved.calendars.map(\.id)).count == saved.calendars.count else { throw Failure.invalid }
        return saved.calendars
    }

    func save(_ calendars: [RegisteredCalendar]) throws {
        try write(JSONEncoder().encode(Registrations(calendars: calendars)), to: registrations)
    }

    /// Damaged content reads as none; the calendar is then read again.
    func content(of id: UUID) -> SavedCalendar? {
        guard let data = try? Data(contentsOf: file(id)) else { return nil }
        return try? PropertyListDecoder().decode(SavedCalendar.self, from: data)
    }

    func save(_ content: SavedCalendar, of id: UUID) throws {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try write(encoder.encode(content), to: file(id))
    }

    /// Deletes what was read of every other calendar.
    func keepOnly(_ ids: Set<UUID>) throws {
        guard FileManager.default.fileExists(atPath: root.path) else { return }
        let names = Set(ids.map { file($0).lastPathComponent })
        var failure: (any Error)?
        for url in try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        where url.pathExtension == Self.contentExtension && !names.contains(url.lastPathComponent) {
            do { try FileManager.default.removeItem(at: url) } catch { failure = error }
        }
        if let failure { throw failure }
    }

    func removeAll() throws {
        if FileManager.default.fileExists(atPath: root.path) { try FileManager.default.removeItem(at: root) }
    }

    private static let contentExtension = "calendar"
    private func file(_ id: UUID) -> URL { root.appendingPathComponent(id.uuidString).appendingPathExtension(Self.contentExtension) }

    private func write(_ data: Data, to url: URL) throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        #if os(iOS) || os(macOS)
        var directory = root
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        #endif
        #if os(iOS)
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: url, options: .atomic)
        #endif
    }
}

extension PersonalEvent {
    /// The events of the device's calendars and of the registered ones as one list. An event of a registered calendar with
    /// exactly the same name and time as one of the device is the same event (user decision, 2026-12-26). All others stay.
    static func merged(device: [PersonalEvent], registered: [[PersonalEvent]]) -> [PersonalEvent] {
        struct Key: Hashable {
            let name: String
            let span: Span
            init(_ event: PersonalEvent) { (name, span) = (event.name ?? event.title, event.span) }
            /// The name as a registered calendar shows it, which shortens the addresses of its site (OwnCalendarAddress).
            init?(shortening event: PersonalEvent) {
                let whole = event.name ?? event.title
                guard whole.contains("://") else { return nil }
                name = whole.replacingOccurrences(of: "[A-Za-z][A-Za-z0-9+.-]*://(?:[^/?#@\\s\"<>]*@)?([^/?#:\\s\"<>、。]*)[^\\s\"<>、。]*",
                                                  with: "$1", options: .regularExpression)
                span = event.span
            }
        }
        var result = device
        var known = Dictionary(device.enumerated().map { (Key($1), $0) }, uniquingKeysWith: { first, _ in first })
        for (index, event) in device.enumerated() {
            if let key = Key(shortening: event), known[key] == nil { known[key] = index }
        }
        for event in registered.joined() {
            guard let index = known[Key(event)] else { result.append(event); continue }
            // The other source can know the place.
            let kept = result[index]
            if kept.location == nil, let location = event.location {
                result[index] = PersonalEvent(id: kept.id, title: kept.title, calendarTitle: kept.calendarTitle,
                                              location: location, span: kept.span, color: kept.color, name: kept.name)
            }
        }
        return result
    }
}
