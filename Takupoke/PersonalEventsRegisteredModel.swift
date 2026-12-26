import Combine
import Foundation
import Security
import UIKit

/// The addresses in the Keychain: only on this device and only while it is unlocked.
struct KeychainCalendarSecrets: CalendarSecrets {
    private struct Failure: Error { let status: OSStatus }
    private static let service = "takupoke.personal-calendars"

    private func query(_ id: String? = nil) -> [CFString: Any] {
        var query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: Self.service]
        if let id { query[kSecAttrAccount] = id }
        return query
    }

    func address(for id: UUID) throws -> String? {
        var query = query(id.uuidString)
        query[kSecReturnData] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess, let data = result as? Data else { throw Failure(status: status) }
        return String(data: data, encoding: .utf8)
    }

    func save(_ address: String, for id: UUID) throws {
        var item = query(id.uuidString)
        item[kSecValueData] = Data(address.utf8)
        item[kSecAttrAccessible] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw Failure(status: status) }
    }

    func keepOnly(_ ids: Set<UUID>) throws {
        var all = query()
        all[kSecReturnAttributes] = true
        all[kSecMatchLimit] = kSecMatchLimitAll
        var result: CFTypeRef?
        let status = SecItemCopyMatching(all as CFDictionary, &result)
        if status == errSecItemNotFound { return }
        guard status == errSecSuccess, let items = result as? [[CFString: Any]] else { throw Failure(status: status) }
        let kept = Set(ids.map(\.uuidString))
        for account in items.compactMap({ $0[kSecAttrAccount] as? String }) where !kept.contains(account) {
            let status = SecItemDelete(query(account) as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else { throw Failure(status: status) }
        }
    }
}

