import Foundation
import UIKit

extension SpecialSchedulesModel {
    /// The files this manual check covers: those started now, and those that wait for an
    /// earlier operation first (#237). Nil when nothing could start.
    @discardableResult
    func checkForUpdates(_ kind: SpecialScheduleKind? = nil) -> (requested: Set<FileRefreshDiagnostics.Source>, deferred: Set<FileRefreshDiagnostics.Source>)? {
        guard ready else { return nil }
        let selected = (kind.map { [$0] } ?? SpecialScheduleKind.allCases).filter { sources[$0] != nil }
        // While another operation of this model runs, the check waits in the existing queue
        // instead of being dropped (#237 ch.8). So does the check of a file that is still being read or retried.
        let blocked = busy ? Set(selected.map(\.rawValue)) :
            fileMonitor.blockedSources.union(selected.map(\.rawValue).filter { FilePipeline.shared.isRecovering($0) })
        pendingManualChecks.formUnion(selected.filter { blocked.contains($0.rawValue) })
        let requested = Set(selected.map(\.rawValue)).subtracting(blocked)
        let deferred = Set(selected.filter { blocked.contains($0.rawValue) }.compactMap { FileRefreshDiagnostics.Source(rawValue: $0.rawValue) })
        guard !requested.isEmpty else { return deferred.isEmpty ? nil : ([], deferred) }
        let previous = currentOperationID
        perform(success: NSLocalizedString("選択済みファイルの更新を確認しました。", comment: "Status or recovery instruction for timetable file analysis.")) { store, control, _ in
            try Self.refreshSelectedFiles(store, requested: requested, control: control, reason: .manual)
        }
        let started = Set(requested.compactMap(FileRefreshDiagnostics.Source.init(rawValue:)))
        recordCheckOperation(started, previous: previous)
        return (started, deferred)
    }

    func refresh(_ kind: SpecialScheduleKind) {
        guard ready, sources[kind]?.grant != nil else { return }
        if busy || FilePipeline.shared.isRecovering(kind.rawValue) || fileMonitor.isRegistering(kind.rawValue) {
            pendingManualRefresh.insert(kind); return
        }
        perform(success: String.localizedStringWithFormat(NSLocalizedString("%@を再取得して解析しました。", comment: "Completed file action. The argument is the title of the timetable file type."), kind.title)) { store, control, _ in
            try Self.refreshSelectedFiles(store, requested: [kind.rawValue], control: control, force: true)
        }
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
        fileMonitor.update(SpecialScheduleKind.allCases.compactMap { kind in
            guard let source = sources[kind] else { return nil }
            return SelectedFileSource(id: kind.rawValue, grant: source.grant)
        }, retryFailedFor: acquired)
    }
}
