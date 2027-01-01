import Foundation

/// One owner per installed revision; callers cancel only their own wait.
@MainActor
final class DistributedRevisionCoordinator {
    private struct Cached {
        let installed: String?
        let result: MappingRevisionResult
        let checkedAt: TimeInterval
    }
    private let minimumInterval: TimeInterval
    private let now: () -> TimeInterval
    private var cached: Cached?
    private var owner: Task<Void,Never>?
    private var operation = UUID()
    private var installed: String?
    private var waiters = [UUID:CheckedContinuation<MappingRevisionResult,Error>]()
    var pendingWaiterCount: Int { waiters.count }

    init(minimumInterval:TimeInterval = 300, now:@escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime }) {
        self.minimumInterval = minimumInterval; self.now = now
    }

    func value(installed:String?,force:Bool,
               fetch:@escaping @MainActor () async throws -> MappingRevisionResult) async throws -> MappingRevisionResult {
        try Task.checkCancellation()
        if owner != nil, self.installed != installed { reset() }
        if owner == nil, !force, let cached, cached.installed == installed {
            let elapsed = now()-cached.checkedAt
            if elapsed >= 0 && elapsed < minimumInterval { return cached.result }
        }
        let waiter = UUID()
        return try await withTaskCancellationHandler(operation:{
            try await withCheckedThrowingContinuation { continuation in
                guard !Task.isCancelled else { continuation.resume(throwing:CancellationError()); return }
                waiters[waiter] = continuation
                if owner == nil {
                    self.installed = installed
                    let token = UUID(); operation = token
                    owner = Task { @MainActor in
                        do { finish(.success(try await fetch()),token:token,installed:installed) }
                        catch { finish(.failure(error),token:token,installed:installed) }
                    }
                }
            }
        },onCancel:{ Task { @MainActor in self.cancel(waiter) } })
    }

    private func finish(_ result:Result<MappingRevisionResult,Error>,token:UUID,installed:String?) {
        guard operation == token else { return }
        owner = nil
        if case .success(let value) = result { cached = Cached(installed:installed,result:value,checkedAt:now()) }
        let pending = Array(waiters.values); waiters.removeAll()
        for continuation in pending { continuation.resume(with:result) }
    }

    private func cancel(_ waiter:UUID) {
        guard let continuation = waiters.removeValue(forKey:waiter) else { return }
        continuation.resume(throwing:CancellationError())
        if waiters.isEmpty { operation = UUID(); owner?.cancel(); owner = nil }
    }

    func reset() {
        operation = UUID(); owner?.cancel(); owner = nil; cached = nil
        let pending = Array(waiters.values); waiters.removeAll()
        for continuation in pending { continuation.resume(throwing:CancellationError()) }
    }
}

enum SyllabusLinkPolicy {
    static let storageKey = "syllabusDepartmentID"
    struct Department: Identifiable {
        let id: String
        let name: String
    }
    static let departments: [Department] = [
        .init(id: "49", name: "通信ネットワーク工学科（2026年度以降入学者）"),
        .init(id: "50", name: "電子システム工学科（2026年度以降入学者）"),
        .init(id: "51", name: "情報工学科（2026年度以降入学者）"),
        .init(id: "35", name: "通信ネットワーク工学科（2019〜2025年度入学者）"),
        .init(id: "36", name: "電子システム工学科（2019〜2025年度入学者）"),
        .init(id: "37", name: "情報工学科（2019〜2025年度入学者）"),
        .init(id: "38", name: "電子情報通信工学専攻（2024年度以降入学者）"),
        .init(id: "27", name: "電子情報通信工学専攻（2023年度以前入学者）"),
        .init(id: "17", name: "通信ネットワーク工学科（2018年度以前入学者）"),
        .init(id: "18", name: "電子システム工学科（2018年度以前入学者）"),
        .init(id: "19", name: "情報工学科（2018年度以前入学者）")
    ]

    /// The `adjustment` of the distributed syllabus link. Its short link opens the department
    /// list, or the subject list when `department_id` and `year` are forwarded (#232). No short
    /// path is written in the app: the URL always comes from the distributed links data.
    static let adjustment = "syllabusDepartmentYear"
    /// The syllabus link in a list without `adjustment`: one saved earlier, or distributed before the field.
    static let linkID = "legacy-280"

    private static func isSyllabus(_ item: LinkItem) -> Bool {
        item.adjustment.map { $0 == adjustment } ?? (item.id == linkID)
    }

    /// The URL to open for `item`. Only the syllabus link with a known department gets the
    /// department and the calendar year added. Anything else, including an invalid URL, opens
    /// the item's own URL.
    static func resolve(item: LinkItem, original: URL, departmentID: String, year: Int) -> URL {
        guard isSyllabus(item), departments.contains(where: { $0.id == departmentID }), (1900...9999).contains(year),
              let url = withDepartment(original, departmentID: departmentID, year: year) else { return original }
        return url
    }