/// Reads shared addresses over HTTPS and files through their bookmarks. Only the address itself is sent.
struct SystemCalendarFeed: CalendarFeed {
    /// Follows a few redirects, each to another address that the user could have entered.
    private final class Redirects: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        private var count = 0  // Used on the session's serial delegate queue only.

        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            count += 1
            guard count <= 5, let target = request.url, (try? CalendarAddress.read(target.absoluteString)) != nil else { return completionHandler(nil) }
            completionHandler(request)
        }
    }

    func download(_ address: URL, saved: SavedCalendar?) async throws -> SavedCalendar {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 60
        let session = URLSession(configuration: configuration, delegate: Redirects(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        var request = URLRequest(url: address)
        request.setValue("text/calendar, */*;q=0.5", forHTTPHeaderField: "Accept")
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        if let tag = saved?.etag { request.setValue(tag, forHTTPHeaderField: "If-None-Match") }
        else if let date = saved?.lastModified { request.setValue(date, forHTTPHeaderField: "If-Modified-Since") }
        do {
            let (data, response) = try await BoundedHTTPResponse.read(request, using: session, maximum: CalendarFile.maximumBytes)
            if let failure = CalendarSourceFailure(status: response.statusCode) { throw failure }
            if response.statusCode == 304 {
                guard var saved else { throw CalendarSourceFailure.service }
                saved.fetchedAt = Date()
                return saved
            }
            func header(_ name: String) -> String? { response.value(forHTTPHeaderField: name).flatMap { $0.utf8.count <= 1024 ? $0 : nil } }
            return SavedCalendar(fetchedAt: Date(), content: data, etag: header("ETag"), lastModified: header("Last-Modified"))
        } catch let error as CalendarSourceFailure {
            throw error
        } catch {
            try Task.checkCancellation()
            switch error {
            case is CancellationError: throw error
            case BoundedHTTPResponse.Failure.sizeExceeded: throw CalendarFile.Failure.tooLarge
            case BoundedHTTPResponse.Failure.deadlineExceeded, URLError.timedOut: throw CalendarSourceFailure.tooSlow
            default: throw CalendarSourceFailure.connection
            }
        }
    }

    func read(bookmark: Data) async throws -> (content: Data, renewed: Data?) {
        try await Self.reading {
            let resolved: MaterialBookmarkResolution
            do { resolved = try MaterialBookmarkResolution.resolve(bookmark) } catch { throw CalendarSourceFailure.fileMissing }
            // A file in 「最近削除した項目」 can still be found by its bookmark.
            guard !resolved.url.pathComponents.contains(".Trash") else { throw CalendarSourceFailure.fileMissing }
            let selection = ScopedMaterialSelection(resolved.url)
            let content = try Self.content(of: selection, coordinator: $0)
            return (content, resolved.isStale ? try? Self.bookmark(of: selection) : nil)
        }
    }

    /// A file that the user has just chosen.
    func read(_ selection: ScopedMaterialSelection) async throws -> RegisteredCalendarLibrary.Original {
        try await Self.reading {
            let content = try Self.content(of: selection, coordinator: $0)
            return .file(name: selection.url.lastPathComponent, content: content, bookmark: try Self.bookmark(of: selection))
        }
    }

    func isSameFile(_ first: Data, _ second: Data) -> Bool {
        guard let first = try? MaterialBookmarkResolution.resolve(first).url, let second = try? MaterialBookmarkResolution.resolve(second).url else { return false }
        return first.resolvingSymlinksInPath() == second.resolvingSymlinksInPath()
    }

    private static func bookmark(of selection: ScopedMaterialSelection) throws -> Data {
        try selection.access { try $0.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil) }
    }

    private static func content(of selection: ScopedMaterialSelection, coordinator: NSFileCoordinator) throws -> Data {
        try selection.access { url in
            var failure: NSError?
            var result: Result<Data, Error>?
            coordinator.coordinate(readingItemAt: url, options: [], error: &failure) { safeURL in
                result = Result {
                    guard try safeURL.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { throw CalendarSourceFailure.fileUnreadable }
                    let handle = try FileHandle(forReadingFrom: safeURL)
                    defer { try? handle.close() }
                    let data = try handle.read(upToCount: CalendarFile.maximumBytes + 1) ?? Data()
                    guard data.count <= CalendarFile.maximumBytes else { throw CalendarFile.Failure.tooLarge }
                    return data
                }
            }
            if let failure { throw failure }
            guard let result else { throw CalendarSourceFailure.fileUnreadable }
            return try result.get()
        }
    }

    /// Opening a file that is only online can block, so it runs on its own queue and ends after a minute.
    private static func reading<Value: Sendable>(_ body: @escaping @Sendable (NSFileCoordinator) throws -> Value) async throws -> Value {
        do {
            return try await BoundedHTTPResponse.CommunicationBudget(total: 60).read {
                let coordinator = Coordinator()
                return try await withTaskCancellationHandler {
                    try await withCheckedThrowingContinuation { continuation in
                        DispatchQueue.global(qos: .utility).async { continuation.resume(with: Result { try body(coordinator.value) }) }
                    }
                } onCancel: { coordinator.value.cancel() }
            }
        } catch {
            try Task.checkCancellation()
            switch error {
            case is CalendarSourceFailure, is CalendarFile.Failure, is CancellationError: throw error
            case BoundedHTTPResponse.Failure.deadlineExceeded: throw CalendarSourceFailure.tooSlow
            case CocoaError.fileNoSuchFile, CocoaError.fileReadNoSuchFile: throw CalendarSourceFailure.fileMissing
            default: throw CalendarSourceFailure.fileUnreadable
            }
        }
    }

    /// `cancel` may be called from any thread.
    private final class Coordinator: @unchecked Sendable { let value = NSFileCoordinator() }
}

/// The registered calendars as the settings show them. `PersonalEventsModel` takes the events from here.
@MainActor
final class RegisteredCalendarsModel: ObservableObject {
    /// UI tests set this before the first use of `PersonalEventsModel.shared`.
    static var makeLibrary: () -> RegisteredCalendarLibrary = {
        RegisteredCalendarLibrary(store: RegisteredCalendarStore(root: URL.applicationSupportDirectory.appendingPathComponent("PersonalCalendars", isDirectory: true)),
                                  secrets: KeychainCalendarSecrets(), feed: SystemCalendarFeed())
    }

    @Published private(set) var state = RegisteredCalendarLibrary.Snapshot()
    @Published private(set) var updating: Set<UUID> = []
    /// Whether the user's last change could not be saved.
    @Published private(set) var saveFailed = false
    /// Called when the shown events can have changed; the value tells whether some must disappear at once.
    var changed: (_ removed: Bool) -> Void = { _ in }

    private let library: RegisteredCalendarLibrary
    private var opening: Task<Void, Never>?
    private var attempts: [UUID: Date] = [:]
    private var clock: Task<Void, Never>?

    init(library: RegisteredCalendarLibrary) { self.library = library }

    deinit { clock?.cancel() }

