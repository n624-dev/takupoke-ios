import SwiftUI

/// Keeps the syllabus of the one department in use. The saved data of another department stays until the
/// new one has arrived, but is never shown for it.
@MainActor
final class SyllabusDepartmentModel: ObservableObject {
    private struct Target: Equatable {
        let departmentID: String?
        let sampleDepartmentID: String?
        let schoolYear: Int
        init(_ scope: SyllabusScope) {
            departmentID = scope.departmentID; sampleDepartmentID = scope.sampleDepartmentID; schoolYear = scope.schoolYear
        }
    }

    @Published private(set) var current: SyllabusLibrary?
    /// Set when the class is not enough yet but a syllabus is distributed, so choosing it leads somewhere.
    @Published private(set) var distributed = false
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
    private let scope: @MainActor () -> SyllabusScope
    private let directoryOverride: URL?
    /// Automatic checks before this time are left out.
    private var nextCheck: TimeInterval = 0
    private var target: Target?
    /// A revision for another school year that did not replace data still in use.
    private var passedRevision: String?
    private var file: URL?
    private var storedReadWarning: String?
    private var retired = false
    private var writing: Task<Void, Error>?
    private let loader = SavedDataLoader<SavedRevisionFile<SavedSyllabusDepartment>>()
    private var searchPreparation: (libraryID: String, task: Task<SyllabusSearchIndex, Error>)?

    /// Inside the folder of the other syllabus data, which is deleted at the end of each half year.
    private nonisolated static let folder = "Syllabus/Department"
    private nonisolated static let stagedPrefix = "download-"

    init(directory: URL? = nil, network: (() -> URLSession)? = nil,
         now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
         baseURL: URL = URL(string: "https://takupoke-api.n624.jp")!,
         scope: @escaping @MainActor () -> SyllabusScope = { SyllabusScope.current() }) {
        directoryOverride = directory
        self.network = network ?? { LinksModel.networkSession() }
        self.now = now
        self.baseURL = baseURL
        self.scope = scope
    }

    /// The syllabus to show, or `nil` when this department and school year have none on the device.
    func library(for scope: SyllabusScope) -> SyllabusLibrary? {
        guard let current, current.belongs(to: scope.departmentID, schoolYear: scope.schoolYear) else { return nil }
        return current
    }

    func resumeAfterRetention() { retired = false }

