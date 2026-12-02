import Foundation

extension MaterialWorker {
    func recoverStoredChanges(defaultYear: Int?, control: AcquisitionControl) throws {
        guard let library, library.needsStoredChangeAnalysis(defaultYear: defaultYear) else { return }
        try pipeline(.changes, reason: .automatic, control: control) { worker, inner in
            try worker.analyzeChanges(defaultYear: defaultYear, control: inner)
        }
    }

    func analyzeChanges(defaultYear: Int?, control: AcquisitionControl, authorizeWeekdayCorrection: Bool = false) throws {
        if control.pipelineTicket == nil {
            try pipeline(.changes, reason: .manual, control: control) { worker, inner in try worker.analyzeChanges(defaultYear: defaultYear, control: inner, authorizeWeekdayCorrection: authorizeWeekdayCorrection) }
            return
        }
        control.pipelineTicket?.enter(.parsing)
        guard let library = library, let record = library.state.record(for: .changes) else {
            throw ChangeParseError(code: .invalidArchive)
        }
        do {
            let check = {
                do { try control.check() }
                catch { throw ChangeParseError(code: .cancelled) }
            }
            if record.source.weekdayConsent.map({ $0.parserVersion < ChangeAnalysis.parserVersion }) == true ||
                record.source.rowSkipConsent.map({ $0.parserVersion < ChangeAnalysis.parserVersion }) == true {
                try library.captureLegacyChangeEdits(check: check)
            }
            if let year = defaultYear, library.state.record(for: .changes)?.source.personalChanges?.year == year {
                let view = try library.changeEditor(year: year, check: check)
                try library.reconcileChangeEdits(view, year: year)
                guard !view.requiresLayoutConfirmation, view.conflicts.isEmpty else { throw ChangeParseError(code: .staleConfirmation) }
                try library.saveChangeEditor(view, year: year, expectedIdentity: record.source.selectionID ?? record.storedName,
                    expectedDigest: record.digest, edits: view.edits, manual: false, check: check)
                control.pipelineTicket?.parsed()
                return
            }
            if let saved = record.source.weekdayConsent, !saved.matches(digest: record.digest, defaultYear: defaultYear) {
                try library.clearWeekdayConsent()
            }
            let useDate = authorizeWeekdayCorrection || library.state.record(for: .changes)?.source.weekdayConsent?.matches(digest: record.digest, defaultYear: defaultYear) == true
            try library.reanalyzeChanges(defaultYear: defaultYear, dateDerivedWeekdays: useDate,
                authorizeWeekdayCorrection: authorizeWeekdayCorrection, check: check)
            control.pipelineTicket?.parsed()
        } catch {
            let failure = (error as? ChangeParseError) ?? ChangeParseError(code: .storage)
            do { try library.recordParseFailure(failure, defaultYear: defaultYear) }
            catch { throw ChangeParseError(code: .storage) }
            throw failure
        }
    }

    func skipChangeRows(_ preview: ChangePreview, rows: Set<Int>, defaultYear: Int, control: AcquisitionControl, correctWeekdays: Bool = false) throws {
        if control.pipelineTicket == nil {
            try pipeline(.changes, reason: .review, control: control) { worker, inner in try worker.skipChangeRows(preview, rows: rows, defaultYear: defaultYear, control: inner, correctWeekdays: correctWeekdays) }
            return
        }
        guard preview.canSkipRows, preview.defaultYear == defaultYear else { throw ChangeParseError(code: .unsupported) }
        try library?.stabilizeLegacyChangeSelection()
        try refresh(.changes, control: control)
        guard let library = library else { throw ChangeParseError(code: .storage) }
        do {
            control.pipelineTicket?.enter(.parsing)
            try library.applyRowSkips(preview, rows: rows, defaultYear: defaultYear, correctWeekdays: correctWeekdays, check: {
                do { try control.check() } catch { throw ChangeParseError(code: .cancelled) }
            })
        } catch {
            let failure = (error as? ChangeParseError) ?? ChangeParseError(code: .storage)
            // A stale confirmation did not parse the newly acquired source.
            if let record = library.state.record(for: .changes),
               record.digest == preview.sourceDigest,
               (record.source.selectionID ?? record.storedName) == preview.sourceIdentity {
                do { try library.recordParseFailure(failure, defaultYear: defaultYear) }
                catch { throw ChangeParseError(code: .storage) }
            }
            throw failure
        }
    }

    func correctWeekdays(_ preview: ChangePreview, defaultYear: Int, control: AcquisitionControl) throws {
        if control.pipelineTicket == nil {
            try pipeline(.changes, reason: .review, control: control) { worker, inner in try worker.correctWeekdays(preview, defaultYear: defaultYear, control: inner) }
            return
        }
        guard preview.canCorrectWeekdays, preview.defaultYear == defaultYear else { throw ChangeParseError(code: .unsupported) }
        try library?.stabilizeLegacyChangeSelection()
        try refresh(.changes, control: control)
        guard let source = library?.state.record(for: .changes), source.digest == preview.sourceDigest,
              (source.source.selectionID ?? source.storedName) == preview.sourceIdentity else { throw ChangeParseError(code: .staleConfirmation) }
        try control.check()
        try analyzeChanges(defaultYear: defaultYear, control: control, authorizeWeekdayCorrection: true)
    }