    var showsAny: Bool { state.calendars.contains(where: \.shown) }
    /// The shown calendars whose last reading failed.
    var failures: [RegisteredCalendar] { state.calendars.filter { $0.shown && state.statuses[$0.id]?.failure != nil } }

    func open() async {
        guard !state.isOpen || state.cleanupFailed else { return }
        if let opening { return await opening.value }
        let task = Task {
            let snapshot = await library.open()
            // The files are not readable before the first unlock, which is not a failure.
            if snapshot.isOpen || UIApplication.shared.isProtectedDataAvailable { apply(snapshot) }
            // Also when a later attempt, such as for the timetable, was the first to succeed.
            startClock()
        }
        opening = task
        await task.value
        opening = nil
    }

    /// The events of each shown calendar; nil while the device is locked.
    func events(from first: SchoolDate, to end: SchoolDate) async -> (sources: [[PersonalEvent]], complete: Bool)? {
        await open()
        guard state.isOpen || state.failed else { return nil }
        return try? await library.events(from: first, to: end)
    }

    /// Reads the calendars whose last reading is 15 minutes ago, and again while the app stays open.
    func activate() async {
        await open()
        startClock()
        await refresh(force: false)
    }

    func refresh(force: Bool) async {
        guard state.isOpen else { return }
        let now = Date()
        let due = state.calendars.filter { calendar in
            calendar.shown && !updating.contains(calendar.id)
                && (force || RegisteredCalendar.isDue(last: attempts[calendar.id] ?? state.statuses[calendar.id]?.updatedAt, now: now))
        }.map(\.id)
        guard !due.isEmpty else { return }
        updating.formUnion(due)
        await withTaskGroup(of: Void.self) { group in
            for id in due { group.addTask { await self.update(id, at: now) } }
        }
    }

    private func update(_ id: UUID, at date: Date) async {
        let snapshot = await library.update(id)
        updating.remove(id)
        // A reading that was stopped, or whose calendar was hidden meanwhile, is due again.
        if !Task.isCancelled, snapshot.calendars.contains(where: { $0.id == id && $0.shown }) { attempts[id] = date }
        apply(snapshot)
    }

    /// Returns what went wrong, or nil.
    func add(address text: String, name: String) async -> String? {
        await add(name: name) { .address(try CalendarAddress.read(text)) }
    }

    func add(_ selection: ScopedMaterialSelection) async -> String? {
        await add(name: "") { try await SystemCalendarFeed().read(selection) }
    }

    private func add(name: String, original: () async throws -> RegisteredCalendarLibrary.Original) async -> String? {
        do {
            let original = try await original()
            await open()
            apply(try await library.add(original, name: name))
            startClock()
            return nil
        } catch is CancellationError {
            return nil
        } catch {
            return (error as? LocalizedError)?.errorDescription ?? CalendarSourceFailure.storage.errorDescription
        }
    }

    func rename(_ id: UUID, _ name: String) async { await change { try await self.library.edit(id, name: name) } }
    func recolor(_ id: UUID, _ color: String) async { await change { try await self.library.edit(id, color: color) } }

    func show(_ id: UUID, _ shown: Bool) async {
        await change(removes: !shown) { try await self.library.edit(id, shown: shown) }
        startClock()  // Does nothing while no calendar is shown.
        if shown { await refresh(force: false) }
    }

    func remove(_ id: UUID) async {
        await change(removes: true) { try await self.library.remove(id) }
        attempts[id] = nil
    }

    func reset() async { await change(removes: true) { try await self.library.reset() } }

    private func change(removes: Bool = false, _ body: () async throws -> RegisteredCalendarLibrary.Snapshot) async {
        do {
            let snapshot = try await body()
            saveFailed = false
            apply(snapshot, removed: removes)
        } catch { saveFailed = true }
    }

    private func apply(_ snapshot: RegisteredCalendarLibrary.Snapshot, removed: Bool = false) {
        guard snapshot.revision > state.revision else { return }
        let showed = showsAny, wasOpen = state.isOpen, content = state.contentRevision
        state = snapshot
        if content != snapshot.contentRevision || showed != showsAny || wasOpen != snapshot.isOpen { changed(removed) }
    }

    private func startClock() {
        guard clock == nil, showsAny else { return }
        clock = Task { [weak self] in
            // Suspended together with the app.
            while (try? await Task.sleep(for: .seconds(60))) != nil {
                guard let self else { return }
                if UIApplication.shared.applicationState == .active { await self.refresh(force: false) }
            }
        }
    }
}
