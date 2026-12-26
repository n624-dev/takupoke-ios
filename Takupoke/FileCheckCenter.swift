import SwiftUI

/// Holds the manual file checks the user started, so their progress and results stay
/// visible after leaving and reopening a screen (#237). Only the latest run of each scope is
/// kept: the status screen's whole check, the check of all selected files, and each file's
/// own check. One scope's run never replaces another's result. Nothing is saved; after a
/// relaunch the current state comes from each file's saved check record.
@MainActor
final class FileCheckCenter: ObservableObject {
    typealias Source = FileRefreshDiagnostics.Source
    static let shared = FileCheckCenter()

    /// The operation a batch of files belongs to.
    enum Scope { case selectedFiles, statusCheck }

    @Published private(set) var selectedFiles: FileCheckRun?
    /// The files of the status screen's 「更新状況を確認」.
    @Published private(set) var statusFiles: FileCheckRun?
    @Published private(set) var singleFiles: [Source: FileCheckRun] = [:]
    private var cancelled = Set<UUID>()
    private weak var materials: MaterialsModel?
    private weak var specials: SpecialSchedulesModel?
    private var watcher: Task<Void, Never>?
    private var cancellationObserver: NSObjectProtocol?
    /// A run whose remaining files only wait in a queue that does not move is ended after this,
    /// counted from when the queue stopped moving.
    private static let pendingLimit: TimeInterval = 300
    private var stalledSince: [UUID: (since: Date, completed: Int)] = [:]
    /// Runs the user stopped (on any screen), as opposed to files cancelled by a period change.
    private var userCancelled = Set<UUID>()

    init() {
        cancellationObserver = NotificationCenter.default.addObserver(forName: .fileChecksCancelled, object: nil, queue: .main) { note in
            let sources = Set((note.object as? Set<String> ?? []).compactMap(Source.init(rawValue:)))
            let userInitiated = note.userInfo?[FileCheckCancellation.userInitiatedKey] as? Bool ?? true
            MainActor.assumeIsolated { FileCheckCenter.shared.noteCancelled(sources, userInitiated: userInitiated) }
        }
    }

    /// 「選択したファイルの更新を確認」: every selected file that can be checked.
    @discardableResult
    func checkSelectedFiles(materials: MaterialsModel, specials: SpecialSchedulesModel, scope: Scope = .selectedFiles) -> UUID? {
        attach(materials, specials)
        // The models only know the last check of each file, so the open runs take theirs before a new one starts.
        refresh(finishing: false)
        let started = Date()
        let regular = materials.checkForUpdates()
        let special = specials.checkForUpdates()
        guard regular != nil || special != nil else { return nil }
        let run = FileCheckRun(sources: Array((regular?.requested ?? []).union(special?.requested ?? [])
                                    .union(regular?.deferred ?? []).union(special?.deferred ?? [])),
                               deferred: (regular?.deferred ?? []).union(special?.deferred ?? []), startedAt: started)
        switch scope {
        case .selectedFiles: selectedFiles = run
        case .statusCheck: statusFiles = run
        }
        refresh()
        return run.id
    }

    func run(_ id: UUID?) -> FileCheckRun? {
        guard let id else { return nil }
        return allRuns.first { $0.id == id }
    }

    private var allRuns: [FileCheckRun] {
        [selectedFiles, statusFiles].compactMap { $0 } + Array(singleFiles.values)
    }

    /// 「このファイルの更新を確認」.
    func check(_ source: Source, materials: MaterialsModel? = nil, specials: SpecialSchedulesModel? = nil) {
        attach(materials, specials)
        // The models only know the last check of each file, so the open runs take theirs before a new one starts.
        refresh(finishing: false)
        let started = Date()
        let result: (requested: Set<Source>, deferred: Set<Source>)?
        switch source {
        case .timetable: result = materials?.checkForUpdates(.timetable)
        case .changes: result = materials?.checkForUpdates(.changes)
        case .exam: result = specials?.checkForUpdates(.exam)
        case .examReturn: result = specials?.checkForUpdates(.examReturn)
        }
        guard let result else { return }
        singleFiles[source] = FileCheckRun(sources: Array(result.requested.union(result.deferred)), deferred: result.deferred, startedAt: started)
        refresh()
    }

