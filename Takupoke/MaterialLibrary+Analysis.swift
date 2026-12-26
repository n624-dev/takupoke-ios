import Foundation

extension MaterialLibrary {
    /// Hide a rejected recovery projection without deleting its stored audit.
    /// Strict results have no recovery payload and retain their existing path.
    static func displayableTimetables(_ state: MaterialLibraryState) -> (state:MaterialLibraryState,rejected:Set<String>) {
        var visible = state, rejected = Set<String>()
        for (key,analysis) in state.pdfAnalyses ?? [:] where analysis.recovery != nil {
            if let proved = try? RecoveryValidator.recertifiedTimetable(analysis,hash:analysis.sourceDigest) { visible.pdfAnalyses?[key] = proved }
            else { visible.pdfAnalyses?.removeValue(forKey:key); rejected.insert(key) }
        }
        if var old = state.changeAnalysis, old.version < 13,
           let source = state.record(for: .changes),
           let saved = source.source.personalChanges?.rows,
           old.sourceDigest == saved.digest, old.defaultYear == saved.defaultYear,
           saved.sourceIdentity == (source.source.selectionID ?? source.storedName) {
            let originals = saved.readableOriginals()
            for index in old.records.indices where old.records[index].readableOriginal == nil {
                old.records[index].readableOriginal = originals[old.records[index].raw_text]
            }
            visible.changeAnalysis = old
        }
        return (visible,rejected)
    }

    func saveChangeAnalysis(_ analysis: ChangeAnalysis, authorizeWeekdayCorrection: Bool = false, authorizeRowSkip: Bool = false,
                            check: () throws -> Void = {}) throws {
        guard state.record(for: .changes)?.digest == analysis.sourceDigest,
              analysis.version == ChangeAnalysis.parserVersion,
              analysis.hasValidRecordCount, analysis.excludedSourceRowCount == nil else {
            throw ChangeParseError(code: .storage)
        }
        var next = state
        if let consent = analysis.weekdayConsent {
            guard consent.matches(digest: analysis.sourceDigest, defaultYear: analysis.defaultYear),
                  authorizeWeekdayCorrection || state.record(for: .changes)?.source.weekdayConsent == consent,
                  let index = next.records.firstIndex(where: { $0.kind == .changes }) else { throw ChangeParseError(code: .storage) }
            next.records[index].source.weekdayConsent = consent
        }
        if let consent = analysis.rowSkipConsent {
            let saved = state.record(for: .changes)?.source.rowSkipConsent
            let revalidated = saved.map {
                $0.parserVersion < ChangeAnalysis.parserVersion && $0.rows == consent.rows &&
                $0.identifies(sourceIdentity: consent.sourceIdentity, digest: consent.digest,
                              defaultYear: consent.defaultYear)
            } == true
            guard let index = next.records.firstIndex(where: { $0.kind == .changes }),
                  consent.matches(sourceIdentity: next.records[index].source.selectionID ?? next.records[index].storedName,
                                  digest: analysis.sourceDigest, defaultYear: analysis.defaultYear),
                  authorizeRowSkip || saved == consent || revalidated else { throw ChangeParseError(code: .storage) }
            next.records[index].source.rowSkipConsent = consent
        } else if let index = next.records.firstIndex(where: { $0.kind == .changes }),
                  let saved = next.records[index].source.rowSkipConsent {
            // A success must never silently omit the exclusions used to obtain it.
            guard authorizeRowSkip || !saved.identifies(sourceIdentity: next.records[index].source.selectionID ?? next.records[index].storedName,
                                   digest: analysis.sourceDigest, defaultYear: analysis.defaultYear) else {
                throw ChangeParseError(code: .storage)
            }
            next.records[index].source.rowSkipConsent = nil
        }
        var accepted = analysis
        accepted.sourceModifiedAt = state.record(for: .changes)?.sourceModifiedAt
        accepted.sourceSelectionIdentity = state.record(for: .changes).map { $0.source.selectionID ?? $0.storedName }
        let layout = state.record(for: .changes)?.source.personalChanges?.layout
        try accepted.retainLastKnown(from: state.changeAnalysis, excludedRows: Set(analysis.rowSkipConsent?.rows ?? []),
                                     headings: Set((layout?.original ?? []).map(ChangeNormalizer.headingKey)), check: check)
        next.changeAnalysis = accepted
        next.changeParseAttempt = ChangeParseAttempt(date: analysis.parsedAt, sourceDigest: analysis.sourceDigest,
                                                     defaultYear: analysis.defaultYear, failure: nil, parserVersion: ChangeAnalysis.parserVersion)
        try check()
        try persist(next)
    }

