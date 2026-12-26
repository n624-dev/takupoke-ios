import Foundation
import UIKit

extension MaterialsModel {
    /// The files this manual check covers: those started now, and those that wait for an
    /// earlier operation first (#237). Nil when nothing could start.
    @discardableResult
    func checkForUpdates(_ kind: MaterialKind? = nil) -> (requested: Set<FileRefreshDiagnostics.Source>, deferred: Set<FileRefreshDiagnostics.Source>)? {
        guard ready else { return nil }
        let selected = (kind.map { [$0] } ?? [.timetable, .changes]).filter { state.record(for: $0) != nil }
        // While another operation of this model runs, the check waits in the existing queue
        // instead of being dropped (#237 ch.8). So does the check of a file that is still being read or retried.
        let blocked = busy ? Set(selected.map(\.rawValue)) :
            fileMonitor.blockedSources.union(selected.map(\.rawValue).filter { FilePipeline.shared.isRecovering($0) })
        pendingManualChecks.formUnion(selected.filter { blocked.contains($0.rawValue) })
        let requested = Set(selected.map(\.rawValue)).subtracting(blocked)
        let deferred = Set(selected.filter { blocked.contains($0.rawValue) }.compactMap { FileRefreshDiagnostics.Source(rawValue: $0.rawValue) })
        guard !requested.isEmpty else { return deferred.isEmpty ? nil : ([], deferred) }
        let previous = currentOperationID
        let year = automaticChangeSchoolYear
        perform(success: NSLocalizedString("選択済みファイルの更新を確認しました。", comment: "Status or recovery instruction for timetable file analysis."), preserveChangePreview: true) { worker, control in
            try Self.refreshSelectedFiles(worker, requested: requested, year: year, control: control, reason: .manual)
        }
        let started = Set(requested.compactMap(FileRefreshDiagnostics.Source.init(rawValue:)))
        recordCheckOperation(started, previous: previous)
        return (started, deferred)
    }

    func setFileMonitoring(_ foreground: Bool) {
        observePipeline(foreground)
        if !foreground && UIApplication.shared.applicationState != .active { leftApp = true }
        // Opening the app ends the user's pause. Replacing the school data while the app stays open does not.
        if foreground && !fileRefreshQueue.foreground && leftApp { FileRefreshQueue.setPausedByUser(false) }
        fileRefreshQueue.setForeground(foreground)
        fileMonitor.setForeground(foreground)
        if foreground {
            leftApp = false
            if FileRefreshQueue.pausedByUser() { pauseAutomaticChecks() }
        }
    }

    func updateFileMonitoring(retryFailedFor acquired: Set<String>) {
        fileMonitor.update([MaterialKind.timetable, .changes].compactMap { kind in
            guard let source = state.record(for: kind)?.source, source.grant != nil else { return nil }
            return SelectedFileSource(id: kind.rawValue, grant: source.grant, childName: source.childName)
        }, retryFailedFor: acquired)
    }

    func runPendingFileRefresh() {
        if waitsToRenew { renewStoredFiles() }
        let year = automaticChangeSchoolYear
        var blocked = Set(FilePipeline.shared.activeSources.map(\.rawValue)).union(fileMonitor.blockedSources)
        // Without a school year the changes cannot be read. The request waits for it instead of being used up.
        if year == nil || schoolYearIsBeingEdited { blocked.insert(MaterialKind.changes.rawValue) }
        let requested = fileRefreshQueue.take(ready: ready, busy: busy, blocked: blocked)
        guard !requested.isEmpty else { return }
        perform(success: NSLocalizedString("保存済みファイルの変更を確認しました。", comment: "Status or recovery instruction for timetable file analysis."), preserveChangePreview: true) { worker, control in
            try Self.refreshSelectedFiles(worker, requested: requested, year: year, control: control)
        }
    }

    nonisolated static func refreshSelectedFiles(_ worker: MaterialWorker, requested: Set<String>,
                                                 year: Int?, control: AcquisitionControl, reason: FilePipeline.Reason = .automatic) throws {
        try SelectedFileRefresher.refresh(requested: requested, check: control.check) { kind in
            try worker.pipeline(kind, reason: reason, control: control) { worker, control in
                if reason == .manual, worker.library?.state.record(for: kind)?.source.grant == nil {
                    throw MaterialError.accessExpired
                }
                try worker.refreshIfChanged(kind, defaultYear: year, control: control)
            }
        }
    }
}
