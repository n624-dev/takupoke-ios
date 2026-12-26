import Foundation

/// One user-requested update check of selected timetable files (#237).
///
/// The run keeps its own start and end times. Its progress and result are read from the
/// pipeline's per-file statuses that started after the run, so a later automatic check or
/// another manual operation never rewrites this run's result.
struct FileCheckRun: Equatable, Sendable {
    typealias Source = FileRefreshDiagnostics.Source

    enum Outcome: Equatable, Sendable {
        /// Not started yet: queued behind other files of this run.
        case pending
        /// An earlier operation on this file must finish before this check can start.
        case waitingForPrevious
        case running(FilePipeline.Stage)
        case unchanged
        /// The file was the same, but its analysis was redone (for example, a newer parser).
        case reanalyzed
        case updated
        case failed
        case cancelled
        /// The file was selected again during the run; the old file's check no longer applies.
        case replaced

        var isFinished: Bool {
            switch self {
            case .pending, .waitingForPrevious, .running: return false
            case .unchanged, .reanalyzed, .updated, .failed, .cancelled, .replaced: return true
            }
        }

        /// The file was actually checked (with or without changes).
        var isChecked: Bool {
            switch self {
            case .unchanged, .reanalyzed, .updated: return true
            default: return false
            }
        }
    }

    let id: UUID
    /// In the order the files are listed on screen.
    let sources: [Source]
    /// Files whose check waited for an earlier operation when the run started.
    let deferred: Set<Source>
    let startedAt: Date
    private(set) var finishedAt: Date?
    private(set) var outcomes: [Source: Outcome]
    /// The manual check operation that works on each file for this run. Only its statuses are
    /// this run's answer, and stopping the run stops only these, not a re-download the user
    /// started later (#237).
    /// A file can have several when a later check starts while an earlier one still retries.
    private(set) var requests: [Source: [UUID]] = [:]
    private var answeredAt: [Source: Date] = [:]
    /// Files whose operation was stopped, with this run or from another screen, while this run was reading them.
    private var stopped: Set<Source> = []

    init(id: UUID = UUID(), sources: [Source], deferred: Set<Source> = [], startedAt: Date = Date()) {
        self.id = id
        self.sources = Source.allCases.filter(sources.contains)
        self.deferred = deferred
        self.startedAt = startedAt
        outcomes = Dictionary(uniqueKeysWithValues: self.sources.map { ($0, deferred.contains($0) ? .waitingForPrevious : .pending) })
        if self.sources.isEmpty { finishedAt = startedAt }
    }

    var isFinished: Bool { finishedAt != nil }
    var completedCount: Int { sources.filter { outcomes[$0]?.isFinished == true }.count }
    func outcome(_ source: Source) -> Outcome { outcomes[source] ?? .pending }

    /// Records the check operations the models started for these files after the run began.
    mutating func adopt(operations: [Source: (id: UUID, startedAt: Date)]) {
        guard !isFinished else { return }
        for source in sources where outcomes[source]?.isFinished != true {
            // After this run's check was stopped, a later one belongs to another run.
            guard !stopped.contains(source), let operation = operations[source], operation.startedAt >= startedAt else { continue }
            if requests[source]?.contains(operation.id) != true { requests[source, default: []].append(operation.id) }
        }
    }

    /// The file's check has not begun, so one that waits in a queue is still needed.
    func needsQueuedCheck(_ source: Source) -> Bool {
        sources.contains(source) && outcomes[source]?.isFinished != true && requests[source] == nil
    }

    /// Reads the manual statuses that belong to this run. A status that started before the run
    /// (an older operation) is not this run's answer, however it ended.
    /// `ended` holds the requests that already ended, so another operation that started on the
    /// file since then does not hide this run's answer.
    /// `selecting` holds the files whose selection waits for another file and has no status yet.
    mutating func update(statuses: [Source: FilePipeline.Status], ended: [Source: [FilePipeline.Status]] = [:],
                         cancelled: Bool = false, selecting: Set<Source> = [], at date: Date = Date()) {
        guard !isFinished else { return }
        for source in sources where outcomes[source]?.isFinished != true {
            if cancelled { stopped.insert(source) }
            guard let status = answer(source, current: statuses[source], ended: ended[source] ?? [], selecting: selecting.contains(source)) else {
                // A stopped reading without a status (its school year was closed, for example) has nothing left to report.
                if stopped.contains(source) { outcomes[source] = .cancelled }
                continue
            }
            if let finished = status.requestFinishedAt { answeredAt[source] = finished }
            // A new selection replaces the file this run was asked to check (#237 ch.8).
            outcomes[source] = status.reason == .selection ? .replaced : Self.outcome(of: status)
            // The reading that was stopped can hang in the file provider. The user does not wait for it.
            if stopped.contains(source), status.isHeldByWorker { outcomes[source] = .cancelled }
        }
        if sources.allSatisfy({ outcomes[$0]?.isFinished == true }) {
            finishedAt = answeredAt.values.max().map { max($0, startedAt) } ?? date
        }
    }