    /// The user stopped the file operations; unfinished runs report the cancellation.
    func cancelRunning() {
        for run in allRuns where !run.isFinished { cancelled.insert(run.id); userCancelled.insert(run.id) }
        refresh()
    }

    func wasCancelledByUser(_ id: UUID?) -> Bool {
        guard let id else { return false }
        return userCancelled.contains(id)
    }

    /// Another unfinished check also waits for this file, so stopping one check must not
    /// take the file away from the other.
    func isAwaited(_ source: Source, byOtherThan id: UUID) -> Bool {
        allRuns.contains { $0.id != id && $0.sources.contains(source) && !$0.outcome(source).isFinished }
    }

    /// Stops only this run (the status screen's own cancel button).
    func cancel(_ id: UUID?) {
        guard let id, run(id)?.isFinished == false else { return }
        cancelled.insert(id)
        userCancelled.insert(id)
        refresh()
    }

    /// The model stopped these files' operations; checks that never started end as cancelled.
    private func noteCancelled(_ sources: Set<Source>, userInitiated: Bool) {
        guard !sources.isEmpty else { return }
        // Only runs that still had one of these files open were stopped by it. A period change
        // stops them too, but that is not reported as the user's cancellation.
        func open(_ run: FileCheckRun) -> [Source] { sources.filter { run.sources.contains($0) && !run.outcome($0).isFinished } }
        let before = allRuns.filter { !$0.isFinished }.map { ($0.id, open($0)) }
        // An answer that is there already is not a cancellation, but the cancellation itself can be there too.
        // The model has already dropped the waiting checks, so a run without an answer is not reported as failed here.
        refresh(finishing: false)
        if userInitiated {
            for (id, files) in before {
                guard let run = run(id), files.contains(where: { !run.outcome($0).isFinished || run.outcome($0) == .cancelled }) else { continue }
                userCancelled.insert(id)
            }
        }
        if var run = selectedFiles, !run.isFinished { run.cancel(sources); selectedFiles = run }
        if var run = statusFiles, !run.isFinished { run.cancel(sources); statusFiles = run }
        for (source, var run) in singleFiles where !run.isFinished { run.cancel(sources); singleFiles[source] = run }
    }

    func isRunning(_ id: UUID?) -> Bool {
        guard let id else { return false }
        return allRuns.contains { $0.id == id && !$0.isFinished }
    }

