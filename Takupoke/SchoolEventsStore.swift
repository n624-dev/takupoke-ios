import Foundation

/// Annual coverage comes from validated saved payloads, not whether a day has
/// an event or the combined analysis contains a different school year's data.
struct SchoolEventsCoverage {
    let savedYears: Set<Int>

    func contains(day: SchoolDate) -> Bool { savedYears.contains(day.schoolYear) }

    func coversWeek(starting day: SchoolDate) -> Bool {
        (0..<7).allSatisfy { offset in
            guard let date = day.addingDays(offset) else { return false }
            return contains(day: date)
        }
    }
}

struct SchoolEventsAvailableLoad {
    let saved: [Int: SavedSchoolEvents]
    let failedYears: Set<Int>

    var warning: String? { Self.warning(for: failedYears) }

    static func warning(for years: Set<Int>) -> String? {
        guard !years.isEmpty else { return nil }
        let yearsLabel = years.sorted().map(String.init).joined(separator: NSLocalizedString("、", comment: "Separator between school years."))
        return String.localizedStringWithFormat(NSLocalizedString("%@年度の保存済み学校行事を読み取れません。正常な年度の結果は表示しています。該当年度を再取得してください。端末内の結果は削除していません。", comment: "The school years whose saved events could not be read."), yearsLabel)
    }
}

final class SchoolEventsStore: Sendable {
    // The API bounds the payload alone to 1 MB. The on-disk envelope also
    // contains a timestamp and a bounded, JSON-escaped ETag.
    private static let maximumSavedBytes = 1_000_000 + 2_048
    private let root: URL

    private static func cacheEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        // Match the compact API representation when applying its payload limit.
        encoder.outputFormatting = .withoutEscapingSlashes
        return encoder
    }

    init(root: URL) throws {
        self.root = root
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        #if os(iOS) || os(macOS)
        var directory = root
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        #endif
        #if os(iOS)
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: root.path)
        #endif
    }

    func loadAll() throws -> [Int: SavedSchoolEvents] {
        let available = try loadAvailable()
        guard available.failedYears.isEmpty else { throw SchoolEventsError.invalidResponse }
        return available.saved
    }

    /// Only confirmed content/type failures are isolated by year. Directory,
    /// permission/protection and cancellation errors still prevent readiness.
    func loadAvailable() throws -> SchoolEventsAvailableLoad {
        try Task.checkCancellation()
        guard try root.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
            throw CocoaError(.fileReadUnknown)
        }
        let files = try FileManager.default.contentsOfDirectory(at: root,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey], options: [.skipsHiddenFiles])
        var saved: [Int: SavedSchoolEvents] = [:]
        var failedYears = Set<Int>()
        for file in files {
            try Task.checkCancellation()
            guard file.lastPathComponent.hasPrefix("events-"), file.pathExtension == "json",
                  let year = Int(file.deletingPathExtension().lastPathComponent.dropFirst(7)),
                  (1900...9998).contains(year) else { continue }
            let info = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
            guard info.isRegularFile == true, info.isSymbolicLink != true,
                  let size = info.fileSize, (0...Self.maximumSavedBytes).contains(size) else {
                failedYears.insert(year)
                continue
            }
            // I/O failure may be transient device protection; do not mislabel
            // it as corrupt JSON or expose a writable ready state.
            let data = try Data(contentsOf: file)
            try Task.checkCancellation()
            do {
                guard data.count <= Self.maximumSavedBytes else { throw SchoolEventsError.invalidResponse }
                let value = try JSONDecoder().decode(SavedSchoolEvents.self, from: data)
                let verified = try SchoolEventsPayload.decode(Self.cacheEncoder().encode(value.payload), requestedYear: year)
                try Task.checkCancellation()
                saved[year] = SavedSchoolEvents(fetchedAt: value.fetchedAt, payload: verified,
                                               apiETag: value.apiETag.flatMap {
                                                   SchoolEventsResponse.validETag($0) ? $0 : nil
                                               }, responseDataVersion: value.responseDataVersion.flatMap {
                                                   SchoolEventsSourceStatus.isDataVersion($0) ? $0 : nil
                                               }, lastEventsCheckedAt: value.lastEventsCheckedAt)
            } catch is DecodingError {
                failedYears.insert(year)
            } catch SchoolEventsError.invalidResponse {
                failedYears.insert(year)
            }
        }
        try Task.checkCancellation()
        return SchoolEventsAvailableLoad(saved: saved, failedYears: failedYears)
    }

    func save(_ payload: SchoolEventsPayload, apiETag: String? = nil, fetchedAt: Date = Date(),
              responseDataVersion: String? = nil, lastEventsCheckedAt: Date? = nil) throws {
        try save(SavedSchoolEvents(fetchedAt: fetchedAt, payload: payload, apiETag: apiETag,
            responseDataVersion: responseDataVersion, lastEventsCheckedAt: lastEventsCheckedAt))
    }

    func save(_ value: SavedSchoolEvents) throws {
        let payload = value.payload, apiETag = value.apiETag, responseDataVersion = value.responseDataVersion
        let encoder = Self.cacheEncoder()
        let checked = try SchoolEventsPayload.decode(encoder.encode(payload), requestedYear: payload.schoolYear)
        guard (apiETag == nil || SchoolEventsResponse.validETag(apiETag!)),
              responseDataVersion == nil || SchoolEventsSourceStatus.isDataVersion(responseDataVersion!) else {
            throw SchoolEventsError.invalidResponse
        }
        let url = root.appendingPathComponent("events-\(checked.schoolYear).json")
        let data = try encoder.encode(value)
        guard data.count <= Self.maximumSavedBytes else { throw SchoolEventsError.invalidResponse }
        try write(data, to: url)
    }

    /// Advisory files are isolated from events-*.json. Damage or protection
    /// failures here must never prevent loading healthy annual events.
    func loadSourceStatus(year: Int) throws -> SavedSchoolEventsSourceStatus? {
        guard (1900...9998).contains(year) else { throw SchoolEventsError.invalidResponse }
        let file = root.appendingPathComponent("source-status-\(year).json")
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        let info = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard info.isRegularFile == true, info.isSymbolicLink != true,
              let size = info.fileSize, (0...18_432).contains(size) else { throw SchoolEventsError.invalidResponse }
        let data = try Data(contentsOf: file)
        guard data.count <= 18_432, let value = try? JSONDecoder().decode(SavedSchoolEventsSourceStatus.self, from: data),
              value.isValid(year: year) else {
            throw SchoolEventsError.invalidResponse
        }
        return value
    }

    func saveSourceStatus(_ value: SavedSchoolEventsSourceStatus) throws {
        guard value.isValid(year: value.response.schoolYear) else {
            throw SchoolEventsError.invalidResponse
        }
        let data = try JSONEncoder().encode(value)
        guard data.count <= 18_432 else { throw SchoolEventsError.invalidResponse }
        let url = root.appendingPathComponent("source-status-\(value.response.schoolYear).json")
        try write(data, to: url)
    }

    func loadRefreshState(year: Int) throws -> SchoolEventsRefreshState? {
        let url = root.appendingPathComponent("refresh-\(year).json")
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let info = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard info.isRegularFile == true, info.isSymbolicLink != true,
              let size = info.fileSize, (0...4096).contains(size) else { throw SchoolEventsError.invalidResponse }
        let data = try Data(contentsOf: url)
        guard data.count <= 4096 else { throw SchoolEventsError.invalidResponse }
        let state = try JSONDecoder().decode(SchoolEventsRefreshState.self, from: data)
        guard state.isValid(year: year) else { throw SchoolEventsError.invalidResponse }
        return state
    }

    func saveRefreshState(_ value: SchoolEventsRefreshState) throws {
        guard value.isValid(year: value.target.year) else { throw SchoolEventsError.invalidResponse }
        let url = root.appendingPathComponent("refresh-\(value.target.year).json")
        try write(JSONEncoder().encode(value), to: url)
    }

    private func write(_ data: Data, to url: URL) throws {
        try Task.checkCancellation()
        #if os(iOS)
        try data.write(to: url, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: url, options: .atomic)
        #endif
    }
}

