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

struct AccountDataSelection: OptionSet {
    let rawValue: Int
    static let links = Self(rawValue: 1)
    static let mappings = Self(rawValue: 2)
    static let times = Self(rawValue: 4)
    static let all: Self = [.links, .mappings, .times]
    var scope: String {
        (["openid"] + (!intersection([.mappings, .times]).isEmpty ? ["mapping.read"] : []) +
         (contains(.links) ? ["links.read"] : [])).joined(separator: " ")
    }
    var permitsSchoolNetwork: Bool { self == .links }
    func acceptsAssurance(acr: String, amr: [String]) -> Bool {
        (acr == "urn:takunin:assurance:strict" && amr == ["microsoft"]) ||
        (permitsSchoolNetwork && acr == "urn:takunin:assurance:standard" && amr == ["school_network"])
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

    static func resolve(_ link: LinkItem, departmentID: String, year: Int) -> URL? {
        guard let original = link.url else { return nil }
        let host = "l.n624.jp"
        let authority = "https://\(host)".utf8
        let href = link.href.utf8
        // Match the exact HTTPS authority of the shortener. User information,
        // explicit ports and encoded or alternate host spellings do not match.
        guard link.adjustment == "syllabusDepartmentYear",
              href.starts(with: authority),
              href.dropFirst(authority.count).first.map({ "/?#".utf8.contains($0) }) ?? true,
              original.scheme == "https", original.host == host,
              original.user == nil, original.password == nil, original.port == nil,
              departments.contains(where: { $0.id == departmentID }), (1900...9999).contains(year),
              var adjusted = URLComponents(url: original, resolvingAgainstBaseURL: false) else { return original }
        var query = adjusted.percentEncodedQueryItems ?? []
        query.removeAll {
            let name = $0.name.removingPercentEncoding
            return name == "department_id" || name == "year"
        }
        query.append(URLQueryItem(name: "department_id", value: departmentID))
        query.append(URLQueryItem(name: "year", value: String(year)))
        adjusted.percentEncodedQueryItems = query
        return adjusted.url ?? original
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

    var errorDescription: String? {
        switch self {
        case .invalidResponse: return "一覧のデータを確認できませんでした。保存済みの一覧は保持しています。"
        case .unavailable: return "一覧を取得できませんでした。通信状態を確認して再試行してください。"
        case .storage: return "一覧を保存できませんでした。保存済みの一覧は保持しています。"
        }
    }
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
    private(set) var adjustment: String? = nil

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
    let version: String
    let linksVersion: String
    let categories: [LinkCategory]

    func recommendations(hiddenIDs: Set<String>) -> [LinkItem] {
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
        guard version == "v1", linksVersion.hasPrefix("sha256-"), linksVersion.utf8.count == 71,
              linksVersion.utf8.dropFirst(7).allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }),
              !categories.isEmpty, categories.count <= 100 else { return false }
        var categoryIDs = Set<String>()
        var linkIDs = Set<String>()
        for category in categories {
            guard Self.validID(category.id), categoryIDs.insert(category.id).inserted,
                  Self.validText(category.label, max: 80) else { return false }
            for item in category.buttons {
                guard Self.validID(item.id), linkIDs.insert(item.id).inserted,
                      item.categoryId == category.id, Self.validText(item.label, max: 80),
                      Self.validURL(item.href), !item.color.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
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