    /// Returns when the run has an answer for every file (or was replaced). Without
    /// `honoringCancellation`, it keeps waiting after the caller's task was cancelled, up to `limit`.
    func waitUntilFinished(_ id: UUID, honoringCancellation: Bool = true, limit: TimeInterval? = nil) async {
        let deadline = limit.map { Date().addingTimeInterval($0) }
        while isRunning(id) {
            if honoringCancellation && Task.isCancelled { return }
            if let deadline, Date() >= deadline { return }
            // Task.sleep throws at once in a cancelled task, so the wait uses the run loop's pace.
            if Task.isCancelled {
                await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { continuation.resume() }
                }
            } else {
                try? await Task.sleep(nanoseconds: 300_000_000)
            }
        }
    }

    private func attach(_ materials: MaterialsModel?, _ specials: SpecialSchedulesModel?) {
        if let materials { self.materials = materials }
        if let specials { self.specials = specials }
        guard watcher == nil else { return }
        // Pipeline changes arrive from worker threads and the models finish after them, so the
        // runs are re-read on a short interval while any is unfinished.
        watcher = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 300_000_000)
                guard let self else { return }
                self.refresh()
                if !self.hasUnfinishedRun { self.watcher = nil; return }
            }
        }
    }

    private var hasUnfinishedRun: Bool {
        allRuns.contains { !$0.isFinished }
    }

    private func refresh(finishing: Bool = true) {
        let observation = FilePipeline.shared.observation
        let statuses = observation.statuses
        let active = observation.activeSources
        // A reading that does not come back from the file provider keeps its file active for as long as the app runs.
        let held = active.filter { statuses[$0]?.isHeldByWorker == true }
        let idle = materials?.busy != true && specials?.busy != true
        let pending = Set((materials?.pendingManualChecks.compactMap { Source(rawValue: $0.rawValue) } ?? []) +
                          (specials?.pendingManualChecks.compactMap { Source(rawValue: $0.rawValue) } ?? []))
        let selecting = Set((materials?.queuedSelections ?? []).union(specials?.queuedSelections ?? []).compactMap(Source.init(rawValue:)))
        let operations = (materials?.checkOperations ?? [:]).merging(specials?.checkOperations ?? [:]) { $1 }
        let now = Date()
        func advanced(_ run: FileCheckRun) -> FileCheckRun {
            var run = run
            run.adopt(operations: operations)
            run.update(statuses: statuses, ended: observation.requested, cancelled: cancelled.contains(run.id), selecting: selecting)
            guard finishing else { return run }
            // A file that never reached the pipeline while everything is idle has no answer to
            // wait for. A queue that stays idle without moving does not keep the run open forever.
            let stalled = !run.isFinished && idle && active.subtracting(held).isDisjoint(with: run.sources)
            if stalled && pending.union(selecting).isDisjoint(with: run.sources) && held.isDisjoint(with: run.sources) {
                run.finishRemaining()
            } else {
                // Counted from the last time a file of this run finished, so a model that is
                // busy now and then does not keep the run open forever.
                let mark = stalledSince[run.id]
                if mark == nil || mark?.completed != run.completedCount {
                    stalledSince[run.id] = (now, run.completedCount)
                } else if stalled, let since = mark?.since, now.timeIntervalSince(since) > Self.pendingLimit {
                    run.finishRemaining()
                }
            }
            return run
        }
        if let run = selectedFiles, !run.isFinished {
            let next = advanced(run)
            if next != run { selectedFiles = next }
        }
        if let run = statusFiles, !run.isFinished {
            let next = advanced(run)
            if next != run { statusFiles = next }
        }
        let open = Set(allRuns.filter { !$0.isFinished }.map(\.id))
        stalledSince = stalledSince.filter { open.contains($0.key) }
        for (source, run) in singleFiles where !run.isFinished {
            let next = advanced(run)
            if next != run { singleFiles[source] = next }
        }
        if finishing { dropUnneededChecks() }
    }

    /// Reads the answers there are now, before a model starts a check that waited.
    func settle() {
        refresh(finishing: false)
        dropUnneededChecks()
    }

    /// A queued check whose run ended meanwhile, answered, stopped or given up, would read the file for nobody.
    private func dropUnneededChecks() {
        func needed(_ rawValue: String) -> Bool {
            Source(rawValue: rawValue).map { source in allRuns.contains { $0.needsQueuedCheck(source) } } ?? false
        }
        if let materials { materials.pendingManualChecks = materials.pendingManualChecks.filter { needed($0.rawValue) } }
        if let specials { specials.pendingManualChecks = specials.pendingManualChecks.filter { needed($0.rawValue) } }
    }
}

/// Progress while the run is going, then its result with the time it finished.
struct FileCheckRunView: View {
    let run: FileCheckRun

