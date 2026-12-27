import Foundation
import SwiftUI

/// The saved list of one audience and its updates. Nothing here signs in or opens a browser.
@MainActor
final class LinksFeed {
    struct State: Equatable {
        var saved: SavedLinks?
        var busy = false
        var failed = false
        /// The last check was not made on the school network. The saved links stay in use.
        var outsideSchoolNetwork = false
        var message: String?
        var confirmation: DistributedRevisionConfirmation?
    }

    let access: LinkAccess
    private(set) var state = State() { didSet { if state != oldValue { changed() } } }
    private let baseURL: URL
    private let network: () -> URLSession
    private let changed: () -> Void
    private let now: () -> TimeInterval
    private let revisions = DistributedRevisionCoordinator()
    private var store: LinksStore?
    private var generation = UUID()
    private var storedReadWarning: String?
    /// Automatic checks before this time are left out.
    private var nextCheck: TimeInterval = 0
    static let interval: TimeInterval = 300
    static let retryInterval: TimeInterval = 60
    var pendingWaiterCount: Int { revisions.pendingWaiterCount }

    init(access: LinkAccess, baseURL: URL, network: @escaping () -> URLSession, now: @escaping () -> TimeInterval,
         changed: @escaping () -> Void) {
        self.access = access; self.baseURL = baseURL; self.network = network; self.now = now; self.changed = changed
    }

    struct Snapshot: Sendable {
        let store: LinksStore
        let saved: SavedLinks?
        let readFailed: Bool
        let confirmation: DistributedRevisionConfirmation?
    }

    nonisolated static func read(_ root: URL, access: LinkAccess) throws -> Snapshot {
        let store = try LinksStore(root: root, access: access)
        do {
            let saved = try store.load()
            let confirmation = saved.flatMap {
                DistributedRevisionConfirmation.load(beside: store.file, installation: .init(revision: $0.revision, acquiredAt: $0.checkedAt))
            }
            return Snapshot(store: store, saved: saved, readFailed: false, confirmation: confirmation)
        } catch {
            return Snapshot(store: store, saved: nil, readFailed: true, confirmation: nil)
        }
    }

    func open(_ snapshot: Snapshot) {
        store = snapshot.store
        storedReadWarning = snapshot.readFailed
            ? NSLocalizedString("保存済みの一覧を読み込めませんでした。更新を試してください。", comment: "Visible message about link data or preferences.") : nil
        state = State(saved: snapshot.saved, failed: snapshot.readFailed, message: storedReadWarning, confirmation: snapshot.confirmation)
    }

    private var installation: DistributedRevisionConfirmation.Installation? {
        state.saved.map { .init(revision: $0.revision, acquiredAt: $0.checkedAt) }
    }

    private func record(_ confirmation: DistributedRevisionConfirmation, in next: inout State) {
        next.confirmation = confirmation
        confirmation.save(beside: store?.file)
    }

    /// Checks the distributed list and saves a newer one. Several callers share one request, and each ends only its own wait.
    func refresh(force: Bool) async {
        guard store != nil, !Task.isCancelled, force || now() >= nextCheck || revisions.pendingWaiterCount > 0 else { return }
        _ = try? await revisions.value(installed: state.saved?.revision, force: true) { [self] in
            let operation = generation, session = network()
            state.busy = true
            defer {
                session.invalidateAndCancel()
                if operation == generation { state.busy = false }
            }
            do {
                let replacement = try await newerList(using: session)
                try Task.checkCancellation()
                guard operation == generation, let store else { throw CancellationError() }
                adopt(replacement, in: store)
                return .unchanged
            } catch {
                guard operation == generation, !Task.isCancelled, !(error is CancellationError) else { throw CancellationError() }
                report(error)
                throw error
            }
        }
    }

