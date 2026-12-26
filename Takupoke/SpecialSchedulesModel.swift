import Combine
import Foundation
import SwiftUI

/// Written only by the serial import worker, then read once on the main queue.
final class SpecialDiagnosticCapture {
    var report: String?
    var positionsReport: String?
    var failure: PDFParseError?
    var store: SpecialScheduleStore?
    var recoveryPages: [RecoveryReadPage]?
    var evidenceStoredName: String?
    var evidenceDigest: String?
}

@MainActor
final class SpecialSchedulesModel: ObservableObject {
    @Published private(set) var records: [SpecialScheduleKind: SpecialScheduleRecord] = [:] {
        didSet {
            let next = records.values.map(\.analysis).sorted { $0.kind.rawValue < $1.kind.rawValue }
            if scheduleAnalyses != next { scheduleAnalyses = next; scheduleGeneration = UUID() }
        }
    }
    private(set) var scheduleAnalyses = [SpecialScheduleAnalysis]()
    private(set) var scheduleGeneration = UUID()
    @Published private(set) var sources: [SpecialScheduleKind: SpecialScheduleSource] = [:]
    @Published private(set) var acquisitionAttempts: [SpecialScheduleKind: AcquisitionAttempt] = [:]
    @Published private(set) var urls: [SpecialScheduleKind: URL] = [:]
    @Published private(set) var analysisPDFURLs: [SpecialScheduleKind: URL] = [:]
    @Published private(set) var ready = false
    @Published private(set) var busy = false
    @Published private(set) var message: String?
    @Published private(set) var wasPartiallyRecovered = false
    @Published private(set) var failed = false
    @Published private(set) var lastOperationUsedPipeline = false
    private var pendingPipelineRequest: FilePipeline.Request?
    @Published private(set) var cancellationRequested = false
    @Published private(set) var lastOperationWasCancelled = false
    private(set) var rejectedRecoveryKinds = Set<SpecialScheduleKind>()
    @Published private(set) var returnPositionsReport: String?
    @Published var fullReadReports: [SpecialScheduleKind: String] = [:]

    private let queue = DispatchQueue(label: "io.github.n624dev.takupoke.special-schedules", qos: .userInitiated)
    private var recoveryCaptures: [SpecialScheduleKind: (String, [RecoveryReadPage])] = [:]
    private var store: SpecialScheduleStore?
    private var retired = false
    /// Whether the user has left the app since the automatic checks last ran.
    var leftApp = true
    private var generation = UUID()
    private var control: AcquisitionControl?
    private var backgroundRefreshID: UUID?
    var pendingManualRefresh = Set<SpecialScheduleKind>()
    var pendingManualChecks = Set<SpecialScheduleKind>()
    /// The operation each manual update check last started per file, so a check knows which
    /// pipeline requests are its own (#237). A re-download or selection is not recorded here.
    private(set) var checkOperations: [FileRefreshDiagnostics.Source: (id: UUID, startedAt: Date)] = [:]
    /// Makes the running operation skip these files if it has not reached them yet.
    func skipInCurrentOperation(_ sources: Set<FileRefreshDiagnostics.Source>) {
        guard busy, !sources.isEmpty else { return }
        control?.skip(Set(sources.map(\.rawValue)))
    }
    /// The operation that is running now, if any.
    var currentOperationID: UUID? { busy ? control?.operationID : nil }

