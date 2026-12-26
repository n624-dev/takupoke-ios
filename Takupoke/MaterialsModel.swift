import Combine
import Foundation
import SwiftUI

/// The stages of file checks and the registration of file monitoring. Only the screens that show a file's
/// state observe them: a check of four files passes through dozens of stages, and Home and the timetable
/// show none of them.
@MainActor
final class FileStageActivity: ObservableObject {
    static let shared = FileStageActivity()
    func changed() { objectWillChange.send() }
}

@MainActor
final class MaterialsModel: ObservableObject {
    @Published private(set) var state = MaterialLibraryState() {
        didSet {
            if !TimetableSchedule.sameProjection(oldValue.pdfAnalyses?[MaterialKind.timetable.rawValue],state.pdfAnalyses?[MaterialKind.timetable.rawValue]) ||
                !TimetableSchedule.sameProjection(oldValue.changeAnalysis,state.changeAnalysis) { scheduleGeneration = UUID() }
        }
    }
    private(set) var scheduleGeneration = UUID()
    private var preparedSchedule: (generation: UUID, materials: TimetableSchedule.SourceIndex.Materials)?
    /// Built on the material queue together with the state; made here only when that one is not for the current state.
    var scheduleMaterials: TimetableSchedule.SourceIndex.Materials {
        if let preparedSchedule, preparedSchedule.generation == scheduleGeneration { return preparedSchedule.materials }
        let materials = Self.scheduleMaterials(of: state)
        preparedSchedule = (scheduleGeneration, materials)
        return materials
    }

    nonisolated private static func scheduleMaterials(of state: MaterialLibraryState) -> TimetableSchedule.SourceIndex.Materials {
        .init(timetable: state.pdfAnalyses?[MaterialKind.timetable.rawValue], changes: state.changeAnalysis)
    }

    private func publish(_ state: MaterialLibraryState, _ materials: TimetableSchedule.SourceIndex.Materials) {
        self.state = state
        preparedSchedule = (scheduleGeneration, materials)
    }

    @Published private(set) var busy = false
    @Published private(set) var ready = false
    @Published private(set) var message: String?
    @Published private(set) var wasPartiallyRecovered = false
    @Published private(set) var failed = false
    @Published private(set) var lastOperationUsedPipeline = false
    private var pendingPipelineRequest: FilePipeline.Request?
    @Published private(set) var cancellationRequested = false
    @Published private(set) var lastOperationWasCancelled = false
    @Published private(set) var changePreview: ChangePreview?
    @Published private(set) var pdfURLs: [String: URL] = [:]
    @Published private(set) var analysisPDFURLs: [String: URL] = [:]
    @Published private(set) var timetableReadReport: String?
    @Published private(set) var timetableFailure: PDFParseError?
    private var changeFailureContext: (identity: String, digest: String, year: Int)?
    private(set) var rejectedRecoveryKinds = Set<String>()

    var canPreviewChanges: Bool {
        guard let year = automaticChangeSchoolYear, let record = state.record(for: .changes), let attempt = state.changeParseAttempt,
              attempt.sourceDigest == record.digest, attempt.parserVersion == ChangeAnalysis.parserVersion else { return false }
        if let analysis = state.changeAnalysis, analysis.isPartial, analysis.matches(record: record, defaultYear: year) { return true }
        if record.source.rowSkipConsent?.matches(sourceIdentity: record.source.selectionID ?? record.storedName,
            digest: record.digest, defaultYear: year) == true { return true }
        guard attempt.failure.map({ $0.permitsPreview || [.cancelled, .storage, .staleConfirmation].contains($0.code) }) == true else { return false }
        return attempt.matches(digest: record.digest, defaultYear: year)
    }