    func analyzePDF(kind: MaterialKind, control: AcquisitionControl) throws {
        if control.pipelineTicket == nil && kind != .events {
            try pipeline(kind, reason: .manual, control: control) { worker, inner in try worker.analyzePDF(kind: kind, control: inner) }
            return
        }
        control.pipelineTicket?.enter(.parsing)
        let diagnostics = kind == .timetable ? PDFDiagnosticRecorder() : nil
        diagnostics?.record(.start)
        if kind == .timetable { timetableReadReport = nil; timetableFailure = nil }
        let check = {
            do { try control.check() } catch { throw PDFParseError(code: .cancelled) }
        }
        var diagnosticURL: URL?
        var succeeded = false
#if DEBUG && TAKUPOKE_INTERNAL_DIAGNOSTICS
        defer {
            if kind == .timetable {
                var full = diagnosticURL.map { PDFKitReader.diagnose($0, check: check) } ?? PDFFullReadDiagnostic()
                if diagnosticURL == nil { full.incomplete.append(.unavailable) }
                diagnostics?.record(.complete)
                full.sourceName = library?.state.record(for: kind)?.originalName
                full.analysisSucceeded = succeeded
                full.attemptFailure = timetableFailure
                full.trace = diagnostics?.snapshot
                // Full source data stays in memory; the ordinary manifest stores
                // only the previous result and the bounded numeric failure trace.
                timetableReadReport = (try? PDFFullDiagnosticEncoding.report(full)) ??
                    (try? full.jsonData()).flatMap { String(data: $0, encoding: .utf8) }.map { "TAKUPOKE-PDF-FULL-JSON-1\n" + $0 }
            }
        }
#endif
        do {
            diagnostics?.record(.material)
            guard kind != .changes, let library = library, let record = library.state.record(for: kind),
                  let url = library.localURL(for: kind) else { throw PDFParseError(code: .unreadable) }
            diagnosticURL = url
            let captured = kind == .timetable ? RecoveryReadCapture() : nil
            if kind == .timetable { recoveryCapture = captured; recoveryCapturedStoredName = record.storedName }
            let pages = try PDFKitReader.read(url, kind: kind, diagnostics: diagnostics, capture: captured, check: check)
            diagnostics?.record(.parse, values: [Double(pages.count)])
            let analysis = try PDFSchoolParser.parse(pages, kind: kind, digest: record.digest, name: record.originalName, check: check)
            diagnostics?.record(.parseComplete, values: [Double(analysis.lessons.count), Double(analysis.events.count)])
            control.pipelineTicket?.enter(.validating)
            try check()
            diagnostics?.record(.save)
            do { try library.savePDFAnalysis(analysis) } catch { throw PDFParseError(code: .storage) }
            control.pipelineTicket?.parsed()
            diagnostics?.record(.saveComplete)
            succeeded = true
        } catch {
            var failure = diagnostics?.attaching(to: error) ?? ((error as? PDFParseError) ?? PDFParseError(code: .unreadable))
            if kind == .timetable { timetableFailure = failure }
            diagnostics?.record(.failureSave)
            do {
                if let library = library {
                    try library.recordPDFFailure(failure, kind: kind)
                    diagnostics?.record(.failureSaved)
                } else { diagnostics?.record(.failureSaveFailed) }
            } catch {
                diagnostics?.record(.failureSaveFailed)
                let storage = diagnostics?.attaching(to: PDFParseError(code: .storage)) ?? PDFParseError(code: .storage)
                if kind == .timetable { timetableFailure = storage }
                throw storage
            }
            if let diagnostics = diagnostics { failure.trace = diagnostics.snapshot }
            if kind == .timetable { timetableFailure = failure }
            throw failure
        }
    }

    func pdfURL(for kind: MaterialKind) -> URL? { library?.localURL(for: kind) }

    func saveRecoveredTimetable(_ analysis: PDFAnalysis, in library: MaterialLibrary) throws {
        try library.savePDFAnalysis(analysis)
        timetableFailure = nil
    }

    func previewChanges(defaultYear: Int? = nil, control: AcquisitionControl) throws {
        if control.pipelineTicket == nil {
            try pipeline(.changes, reason: .review, control: control) { worker, inner in try worker.previewChanges(defaultYear: defaultYear, control: inner) }
            return
        }
        control.pipelineTicket?.enter(.parsing)
        guard let library = library else { throw ChangeParseError(code: .storage) }
        try library.stabilizeLegacyChangeSelection()
        let check = {
            do { try control.check() }
            catch { throw ChangeParseError(code: .cancelled) }
        }
        changePreview = try library.previewChanges(defaultYear: defaultYear, check: check)
        // No manifest write: neither the last success nor the failed attempt changes.
    }
}