    func recordCheckOperation(_ sources: Set<FileRefreshDiagnostics.Source>, previous: UUID?) {
        guard busy, let id = control?.operationID, id != previous else { return }
        let now = Date()
        for source in sources { checkOperations[source] = (id, now) }
    }
    /// Saved files still have to be read again when the running operation ends.
    var waitsToRenew = false
    private var renewsAfterLoading = false
    private var pendingSelections = PendingFileSelections<SpecialScheduleKind, ScopedMaterialSelection>()
    /// The selection the running operation reads. The pipeline has no status of it at first.
    private var takenSelection: (operation: UUID?, kind: SpecialScheduleKind)?
    /// Files the user selected whose reading has not begun or not ended.
    var queuedSelections: Set<String> {
        var kinds = pendingSelections.kinds
        if busy, let takenSelection, takenSelection.operation == currentOperationID { kinds.append(takenSelection.kind) }
        return Set(kinds.map(\.rawValue))
    }
    @Published var fileRefreshQueue = FileRefreshQueue()
    private var pipelineEvents: AnyCancellable?
    private var pipelineObservation: FilePipeline.Observation?
    private static let pipelineSources: Set<FileRefreshDiagnostics.Source> = [.exam, .examReturn]
    var pipelineMonitorIDs: [FileRefreshDiagnostics.Source: UUID] = [:]
    func observePipeline(_ foreground: Bool) {
        guard foreground else { pipelineEvents = nil; pipelineObservation = nil; return }
        if pipelineEvents == nil {
            pipelineEvents = NotificationCenter.default.publisher(for: .filePipelineChanged).sink { [weak self] change in
                guard (change.object as? FilePipeline) === FilePipeline.shared else { return }
                Task { @MainActor [weak self] in self?.applyPipelineObservation() }
            }
        }
        applyPipelineObservation()
    }

    private func applyPipelineObservation() {
        guard pipelineEvents != nil, !retired else { return }
        let current = FilePipeline.shared.observation.restricting(to: Self.pipelineSources)
        let previous = pipelineObservation
        guard current != previous else { return }
        pipelineObservation = current
        FileStageActivity.shared.changed()
        if current.completed != previous?.completed { reloadPipelineProjection() }
        runPendingSelection()
        runPendingFileRefresh()
    }
    lazy var fileMonitor = SelectedFileMonitor(registrationChanged: { [weak self] in
        guard let self, !self.retired else { return }
        FileStageActivity.shared.changed()
        self.runPendingSelection()
        self.runPendingFileRefresh()
    }, changed: { [weak self] id in
        guard self?.cancellationRequested == false else { return }
        self?.fileRefreshQueue.request(id)
        self?.runPendingFileRefresh()
    })

    private func applyPipelineResult(_ observation: FilePipeline.Observation) {
        guard !busy, let request = pendingPipelineRequest,
              let result = observation.result(for: request.id, sources: request.sources) else { return }
        pendingPipelineRequest = nil
        switch result {
        case .succeeded: if message != request.successMessage { message = request.successMessage }
        case .cancelled:
            if !lastOperationWasCancelled { lastOperationWasCancelled = true }
            let description = MaterialError.cancelled.localizedDescription
            if message != description { message = description }
        case .failed(let explanation):
            if !failed { failed = true }
            if message != explanation { message = explanation }
        }
    }

    func reloadPipelineProjection() {
        guard ready, !retired, let store else { return }
        let capturedGeneration = generation
        queue.async {
            let outcomes = FilePipeline.shared.observation.restricting(to: [.exam, .examReturn]).completed
            let projection = store.displayableRecords(), sources = store.sources
            let acquisitionAttempts = store.acquisitionAttempts
            let evidence = store.pipelineEvidence
            let urls = Dictionary(uniqueKeysWithValues: SpecialScheduleKind.allCases.compactMap { kind in
                store.selectedURL(for: kind).map { (kind, $0) }
            })
            let analysisURLs = Self.analysisPDFURLs(in: store, visible: projection.records)
            DispatchQueue.main.async {
                guard !self.retired, self.generation == capturedGeneration else { return }
                self.records = projection.records; self.rejectedRecoveryKinds = projection.rejected
                self.sources = sources
                if self.urls != urls { self.urls = urls }
                if self.analysisPDFURLs != analysisURLs { self.analysisPDFURLs = analysisURLs }
                self.acquisitionAttempts = acquisitionAttempts

                let latest = FilePipeline.shared.observation
                let currentOutcomes = outcomes.filter { latest.completed[$0.key]?.id == $0.value.id }
                let acquired = FilePipeline.claimMonitorRegistrations(in: currentOutcomes, handled: &self.pipelineMonitorIDs)
                self.updateFileMonitoring(retryFailedFor: acquired)
                self.applyPipelineResult(latest)
                for kind in SpecialScheduleKind.allCases {
                    if let value = evidence[kind], value.storedName == sources[kind]?.storedName, value.digest == sources[kind]?.digest {
                        if self.fullReadReports[kind] != value.report { self.fullReadReports[kind] = value.report }
                        if let pages = value.pages, let storedName = value.storedName { self.recoveryCaptures[kind] = (storedName, pages) }
                        else { self.recoveryCaptures.removeValue(forKey: kind) }
                    } else if self.recoveryCaptures[kind]?.0 != sources[kind]?.storedName {
                        self.recoveryCaptures.removeValue(forKey: kind)
                        if self.fullReadReports[kind] != nil { self.fullReadReports[kind] = nil }
                    }
                }
            }
        }
    }