    private let worker = MaterialWorker()
    private var queue: DispatchQueue { worker.ownerQueue }
    /// Saved files still have to be read again when the running operation ends.
    var waitsToRenew = false
    private var renewsAfterLoading = false
    private var retired = false
    /// Whether the user has left the app since the automatic checks last ran.
    var leftApp = true
    private var generation = UUID()
    private var control: AcquisitionControl?
    private var backgroundRefreshID: UUID?
    var pendingManualRefresh = Set<MaterialKind>()
    private var schoolYearResume: Task<Void, Never>?
    var pendingManualChecks = Set<MaterialKind>()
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
    private var pendingSelections = PendingFileSelections<MaterialKind, ScopedMaterialSelection>()
    /// The selection the running operation reads. The pipeline has no status of it at first.
    private var takenSelection: (operation: UUID?, kind: MaterialKind)?
    /// Files the user selected whose reading has not begun or not ended.
    var queuedSelections: Set<String> {
        var kinds = pendingSelections.kinds
        if busy, let takenSelection, takenSelection.operation == currentOperationID { kinds.append(takenSelection.kind) }
        return Set(kinds.map(\.rawValue))
    }
    @Published var fileRefreshQueue = FileRefreshQueue()
    private var pipelineEvents: AnyCancellable?
    private var pipelineObservation: FilePipeline.Observation?
    private static let pipelineSources: Set<FileRefreshDiagnostics.Source> = [.timetable, .changes]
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
        guard ready, !retired else { return }
        let capturedGeneration = generation
        queue.async {
            let outcomes = FilePipeline.shared.observation.restricting(to: [.timetable, .changes]).completed
            guard let library = self.worker.library else { return }
            let display = MaterialLibrary.displayableTimetables(library.state)
            let report = self.worker.timetableReadReport, failure = self.worker.timetableFailure
            let urls = Dictionary(uniqueKeysWithValues: [MaterialKind.timetable, .events].compactMap { kind in
                library.localURL(for: kind).map { (kind.rawValue, $0) }
            })
            let analysisURLs = Self.analysisPDFURLs(in: library, visible: display.state)
            let scheduleMaterials = Self.scheduleMaterials(of: display.state)
            DispatchQueue.main.async {
                guard !self.retired, self.generation == capturedGeneration else { return }
                self.publish(display.state, scheduleMaterials)
                self.rejectedRecoveryKinds = display.rejected
                if self.pdfURLs != urls { self.pdfURLs = urls }
                if self.analysisPDFURLs != analysisURLs { self.analysisPDFURLs = analysisURLs }
                if self.timetableReadReport != report { self.timetableReadReport = report }
                if self.timetableFailure != failure { self.timetableFailure = failure }

                let latest = FilePipeline.shared.observation
                let currentOutcomes = outcomes.filter { latest.completed[$0.key]?.id == $0.value.id }
                let acquired = FilePipeline.claimMonitorRegistrations(in: currentOutcomes, handled: &self.pipelineMonitorIDs)
                self.updateFileMonitoring(retryFailedFor: acquired)
                self.applyPipelineResult(latest)
            }
        }
    }

    func loadIfNeeded() {
        // A background launch can have opened the saved files already.
        guard !ready else { renewStoredFiles(); return }
        guard !busy else { return }
        let year = automaticChangeSchoolYear
        renewsAfterLoading = true
        perform(success: nil, completion: { [weak self] _ in
            // Work that was stopped meanwhile waits for the next time the app is opened.
            if self?.renewsAfterLoading == true { self?.renewStoredFiles() }
        }) { worker, control in
            try worker.open()
            try worker.recoverStoredChanges(defaultYear: year, control: control)
        }
    }

    /// An app update can read the timetable differently. The saved copy is read again on the device, so that the
    /// result is also renewed while the original cannot be opened. The previous result stays on screen meanwhile.
    func renewStoredFiles() {
        waitsToRenew = false
        let year = schoolYearIsBeingEdited ? nil : automaticChangeSchoolYear
        guard ready, Self.needsTimetableRenewal(state) ||
                (year != nil && MaterialLibrary.needsStoredChangeAnalysis(state, defaultYear: year)) else { return }
        // A reading that was stopped can still hold a file. `runPendingFileRefresh` comes back here when it ends.
        guard !busy, ![MaterialKind.timetable, .changes].contains(where: { FilePipeline.shared.isRecovering($0.rawValue) }) else {
            waitsToRenew = true
            return
        }
        perform(success: nil, preserveChangePreview: true) { try Self.renewStoredFiles($0, year: year, control: $1) }
    }

    /// While the saved workbook is read again after an app update, the reservations of its exams stay.
    var renewsStoredChanges: Bool {
        (busy || waitsToRenew) && MaterialLibrary.needsStoredChangeAnalysis(state, defaultYear: automaticChangeSchoolYear)
    }

    /// The reason of a failure is kept with its file.
    nonisolated private static func renewStoredFiles(_ worker: MaterialWorker, year: Int?, control: AcquisitionControl) throws {
        var failure: Error?
        if year != nil {
            do { try worker.recoverStoredChanges(defaultYear: year, control: control) } catch { try control.check(); failure = error }
        }
        if let state = worker.library?.state, needsTimetableRenewal(state) {
            do {
                try worker.pipeline(.timetable, reason: .automatic, control: control) { worker, control in
                    try worker.analyzePDF(kind: .timetable, control: control)
                }
            } catch { try control.check(); failure = error }
        }
        if let failure { throw failure }
    }

    nonisolated private static func needsTimetableRenewal(_ state: MaterialLibraryState) -> Bool {
        guard let record = state.record(for: .timetable), let saved = state.pdfAnalyses?[MaterialKind.timetable.rawValue],
              saved.recovery == nil, saved.sourceDigest == record.digest else { return false }
        return saved.version != PDFAnalysis.parserVersion &&
            state.pdfParseAttempts?[MaterialKind.timetable.rawValue]?.parserVersion != PDFAnalysis.parserVersion
    }

    func selectFile(_ url: ScopedMaterialSelection, kind: MaterialKind) {
        guard !retired else { return }
        FilePipeline.shared.cancel(kind.rawValue)
        pendingSelections.append(url, kind: kind)
        runPendingSelection()
    }

    private func runPendingSelection() {
        if !retired, let selected = pendingSelections.take(busy: busy, blocked: { kind in
            FilePipeline.shared.isRecovering(kind.rawValue) || fileMonitor.isRegistering(kind.rawValue) ||
                (kind == .changes && schoolYearIsBeingEdited) || !acceptsChangeYear(kind)
        }) {
            let (kind, url) = selected
            let year = automaticChangeSchoolYear
            perform(success: String.localizedStringWithFormat(NSLocalizedString("%@を取得して解析しました。", comment: "Completed file action. The argument is the title of the timetable file type."), kind.title)) { worker, control in
                try worker.pipeline(kind, reason: .selection, control: control) { worker, control in
                    try worker.selectFile(url, kind: kind, control: control)
                    try Self.analyzeAfterAcquisition(kind, year: year, worker: worker, control: control)
                }
            }
            takenSelection = (currentOperationID, kind)
            return
        }
        // A check whose run has its answer by now, from a selection that just ended for example, is not started.
        if !pendingManualChecks.isEmpty { FileCheckCenter.shared.settle() }
        if !busy, let kind = pendingManualRefresh.first(where: { !FilePipeline.shared.isRecovering($0.rawValue) && !fileMonitor.isRegistering($0.rawValue) &&
            !($0 == .changes && schoolYearIsBeingEdited) && acceptsChangeYear($0) }) {
            pendingManualRefresh.remove(kind); refresh(kind)
        } else if !busy, let kind = pendingManualChecks.first(where: { !FilePipeline.shared.isRecovering($0.rawValue) && !fileMonitor.isRegistering($0.rawValue) &&
            !($0 == .changes && schoolYearIsBeingEdited) }) {
            pendingManualChecks.remove(kind); checkForUpdates(kind)
        }
    }

    func refresh(_ kind: MaterialKind) {
        guard !retired else { return }
        if busy || FilePipeline.shared.isRecovering(kind.rawValue) || fileMonitor.isRegistering(kind.rawValue) {
            pendingManualRefresh.insert(kind); return
        }
        guard acceptsChangeYear(kind) else { pendingManualRefresh.insert(kind); return }
        let year = automaticChangeSchoolYear
        perform(success: String.localizedStringWithFormat(NSLocalizedString("%@を再取得して解析しました。", comment: "Completed file action. The argument is the title of the timetable file type."), kind.title)) { worker, control in
            try worker.pipeline(kind, reason: .manual, control: control) { worker, control in
                try worker.refresh(kind, control: control)
                try Self.analyzeAfterAcquisition(kind, year: year, worker: worker, control: control)
            }
        }
    }

    func fetchEvents() {
        perform(success: NSLocalizedString("学校行事PDFを取得・確認して解析しました。", comment: "Status or recovery instruction for timetable file analysis.")) { worker, control in
            try worker.fetchEvents(control: control)
            try worker.analyzePDF(kind: .events, control: control)
        }
    }

    var automaticChangeSchoolYear: Int? {
        ChangeNormalizer.effectiveSchoolYear(
            configured: UserDefaults.standard.string(forKey: ChangeNormalizer.schoolYearSettingKey),
            today: SchoolDate.today())
    }

    var changeFailureMessage: String? {
        guard failed, let context = changeFailureContext, let record = state.record(for: .changes),
              context.identity == (record.source.selectionID ?? record.storedName),
              context.digest == record.digest, context.year == automaticChangeSchoolYear else { return nil }
        return message
    }

    /// Files that wait until the school year is entered are read once the user stops typing.
    /// An empty field is valid too, so each keystroke must not start a reading that locks the field.
    func changeSchoolYearEdited() {
        schoolYearResume?.cancel()
        schoolYearResume = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: 1_500_000_000) } catch { return }
            guard let self else { return }
            self.schoolYearResume = nil
            self.runPendingSelection()
            self.runPendingFileRefresh()
        }
    }

    /// Whatever else becomes ready meanwhile does not start the waiting files either.
    var schoolYearIsBeingEdited: Bool { schoolYearResume != nil }

    private func acceptsChangeYear(_ kind: MaterialKind) -> Bool {
        guard kind == .changes, automaticChangeSchoolYear == nil else { return true }
        if !failed { failed = true }
        let description = ChangeParseError(code: .defaultYear).localizedDescription
        if message != description { message = description }
        return false
    }

    private nonisolated static func analyzeAfterAcquisition(_ kind: MaterialKind, year: Int?,
                                                            worker: MaterialWorker,
                                                            control: AcquisitionControl) throws {
        if kind == .changes {
            guard let year else { throw ChangeParseError(code: .defaultYear) }
            try worker.analyzeChanges(defaultYear: year, control: control)
        }
        else { try worker.analyzePDF(kind: kind, control: control) }
    }

    func analyzeChanges(defaultYear: Int?) {
        guard let year = defaultYear ?? automaticChangeSchoolYear, (1900...9998).contains(year) else {
            if !failed { failed = true }
            let description = ChangeParseError(code: .defaultYear).localizedDescription
            if message != description { message = description }
            return
        }
        perform(success: NSLocalizedString("時間割変更を解析しました。", comment: "Status or recovery instruction for timetable file analysis."), changeYear: year) {
            worker, control in
            try worker.pipeline(.changes, reason: .manual, control: control) { worker, control in
                try worker.analyzeChanges(defaultYear: year, control: control)
            }
        }
    }

    func analyzePDF(_ kind: MaterialKind) {
        perform(success: String.localizedStringWithFormat(NSLocalizedString("%@を解析しました。", comment: "Completed file action. The argument is the title of the timetable file type."), kind.title)) {
            worker, control in
            try worker.pipeline(kind, reason: .manual, control: control) { worker, control in
                try worker.analyzePDF(kind: kind, control: control)
            }
        }
    }

    /// A stopped or retried reading still holds the file. Another operation on it is refused until that ends.
    func waitsForEarlierOperation(_ kind: MaterialKind) -> Bool { FilePipeline.shared.isRecovering(kind.rawValue) }

    func openChangeEditor(sheet: String? = nil, headerRow: Int? = nil) {
        guard let year = automaticChangeSchoolYear else { return }
        perform(success: nil, preserveChangePreview: true, changeYear: year) { worker, control in
            try worker.pipeline(.changes, reason: .review, control: control) { worker, control in
                control.pipelineTicket?.enter(.parsing)
            guard let library = worker.library, let record = library.state.record(for: .changes) else { throw ChangeParseError(code: .invalidArchive) }
            let view = try library.changeEditor(year: year, sheet: sheet, headerRow: headerRow, check: { try control.check() })
            var preview = ChangePreview(sourceName: record.originalName, defaultYear: year, records: [], warnings: [],
                sourceIdentity: record.source.selectionID ?? record.storedName, sourceDigest: record.digest)
            preview.editor = view
            worker.changePreview = preview
            control.pipelineTicket?.unchanged()  // Only the saved copy is opened.
            }
        }
    }

    func savePersonalChanges(_ preview: ChangePreview, view: ChangeWorkbookReview, edits: [Int: ChangeRowEdit]) -> String? {
        if let problem = changePreviewActionFailure(preview) { return problem }
        guard let year = preview.defaultYear, let digest = preview.sourceDigest, let identity = preview.sourceIdentity else {
            return ChangeParseError(code: .staleConfirmation).localizedDescription
        }
        perform(success: NSLocalizedString("個人修正を時間割に反映しました。", comment: "Status or recovery instruction for timetable file analysis."), preserveChangePreview: true, dismissChangePreviewOnSuccess: true, changeYear: year) { worker, control in
            try worker.pipeline(.changes, reason: .review, control: control) { worker, control in
            try worker.refresh(.changes, control: control)
            guard let library = worker.library else { throw ChangeParseError(code: .storage) }
            control.pipelineTicket?.enter(.parsing)
            try library.saveChangeEditor(view, year: year, expectedIdentity: identity, expectedDigest: digest,
                edits: edits, manual: true, check: { try control.check() })
            }
        }
        return nil
    }

    func previewChanges() {
        guard canPreviewChanges else { return }
        guard let year = automaticChangeSchoolYear else { return }
        perform(success: nil, changeYear: year) { try $0.previewChanges(defaultYear: year, control: $1) }
    }

    func changePreviewActionFailure(_ preview: ChangePreview) -> String? {
        if retired { return NSLocalizedString("資料の画面を開き直してください。", comment: "Status or recovery instruction for timetable file analysis.") }
        if busy || waitsForEarlierOperation(.changes) { return NSLocalizedString("処理が終わってから、もう一度確定してください。", comment: "Status or recovery instruction for timetable file analysis.") }
        guard let record = state.record(for: .changes),
              preview.sourceDigest == record.digest,
              preview.sourceIdentity == (record.source.selectionID ?? record.storedName),
              preview.defaultYear == automaticChangeSchoolYear,
              preview.parserVersion == ChangeAnalysis.parserVersion else {
            return NSLocalizedString("資料または補完年度が変わりました。内容を確認し直してください。", comment: "Status or recovery instruction for timetable file analysis.")
        }
        return nil
    }

    @discardableResult
    func correctWeekdays(_ preview: ChangePreview) -> String? {
        if let failure = changePreviewActionFailure(preview) { return failure }
        guard let year = automaticChangeSchoolYear else { return ChangeParseError(code: .defaultYear).localizedDescription }
        guard preview.canCorrectWeekdays else { return NSLocalizedString("曜日の確認内容を開き直してください。", comment: "Status or recovery instruction for timetable file analysis.") }
        perform(success: NSLocalizedString("日付から求めた曜日で読み込みました。同じ内容の行には更新後も適用します。", comment: "Status or recovery instruction for timetable file analysis."), preserveChangePreview: true, dismissChangePreviewOnSuccess: true, changeYear: year) {
            try $0.correctWeekdays(preview, defaultYear: year, control: $1)
        }
        return nil
    }

    func dismissPreview() { if changePreview != nil { changePreview = nil } }

    @discardableResult
    func skipChangeRows(_ preview: ChangePreview, rows: Set<Int>, correctWeekdays: Bool = false) -> String? {
        if let failure = changePreviewActionFailure(preview) { return failure }
        guard let year = automaticChangeSchoolYear else { return ChangeParseError(code: .defaultYear).localizedDescription }
        guard preview.canSkipRows, !rows.isEmpty || correctWeekdays || preview.usesDateDerivedWeekdays else { return NSLocalizedString("除外する行を確認してください。", comment: "Status or recovery instruction for timetable file analysis.") }
        perform(success: String.localizedStringWithFormat(NSLocalizedString("選んだ%lld行を除外して読み込みました。同じ内容の行には更新後も適用します。", comment: "Number of workbook rows excluded by the user."), rows.count), preserveChangePreview: true, dismissChangePreviewOnSuccess: true, changeYear: year) {
            try $0.skipChangeRows(preview, rows: rows, defaultYear: year, control: $1, correctWeekdays: correctWeekdays)
        }
        return nil
    }

    func closeForRetention() async {
        retired = true
        FilePipeline.shared.cancel([FileRefreshDiagnostics.Source.timetable, .changes])
        FilePipeline.shared.clearStatuses([FileRefreshDiagnostics.Source.timetable, .changes])
        generation = UUID()
        setFileMonitoring(false)
        pauseAutomaticChecks()
        cancelCurrentOperation(userInitiated: false)
        // Requests that wait while nothing runs, for a school year for example, belong to the ended period too.
        pendingSelections.clear()
        pendingManualRefresh.removeAll()
        schoolYearResume?.cancel()
        schoolYearResume = nil
        waitsToRenew = false
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            queue.async {
                self.worker.close()
                DispatchQueue.main.async { continuation.resume() }
            }
        }
        state = MaterialLibraryState()
        preparedSchedule = nil
        if !pdfURLs.isEmpty { pdfURLs = [:] }
        if !analysisPDFURLs.isEmpty { analysisPDFURLs = [:] }
        if changePreview != nil { changePreview = nil }
        if wasPartiallyRecovered { wasPartiallyRecovered = false }
        if timetableReadReport != nil { timetableReadReport = nil }
        if timetableFailure != nil { timetableFailure = nil }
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
        guard busy || hadPendingChecks || ["timetable", "changes"].contains(where: { FilePipeline.shared.isRecovering($0) }) else { return }
        defer {
            NotificationCenter.default.post(name: .fileChecksCancelled, object: Set(["timetable", "changes"]),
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
        FilePipeline.shared.cancel([.timetable, .changes])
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
        let year = automaticChangeSchoolYear
        let result = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                perform(success: NSLocalizedString("保存済みファイルの変更を確認しました。", comment: "Status or recovery instruction for timetable file analysis."), completion: {
                    if self.backgroundRefreshID == id { self.backgroundRefreshID = nil }
                    continuation.resume(returning: $0)
                }, preserveChangePreview: true) {  // An open correction keeps its unsaved input; applying it checks the file again.
                    worker, control in
                    try control.check()
                    try worker.open()
                    // The check of the originals that follows reports its own result.
                    do { try Self.renewStoredFiles(worker, year: year, control: control) } catch { try control.check() }
                    let requested = Set([MaterialKind.timetable, .changes].compactMap { kind in
                        worker.library?.state.record(for: kind)?.source.grant == nil ? nil : kind.rawValue
                    }).subtracting(blocked)
                    try Self.refreshSelectedFiles(worker, requested: requested, year: year, control: control, reason: .background)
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

    func perform(success: String?, completion: ((Bool) -> Void)? = nil,
                 preserveChangePreview: Bool = false,
                 dismissChangePreviewOnSuccess: Bool = false,
                 changeYear: Int? = nil,
                 operation: @escaping (MaterialWorker, AcquisitionControl) throws -> Void) {
        guard !busy, !retired else { completion?(false); return }
        if !busy { busy = true }
        if cancellationRequested { cancellationRequested = false }
        if lastOperationWasCancelled { lastOperationWasCancelled = false }
        if failed { failed = false }
        if message != nil { message = nil }
        changeFailureContext = changeYear.flatMap { year in
            state.record(for: .changes).map { (identity: $0.source.selectionID ?? $0.storedName, digest: $0.digest, year: year) }
        }
        if !preserveChangePreview, changePreview != nil { changePreview = nil }
        let worker = self.worker
        let operationGeneration = generation
        let control = AcquisitionControl(intents: FilePipeline.shared.intentSnapshot)
        self.control = control
        pendingPipelineRequest = nil
        if lastOperationUsedPipeline { lastOperationUsedPipeline = false }
        queue.async {
            let result = Result { try operation(worker, control) }
            let preview = worker.changePreview
            worker.clearPreview()
            let display = worker.library.map { MaterialLibrary.displayableTimetables($0.state) }
            let snapshot = display.map { ($0.state, Self.scheduleMaterials(of: $0.state)) }
            let wasRecovered = worker.library?.wasPartiallyRecovered == true
            let timetableReport = worker.timetableReadReport
            let timetableFailure = worker.timetableFailure
            var collectedURLs: [String: URL] = [:]
            for kind in [MaterialKind.timetable, .events] { collectedURLs[kind.rawValue] = worker.pdfURL(for: kind) }
            let pdfURLs = collectedURLs
            let analysisURLs = worker.library.flatMap { library in
                snapshot.map { Self.analysisPDFURLs(in: library, visible: $0.0) }
            } ?? [:]
            let usedPipeline = control.usedPipeline
            let pipelineSources = control.pipelineSources
            let outcomes = FilePipeline.shared.observation
            let stillRunning = pipelineSources.contains {
                outcomes.statuses[$0]?.requestID == control.operationID && outcomes.activeSources.contains($0)
            }
            DispatchQueue.main.async {
                guard !self.retired, operationGeneration == self.generation else { completion?(false); return }
                if self.ready != (snapshot != nil) { self.ready = snapshot != nil }
                if self.wasPartiallyRecovered != wasRecovered { self.wasPartiallyRecovered = wasRecovered }
                if let snapshot = snapshot { self.publish(snapshot.0, snapshot.1) }
                self.rejectedRecoveryKinds = display?.rejected ?? []
                if self.pdfURLs != pdfURLs { self.pdfURLs = pdfURLs }
                if self.analysisPDFURLs != analysisURLs { self.analysisPDFURLs = analysisURLs }
                if self.timetableReadReport != timetableReport { self.timetableReadReport = timetableReport }
                if self.timetableFailure != timetableFailure { self.timetableFailure = timetableFailure }
                if self.busy { self.busy = false }
                if self.lastOperationUsedPipeline != usedPipeline { self.lastOperationUsedPipeline = usedPipeline }
                self.control = nil
                if self.cancellationRequested {
                    self.fileRefreshQueue.discardPending()
                    self.fileMonitor.discardPendingRefreshes()
                }
                let cancelled = self.cancellationRequested
                if self.cancellationRequested { self.cancellationRequested = false }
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
                    if preview != nil || (self.changePreview != nil && (!preserveChangePreview || dismissChangePreviewOnSuccess)) {
                        self.changePreview = preview
                    }
                case .failure(let error):
                    let cancelled = FileOperationOutcome.isCancellation(error)
                    if self.lastOperationWasCancelled != cancelled { self.lastOperationWasCancelled = cancelled }
                    if self.failed != !cancelled { self.failed = !cancelled }
                    let failureMessage = self.lastOperationWasCancelled ? MaterialError.cancelled.localizedDescription :
                        (error as? ChangeParseError)?.localizedDescription
                        ?? (error as? PDFParseError)?.localizedDescription
                        ?? (error as? FilePipeline.Failure)?.localizedDescription
                        ?? ((error as? MaterialError) ?? .unavailable).localizedDescription
                    if self.message != failureMessage { self.message = failureMessage }
                }
                if case .success = result { completion?(true) } else { completion?(false) }
            }
        }
    }

    nonisolated private static func analysisPDFURLs(in library: MaterialLibrary, visible state: MaterialLibraryState) -> [String: URL] {
        Dictionary(uniqueKeysWithValues: [MaterialKind.timetable, .events].compactMap { kind in
            guard state.pdfAnalyses?[kind.rawValue] != nil else { return nil }
            return library.analysisPDFURL(for: kind).map { (kind.rawValue, $0) }
        })
    }
}


extension MaterialsModel {
    func recoverySource() async -> RecoverySelectedSource? {
        guard ready, !busy, !retired, let period = ApplicationData.shared.loadedPeriod else { return nil }
        let capturedSource = RecoverySourceCapture()
        return await withCheckedContinuation { continuation in
            perform(success:nil,completion:{ success in continuation.resume(returning:success ? capturedSource.source : nil) }) { worker,control in
                guard let library = worker.library, let source = library.state.record(for:.timetable),
                      let attempt = library.state.pdfParseAttempts?[MaterialKind.timetable.rawValue],
                      RecoveryPolicy.mayRecover(digest:source.digest,kind:.timetable,parserVersion:PDFAnalysis.currentVersion(for:.timetable),
                        attemptDigest:attempt.sourceDigest,attemptVersion:attempt.parserVersion,failure:attempt.failure,job:attempt.recoveryJob),
                      let url = library.localURL(for:.timetable) else { throw PDFParseError(code:.unsupported) }
                let selected = RecoverySelectedSource(kind:.timetable,url:url,digest:source.digest,originalName:source.originalName,storedName:source.storedName,period:period,captured:worker.recoveryCapturedStoredName == source.storedName ? worker.recoveryCapture?.pages ?? [] : [])
                try control.check()
                capturedSource.source = selected
            }
        }
    }
    func adoptRecovery(_ preview: RecoveryPreview) async -> RecoveryAdoptionResult {
        guard LocalAIFeaturePolicy.enabled else { return .invalidated }
        let ticket = LocalAIFeaturePolicy.capture()
        let cancelled = AcquisitionControl()
        let save = RecoverySaveAttempt()
        return await withTaskCancellationHandler {
        await withCheckedContinuation { continuation in
            perform(success:NSLocalizedString("復旧結果を採用しました。", comment: "Status or recovery instruction for timetable file analysis."),completion:{ continuation.resume(returning:save.result(saved:$0)) }) { worker,control in
                guard let library = worker.library, let selected = library.state.record(for:.timetable),
                      selected.storedName == preview.source.storedName, selected.digest == preview.source.digest,
                      let attempt = library.state.pdfParseAttempts?[MaterialKind.timetable.rawValue],
                      attempt.sourceDigest == selected.digest, attempt.parserVersion == PDFAnalysis.currentVersion(for:.timetable),
                      attempt.failure.map(RecoveryPolicy.eligible) == true,
                      attempt.recoveryJob?.pdfHash == selected.digest,
                      preview.document.pdfHash == selected.digest else { throw PDFParseError(code:.storage) }
                try RecoveryConversion.verifyFile(preview.source,check:{ try cancelled.check(); try control.check() })
                let analysis = try RecoveryConversion.timetable(preview)
                guard preview.source.period == SchoolDataPeriod.current() else { throw PDFParseError(code:.cancelled) }
                try cancelled.check(); try control.check(); try LocalAIFeaturePolicy.check(ticket)
                try save.persist {
                    try worker.saveRecoveredTimetable(analysis, in: library)
                    FilePipeline.shared.clearTerminalStatus(.timetable)
                }
            }
        }
        } onCancel: { cancelled.cancel() }
    }
}