/// One read per model. Only the serial queue touches the result slot. The main
/// actor takes it once, even if a synchronous caller joins before delivery.
@MainActor
final class SavedDataLoader<Value: Sendable> {
    private final class Slot: @unchecked Sendable {
        var result: Result<Value, Error>?
    }

    private let queue = DispatchQueue(label: "jp.n624.takupoke.saved-data", qos: .userInitiated)
    private var pending: Slot?
    private var delivery: Task<Void, Never>?
    private var publish: ((Result<Value, Error>) -> Void)?

    func start(read: @escaping @Sendable () throws -> Value,
               publish: @escaping (Result<Value, Error>) -> Void) {
        guard pending == nil else { return }
        let slot = Slot()
        pending = slot
        self.publish = publish
        queue.async { slot.result = Result { try read() } }
        delivery = Task { [weak self, queue] in
            await withCheckedContinuation { continuation in
                queue.async { continuation.resume() }
            }
            if self?.pending === slot { self?.finish() }
        }
    }

    func wait() async { await delivery?.value }

    // For existing synchronous consumers (including public-only countdown).
    func finish() {
        guard let slot = pending else { return }
        let result = queue.sync {
            defer { slot.result = nil }
            return slot.result
        }
        let apply = publish
        pending = nil
        delivery = nil
        publish = nil
        if let result { apply?(result) }
    }

    // Drain before retention moves or deletes files. No suspended task holds
    // an open database after this returns, even if delivery was already queued.
    func discard() {
        publish = nil
        finish()
    }
}

extension SchoolEventsStore {
    struct Snapshot: Sendable {
        let store: SchoolEventsStore
        let available: SchoolEventsAvailableLoad
        let statuses: [Int: SavedSchoolEventsSourceStatus]
        let errors: [Int: String]
        let states: [Int: SchoolEventsRefreshState]
    }

    static func read(storeRoot: URL?, preferredFormat: SchoolEventsFormat) throws -> Snapshot {
        let base = try storeRoot ?? FileManager.default.url(for: .applicationSupportDirectory,
                                               in: .userDomainMask, appropriateFor: nil, create: true)
        let opened = try SchoolEventsStore(root: base.appendingPathComponent("SchoolEventsAPI", isDirectory: true))
        let available = try opened.loadAvailable()
        let saved = available.saved
        var sourceStatuses: [Int: SavedSchoolEventsSourceStatus] = [:]
        var sourceErrors: [Int: String] = [:]
        var states: [Int: SchoolEventsRefreshState] = [:]
        for (year, current) in saved {
            do { sourceStatuses[year] = try opened.loadSourceStatus(year: year) }
            catch { sourceErrors[year] = NSLocalizedString("保存済みの元PDF確認結果を読み取れません。学校行事は表示しています。", comment: "Status of downloading or checking updates to School Events.") }
            if let state = try? opened.loadRefreshState(year: year),
               state.target == SchoolEventsSourceTarget(current), state.requestedBodyFormat == preferredFormat {
                states[year] = state
            } else {
                states[year] = SchoolEventsRefreshState(target: SchoolEventsSourceTarget(current),
                                                        requestedBodyFormat: preferredFormat)
            }
        }
        return Snapshot(store: opened, available: available, statuses: sourceStatuses, errors: sourceErrors, states: states)
    }
}