    var availability: SpecialScheduleAvailability {
        SpecialScheduleAvailability(ready: ready, busy: busy, failed: failed, sources: sources, records: records,
                                    acquisitionAttempts: acquisitionAttempts)
    }

    func loadIfNeeded() {
        // A background launch can have opened the saved files already.
        guard !ready else { renewStoredAnalyses(); return }
        guard !busy else { return }
        renewsAfterLoading = true
        perform(success: nil, completion: { [weak self] _ in
            // Work that was stopped meanwhile waits for the next time the app is opened.
            if self?.renewsAfterLoading == true { self?.renewStoredAnalyses() }
        }) { store, _, _ in _ = store }
    }

    /// After an app update the saved copies are read again before the originals are, so a countdown and its
    /// reminders do not depend on whether the original can be opened.
    func renewStoredAnalyses() {
        waitsToRenew = false
        let kinds = SpecialScheduleKind.allCases.filter { kind in
            records[kind].map { sources[kind]?.needsRenewal(of: $0) == true } == true
        }
        guard ready, !kinds.isEmpty else { return }
        // A reading that was stopped can still hold a file. `runPendingFileRefresh` comes back here when it ends.
        guard !busy, !kinds.contains(where: { FilePipeline.shared.isRecovering($0.rawValue) }) else {
            waitsToRenew = true
            return
        }
        perform(success: nil) { store, control, _ in try Self.renewStoredAnalyses(store, control: control) }
    }

    /// A stopped or retried reading still holds the file. Another operation on it is refused until that ends.
    func waitsForEarlierOperation(_ kind: SpecialScheduleKind) -> Bool { FilePipeline.shared.isRecovering(kind.rawValue) }

    func importPDF(_ selection: ScopedMaterialSelection, kind: SpecialScheduleKind) {
        guard !retired else { return }
        FilePipeline.shared.cancel(kind.rawValue)
        pendingSelections.append(selection, kind: kind)
        runPendingSelection()
    }

    private func runPendingSelection() {
        guard !retired, let selected = pendingSelections.take(busy: busy, blocked: { kind in
            FilePipeline.shared.isRecovering(kind.rawValue) || fileMonitor.isRegistering(kind.rawValue)
        }) else {
            // A check whose run has its answer by now, from a selection that just ended for example, is not started.
            if !pendingManualChecks.isEmpty { FileCheckCenter.shared.settle() }
            if !retired, !busy, let kind = pendingManualRefresh.first(where: { !FilePipeline.shared.isRecovering($0.rawValue) && !fileMonitor.isRegistering($0.rawValue) }) {
                pendingManualRefresh.remove(kind); refresh(kind)
            } else if !retired, !busy, let kind = pendingManualChecks.first(where: { !FilePipeline.shared.isRecovering($0.rawValue) && !fileMonitor.isRegistering($0.rawValue) }) {
                pendingManualChecks.remove(kind); checkForUpdates(kind)
            }
            return
        }
        analyze(kind: selected.kind, selection: selected.selection)
        takenSelection = (currentOperationID, selected.kind)
    }

