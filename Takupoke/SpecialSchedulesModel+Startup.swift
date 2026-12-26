import Foundation
import SwiftUI

extension SpecialSchedulesModel {
    func runPendingFileRefresh() {
        if waitsToRenew { renewStoredAnalyses() }
        let requested = fileRefreshQueue.take(ready: ready, busy: busy, blocked: Set(FilePipeline.shared.activeSources.map(\.rawValue)).union(fileMonitor.blockedSources))
        guard !requested.isEmpty else { return }
        perform(success: nil) { store, control, _ in
            try Self.refreshSelectedFiles(store, requested: requested, control: control)
        }
    }

    /// Reads the selected copy with the current parser. When that copy cannot be read, the file of the
    /// result still in use is read, so the previous result stays usable.
    nonisolated static func renewStoredAnalyses(_ store: SpecialScheduleStore, control: AcquisitionControl) throws {
        for kind in SpecialScheduleKind.allCases {
            try control.check()
            guard let record = store.records[kind], let source = store.sources[kind], source.needsRenewal(of: record) else { continue }
            do {
                try Self.pipeline(store, kind: kind, reason: .automatic, control: control) { store, control in
                    control.pipelineTicket?.enter(.parsing)
                    let check: () throws -> Void = {
                        do { try control.check() } catch { throw PDFParseError(code: .cancelled) }
                    }
                    func read(_ url: URL, digest: String, name: String) throws -> SpecialScheduleAnalysis {
                        try SpecialScheduleParser.parse(PDFKitReader.readSpecial(url, check: check), kind: kind,
                                                        digest: digest, name: name, check: check)
                    }
                    var failure: Error?
                    if source.attemptParserVersion != SpecialScheduleAnalysis.parserVersion, let url = store.selectedURL(for: kind) {
                        do {
                            let analysis = try read(url, digest: source.digest, name: source.originalName)
                            try store.acceptParsedAnalysis(analysis, selectedURL: url, check: check)
                            control.pipelineTicket?.parsed()
                            return
                        } catch { failure = error }
                        try check()
                    }
                    if source.storedName != record.storedName, record.failedRenewalVersion != SpecialScheduleAnalysis.parserVersion {
                        do {
                            guard let url = store.savedURL(for: kind),
                                  try MaterialFileReader.copy(url, to: nil, isWorkbook: false, check: check).digest == record.digest else {
                                throw PDFParseError(code: .unreadable)
                            }
                            try store.renewRecord(read(url, digest: record.digest, name: record.analysis.sourceName))
                        } catch {
                            try check()
                            // Only a file which cannot be read is given up; another error can be gone at the next launch.
                            if error is PDFParseError || error as? MaterialError == .invalidFile { try store.recordFailedRenewal(kind) }
                        }
                    }
                    if let failure { throw failure }
                    control.pipelineTicket?.unchanged()
                }
            } catch {
                // The reason is kept with the file; the check of the original that follows reports its own result.
                try control.check()
            }
        }
    }