    private func answer(_ source: Source, current: FilePipeline.Status?, ended: [FilePipeline.Status], selecting: Bool) -> FilePipeline.Status? {
        let recent = (ended + [current].compactMap { $0 }).filter { $0.startedAt >= startedAt }
        let selection = recent.last { $0.reason == .selection }
        // The first selection that took another file, even one that could not be read. A selection that still runs, failed
        // before that or was cancelled leaves the file for the check.
        let selected = recent.first { $0.reason == .selection && $0.requestFinishedAt != nil && ([.succeeded, .unchanged].contains($0.stage) || $0.acquiredThisAttempt) }
        let checks = recent.filter { $0.reason == .manual && requests[source]?.contains($0.requestID) == true }
        // The first check that ended is the answer, also when it was stopped. A later one can already belong to another run.
        guard let own = checks.first(where: { $0.requestFinishedAt != nil }) ?? checks.last else { return selected }
        // A file selected before the check began is not the file this run was asked to check.
        if let selected, selected.startedAt <= own.startedAt { return selected }
        // Selecting a file stops its check first, so that cancellation is part of the selection.
        guard own.stage == .cancelled else { return own }
        if let selected { return selected }
        if selecting { return nil }
        // Whether the selection takes another file is known when it ends. One that was stopped while it hangs is not waited for.
        if let selection, selection.requestFinishedAt == nil, !(selection.stage == .cancelled && selection.isHeldByWorker) { return nil }
        return own
    }

    /// The user stopped the operations of these files. Files that never started have no
    /// pipeline answer to wait for; running ones report their own end.
    mutating func cancel(_ cancelledSources: Set<Source>, at date: Date = Date()) {
        guard !isFinished else { return }
        for source in sources where cancelledSources.contains(source) {
            switch outcomes[source] {
            case .pending?, .waitingForPrevious?: outcomes[source] = .cancelled
            case .running?: stopped.insert(source)
            default: break
            }
        }
        if sources.allSatisfy({ outcomes[$0]?.isFinished == true }) { finishedAt = max(date, startedAt) }
    }

    /// The models finished without a pipeline answer for these files (for example, the saved
    /// data could not be opened). They are reported as not checked instead of waiting forever.
    mutating func finishRemaining(at date: Date = Date()) {
        guard !isFinished else { return }
        for source in sources where outcomes[source]?.isFinished != true { outcomes[source] = .failed }
        finishedAt = max(date, startedAt)
    }

    /// The files to stop when the user stops this run. A file its own check operation is
    /// working on is stopped. So is one that operation has not reached yet while it is still
    /// running, so it skips the file. A file that waits in a queue, or that another operation
    /// is working on, is left alone (#237).
    func sourcesToStop(statuses: [Source: FilePipeline.Status], running: Set<UUID>, active: Set<Source>) -> [Source] {
        sources.filter { source in
            guard outcomes[source]?.isFinished != true, let own = requests[source] else { return false }
            if let status = statuses[source], own.contains(status.requestID) { return status.requestFinishedAt == nil }
            // Another request (a re-download, for example) is working on the file.
            if active.contains(source) { return false }
            return own.contains(where: running.contains)
        }
    }

    static func outcome(of status: FilePipeline.Status) -> Outcome {
        // Retries keep the request open; only the request's final state is the answer.
        guard status.requestFinishedAt != nil else {
            return status.stage == .recovering || status.waitingForWorker ? .waitingForPrevious : .running(status.stage)
        }
        switch status.stage {
        case .unchanged: return .unchanged
        case .succeeded: return status.sameContent ? .reanalyzed : .updated
        case .cancelled: return .cancelled
        default: return .failed
        }
    }

    // MARK: Text

    /// For example, 「更新を確認中 — 2/4ファイル完了」.
    var progressTitle: String {
        String.localizedStringWithFormat(NSLocalizedString("更新を確認中 — %1$lld/%2$lldファイル完了", comment: "Progress of a manual check of the selected timetable files. The arguments are the finished and total file counts."), completedCount, sources.count)
    }