    func beginLoading() {
        guard !ready, !retired, MappingModel.protectedDataAvailable else { return }
        loader.start(read: { [directoryOverride] in
            let snapshot = try SavedRevisionFile<SavedSyllabusDepartment>.read(
                directory: directoryOverride, name: Self.folder,
                maximumBytes: SyllabusDepartmentData.maximumBytes + 64 * 1024) { saved in
                guard MappingRevisionResult.isValidRevision(saved.revision) else { throw SyllabusError.storage }
                _ = try saved.data.validated()
                return .init(revision: saved.revision, acquiredAt: saved.fetchedAt)
            }
            // A write that iOS interrupted leaves its own file.
            let folder = snapshot.file.deletingLastPathComponent()
            let items = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
            for item in items where item.lastPathComponent.hasPrefix(Self.stagedPrefix) { try? FileManager.default.removeItem(at: item) }
            return snapshot
        }) { [weak self] result in
            guard let self, !self.ready, !self.retired, MappingModel.protectedDataAvailable else { return }
            switch result {
            case .success(let snapshot):
                self.file = snapshot.file
                self.current = snapshot.current.map { SyllabusLibrary($0) }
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

    /// Checks the syllabus of the department in use and saves a newer one, at most once per interval unless
    /// the user asked for it. A changed class, department or school year is checked at once.
    func refresh(force: Bool = false) async {
        if !ready {
            beginLoading()
            await waitForLoad()
        }
        guard ready, !retired, MappingModel.protectedDataAvailable, !Task.isCancelled else { return }
        follow(Target(scope()))
        guard let target, force || now() >= nextCheck || revisions.pendingWaiterCount > 0 else { return }
        let operation = generation
        _ = try? await revisions.value(installed: nil, force: true) { [self] in
            let session = network()
            busy = true
            defer {
                session.invalidateAndCancel()
                if operation == generation { busy = false }
            }
            do {
                try await update(target, service: SyllabusDepartmentService(baseURL: baseURL, network: session), operation: operation)
                return .unchanged
            } catch {
                guard operation == generation, !Task.isCancelled, !(error is CancellationError) else { throw CancellationError() }
                report(error, target: target)
                throw error
            }
        }
    }

    /// An answer for the department before belongs to another generation and is dropped.
    private func follow(_ next: Target) {
        guard next != target else { return }
        generation = UUID()
        revisions.reset()
        target = next
        nextCheck = 0
        passedRevision = nil
        busy = false
        distributed = false
        failed = storedReadWarning != nil
        message = storedReadWarning
    }

    private func checkOperation(_ operation: UUID) throws {
        try Task.checkCancellation()
        guard operation == generation, !retired, MappingModel.protectedDataAvailable else { throw CancellationError() }
    }

    private func update(_ target: Target, service: SyllabusDepartmentService, operation: UUID) async throws {
        do {
            guard let departmentID = target.departmentID else {
                // The data itself is obtained once the department is known.
                if let sample = target.sampleDepartmentID {
                    _ = try await service.revision(departmentID: sample, installed: nil)
                    try checkOperation(operation)
                    distributed = true
                }
                finishCheck()
                return
            }
            if let current, current.saved.data.departmentId == departmentID {
                let result = try await service.revision(departmentID: departmentID, installed: passedRevision ?? current.saved.revision)
                try checkOperation(operation)
                if result == .unchanged { confirmCurrent(); return }
            }
            let download = try await service.download(departmentID: departmentID)
            try checkOperation(operation)
            if let current, current.belongs(to: departmentID, schoolYear: target.schoolYear),
               !download.library.belongs(to: departmentID, schoolYear: target.schoolYear) {
                passedRevision = download.library.saved.revision
                confirmCurrent()
                return
            }
            try await save(download, operation: operation)
        } catch is SyllabusDepartmentService.NotDistributed {
            try checkOperation(operation)
            distributed = false
            finishCheck()
        }
    }

    private func save(_ download: SyllabusDepartmentService.Download, operation: UUID) async throws {
        guard let file else { throw SyllabusError.storage }
        let staged = file.deletingLastPathComponent().appendingPathComponent(Self.stagedPrefix + UUID().uuidString)
        let task = Task.detached(priority: .userInitiated) {
            try download.bytes.write(to: staged, options: [.completeFileProtection])
        }
        writing = task
        do {
            do { try await task.value } catch { throw SyllabusError.storage }
            // The half year or the department may have changed during the write.
            try checkOperation(operation)
            guard rename(staged.path, file.path) == 0 else { throw SyllabusError.storage }
        } catch {
            try? FileManager.default.removeItem(at: staged)
            throw error
        }
        let saved = download.library.saved
        current = download.library
        passedRevision = nil
        storedReadWarning = nil
        record(.init(adopted: .init(revision: saved.revision, acquiredAt: saved.fetchedAt), at: saved.fetchedAt))
        finishCheck(NSLocalizedString("シラバスの科目データを更新しました。", comment: "Status of the saved syllabus data and its update."))
    }

    private var installation: DistributedRevisionConfirmation.Installation? {
        current.map { .init(revision: $0.saved.revision, acquiredAt: $0.saved.fetchedAt) }
    }

    private func record(_ confirmation: DistributedRevisionConfirmation) {
        revisionConfirmation = confirmation
        confirmation.save(beside: file)
    }

    private func confirmCurrent() {
        if let installation { record(.init(installation: installation, result: .unchanged, at: Date())) }
        finishCheck(NSLocalizedString("シラバスの科目データは最新です。", comment: "Status of the saved syllabus data and its update."))
    }

    private func finishCheck(_ text: String? = nil) {
        nextCheck = now() + LinksFeed.interval
        failed = storedReadWarning != nil
        message = storedReadWarning ?? text
    }

    private func report(_ error: Error, target: Target) {
        nextCheck = now() + LinksFeed.retryInterval
        // Without a department nothing was to be obtained, so there is no failure to show.
        guard let departmentID = target.departmentID else { return }
        if let installation, current?.saved.data.departmentId == departmentID {
            record(.init(failed: installation, previous: revisionConfirmation, at: Date()))
        }
        failed = true
        let description = (error as? BoundedHTTPResponse.Failure)?.errorDescription ??
            (error as? SyllabusError ?? .unavailable).localizedDescription
        message = storedReadWarning.map { String.localizedStringWithFormat(NSLocalizedString("%1$@\n%2$@", comment: "The saved-data warning on its own line before the update error."), $0, description) } ?? description
    }

    /// `nil` when a newer search replaced this one. The texts are prepared at the first search.
    func search(normalizedQuery: String, in library: SyllabusLibrary) async -> [SyllabusEntry]? {
        guard !normalizedQuery.isEmpty, !Task.isCancelled else { return nil }
        if searchPreparation?.libraryID != library.id {
            searchPreparation?.task.cancel()
            searchPreparation = (library.id, Task.detached(priority: .userInitiated) { try SyllabusSearchIndex(library.entries) })
        }
        guard let index = try? await searchPreparation?.task.value, !Task.isCancelled else { return nil }
        let task = Task.detached(priority: .userInitiated) { try index.search(normalizedQuery: normalizedQuery) }
        return await withTaskCancellationHandler {
            guard let results = try? await task.value, !Task.isCancelled else { return nil }
            return results
        } onCancel: { task.cancel() }
    }

    func resetForRetention() {
        retired = true
        loader.discard()
        generation = UUID(); current = nil; file = nil; ready = false; busy = false
        revisions.reset(); nextCheck = 0; target = nil; passedRevision = nil; distributed = false
        searchPreparation?.task.cancel(); searchPreparation = nil
        storedReadWarning = nil
        revisionConfirmation = nil
        failed = false; message = nil
    }

    /// Returns once no write can still add a file to the folder that is being deleted.
    func closeForRetention() async {
        resetForRetention()
        _ = await writing?.result
        writing = nil
    }
}

extension SyllabusScope {
    /// What the settings and today's school year say now.
    static func current() -> Self {
        let defaults = UserDefaults.standard
        return .init(setting: defaults.string(forKey: SyllabusLinkPolicy.storageKey) ?? "",
                     selectedClasses: defaults.string(forKey: "timetableSelectedClasses") ?? "",
                     schoolYear: SchoolDate.today().schoolYear)
    }
}