    var body: some View {
        if run.isFinished {
            if let message = run.resultMessage {
                VStack(alignment: .leading, spacing: 4) {
                    StatusLabel(value: .init(title: message, tone: run.resultTone))
                        .font(.subheadline)
                    if let finished = run.finishedAt {
                        Text("\(Text(finished, format: JapaneseDateDisplay.timestamp))に完了")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("file-check-result")
            }
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Label {
                    Text(run.progressTitle)
                } icon: {
                    ProgressView()
                }
                .font(.subheadline)
                if let detail = run.progressDetail {
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("file-check-progress")
        }
    }
}

/// One file's detail: its own check button, the check's progress or result, and the latest
/// attempt by any route (automatic checks included), kept apart from the last success.
struct SingleFileCheckSection: View {
    let source: FileRefreshDiagnostics.Source
    var materials: MaterialsModel? = nil
    var specials: SpecialSchedulesModel? = nil
    var disabled: Bool
    @ObservedObject private var center = FileCheckCenter.shared

    var body: some View {
        Button("このファイルの更新を確認", systemImage: "arrow.clockwise") {
            center.check(source, materials: materials, specials: specials)
        }
        .disabled(disabled || center.singleFiles[source]?.isFinished == false)
        if let run = center.singleFiles[source] { FileCheckRunView(run: run) }
    }
}

/// 「直近の確認」: when the latest check of this file ran and how it ended, whether it
/// succeeded or not. 「最終確認成功」 stays the date of the last successful check.
struct LatestFileAttemptRow: View {
    let source: FileRefreshDiagnostics.Source
    var saved: AcquisitionAttempt? = nil
    @State private var revision = 0

    var body: some View {
        Group {
            if let status = FilePipeline.shared.snapshot[source], let finished = status.finishedAt {
                LabeledContent("直近の確認") {
                    Text("\(Text(finished, format: JapaneseDateDisplay.timestamp))・\(Self.result(status))")
                }
            } else if let saved {
                LabeledContent("直近の確認") {
                    Text("\(Text(saved.date, format: JapaneseDateDisplay.timestamp))・\(saved.cancelled == true ? String(localized: "中止しました") : saved.failure == nil ? String(localized: "確認しました") : String(localized: "失敗しました"))")
                }
            }
        }
        .id(revision)
        .onReceive(NotificationCenter.default.publisher(for: .filePipelineChanged).receive(on: RunLoop.main)) { _ in revision += 1 }
    }

    static func result(_ status: FilePipeline.Status) -> String {
        switch FileCheckRun.outcome(of: status) {
        case .unchanged: return String(localized: "変更なし")
        case .reanalyzed: return String(localized: "解析結果を更新しました")
        case .updated: return String(localized: "更新しました")
        case .failed: return String(localized: "失敗しました")
        case .cancelled: return String(localized: "中止しました")
        case .replaced: return String(localized: "選び直しました")
        case .pending, .waitingForPrevious, .running: return String(localized: "確認中")
        }
    }
}

/// Files whose change monitoring could not start. The setting can be on while the
/// registration failed, so the file itself says so (#237 ch.5 and ch.12).
enum FileMonitorProblems {
    typealias Source = FileRefreshDiagnostics.Source

    @MainActor
    static func failed(materials: MaterialsModel?, specials: SpecialSchedulesModel?) -> [Source] {
        let registrations = (materials?.fileMonitor.registrations ?? [:])
            .merging(specials?.fileMonitor.registrations ?? [:]) { first, _ in first }
        return Source.allCases.filter {
            registrations[$0.rawValue] == .failed || registrations[$0.rawValue] == .timedOut
        }
    }
}

struct FileMonitorWarning: View {
    let sources: [FileRefreshDiagnostics.Source]

    var body: some View {
        if !sources.isEmpty {
            InlineWarning(verbatim: String.localizedStringWithFormat(
                NSLocalizedString("%@の変更を自動で確認できません。「このファイルの更新を確認」で確認してください。", comment: "Warning when change monitoring of selected files could not start. The argument lists the file types."),
                sources.map(\.title).joined(separator: NSLocalizedString("、", comment: "Separator between file type names."))))
                .accessibilityIdentifier("file-monitor-failed")
        }
    }
}