    /// Adds `department_id` and `year` to a distributed short link, replacing parameters of the
    /// same names and keeping the rest of the query. Only an https `l.n624.jp` URL without
    /// credentials, port or fragment is accepted.
    static func withDepartment(_ url: URL, departmentID: String, year: Int) -> URL? {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.scheme == "https", components.host == "l.n624.jp",
              components.user == nil, components.password == nil, components.port == nil, components.fragment == nil,
              components.path.count > 1 else { return nil }
        let names: Set<String> = ["department_id", "year"]
        components.queryItems = (components.queryItems ?? []).filter { !names.contains($0.name) } +
            [.init(name: "department_id", value: departmentID), .init(name: "year", value: String(year))]
        return components.url
    }
}

enum LinkOpeningMode: String {
    case external
    case inApp

    func destination(for url: URL, opposite: Bool = false) -> LinkOpeningMode {
        guard url.scheme?.lowercased() == "https" else { return .external }
        if opposite { return self == .external ? .inApp : .external }
        return self
    }
}

enum LinksError: LocalizedError {
    case invalidResponse, unavailable, storage
    /// The campus-only list is given only to the school network.
    case outsideSchoolNetwork

    var errorDescription: String? {
        switch self {
        case .invalidResponse: return NSLocalizedString("一覧のデータを確認できませんでした。", comment: "User-facing Links error.")
        case .unavailable: return NSLocalizedString("一覧を取得できませんでした。通信状態を確認して再試行してください。", comment: "User-facing Links error.")
        case .storage: return NSLocalizedString("一覧を保存できませんでした。", comment: "User-facing Links error.")
        case .outsideSchoolNetwork: return NSLocalizedString("学内ネットワークに接続すると、学内限定のリンクを自動で取得します。", comment: "Why the campus-only links cannot be updated now. Not an error.")
        }
    }
}

/// Who a list is distributed to. The two lists are fetched, saved and updated separately.
enum LinkAccess: String, Codable, CaseIterable, Sendable {
    /// Links that are public on the Internet.
    case everyone = "public"
    /// Links given only to the school network. Once saved they stay visible elsewhere.
    case campus

    var path: String { "v2/links/" + rawValue }
}

struct LinkItem: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let categoryId: String
    let label: String
    let href: String
    let color: String
    let visible: Bool
    let sortOrder: Int
    let recommended: Bool
    let recommendationOrder: Int
    let searchAliases: [String]
    let searchTerms: String
    /// A short remark, for example that the page opens only on the school network.
    var note: String? = nil
    /// How the app completes the URL when opening it. An unknown value means no change.
    var adjustment: String? = nil

    var url: URL? { URL(string: href) }
    var displayColor: String { LinksPayload.colors.contains(color) ? color : "gray" }
}

struct LinkCategory: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let label: String
    let sortOrder: Int
    let buttons: [LinkItem]
}

struct LinksPayload: Codable, Equatable {
    /// 「v2」, or 「v1」 for the undivided list earlier versions saved.
    let version: String
    var access: LinkAccess? = nil
    let linksVersion: String
    let categories: [LinkCategory]

    static func recommendations(in categories: [LinkCategory], hiddenIDs: Set<String>) -> [LinkItem] {
        categories.flatMap(\.buttons)
            .filter { $0.visible && $0.recommended && !hiddenIDs.contains($0.id) }
            .sorted {
                if $0.recommendationOrder != $1.recommendationOrder {
                    return $0.recommendationOrder < $1.recommendationOrder
                }
                if $0.sortOrder != $1.sortOrder { return $0.sortOrder < $1.sortOrder }
                return $0.label.compare($1.label, locale: Locale(identifier: "ja")) == .orderedAscending
            }
    }

    /// One list for the screens. A link in both counts as the first one's, so a list saved before a link became
    /// public does not repeat it.
    static func merged(_ lists: [[LinkCategory]]) -> [LinkCategory] {
        var order: [String] = [], found: [String: LinkCategory] = [:], buttons: [String: [LinkItem]] = [:], seen = Set<String>()
        for category in lists.joined() {
            if found[category.id] == nil { found[category.id] = category; order.append(category.id) }
            buttons[category.id, default: []] += category.buttons.filter { seen.insert($0.id).inserted }
        }
        func sorted<Value>(_ values: [Value], by key: (Value) -> Int) -> [Value] {
            values.enumerated().sorted { (key($0.element), $0.offset) < (key($1.element), $1.offset) }.map(\.element)
        }
        return sorted(order.compactMap { found[$0] }, by: \.sortOrder).compactMap { category in
            let items = sorted(buttons[category.id] ?? [], by: \.sortOrder)
            return items.isEmpty ? nil : LinkCategory(id: category.id, label: category.label, sortOrder: category.sortOrder, buttons: items)
        }
    }