    nonisolated static func refreshSelectedFiles(_ store: SpecialScheduleStore, requested: Set<String>,
                                                 control: AcquisitionControl, force: Bool = false, reason: FilePipeline.Reason = .automatic) throws {
            var failure: Error?
            for kind in SpecialScheduleKind.allCases where requested.contains(kind.rawValue) {
                try control.check()
                guard let source = store.sources[kind] else { continue }
                let diagnosticSource = FileRefreshDiagnostics.Source(rawValue: kind.rawValue)
                FileRefreshDiagnostics.shared.record(.refreshStarted, source: diagnosticSource)
                let record = store.records[kind]
                let saved = record.flatMap { RecoveryConversion.trustsAcquisitionCache($0.analysis,hash:source.digest) ? $0:nil }
                // As in needsAnalysis, a stopped reading or one that could not be saved says nothing about the file.
                let isUndecided = source.failure.map { $0.code == .cancelled || $0.code == .storage } ?? true
                let needsClockValidation = kind == .exam && isUndecided && saved?.digest == source.digest
                    && saved?.analysis.consecutiveTimes == nil && saved?.analysis.recoveredExamClockEvidence == nil
                let needsAnalysis = PDFParseAttempt.needsAnalysis(digest: source.digest, parserVersion: SpecialScheduleAnalysis.parserVersion,
                    analysisDigest: saved?.digest, analysisVersion: saved?.analysis.version, attemptDigest: source.digest,
                    failure: source.failure, attemptVersion: source.attemptParserVersion)
                do {
                    try Self.pipeline(store, kind: kind, reason: force ? .manual : reason, control: control) { store, control in
                    if reason == .manual, source.grant == nil { throw MaterialError.accessExpired }
                    var changed = false
                    if let grant = source.grant {
                        let staged = store.newStagingURL()
                        defer { store.discardStaging(staged) }
                        let reference = try MaterialBookmarkResolution.resolve(grant.bookmark)
                        let selection = ScopedMaterialSelection(reference.url)
                        let acquired = try selection.access { _ in
                            let copy = try Self.copy(selection, to: staged, kind: kind, control: control)
                            guard reference.isStale else { return (copy, Optional<SourceGrant>.none) }
                            guard let saved = store.selectedURL(for: kind) else { throw MaterialError.bookmarkStale }
                            let renewed = try reference.renewedGrant(grant, receivedDigest: copy.digest, savedDigest: source.digest) {
                                try MaterialFileReader.copy(saved, to: nil, isWorkbook: false, check: control.check).digest
                            }
                            return (copy, renewed)
                        }
                        let ((name, count, digest, receipt), renewed) = acquired
                        FileRefreshDiagnostics.shared.record(digest == source.digest ? .hashSame : .hashChanged,
                                                             source: diagnosticSource)
                        control.pipelineTicket?.enter(.validating)
                        try control.check()
                        if digest == source.digest, (!force || renewed != nil), store.hasSelectedFile(kind) {
                            control.pipelineTicket?.unchanged()
                            try store.recordSuccessfulCheck(kind, digest: digest, originalName: name, renewedGrant: renewed)
                        } else {
                            try store.saveSelection(staged: staged, kind: kind, originalName: name,
                                                    byteCount: count, digest: digest, grant: grant)
                            changed = true
                        }
                        if let ticket = control.pipelineTicket { ticket.afterCommit { receipt.acknowledge() } }
                    else { receipt.acknowledge() }
                        control.recordProviderAcquisition(kind.rawValue)
                    }
                    // Check the provider before retrying an older local parser failure.
                    // A malformed old copy must not prevent acquiring its replacement.
                    if changed || needsAnalysis || needsClockValidation || force {
                        guard let selectedURL = store.selectedURL(for: kind),
                              let selectedSource = store.sources[kind] else { throw MaterialError.unavailable }
                        control.pipelineTicket?.enter(.parsing)
                        let parseCheck: () throws -> Void = {
                            do { try control.check() } catch { throw PDFParseError(code: .cancelled) }
                        }
                        let pages = try PDFKitReader.readSpecial(selectedURL, check: parseCheck)
                        let analysis = try SpecialScheduleParser.parse(pages, kind: kind,
                                                                       digest: selectedSource.digest,
                                                                       name: selectedSource.originalName,
                                                                       check: parseCheck)
                        control.pipelineTicket?.enter(.validating)
                        try parseCheck()
                        try store.acceptParsedAnalysis(analysis, selectedURL: selectedURL, check: parseCheck)
                        control.pipelineTicket?.parsed()
                    }
                    }
                } catch {
                    if (error as? FilePipeline.Failure) == .cancelled || (error as? FilePipeline.Failure) == .stale {
                        try control.check()
                        FileRefreshDiagnostics.shared.record(.cancelled, source: diagnosticSource)
                        failure = error
                        continue
                    }
                    if FileOperationOutcome.isCancellation(error) {
                        FileRefreshDiagnostics.shared.record(.cancelled, source: diagnosticSource)
                        throw error
                    }
                    FileRefreshDiagnostics.shared.record(.refreshFailed, source: diagnosticSource)
                    failure = error
                }
            }
            if let failure { throw failure }
    }
}
