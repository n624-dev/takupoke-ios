import SwiftUI

/// Holds the manual file checks the user started, so their progress and results stay
/// visible after leaving and reopening a screen (#237). Only the latest run of each scope is
/// kept: the check of all selected files, and each file's own check. Nothing is saved; after
/// a relaunch the current state comes from each file's saved check record.
@MainActor
final class FileCheckCenter: ObservableObject {
    typealias Source = FileRefreshDiagnostics.Source
    static let shared = FileCheckCenter()

    @Published private(set) var selectedFiles: FileCheckRun?
    @Published private(set) var singleFiles: [Source: FileCheckRun] = [:]
    private var cancelled = Set<UUID>()
    private weak var materials: MaterialsModel?
    private weak var specials: SpecialSchedulesModel?
    private var watcher: Task<Void, Never>?

    /// 「選択したファイルの更新を確認」: every selected file that can be checked.
    @discardableResult
    func checkSelectedFiles(materials: MaterialsModel, specials: SpecialSchedulesModel) -> UUID? {
        attach(materials, specials)
        let started = Date()
        let regular = materials.checkForUpdates()
        let special = specials.checkForUpdates()
        guard regular != nil || special != nil else { return nil }
        let run = FileCheckRun(sources: Array((regular?.requested ?? []).union(special?.requested ?? [])
                                    .union(regular?.deferred ?? []).union(special?.deferred ?? [])),
                               deferred: (regular?.deferred ?? []).union(special?.deferred ?? []), startedAt: started)
        selectedFiles = run
        refresh()
        return run.id
    }

    /// 「このファイルの更新を確認」.
    func check(_ source: Source, materials: MaterialsModel? = nil, specials: SpecialSchedulesModel? = nil) {
        attach(materials, specials)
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
        for run in [selectedFiles].compactMap({ $0 }) + Array(singleFiles.values) where !run.isFinished { cancelled.insert(run.id) }
        refresh()
    }

    func isRunning(_ id: UUID?) -> Bool {
        guard let id else { return false }
        return ([selectedFiles].compactMap { $0 } + Array(singleFiles.values)).contains { $0.id == id && !$0.isFinished }
    }

    /// Returns when the run has an answer for every file (or was replaced).
    func waitUntilFinished(_ id: UUID) async {
        while isRunning(id) && !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 300_000_000)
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
        selectedFiles?.isFinished == false || singleFiles.values.contains { !$0.isFinished }
    }

    private func refresh() {
        let statuses = FilePipeline.shared.observation.statuses
        let active = FilePipeline.shared.activeSources
        let idle = materials?.busy != true && specials?.busy != true
        let pending = Set((materials?.pendingManualChecks.compactMap { Source(rawValue: $0.rawValue) } ?? []) +
                          (specials?.pendingManualChecks.compactMap { Source(rawValue: $0.rawValue) } ?? []))
        func advanced(_ run: FileCheckRun) -> FileCheckRun {
            var run = run
            run.update(statuses: statuses, cancelled: cancelled.contains(run.id))
            // A file that never reached the pipeline while everything is idle has no answer to wait for.
            if !run.isFinished, idle, active.isDisjoint(with: run.sources), pending.isDisjoint(with: run.sources) {
                run.finishRemaining()
            }
            return run
        }
        if let run = selectedFiles, !run.isFinished {
            let next = advanced(run)
            if next != run { selectedFiles = next }
        }
        for (source, run) in singleFiles where !run.isFinished {
            let next = advanced(run)
            if next != run { singleFiles[source] = next }
        }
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
        case .pending, .waitingForPrevious, .running: return String(localized: "確認中")
        }
    }
}