    /// nil when the saved list is the distributed one.
    private func newerList(using session: URLSession) async throws -> SavedLinks? {
        // A list without a revision, from an earlier version, is always replaced.
        if let installed = state.saved?.revision {
            let result = try await MappingService(baseURL: baseURL, network: session).checkRevision(installed: installed,
                path: access.path + "/revision", refusalMaximum: Self.refusalMaximum, failure: LinksResponse.failure)
            if result == .unchanged { return nil }
        }
        var request = URLRequest(url: baseURL.appendingPathComponent(access.path))
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await BoundedHTTPResponse.read(request, using: session, maximum: LinksPayload.maximumBytes,
                                                                    refusalMaximum: Self.refusalMaximum)
        guard response.statusCode == 200 else { throw LinksResponse.failure(status: response.statusCode, data: data) }
        guard let revision = response.value(forHTTPHeaderField: "X-Links-Revision"),
              MappingRevisionResult.isValidRevision(revision) else { throw LinksError.invalidResponse }
        var replacement = try LinksResponse.decode(status: 200, data: data,
            receivedETag: response.value(forHTTPHeaderField: "ETag"), saved: nil)
        guard replacement.payload.access == access else { throw LinksError.invalidResponse }
        replacement.revision = revision
        return replacement
    }
    private static let refusalMaximum = 4096

    private func adopt(_ replacement: SavedLinks?, in store: LinksStore) {
        nextCheck = now() + Self.interval
        var next = state
        if let replacement {
            do { try store.save(replacement) } catch { report(LinksError.storage); return }
            next.saved = replacement
            record(.init(adopted: .init(revision: replacement.revision, acquiredAt: replacement.checkedAt), at: replacement.checkedAt), in: &next)
            next.message = NSLocalizedString("一覧を更新しました。", comment: "Visible message about link data or preferences.")
        } else {
            if let installation { record(.init(installation: installation, result: .unchanged, at: Date()), in: &next) }
            next.message = NSLocalizedString("一覧は最新です。", comment: "Visible message about link data or preferences.")
        }
        storedReadWarning = nil
        next.failed = false
        next.outsideSchoolNetwork = false
        state = next
    }

    private func report(_ error: Error) {
        nextCheck = now() + Self.retryInterval
        var next = state
        if case LinksError.outsideSchoolNetwork = error {
            // Expected away from school. What was saved there stays as it is.
            next.outsideSchoolNetwork = true
            next.failed = storedReadWarning != nil
            next.message = storedReadWarning ?? LinksError.outsideSchoolNetwork.localizedDescription
            state = next
            return
        }
        if let installation { record(.init(failed: installation, previous: state.confirmation, at: Date()), in: &next) }
        let description = (error as? BoundedHTTPResponse.Failure)?.errorDescription ?? (error as? LinksError ?? .unavailable).localizedDescription
        let updateFailure = state.saved != nil
            ? String.localizedStringWithFormat(NSLocalizedString("%@ 保存済みの一覧を表示しています。", comment: "Update error followed by confirmation that the previously saved data is still in use."), description)
            : description
        next.failed = true
        next.outsideSchoolNetwork = false
        next.message = storedReadWarning.map { String.localizedStringWithFormat(NSLocalizedString("%1$@\n%2$@", comment: "The saved-data warning on its own line before the update error."), $0, updateFailure) } ?? updateFailure
        state = next
    }

    func reset() {
        generation = UUID()
        revisions.reset()
        store = nil; storedReadWarning = nil; nextCheck = 0
        state = State()
    }
}

/// The links of both audiences as one list, with the user's own settings for them.
@MainActor
final class LinksModel: ObservableObject {
    /// The state of each list, for the screens that show how it was obtained.
    @Published private(set) var feeds: [LinkAccess: LinksFeed.State] = [:]
    @Published private(set) var categories: [LinkCategory] = [] {
        didSet {
            searchPreparation?.cancel()
            searchPreparation = nil
            searchRevision = UUID()
        }
    }
    @Published private(set) var preferences = LinkPreferences()
    @Published private(set) var ready = false
    @Published private(set) var preferencesReady = true
    /// The place where the lists are saved cannot be opened.
    @Published private(set) var storageMessage: String?
    @Published private(set) var preferencesError: String?