    func analyzePDF(_ kind: SpecialScheduleKind) {
        analyze(kind: kind, selection: nil)
    }

    func canRemoveSelection(_ kind: SpecialScheduleKind) -> Bool {
        ready && !busy && !retired && sources[kind] != nil && !FilePipeline.shared.isRecovering(kind.rawValue)
    }

    func removeSelection(_ kind: SpecialScheduleKind) {
        guard canRemoveSelection(kind), let period = ApplicationData.shared.loadedPeriod,
              let pipelineSource = FileRefreshDiagnostics.Source(rawValue: kind.rawValue) else { return }
        FilePipeline.shared.clearTerminalStatus(pipelineSource)
        pendingSelections.clear(kind)
        pendingManualRefresh.remove(kind)
        pendingManualChecks.remove(kind)
        fileRefreshQueue.discardPending(kind.rawValue)
        perform(success: String.localizedStringWithFormat(NSLocalizedString("%@の選択を解除しました。", comment: "Completed file action. The argument is the title of the timetable file type."), kind.title), reporting: kind, completion: { [weak self] succeeded in
            guard let self, succeeded else { return }
            self.recoveryCaptures.removeValue(forKey: kind)
            self.fileRefreshQueue.discardPending(kind.rawValue)
            ApplicationData.shared.notifications.removeSpecialSchedule(kind)
        }) { store, control, _ in
            try control.check()
            guard period == SchoolDataPeriod.current() else { throw FilePipeline.Failure.stale }
            try store.removeSelection(kind)
        }
    }