    func savePDFAnalysis(_ analysis: PDFAnalysis) throws {
        guard Self.validPDFAnalysis(analysis), state.record(for: analysis.kind)?.digest == analysis.sourceDigest else {
            throw PDFParseError(code: .storage)
        }
        if analysis.recovery?.previousAcceptance != nil {
            guard let old = state.pdfAnalyses?[analysis.kind.rawValue],
                  let proved = try RecoveryValidator.recertifiedTimetable(old,hash:analysis.sourceDigest),
                  try JSONEncoder.sortedRecoveryEncoding(proved) == JSONEncoder.sortedRecoveryEncoding(analysis) else { throw PDFParseError(code:.storage) }
        }
        var next = state
        var analyses = next.pdfAnalyses ?? [:]
        var attempts = next.pdfParseAttempts ?? [:]
        analyses[analysis.kind.rawValue] = analysis
        attempts[analysis.kind.rawValue] = PDFParseAttempt(date: analysis.parsedAt, sourceDigest: analysis.sourceDigest, failure: nil, parserVersion: PDFAnalysis.currentVersion(for: analysis.kind))
        next.pdfAnalyses = analyses
        next.pdfParseAttempts = attempts
        try persist(next)
    }

    /// Runs on the existing serial acquisition worker. The database's
    /// generation-checked transaction re-reads the previous stored snapshot.
    @discardableResult
    func recertifyAcceptedTimetable(hash: String) throws -> Bool {
        guard state.record(for:.timetable)?.digest == hash,
              let original = state.pdfAnalyses?[MaterialKind.timetable.rawValue],
              let current = try RecoveryValidator.recertifiedTimetable(original,hash:hash) else { return false }
        guard current.version != original.version || current.recovery != original.recovery else { return true }
        var next = state
        next.pdfAnalyses?[MaterialKind.timetable.rawValue] = current
        next.pdfParseAttempts?[MaterialKind.timetable.rawValue] = PDFParseAttempt(date:original.parsedAt,sourceDigest:hash,failure:nil,parserVersion:PDFAnalysis.parserVersion)
        try persist(next)
        return true
    }

    func recordPDFFailure(_ error: PDFParseError, kind: MaterialKind) throws {
        let parserVersion = PDFAnalysis.currentVersion(for: kind)
        let source = state.record(for: kind)
        if kind == .timetable, error.code == .cancelled, let source,
           let previous = state.pdfParseAttempts?[kind.rawValue], previous.recoveryJob?.state == .pending,
           RecoveryPolicy.mayRecover(digest: source.digest, kind: .timetable, parserVersion: parserVersion,
                                     attemptDigest: previous.sourceDigest, attemptVersion: previous.parserVersion,
                                     failure: previous.failure, job: previous.recoveryJob) { return }
        var next = state
        var attempts = next.pdfParseAttempts ?? [:]
        attempts[kind.rawValue] = PDFParseAttempt(date: Date(), sourceDigest: source?.digest, failure: error,
            recoveryJob: kind == .timetable && RecoveryPolicy.eligible(error) && !(state.pdfAnalyses?[kind.rawValue]?.version == parserVersion && RecoveryValidator.previouslyAccepted(state.pdfAnalyses?[kind.rawValue]?.recovery, hash:source?.digest ?? "")) ? source.map {
                RecoveryJob(pdfHash: $0.digest, kind: .timetable, state: .pending, createdAt: Date())
            } : nil, parserVersion: parserVersion)
        next.pdfParseAttempts = attempts
        try persist(next)
    }

    func clearWeekdayConsent() throws {
        guard let index = state.records.firstIndex(where: { $0.kind == .changes }), state.records[index].source.weekdayConsent != nil else { return }
        var next = state; next.records[index].source.weekdayConsent = nil
        try persist(next)
    }

    func clearRowSkipConsent() throws {
        guard let index = state.records.firstIndex(where: { $0.kind == .changes }), state.records[index].source.rowSkipConsent != nil else { return }
        var next = state; next.records[index].source.rowSkipConsent = nil
        try persist(next)
    }

    func recordParseFailure(_ error: ChangeParseError, defaultYear: Int?) throws {
        var next = state
        next.changeParseAttempt = ChangeParseAttempt(date: Date(), sourceDigest: state.record(for: .changes)?.digest,
                                                     defaultYear: defaultYear, failure: error, parserVersion: ChangeAnalysis.parserVersion)
        try persist(next)
    }
}