    /// The file currently being worked on and its step, or the files that wait for an earlier operation.
    var progressDetail: String? {
        var lines: [String] = []
        for source in sources {
            if case .running(let stage) = outcome(source) {
                lines.append(String.localizedStringWithFormat(Self.stepFormat(stage), source.title))
            }
        }
        let waiting = sources.filter { outcome($0) == .waitingForPrevious }
        if !waiting.isEmpty {
            lines.append(String.localizedStringWithFormat(NSLocalizedString("%@は前の処理の終了を待っています。", comment: "Files whose manual check waits for an earlier operation. The argument lists the file types."), Self.list(waiting)))
        }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    private static func stepFormat(_ stage: FilePipeline.Stage) -> String {
        switch stage {
        case .queued: return NSLocalizedString("%@の確認を待っています", comment: "Step of a manual file check. The argument is the file type.")
        case .access, .acquiring: return NSLocalizedString("%@を取得中", comment: "Step of a manual file check. The argument is the file type.")
        case .checkingDigest: return NSLocalizedString("%@の変更を確認中", comment: "Step of a manual file check. The argument is the file type.")
        case .parsing, .validating: return NSLocalizedString("%@を読み取り中", comment: "Step of a manual file check. The argument is the file type.")
        // A temporary failure keeps the request open until its retry ends.
        case .failed, .timedOut: return NSLocalizedString("%@の再試行を待っています", comment: "Step of a manual file check. The argument is the file type.")
        case .cancelled: return NSLocalizedString("%@の中止を待っています", comment: "Step of a manual file check. The argument is the file type.")
        default: return NSLocalizedString("%@を保存中", comment: "Step of a manual file check. The argument is the file type.")
        }
    }

    /// The finished run's answer in one or two sentences. Shown even when nothing changed.
    var resultMessage: String? {
        guard isFinished, !sources.isEmpty else { return nil }
        let of = { (outcome: Outcome) in self.sources.filter { self.outcome($0) == outcome } }
        let updated = of(.updated), reanalyzed = of(.reanalyzed), unchanged = of(.unchanged)
        let failed = of(.failed), cancelled = of(.cancelled), replaced = of(.replaced)
        if !cancelled.isEmpty {
            return String.localizedStringWithFormat(NSLocalizedString("更新確認を中止しました。%1$lld/%2$lldファイルの確認が完了しています。", comment: "Result of a cancelled manual check. The arguments are the checked and total file counts."), sources.filter { outcome($0).isChecked }.count, sources.count)
        }
        var sentences: [String] = []
        if !updated.isEmpty {
            sentences.append(String.localizedStringWithFormat(NSLocalizedString("%lldファイルを更新しました。", comment: "Result of a manual file check: the number of files updated."), updated.count))
        }
        if !reanalyzed.isEmpty {
            sentences.append(String.localizedStringWithFormat(NSLocalizedString("%lldファイルは変更がなく、解析結果を更新しました。", comment: "Result of a manual file check: unchanged files whose analysis was redone."), reanalyzed.count))
        }
        if !unchanged.isEmpty {
            if sentences.isEmpty && failed.isEmpty {
                sentences.append(String.localizedStringWithFormat(NSLocalizedString("%lldファイルを確認しました。変更はありません。", comment: "Result of a manual file check where no file changed."), unchanged.count))
            } else {
                sentences.append(String.localizedStringWithFormat(NSLocalizedString("ほか%lldファイルに変更はありません。", comment: "Result of a manual file check: the number of other files without changes."), unchanged.count))
            }
        }
        if !failed.isEmpty {
            sentences.append(String.localizedStringWithFormat(NSLocalizedString("%@は確認できませんでした。", comment: "Result of a manual file check: the file types that could not be checked."), Self.list(failed)))
        }
        if !replaced.isEmpty {
            sentences.append(String.localizedStringWithFormat(NSLocalizedString("%@は選び直したため、確認を取りやめました。", comment: "Result of a manual file check: file types selected again during the check."), Self.list(replaced)))
        }
        return sentences.dropFirst().reduce(sentences.first ?? "") {
            String.localizedStringWithFormat(NSLocalizedString("%1$@%2$@", comment: "Two sentences of a file check result, in reading order."), $0, $1)
        }
    }

    var resultTone: StatusPresentation.Tone {
        let values = sources.map(outcome)
        if values.contains(.failed) { return .attention }
        if values.contains(.cancelled) || values.contains(.replaced) { return .neutral }
        return .good
    }

    private static func list(_ sources: [Source]) -> String {
        sources.map(\.title).joined(separator: NSLocalizedString("、", comment: "Separator between file type names."))
    }
}


extension FileRefreshDiagnostics.Source {
    var title: String {
        switch self {
        case .timetable: return MaterialKind.timetable.title
        case .changes: return MaterialKind.changes.title
        case .exam: return SpecialScheduleKind.exam.title
        case .examReturn: return SpecialScheduleKind.examReturn.title
        }
    }
}

extension Notification.Name {
    /// Posted by the file models when their operations are stopped. The object is the set of
    /// `FileRefreshDiagnostics.Source` raw values whose pending checks were discarded; the
    /// user info says whether the user stopped them (`FileCheckCancellation.userInitiatedKey`).
    static let fileChecksCancelled = Notification.Name("fileChecksCancelled")
}

enum FileCheckCancellation {
    static let userInitiatedKey = "userInitiated"
}
