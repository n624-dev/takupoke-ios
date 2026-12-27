import SwiftUI

@MainActor
final class SyllabusModel: ObservableObject {
    @Published private(set) var current: SavedSyllabus?
    @Published private(set) var ready = false
    @Published private(set) var busy = false
    @Published private(set) var failed = false
    @Published private(set) var message: String?
    @Published private(set) var revisionConfirmation: DistributedRevisionConfirmation?
    private var generation = UUID()
    private let revisions = DistributedRevisionCoordinator()
    private let baseURL: URL
    private let network: () -> URLSession
    private let now: () -> TimeInterval
    /// Automatic checks before this time are left out.
    private var nextCheck: TimeInterval = 0
    private var file: URL?
    /// Set when saved data exists but cannot be read; it is not the same as data never downloaded.
    private(set) var storedReadWarning: String?
    private let directoryOverride: URL?

    init(directory: URL? = nil, network: (() -> URLSession)? = nil,
         now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         baseURL: URL = URL(string: "https://takupoke-api.n624.jp")!) {
        directoryOverride = directory
        self.network = network ?? { LinksModel.networkSession() }
        self.now = now
        self.baseURL = baseURL
    }

    private var installation: DistributedRevisionConfirmation.Installation? {
        current.map { .init(revision: $0.revision, acquiredAt: $0.fetchedAt) }
    }

    private func recordConfirmation(_ confirmation: DistributedRevisionConfirmation) {
        revisionConfirmation = confirmation
        confirmation.save(beside: file)
    }

    private struct FirstFormat: Decodable {
        struct Version: Decodable { let schemaVersion: Int }
        let data: Version
    }

    private let loader = SavedDataLoader<SavedRevisionFile<SavedSyllabus>>()
    private var retired = false

    func resumeAfterRetention() { retired = false }

    func beginLoading() {
        guard !ready, !retired, MappingModel.protectedDataAvailable else { return }
        loader.start(read: { [directoryOverride] in
            // The data of earlier versions lacks the teachers and is obtained again; it is not damaged.
            try SavedRevisionFile<SavedSyllabus>.discard(directory: directoryOverride, name: "Syllabus", where: { (old: FirstFormat) in
                old.data.schemaVersion == 1
            })
            return try SavedRevisionFile<SavedSyllabus>.read(directory: directoryOverride, name: "Syllabus",
                                                  maximumBytes: SyllabusData.maximumBytes + 64 * 1024) { saved in
                guard MappingRevisionResult.isValidRevision(saved.revision) else { throw SyllabusError.storage }
                _ = try saved.data.validated()
                return .init(revision: saved.revision, acquiredAt: saved.fetchedAt)
            }
        }) { [weak self] result in
            guard let self, !self.ready, !self.retired, MappingModel.protectedDataAvailable else { return }
            switch result {
            case .success(let snapshot):
                self.file = snapshot.file
                self.current = snapshot.current
                self.revisionConfirmation = snapshot.confirmation
                self.storedReadWarning = snapshot.invalid ? NSLocalizedString("保存済みのシラバスの科目データを読み込めませんでした。自動で取得し直します。", comment: "Status of the saved syllabus data and its update.") : nil
                self.failed = snapshot.invalid
                self.message = self.storedReadWarning
                self.ready = true
            case .failure:
                self.failed = true
                self.message = SyllabusError.storage.localizedDescription
            }
        }
    }

    func waitForLoad() async { await loader.wait() }

    func loadIfNeeded() {
        beginLoading()
        loader.finish()
    }

    /// Checks the distributed data and saves a newer one, at most once per interval unless the user asked for it.
    /// Several callers share one request.
    func refresh(force: Bool = false) async {
        let operation = generation
        if !ready {
            beginLoading()
            await waitForLoad()
        }
        guard operation == generation, ready, !retired, MappingModel.protectedDataAvailable, !Task.isCancelled,
              force || now() >= nextCheck || revisions.pendingWaiterCount > 0 else { return }
        _ = try? await revisions.value(installed: current?.revision, force: true) { [self] in
            let session = network()
            busy = true
            defer {
                session.invalidateAndCancel()
                if operation == generation { busy = false }
            }
            do {
                let service = SyllabusService(baseURL: baseURL, network: session)
                var replacement: SavedSyllabus?
                var available = current == nil
                if !available { available = try await service.revision(installed: current?.revision) != .unchanged }
                if available { replacement = try await service.download() }
                try Task.checkCancellation()
                guard operation == generation, !retired, MappingModel.protectedDataAvailable else { throw CancellationError() }
                try adopt(replacement)
                return .unchanged
            } catch {
                guard operation == generation, !Task.isCancelled, !(error is CancellationError) else { throw CancellationError() }
                report(error)
                throw error
            }
        }
    }

    private func adopt(_ replacement: SavedSyllabus?) throws {
        if let replacement {
            guard let file else { throw SyllabusError.storage }
            do { try JSONEncoder().encode(replacement).write(to: file, options: [.atomic, .completeFileProtection]) }
            catch { throw SyllabusError.storage }
            current = replacement
            if let installation { recordConfirmation(.init(adopted: installation, at: replacement.fetchedAt)) }
            message = NSLocalizedString("シラバスの科目データを更新しました。", comment: "Status of the saved syllabus data and its update.")
        } else {
            if let installation { recordConfirmation(.init(installation: installation, result: .unchanged, at: Date())) }
            message = NSLocalizedString("シラバスの科目データは最新です。", comment: "Status of the saved syllabus data and its update.")
        }
        nextCheck = now() + LinksFeed.interval
        storedReadWarning = nil
        failed = false
    }

    private func report(_ error: Error) {
        nextCheck = now() + LinksFeed.retryInterval
        if let installation { recordConfirmation(.init(failed: installation, previous: revisionConfirmation, at: Date())) }
        failed = true
        let description = (error as? BoundedHTTPResponse.Failure)?.errorDescription ??
            (error as? SyllabusError ?? .unavailable).localizedDescription
        message = storedReadWarning.map { String.localizedStringWithFormat(NSLocalizedString("%1$@\n%2$@", comment: "The saved-data warning on its own line before the update error."), $0, description) } ?? description
    }

    func resetForRetention() {
        retired = true
        loader.discard()
        generation = UUID(); current = nil; file = nil; ready = false; busy = false
        revisions.reset(); nextCheck = 0
        storedReadWarning = nil
        revisionConfirmation = nil
        failed = false; message = nil
    }
}