    private let preferencesStore: LinkPreferencesStore
    private let storeRoot: URL?
    private var everyone: LinksFeed!
    private var campus: LinksFeed!
    private var generation = UUID()
    private var searchPreparation: Task<LinkSearch.Index, Error>?
    private(set) var searchRevision = UUID()
    var pendingRevisionWaiters: Int { everyone.pendingWaiterCount }

    init(preferencesStore: LinkPreferencesStore = LinkPreferencesStore(), storeRoot: URL? = nil,
         network: (() -> URLSession)? = nil, now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         baseURL: URL = URL(string: "https://takupoke-api.n624.jp")!) {
        self.preferencesStore = preferencesStore
        self.storeRoot = storeRoot
        func feed(_ access: LinkAccess) -> LinksFeed {
            LinksFeed(access: access, baseURL: baseURL, network: network ?? { Self.networkSession() }, now: now) { [weak self] in
                self?.publish(access)
            }
        }
        everyone = feed(.everyone)
        campus = feed(.campus)
    }

    private func publish(_ access: LinkAccess) {
        let state = (access == .everyone ? everyone : campus).state
        let replaced = feeds[access]?.saved != state.saved
        feeds[access] = state
        guard replaced else { return }
        let merged = LinksPayload.merged([LinkAccess.everyone, .campus].map { feeds[$0]?.saved?.payload.categories ?? [] })
        if merged != categories { categories = merged }
    }

    /// Whether any list was ever saved.
    var acquired: Bool { feeds.values.contains { $0.saved != nil } }
    var busy: Bool { feeds.values.contains(where: \.busy) }
    /// The campus-only list cannot be updated away from school, so only the public one tells of a failed update.
    var failed: Bool { message != nil }
    /// What needs attention; nil in normal use.
    var message: String? {
        if let storageMessage { return storageMessage }
        guard let state = feeds[.everyone], state.failed else { return nil }
        return state.message
    }
    var revisionConfirmation: DistributedRevisionConfirmation? { feeds[.everyone]?.confirmation }
    /// The campus-only links were never obtained, and the last check was not made at school.
    var needsSchoolNetwork: Bool {
        guard let state = feeds[.campus] else { return false }
        return state.saved == nil && state.outsideSchoolNetwork
    }
    /// The campus-only links were never obtained, and the last check failed for another reason.
    var campusUnavailable: Bool {
        guard let state = feeds[.campus] else { return false }
        return state.saved == nil && state.failed && !state.outsideSchoolNetwork
    }

    var visibleFavorites: [LinkItem] {
        categories.flatMap(\.buttons).filter { $0.visible && !isHidden($0.id) && isFavorite($0.id) }
    }

    var visibleRecommendations: [LinkItem] {
        LinksPayload.recommendations(in: categories, hiddenIDs: preferences.hiddenIDs)
    }

    func search(normalizedQuery: String, revision: UUID, excluding hidden: Set<String>) async -> [LinkSearch.Hit]? {
        guard revision == searchRevision, !normalizedQuery.isEmpty, !Task.isCancelled else { return nil }
        if searchPreparation == nil {
            let categories = self.categories
            searchPreparation = Task.detached(priority:.userInitiated) { try LinkSearch.Index(categories:categories) }
        }
        guard let index = try? await searchPreparation?.value, revision == searchRevision, !Task.isCancelled else { return nil }
        let task = Task.detached(priority:.userInitiated) {
            try index.search(normalizedQuery:normalizedQuery,excluding:hidden)
        }
        return await withTaskCancellationHandler {
            guard let results = try? await task.value, revision == searchRevision, !Task.isCancelled else { return nil }
            return results
        } onCancel: { task.cancel() }
    }

    private let loader = SavedDataLoader<[LinksFeed.Snapshot]>()

