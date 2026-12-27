import SwiftUI

@MainActor
final class TimetableTimesModel: ObservableObject {
    @Published private(set) var current: SavedTimetableTimes?
    @Published private(set) var updateAvailable = false
    @Published private(set) var ready = false
    @Published private(set) var busy = false
    @Published private(set) var failed = false
    @Published private(set) var message: String?
    @Published private(set) var revisionConfirmation: DistributedRevisionConfirmation?
    private var generation = UUID()
    private let revisions = DistributedRevisionCoordinator()
    private var revisionBusyOwner: UUID?
    private let baseURL: URL
    private var file: URL?
    private var storedReadWarning: String?
    private let directoryOverride: URL?

    init(directory: URL? = nil, baseURL: URL = URL(string: "https://takupoke-api.n624.jp")!) {
        directoryOverride = directory
        self.baseURL = baseURL
    }

    private var installation: DistributedRevisionConfirmation.Installation? {
        current.map { .init(revision: $0.revision, acquiredAt: $0.fetchedAt) }
    }

    private func recordConfirmation(_ confirmation: DistributedRevisionConfirmation) {
        revisionConfirmation = confirmation
        confirmation.save(beside: file)
    }

    private let loader = SavedDataLoader<SavedRevisionFile<SavedTimetableTimes>>()
    private var retired = false

    func resumeAfterRetention() { retired = false }

    func beginLoading() {
        guard !ready, !retired, MappingModel.protectedDataAvailable else { return }
        loader.start(read: { [directoryOverride] in
            try SavedRevisionFile<SavedTimetableTimes>.read(directory: directoryOverride, name: "TimetableTimes",
                                                  maximumBytes: 132 * 1024) { saved in
                guard MappingRevisionResult.isValidRevision(saved.revision) else { throw TimetableTimesError.storage }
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
                self.updateAvailable = snapshot.confirmation?.hasNewerRevision == true
                self.storedReadWarning = snapshot.invalid ? NSLocalizedString("保存済みの授業時刻を読み込めませんでした。学校アカウントで取得し直してください。", comment: "Status of the saved Lesson Times and their update.") : nil
                self.failed = snapshot.invalid
                self.message = self.storedReadWarning
                self.ready = true
            case .failure:
                self.report(TimetableTimesError.storage)
            }
        }
    }

    func waitForLoad() async { await loader.wait() }

    func loadIfNeeded() {
        beginLoading()
        loader.finish()
    }

    func revision(using suppliedNetwork: URLSession? = nil) async throws -> MappingRevisionResult {
        let operation = generation
        if !ready {
            beginLoading()
            await waitForLoad()
        }
        guard operation == generation, !retired, MappingModel.protectedDataAvailable, !Task.isCancelled else { throw CancellationError() }
        guard ready else { throw TimetableTimesError.storage }
        let inspected = installation
        return try await revisions.value(installed: inspected?.revision, force: true) { [self] in
            guard operation == generation, installation == inspected else { throw CancellationError() }
            let network = suppliedNetwork ?? LinksModel.networkSession()
            let owner = UUID()
            revisionBusyOwner = owner; busy = true
            defer {
                if suppliedNetwork == nil { network.invalidateAndCancel() }
                if revisionBusyOwner == owner { revisionBusyOwner = nil; busy = false }
            }
            let result: MappingRevisionResult
            do {
                result = try await TimetableTimesService(baseURL: baseURL, network: network).revision(installed: inspected?.revision)
                try Task.checkCancellation()
                guard operation == generation, installation == inspected else { throw CancellationError() }
            } catch {
                guard !Task.isCancelled, !(error is CancellationError),
                      operation == generation, installation == inspected else { throw CancellationError() }
                if let inspected { recordConfirmation(.init(failed: inspected, previous: revisionConfirmation, at: Date())) }
                throw error
            }
            if let inspected { recordConfirmation(.init(installation: inspected, result: result, at: Date())) }
            updateAvailable = result != .unchanged
            failed = storedReadWarning != nil
            message = storedReadWarning ?? (updateAvailable ? nil : NSLocalizedString("授業時刻は最新です。", comment: "Status of the saved Lesson Times and their update."))
            return result
        }
    }

    func check() async {
        guard !Task.isCancelled else { return }
        let operation = generation
        do { _ = try await revision() }
        catch {
            if !Task.isCancelled, !(error is CancellationError), operation == generation {
                report(error, checkingRevision: true)
            }
        }
    }

    func download(token: String, revision: String, network: URLSession) async throws {
        guard let file else { throw TimetableTimesError.storage }
        let operation = generation
        let saved = try await TimetableTimesService(baseURL: baseURL, network: network).download(token: token, revision: revision)
        try Task.checkCancellation()
        guard operation == generation else { throw CancellationError() }
        do {
            try JSONEncoder().encode(saved).write(to: file, options: [.atomic, .completeFileProtection])
        } catch { throw TimetableTimesError.storage }
        storedReadWarning = nil
        revisions.reset()
        current = saved; updateAvailable = false; failed = false; message = NSLocalizedString("授業時刻を更新しました。", comment: "Status of the saved Lesson Times and their update.")
        if let installation { recordConfirmation(.init(adopted: installation, at: saved.fetchedAt)) }
    }

    func report(_ error: Error, checkingRevision: Bool = false) {
        guard !(error is CancellationError) else { return }
        failed = true
        let warning = storedReadWarning
        let description = (error as? BoundedHTTPResponse.Failure)?.errorDescription ??
            (error as? MappingError)?.authenticationFailureDescription ??
            (error as? TimetableTimesError)?.localizedDescription ??
            (checkingRevision ? NSLocalizedString("授業時刻の更新を確認できませんでした。", comment: "Status of the saved Lesson Times and their update.") : TimetableTimesError.unavailable.localizedDescription)
        message = warning.map { String.localizedStringWithFormat(NSLocalizedString("%1$@\n%2$@", comment: "The saved-data warning on its own line before the update error."), $0, description) } ?? description
    }

    func resetForRetention() {
        retired = true
        loader.discard()
        generation = UUID(); current = nil; file = nil; ready = false; busy = false
        revisions.reset(); revisionBusyOwner = nil
        storedReadWarning = nil
        revisionConfirmation = nil
        updateAvailable = false; failed = false; message = nil
    }
}