    func closeForRetention() async {
        retired = true
        FilePipeline.shared.cancel([FileRefreshDiagnostics.Source.exam, .examReturn])
        FilePipeline.shared.clearStatuses([FileRefreshDiagnostics.Source.exam, .examReturn])
        generation = UUID()
        setFileMonitoring(false)
        pauseAutomaticChecks()
        cancelCurrentOperation(userInitiated: false)
        // Requests that wait while nothing runs belong to the ended period too.
        pendingSelections.clear()
        pendingManualRefresh.removeAll()
        waitsToRenew = false
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            queue.async {
                DispatchQueue.main.async { continuation.resume() }
            }
        }
        store = nil
        recoveryCaptures = [:]
        records = [:]
        sources = [:]
        if !urls.isEmpty { urls = [:] }
        if !analysisPDFURLs.isEmpty { analysisPDFURLs = [:] }
        if !fullReadReports.isEmpty { fullReadReports = [:] }
        if returnPositionsReport != nil { returnPositionsReport = nil }
        acquisitionAttempts = [:]
        if wasPartiallyRecovered { wasPartiallyRecovered = false }
        if ready { ready = false }
        if busy { busy = false }
        if cancellationRequested { cancellationRequested = false }
        if lastOperationWasCancelled { lastOperationWasCancelled = false }
        control = nil
        if message != nil { message = nil }
        if failed { failed = false }
        fileMonitor.update([])
    }

    func resumeAfterRetention() {
        guard retired else { return }
        retired = false
        if !FileRefreshQueue.pausedByUser() { resumeAutomaticChecks() }
    }

    func pauseAutomaticChecks() {
        fileRefreshQueue.suspend()
        fileMonitor.suspend()
    }

    func resumeAutomaticChecks() {
        guard !retired else { return }
        fileRefreshQueue.resume()
        fileMonitor.resume()
    }

    /// `userInitiated` is false when the app stops the work itself (a period change); the
    /// file checks then do not report that the user stopped them.
    func cancelCurrentOperation(userInitiated: Bool = true) {
        // Manual checks that wait for registration or for this model are stopped too, and
        // their runs report the cancellation instead of a failure (#237).
        let hadPendingChecks = !pendingManualChecks.isEmpty
        // Saved files that wait to be read again wait for the next time the app is opened.
        waitsToRenew = false
        renewsAfterLoading = false
        pendingManualChecks.removeAll()
        guard busy || hadPendingChecks || ["exam", "examReturn"].contains(where: { FilePipeline.shared.isRecovering($0) }) else { return }
        defer {
            NotificationCenter.default.post(name: .fileChecksCancelled, object: Set(["exam", "examReturn"]),
                                            userInfo: [FileCheckCancellation.userInitiatedKey: userInitiated])
        }
        FileRefreshDiagnostics.shared.record(.cancelled)
        // A delayed retry has no model operation completion to clear this flag.
        if cancellationRequested != busy { cancellationRequested = busy }
        fileRefreshQueue.discardPending()
        fileMonitor.discardPendingRefreshes()
        pendingSelections.clear()
        pendingManualRefresh.removeAll()
        pendingManualChecks.removeAll()
        FilePipeline.shared.cancel([.exam, .examReturn])
        control?.cancel()
        if busy {
            let description = NSLocalizedString("中止を要求しました。処理の終了を待っています。", comment: "Status or recovery instruction for timetable file analysis.")
            if message != description { message = description }
        } else {
            if !lastOperationWasCancelled { lastOperationWasCancelled = true }
            if failed { failed = false }
            let description = MaterialError.cancelled.localizedDescription
            if message != description { message = description }
            pendingPipelineRequest = nil
        }
    }

    func refreshInBackground() async -> Bool {
        guard !FileRefreshQueue.pausedByUser(), !fileRefreshQueue.suspended, !busy, !retired, !Task.isCancelled else { return false }
        let blocked = fileMonitor.blockedSources
        let id = UUID()
        backgroundRefreshID = id
        let result = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                perform(success: nil, completion: {
                    if self.backgroundRefreshID == id { self.backgroundRefreshID = nil }
                    continuation.resume(returning: $0)
                }) { store, control, _ in
                    try control.check()
                    try Self.renewStoredAnalyses(store, control: control)
                    let requested = Set(SpecialScheduleKind.allCases.compactMap { kind in
                        store.sources[kind]?.grant == nil ? nil : kind.rawValue
                    }).subtracting(blocked)
                    try Self.refreshSelectedFiles(store, requested: requested, control: control, reason: .background)
                }
            }
        } onCancel: {
            Task { @MainActor in
                if self.backgroundRefreshID == id { self.control?.cancel() }
            }
        }
        if backgroundRefreshID == id { backgroundRefreshID = nil }
        return result && !Task.isCancelled
    }

    func perform(success: String?, reporting kind: SpecialScheduleKind? = nil,
                         completion: ((Bool) -> Void)? = nil,
                         operation: @escaping (SpecialScheduleStore, AcquisitionControl,
                                               SpecialDiagnosticCapture) throws -> Void) {
        guard !busy, !retired else { completion?(false); return }
        if !busy { busy = true }
        if cancellationRequested { cancellationRequested = false }
        if lastOperationWasCancelled { lastOperationWasCancelled = false }
        if returnPositionsReport != nil { returnPositionsReport = nil }
        if failed { failed = false }
        if message != nil { message = nil }
        let operationGeneration = generation
        let control = AcquisitionControl(intents: FilePipeline.shared.intentSnapshot)
        self.control = control
        pendingPipelineRequest = nil
        if lastOperationUsedPipeline { lastOperationUsedPipeline = false }
        let existingStore = store
        let ownerQueue = queue
        queue.async {
            let capture = SpecialDiagnosticCapture()
            let result = Result { () throws -> Void in
                try control.check()
                let store: SpecialScheduleStore
                if let existing = existingStore { store = existing }
                else {
                    let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                           appropriateFor: nil, create: true)
                    store = try SpecialScheduleStore.openRecovering(
                        root: base.appendingPathComponent("SpecialSchedulesSQLite", isDirectory: true), ownerQueue: ownerQueue)
                }
                capture.store = store
                try operation(store, control, capture)
            }
            let projection = capture.store?.displayableRecords()
            let frozenSources = capture.store?.sources ?? [:]
            let frozenAcquisitionAttempts = capture.store?.acquisitionAttempts ?? [:]
            let frozenURLs = Dictionary(uniqueKeysWithValues: SpecialScheduleKind.allCases.compactMap { kind in
                capture.store?.selectedURL(for: kind).map { (kind, $0) }
            })
            let analysisURLs = capture.store.flatMap { store in
                projection.map { Self.analysisPDFURLs(in: store, visible: $0.records) }
            } ?? [:]
            let usedPipeline = control.usedPipeline
            let pipelineSources = control.pipelineSources
            let outcomes = FilePipeline.shared.observation
            let stillRunning = pipelineSources.contains {
                outcomes.statuses[$0]?.requestID == control.operationID && outcomes.activeSources.contains($0)
            }
            DispatchQueue.main.async {
                guard !self.retired, operationGeneration == self.generation else { completion?(false); return }
                if self.busy { self.busy = false }
                if self.lastOperationUsedPipeline != usedPipeline { self.lastOperationUsedPipeline = usedPipeline }
                self.control = nil
                if self.cancellationRequested {
                    self.fileRefreshQueue.discardPending()
                    self.fileMonitor.discardPendingRefreshes()
                }
                let cancelled = self.cancellationRequested
                if self.cancellationRequested { self.cancellationRequested = false }
                if self.returnPositionsReport != capture.positionsReport { self.returnPositionsReport = capture.positionsReport }
                if let kind, self.fullReadReports[kind] != capture.report { self.fullReadReports[kind] = capture.report }
                if let store = capture.store {
                    self.store = store
                    if self.wasPartiallyRecovered != store.wasPartiallyRecovered { self.wasPartiallyRecovered = store.wasPartiallyRecovered }
                    self.records = projection?.records ?? [:]
                    self.rejectedRecoveryKinds = projection?.rejected ?? []
                    self.sources = frozenSources
                    self.acquisitionAttempts = frozenAcquisitionAttempts
                    if self.urls != frozenURLs { self.urls = frozenURLs }
                    if self.analysisPDFURLs != analysisURLs { self.analysisPDFURLs = analysisURLs }
                    if !self.ready { self.ready = true }
                    if let kind, let pages = capture.recoveryPages, let source = frozenSources[kind],
                       capture.evidenceStoredName == source.storedName, capture.evidenceDigest == source.digest {
                        self.recoveryCaptures[kind] = (source.storedName, pages)
                    }
                }
                let latest = FilePipeline.shared.observation
                let currentOutcomes = outcomes.restricting(to: pipelineSources).completed
                    .filter { latest.completed[$0.key]?.id == $0.value.id && $0.value.requestID == control.operationID }
                let committed = FilePipeline.claimMonitorRegistrations(in: currentOutcomes, handled: &self.pipelineMonitorIDs)
                let direct = control.acquiredProviderSources.subtracting(pipelineSources.map(\.rawValue))
                self.updateFileMonitoring(retryFailedFor: committed.union(direct))
                defer { self.runPendingSelection(); self.runPendingFileRefresh() }
                if stillRunning, !cancelled, completion == nil {
                    self.pendingPipelineRequest = .init(id: control.operationID, sources: pipelineSources, successMessage: success)
                    self.applyPipelineResult(latest)
                    return
                }
                switch result {
                case .success:
                    if self.message != success { self.message = success }
                case .failure(let error):
                    let cancelled = FileOperationOutcome.isCancellation(error)
                    if self.lastOperationWasCancelled != cancelled { self.lastOperationWasCancelled = cancelled }
                    if self.failed != !cancelled { self.failed = !cancelled }
                    let failureMessage = self.lastOperationWasCancelled ? MaterialError.cancelled.localizedDescription :
                        (error as? PDFParseError)?.localizedDescription
                        ?? (error as? FilePipeline.Failure)?.localizedDescription
                        ?? (error as? MaterialError)?.localizedDescription
                        ?? String.localizedStringWithFormat(NSLocalizedString("%@を保存できませんでした。", comment: "The type of timetable that could not be saved."), kind?.title ?? NSLocalizedString("試験時間割・試験返却時間割", comment: "Combined label for both optional timetable file types."))
                    if self.message != failureMessage { self.message = failureMessage }
                }
                if case .success = result { completion?(true) } else { completion?(false) }
            }
        }
    }

    nonisolated private static func analysisPDFURLs(in store: SpecialScheduleStore,
                                                    visible records: [SpecialScheduleKind: SpecialScheduleRecord]) -> [SpecialScheduleKind: URL] {
        Dictionary(uniqueKeysWithValues: records.keys.compactMap { kind in
            store.savedURL(for: kind).map { (kind, $0) }
        })
    }

}


