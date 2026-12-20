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

        var isFinished: Bool {
            switch self {
            case .pending, .waitingForPrevious, .running: return false
            case .unchanged, .reanalyzed, .updated, .failed, .cancelled: return true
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

    /// Reads the manual statuses that belong to this run. A status that started before the run
    /// (an older operation) is not this run's answer, however it ended.
    mutating func update(statuses: [Source: FilePipeline.Status], cancelled: Bool = false, at date: Date = Date()) {
        guard !isFinished else { return }
        for source in sources where outcomes[source]?.isFinished != true {
            guard let status = statuses[source], status.reason == .manual, status.startedAt >= startedAt else {
                if cancelled { outcomes[source] = .cancelled }
                continue
            }
            outcomes[source] = Self.outcome(of: status)
        }
        if sources.allSatisfy({ outcomes[$0]?.isFinished == true }) {
            finishedAt = sources.compactMap { statuses[$0]?.requestFinishedAt }.max().map { max($0, startedAt) } ?? date
        }
    }

    /// The models finished without a pipeline answer for these files (for example, the saved
    /// data could not be opened). They are reported as not checked instead of waiting forever.
    mutating func finishRemaining(at date: Date = Date()) {
        guard !isFinished else { return }
        for source in sources where outcomes[source]?.isFinished != true { outcomes[source] = .failed }
        finishedAt = max(date, startedAt)
    }

    static func outcome(of status: FilePipeline.Status) -> Outcome {
        // Retries keep the request open; only the request's final state is the answer.
        guard status.requestFinishedAt != nil else {
            return status.stage == .recovering ? .waitingForPrevious : .running(status.stage)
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
        default: return NSLocalizedString("%@を保存中", comment: "Step of a manual file check. The argument is the file type.")
        }
    }

    /// The finished run's answer in one or two sentences. Shown even when nothing changed.
    var resultMessage: String? {
        guard isFinished, !sources.isEmpty else { return nil }
        let of = { (outcome: Outcome) in self.sources.filter { self.outcome($0) == outcome } }
        let updated = of(.updated), reanalyzed = of(.reanalyzed), unchanged = of(.unchanged)
        let failed = of(.failed), cancelled = of(.cancelled)
        if !cancelled.isEmpty {
            return String.localizedStringWithFormat(NSLocalizedString("更新確認を中止しました。%1$lld/%2$lldファイルの確認が完了しています。", comment: "Result of a cancelled manual check. The arguments are the finished and total file counts."), sources.count - cancelled.count, sources.count)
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
        return sentences.dropFirst().reduce(sentences.first ?? "") {
            String.localizedStringWithFormat(NSLocalizedString("%1$@%2$@", comment: "Two sentences of a file check result, in reading order."), $0, $1)
        }
    }

    var resultTone: StatusPresentation.Tone {
        let values = sources.map(outcome)
        if values.contains(.failed) { return .attention }
        if values.contains(.cancelled) { return .neutral }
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
