import SwiftUI

@MainActor
final class SyllabusModel: ObservableObject {
    @Published private(set) var current: SavedSyllabus?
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
    /// Set when saved data exists but cannot be read; it is not the same as data never downloaded.
    private(set) var storedReadWarning: String?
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

    func loadIfNeeded() {
        guard !ready else { return }
        do {
            let directory: URL
            if let directoryOverride { directory = directoryOverride }
            else {
                let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
                directory = base.appendingPathComponent("Syllabus", isDirectory: true)
            }
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            #if os(iOS)
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: directory.path)
            #endif
            var protectedDirectory = directory
            var values = URLResourceValues(); values.isExcludedFromBackup = true
            try protectedDirectory.setResourceValues(values)
            let file = directory.appendingPathComponent("current.json")
            // An unreadable cache must not prevent a user-requested replacement.
            // Directory setup failures still leave the model unavailable.
            if FileManager.default.fileExists(atPath: file.path) {
                do {
                    guard let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= SyllabusData.maximumBytes + 64 * 1024 else { throw SyllabusError.storage }
                    let saved = try JSONDecoder().decode(SavedSyllabus.self, from: Data(contentsOf: file))
                    guard MappingPackage.validRevision(saved.revision) else { throw SyllabusError.storage }
                    _ = try saved.data.validated()
                    current = saved
                } catch {
                    storedReadWarning = NSLocalizedString("保存済みのシラバスの科目データを読み込めませんでした。学校アカウントで取得し直してください。", comment: "Status of the saved syllabus data and its update.")
                }
            }
            self.file = file
            if let installation {
                revisionConfirmation = .load(beside: file, installation: installation)
                updateAvailable = revisionConfirmation?.hasNewerRevision == true
            }
            failed = storedReadWarning != nil
            message = storedReadWarning
            ready = true
        } catch { report(SyllabusError.storage) }
    }

    func revision(using suppliedNetwork: URLSession? = nil) async throws -> MappingRevisionResult {
        loadIfNeeded()
        guard ready else { throw SyllabusError.storage }
        let operation = generation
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
                result = try await SyllabusService(baseURL: baseURL, network: network).revision(installed: inspected?.revision)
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
            message = storedReadWarning ?? (updateAvailable ? nil : NSLocalizedString("シラバスの科目データは最新です。", comment: "Status of the saved syllabus data and its update."))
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
        guard let file else { throw SyllabusError.storage }
        let operation = generation
        let saved = try await SyllabusService(baseURL: baseURL, network: network).download(token: token, revision: revision)
        try Task.checkCancellation()
        guard operation == generation else { throw CancellationError() }
        do {
            try JSONEncoder().encode(saved).write(to: file, options: [.atomic, .completeFileProtection])
        } catch { throw SyllabusError.storage }
        storedReadWarning = nil
        revisions.reset()
        current = saved; updateAvailable = false; failed = false; message = NSLocalizedString("シラバスの科目データを更新しました。", comment: "Status of the saved syllabus data and its update.")
        if let installation { recordConfirmation(.init(adopted: installation, at: saved.fetchedAt)) }
    }

    func report(_ error: Error, checkingRevision: Bool = false) {
        guard !(error is CancellationError) else { return }
        failed = true
        let warning = storedReadWarning
        let description = (error as? BoundedHTTPResponse.Failure)?.errorDescription ??
            (error as? MappingError)?.authenticationFailureDescription ??
            (error as? SyllabusError)?.localizedDescription ??
            (checkingRevision ? NSLocalizedString("シラバスの科目データの更新を確認できませんでした。", comment: "Status of the saved syllabus data and its update.") : SyllabusError.unavailable.localizedDescription)
        message = warning.map { String.localizedStringWithFormat(NSLocalizedString("%1$@\n%2$@", comment: "The saved-data warning on its own line before the update error."), $0, description) } ?? description
    }

    func resetForRetention() {
        generation = UUID(); current = nil; file = nil; ready = false; busy = false
        revisions.reset(); revisionBusyOwner = nil
        storedReadWarning = nil
        revisionConfirmation = nil
        updateAvailable = false; failed = false; message = nil
    }
}