    nonisolated private static func read(_ storeRoot: URL?) throws -> [LinksFeed.Snapshot] {
        let base = try storeRoot ?? FileManager.default.url(for: .applicationSupportDirectory,
                                               in: .userDomainMask, appropriateFor: nil, create: true)
        let root = base.appendingPathComponent("LinksAPI", isDirectory: true)
        return try [LinkAccess.everyone, .campus].map { try LinksFeed.read(root, access: $0) }
    }

    /// The saved lists are decoded and validated on the loader's queue, as the other saved data is.
    private func beginLoading() {
        guard !ready else {
            if !preferencesReady { reloadPreferences() }
            return
        }
        loader.start(read: { [storeRoot] in try Self.read(storeRoot) }) { [weak self] result in
            guard let self, !self.ready else { return }
            switch result {
            case .success(let snapshots):
                for snapshot in snapshots { (snapshot.store.access == .everyone ? self.everyone : self.campus).open(snapshot) }
                self.storageMessage = nil
                self.reloadPreferences()
                self.ready = true
            case .failure:
                self.storageMessage = NSLocalizedString("一覧の保存先を開けませんでした。再試行してください。", comment: "Visible message about link data or preferences.")
            }
        }
    }

    func loadIfNeeded() {
        beginLoading()
        loader.finish()
    }

    func reloadPreferences() {
        do {
            preferences = try preferencesStore.load()
            preferencesReady = true
            preferencesError = nil
        } catch {
            if let recovered = try? preferencesStore.recoverReadableValues() {
                preferences = recovered
                preferencesReady = true
                preferencesError = NSLocalizedString("読み取れた一覧設定を引き継ぎ、元の設定を端末に保全しました。", comment: "Visible message about link data or preferences.")
                return
            }
            preferencesReady = false
            preferencesError = NSLocalizedString("一覧の設定を読み込めませんでした。保存済みの設定は変更していません。", comment: "Visible message about link data or preferences.")
        }
    }

    /// Updates both lists in the background, at most once per interval unless the user asked for it.
    func refresh(force: Bool = false) async {
        guard !Task.isCancelled else { return }
        let operation = generation
        beginLoading()
        await loader.wait()
        guard operation == generation, !Task.isCancelled, ready else { return }
        async let everyone: Void = self.everyone.refresh(force: force)
        async let campus: Void = self.campus.refresh(force: force)
        _ = await (everyone, campus)
    }

    func resetForRetention() {
        generation = UUID()
        loader.discard()
        everyone.reset()
        campus.reset()
        ready = false
        storageMessage = nil
    }

    static func networkSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil; config.httpCookieStorage = nil; config.httpShouldSetCookies = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 20
        return URLSession(configuration: config)
    }

    func isFavorite(_ id: String) -> Bool { preferences.favoriteIDs.contains(id) }
    func isHidden(_ id: String) -> Bool { preferences.hiddenIDs.contains(id) }
    func color(for item: LinkItem) -> String {
        guard let color = preferences.colorOverrides[item.id], LinksPayload.colors.contains(color) else { return item.displayColor }
        return color
    }

    func toggleFavorite(_ id: String) {
        changePreferences { draft in
            if !draft.favoriteIDs.insert(id).inserted { draft.favoriteIDs.remove(id) }
        }
    }

    func hide(_ id: String) { changePreferences { _ = $0.hiddenIDs.insert(id) } }
    func restore(_ id: String) { changePreferences { _ = $0.hiddenIDs.remove(id) } }

    func setColor(_ color: String?, for id: String) {
        changePreferences { draft in
            if let color, LinksPayload.colors.contains(color) { draft.colorOverrides[id] = color }
            else { draft.colorOverrides.removeValue(forKey: id) }
        }
    }

    private func changePreferences(_ edit: (inout LinkPreferences) -> Void) {
        guard preferencesReady else { return }
        var draft = preferences
        edit(&draft)
        do {
            try preferencesStore.save(draft)
            preferences = draft
            preferencesError = nil
        } catch {
            preferencesError = NSLocalizedString("一覧の設定を保存できませんでした。保存済みの設定は変更していません。", comment: "Visible message about link data or preferences.")
        }
    }
}