    static let maximumBytes = 3_000_000
    static let colors: Set<String> = [
        "sky", "blue", "emerald", "green", "amber", "yellow", "orange", "rose",
        "red", "indigo", "purple", "pink", "teal", "slate", "gray"
    ]

    static func decode(_ data: Data) throws -> Self {
        guard data.count <= maximumBytes,
              let payload = try? JSONDecoder().decode(Self.self, from: data),
              payload.isValid else { throw LinksError.invalidResponse }
        return payload
    }

    private static func validID(_ value: String) -> Bool {
        !value.isEmpty && value.utf8.count <= 100 && value.utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 95
        }
    }

    private static func validText(_ value: String, max: Int) -> Bool {
        !value.isEmpty && value.count <= max && value == value.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func validNote(_ value: String) -> Bool {
        validText(value, max: 60) && !value.unicodeScalars.contains { $0.properties.generalCategory == .control }
    }

    private static func validURL(_ value: String) -> Bool {
        guard value.utf8.count <= 2048,
              !value.unicodeScalars.contains(where: {
                  CharacterSet.whitespacesAndNewlines.contains($0) || CharacterSet.controlCharacters.contains($0) || $0.value == 92
              }), let url = URL(string: value), let scheme = url.scheme?.lowercased() else { return false }
        if scheme == "jrshikoku" { return value.lowercased().hasPrefix("jrshikoku:") }
        return scheme == "https" && value.lowercased().hasPrefix("https://") &&
            url.host != nil && url.user == nil && url.password == nil
    }

    private var isValid: Bool {
        guard access == nil ? version == "v1" && !categories.isEmpty : version == "v2", linksVersion.hasPrefix("sha256-"), linksVersion.utf8.count == 71,
              linksVersion.utf8.dropFirst(7).allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
              categories.count <= 100 else { return false }
        var categoryIDs = Set<String>()
        var linkIDs = Set<String>()
        for category in categories {
            guard Self.validID(category.id), categoryIDs.insert(category.id).inserted,
                  Self.validText(category.label, max: 80) else { return false }
            for item in category.buttons {
                guard Self.validID(item.id), linkIDs.insert(item.id).inserted,
                      item.categoryId == category.id, Self.validText(item.label, max: 80),
                      Self.validURL(item.href), item.note.map(Self.validNote) ?? true, !item.color.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      item.searchAliases.count <= 20,
                      item.searchAliases.allSatisfy({ Self.validText($0, max: 80) }),
                      !item.searchTerms.isEmpty, item.searchTerms.count <= 5_000 else { return false }
            }
        }
        return linkIDs.count <= 800
    }
}

struct SavedLinks: Codable, Equatable {
    let payload: LinksPayload
    let apiETag: String
    let checkedAt: Date
    var revision: String? = nil
}

enum LinksResponse {
    static func validETag(_ value: String) -> Bool {
        let tag = value.hasPrefix("W/\"") ? String(value.dropFirst(2)) : value
        return tag.utf8.count >= 3 && tag.utf8.count <= 256 && tag.first == "\"" && tag.last == "\"" &&
            tag.utf8.dropFirst().dropLast().allSatisfy { (32...126).contains($0) && $0 != 34 }
    }

    /// Why a request was refused. Only the server's own answer says that the device is not on the school network.
    static func failure(status: Int, data: Data) -> LinksError {
        struct Body: Decodable {
            struct Detail: Decodable { let code: String }
            let error: Detail
        }
        guard status == 403, let body = try? JSONDecoder().decode(Body.self, from: data),
              body.error.code == "OUTSIDE_SCHOOL_NETWORK" else { return .unavailable }
        return .outsideSchoolNetwork
    }

    static func decode(status: Int, data: Data, receivedETag: String?, saved: SavedLinks?,
                       checkedAt: Date = Date()) throws -> SavedLinks {
        guard status == 200 || status == 304 else { throw LinksError.unavailable }
        guard let receivedETag, validETag(receivedETag) else { throw LinksError.invalidResponse }
        switch status {
        case 200:
            return SavedLinks(payload: try LinksPayload.decode(data), apiETag: receivedETag, checkedAt: checkedAt)
        case 304:
            guard data.isEmpty, let saved,
                  (receivedETag.hasPrefix("W/") ? String(receivedETag.dropFirst(2)):receivedETag) ==
                    (saved.apiETag.hasPrefix("W/") ? String(saved.apiETag.dropFirst(2)):saved.apiETag) else {
                throw LinksError.invalidResponse
            }
            return SavedLinks(payload: saved.payload, apiETag: receivedETag, checkedAt: checkedAt)
        default:
            throw LinksError.invalidResponse
        }
    }
}

/// Stable row inputs; fetch status and messages are deliberately absent.
struct LinkRowPresentation: Equatable, Sendable {
    let item: LinkItem
    let subtitle: String?
    let preferencesReady: Bool
    let favorite: Bool
    let color: String
    let hasColorOverride: Bool
    let actionOwner: UUID
}