extension SpecialSchedulesModel {
    func recoverySource(_ kind: SpecialScheduleKind) async -> RecoverySelectedSource? {
        guard ready, !busy, !retired, let period = ApplicationData.shared.loadedPeriod else { return nil }
        let captured = recoveryCaptures[kind]
        let capturedSource = RecoverySourceCapture()
        return await withCheckedContinuation { continuation in
            perform(success:nil,completion:{ success in continuation.resume(returning:success ? capturedSource.source : nil) }) { store,control,_ in
                guard let source = store.sources[kind],
                      RecoveryPolicy.mayRecover(digest:source.digest,kind:kind == .exam ? .exam : .return,parserVersion:SpecialScheduleAnalysis.parserVersion,
                        attemptDigest:source.digest,attemptVersion:source.attemptParserVersion,failure:source.failure,job:source.recoveryJob),
                      let url = store.selectedURL(for:kind) else { throw PDFParseError(code:.unsupported) }
                let selected = RecoverySelectedSource(kind:kind == .exam ? .exam : .return,url:url,digest:source.digest,originalName:source.originalName,storedName:source.storedName,period:period,captured:captured?.0 == source.storedName ? captured?.1 ?? [] : [])
                try control.check(); capturedSource.source = selected
            }
        }
    }
    func adoptRecovery(_ preview: RecoveryPreview) async -> RecoveryAdoptionResult {
        guard LocalAIFeaturePolicy.enabled else { return .invalidated }
        let kind: SpecialScheduleKind = preview.document.kind == .exam ? .exam : .examReturn
        let ticket = LocalAIFeaturePolicy.capture()
        let cancelled = AcquisitionControl()
        let save = RecoverySaveAttempt()
        return await withTaskCancellationHandler {
        await withCheckedContinuation { continuation in
            perform(success:NSLocalizedString("復旧結果を採用しました。", comment: "Status or recovery instruction for timetable file analysis."),completion:{ continuation.resume(returning:save.result(saved:$0)) }) { store,control,_ in
                guard let selected = store.sources[kind], selected.attemptParserVersion == SpecialScheduleAnalysis.parserVersion,
                      selected.failure.map(RecoveryPolicy.eligible) == true, selected.recoveryJob?.pdfHash == selected.digest,
                      let selectedURL = store.selectedURL(for:kind), selectedURL == preview.source.url else { throw PDFParseError(code:.storage) }
                let analysis = try RecoveryConversion.special(preview, selected:selected)
                try RecoveryConversion.verifyFile(preview.source,check:{ try cancelled.check(); try control.check() })
                guard preview.source.period == SchoolDataPeriod.current() else { throw PDFParseError(code:.cancelled) }
                try cancelled.check(); try control.check(); try LocalAIFeaturePolicy.check(ticket)
                try save.persist {
                    try store.saveAnalysis(analysis)
                    if let source = FileRefreshDiagnostics.Source(rawValue: kind.rawValue) { FilePipeline.shared.clearTerminalStatus(source) }
                }
            }
        }
        } onCancel: { cancelled.cancel() }
    }
}
