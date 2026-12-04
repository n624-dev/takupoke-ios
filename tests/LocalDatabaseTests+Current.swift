import Foundation
import XCTest
import GRDB
@testable import TakupokeParsing

extension LocalDatabaseTests {
    func testOpeningLibraryRecoversVerifiedCopiesAndPreservesOriginalStore() throws {
        let (db, library) = try runtimeStore()
        for kind in [MaterialKind.timetable, .changes] {
            let bytes = kind == .changes ? Data([0x50, 0x4b, 0x03, 0x04, 0x00]) : Data("%PDF-fictional".utf8)
            let staged = library.newStagingURL()
            try bytes.write(to: staged)
            let saved = try MaterialFileReader.copy(staged, to: nil, isWorkbook: kind == .changes, check: {})
            try library.commit(staged: staged, kind: kind, source: MaterialSource(), originalName: "fictional.\(kind.fileExtension)",
                               byteCount: saved.count, digest: saved.digest, modifiedAt: nil)
        }
        let prior = try XCTUnwrap(library.state.record(for: .timetable))
        let analysis = PDFAnalysis(kind: .timetable, sourceDigest: prior.digest, sourceName: prior.originalName,
            parsedAt: time, schoolYear: 2033, term: "前期", lessons: [
                PDFLesson(className: "3_IT", weekday: 1, period: 1,
                    names: .init(subject: "架空科目A", teacher: "架空教員A", room: ""),
                    sourceText: "架空原文", page: 1)
            ], events: [], notices: [])
        try library.savePDFAnalysis(analysis)
        let good = try XCTUnwrap(library.localURL(for: .timetable))
        let bad = try XCTUnwrap(library.localURL(for: .changes))
        try db.queue.write { db in
            try db.execute(sql: "UPDATE currentRecord SET record = ? WHERE kind = 'changes'", arguments: [Data([0x7B])])
        }
        try db.close()
        let oldDatabase = runtime.appendingPathComponent("library.sqlite")
        let originalBytes = try Data(contentsOf: oldDatabase)
        do {
            let recovered = try LocalMaterialDatabase.openLibrary(root: runtime)
            XCTAssertEqual(recovered.state.records.map(\.kind), [.timetable])
            XCTAssertEqual(recovered.state.pdfAnalyses?["timetable"]?.lessons.first?.names.subject, "架空科目A")
            XCTAssertEqual(try Data(contentsOf: XCTUnwrap(recovered.localURL(for: .timetable))), Data("%PDF-fictional".utf8))
            XCTAssertNotEqual(recovered.localURL(for: .timetable), good)
        }
        XCTAssertEqual(try Data(contentsOf: oldDatabase), originalBytes)
        XCTAssertTrue(FileManager.default.fileExists(atPath: bad.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: good.path))
        let reopened = try LocalMaterialDatabase.openLibrary(root: runtime)
        XCTAssertEqual(reopened.state.records.map(\.kind), [.timetable])
        XCTAssertNil(reopened.state.record(for: .changes))
    }

    func testAnalysisPDFURLUsesTheOriginalActuallyReferencedByTheSavedAnalysis() throws {
        let example = try fixture()
        let (db, library) = try runtimeStore()
        defer { try? db.close() }
        try acquire(library, kind: .timetable)
        let prior = try XCTUnwrap(library.localURL(for: .timetable))
        XCTAssertNil(library.analysisPDFURL(for: .timetable))
        let analysis = try XCTUnwrap(example.pdfAnalyses?["timetable"])
        try library.savePDFAnalysis(analysis)
        XCTAssertEqual(library.analysisPDFURL(for: .timetable), prior)

        try acquire(library, kind: .timetable, suffix: "fictional-new-original")
        try library.recordPDFFailure(PDFParseError(code: .ambiguous), kind: .timetable)
        let latest = try XCTUnwrap(library.localURL(for: .timetable))
        XCTAssertNotEqual(latest, prior)
        XCTAssertEqual(library.analysisPDFURL(for: .timetable), prior)
        let reopened = try LocalMaterialDatabase(url: runtime.appendingPathComponent("library.sqlite"))
        defer { try? reopened.close() }
        let restored = try MaterialLibrary(root: runtime, persistence: reopened)
        XCTAssertEqual(restored.analysisPDFURL(for: .timetable), prior)
        XCTAssertEqual(restored.localURL(for: .timetable), latest)
        XCTAssertNotEqual(try Data(contentsOf: prior), try Data(contentsOf: latest))
    }

    func testUnchangedAcquisitionOnlyReadsItsMetadataAndKeepsRollbackAndGenerationChecks() throws {
        let example = try fixture()
        let (db, library) = try runtimeStore()
        defer { try? db.close() }
        try acquire(library, kind: .events)
        try acquire(library, kind: .timetable)
        let timetable = try XCTUnwrap(example.pdfAnalyses?["timetable"])
        try library.savePDFAnalysis(timetable)
        try library.savePDFAnalysis(XCTUnwrap(example.pdfAnalyses?["events"]))
        let original = try XCTUnwrap(library.state.record(for: .events))
        let priorAttempt = try XCTUnwrap(library.state.attempts["events"])
        let initialState = try LocalMaterialDatabase.encode(library.state)
        let otherWriter = try LocalMaterialDatabase(url: runtime.appendingPathComponent("library.sqlite"))
        defer { try? otherWriter.close() }
        _ = try otherWriter.load()
        var source = original.source
        source.remoteETag = "fictional-new-validator"

        db.beforeCommit = { throw MaterialError.unavailable }
        XCTAssertThrowsError(try library.recordUnchanged(.events, source: source))
        XCTAssertEqual(try LocalMaterialDatabase.encode(library.state), initialState)
        XCTAssertEqual(try LocalMaterialDatabase.encode(db.load()), initialState)
        db.beforeCommit = {}

        var statements = [String]()
        try db.queue.write { database in
            database.trace { statements.append(String(describing: $0).lowercased()) }
        }
        try library.recordUnchanged(.events, source: source)
        try db.queue.write { $0.trace(nil) }
        XCTAssertTrue(statements.contains { $0.contains("update currentrecord set record") })
        XCTAssertFalse(statements.contains { $0.contains("from lesson") || $0.contains("from changerow") || $0.contains("analysis a") })
        let stored = try db.load()
        XCTAssertEqual(try LocalMaterialDatabase.encode(stored), try LocalMaterialDatabase.encode(library.state))
        let checked = try XCTUnwrap(stored.record(for: .events))
        XCTAssertEqual(checked.storedName, original.storedName)
        XCTAssertEqual(checked.lastAcquiredAt, original.lastAcquiredAt)
        XCTAssertEqual(checked.source.remoteETag, source.remoteETag)
        XCTAssertEqual(checked.lastCheckedAt, stored.attempts["events"]?.date)
        XCTAssertNotEqual(checked.lastCheckedAt, priorAttempt.date)
        let attempt = try XCTUnwrap(stored.attempts["events"])
        XCTAssertThrowsError(try otherWriter.saveAcquisition(checked, replacing: original, attempt: attempt, moveToEnd: false)) {
            guard case LocalMaterialDatabase.StoreError.staleState = $0 else {
                return XCTFail("Expected the old generation to be rejected")
            }
        }
        XCTAssertEqual(try LocalMaterialDatabase.encode(db.load()), try LocalMaterialDatabase.encode(stored))
    }

    func testUnchangedPipelineCommitsOnlyAcquisitionMetadataOnTheLiveDatabase() throws {
        let example = try fixture()
        let (db, library) = try runtimeStore()
        defer { try? db.close() }
        try acquire(library, kind: .timetable)
        try acquire(library, kind: .events)
        let saved = try XCTUnwrap(example.pdfAnalyses?["timetable"])
        try library.savePDFAnalysis(saved)
        let previous = try XCTUnwrap(library.state.record(for: .timetable))
        let expected = try library.pipelineIdentity(.timetable)
        let work = try library.isolatedCopy(at: runtime.appendingPathComponent("fictional-work"))
        let staged = work.newStagingURL()
        try Data(contentsOf: XCTUnwrap(work.localURL(for: .timetable))).write(to: staged)
        let modified = Date(timeIntervalSince1970: 1_700_000_000)
        try work.commit(staged: staged, kind: .timetable, source: previous.source,
                        originalName: previous.originalName, byteCount: previous.byteCount,
                        digest: previous.digest, modifiedAt: modified, reuseUnchanged: true)
        XCTAssertEqual(work.metadataOnlyAcquisition, .timetable)
        let ticket = FilePipeline.Ticket(source: .timetable, reason: .manual, period: .current(), limits: .init(), now: { 0 })
        ticket.acquired()
        var statements = [String]()
        try db.queue.write { $0.trace { statements.append(String(describing: $0).lowercased()) } }
        try library.acceptPipeline(work, kind: .timetable, expected: expected, ticket: ticket)
        try db.queue.write { $0.trace(nil) }
        XCTAssertFalse(statements.contains { $0.contains("from lesson") || $0.contains("analysis a") })
        XCTAssertNotNil(ticket.successDates.acquired)
        XCTAssertEqual(library.state.records.map(\.kind), [.events, .timetable])
        let stored = try db.load()
        XCTAssertEqual(stored.records.map(\.kind), [.events, .timetable])
        XCTAssertEqual(stored.record(for: .timetable)?.sourceModifiedAt, modified)
        XCTAssertEqual(stored.record(for: .timetable)?.storedName, previous.storedName)
        XCTAssertEqual(try LocalMaterialDatabase.encode(stored.pdfAnalyses?["timetable"]), try LocalMaterialDatabase.encode(saved))
    }

    func testCancellingTimetableReanalysisKeepsTheSameOriginalRecoveryJob() throws {
        let (db, library) = try runtimeStore()
        defer { try? db.close() }
        let version = PDFAnalysis.currentVersion(for: .timetable)
        func assertRetryableCancellation() throws {
            let digest = try XCTUnwrap(library.state.record(for: .timetable)?.digest)
            let attempt = try XCTUnwrap(db.load().pdfParseAttempts?["timetable"])
            XCTAssertEqual(attempt.failure?.code, .cancelled)
            XCTAssertNil(attempt.recoveryJob)
            XCTAssertTrue(PDFParseAttempt.needsAnalysis(digest: digest, parserVersion: version, analysisDigest: nil,
                analysisVersion: nil, attemptDigest: attempt.sourceDigest, failure: attempt.failure, attemptVersion: attempt.parserVersion))
        }

        try acquire(library, kind: .timetable)
        try library.recordPDFFailure(.init(code: .cancelled), kind: .timetable)
        try assertRetryableCancellation()
        try library.recordPDFFailure(.init(code: .unsupported, stage: .characterMapping), kind: .timetable)
        let pending = try XCTUnwrap(library.state.pdfParseAttempts?["timetable"]?.recoveryJob)
        XCTAssertEqual(pending.state, .pending)
        let previous = try LocalMaterialDatabase.encode(db.load())
        let file = try XCTUnwrap(library.localURL(for: .timetable))
        let bytes = try Data(contentsOf: file)
        try library.recordPDFFailure(.init(code: .cancelled), kind: .timetable)
        XCTAssertEqual(try LocalMaterialDatabase.encode(library.state), previous)
        let reopened = try LocalMaterialDatabase(url: runtime.appendingPathComponent("library.sqlite"))
        defer { try? reopened.close() }
        XCTAssertEqual(try LocalMaterialDatabase.encode(reopened.load()), previous)
        XCTAssertEqual(try Data(contentsOf: file), bytes)

        try library.recordPDFFailure(.init(code: .storage), kind: .timetable)
        XCTAssertEqual(try db.load().pdfParseAttempts?["timetable"]?.failure?.code, .storage)
        XCTAssertNil(try db.load().pdfParseAttempts?["timetable"]?.recoveryJob)
        try library.recordPDFFailure(.init(code: .unsupported, stage: .characterMapping), kind: .timetable)
        try acquire(library, kind: .timetable, suffix: "replacement")
        try library.recordPDFFailure(.init(code: .cancelled), kind: .timetable)
        try assertRetryableCancellation()
    }

    func testRowSkipConsentAndResultRollbackTogetherAndOldPayloadRemainsReadable() throws {
        let example = try fixture(); let (db, library) = try runtimeStore()
        defer { try? db.close() }
        try acquire(library, kind: .changes)
        var analysis = try XCTUnwrap(example.changeAnalysis)
        try library.saveChangeAnalysis(analysis)
        let previous = try LocalMaterialDatabase.encode(library.state)
        let source = try XCTUnwrap(library.state.record(for: .changes))
        let consent = ChangeRowSkipConsent(sourceIdentity: source.source.selectionID ?? source.storedName,
            digest: source.digest, defaultYear: analysis.defaultYear, parserVersion: ChangeAnalysis.parserVersion, rows: [3, 4])
        analysis.rowSkipConsent = consent
        analysis.parsedAt = time.addingTimeInterval(1)
        XCTAssertThrowsError(try library.saveChangeAnalysis(analysis))
        db.beforeCommit = { throw MaterialError.invalidState }
        XCTAssertThrowsError(try library.saveChangeAnalysis(analysis, authorizeRowSkip: true))
        XCTAssertEqual(try LocalMaterialDatabase.encode(library.state), previous)
        XCTAssertEqual(try LocalMaterialDatabase.encode(db.load()), previous)
        db.beforeCommit = {}
        try library.saveChangeAnalysis(analysis, authorizeRowSkip: true)
        XCTAssertEqual(try db.load().record(for: .changes)?.source.rowSkipConsent, consent)
        XCTAssertEqual(try db.load().changeAnalysis?.rowSkipConsent, consent)
        try library.clearRowSkipConsent()
        XCTAssertNil(try db.load().record(for: .changes)?.source.rowSkipConsent)
        XCTAssertEqual(try db.load().changeAnalysis?.rowSkipConsent, consent)
        // Optional new fields are absent in existing installations.
        let decoded = try JSONDecoder().decode(MaterialLibraryState.self, from: previous)
        XCTAssertNil(decoded.record(for: .changes)?.source.rowSkipConsent)
        XCTAssertNil(decoded.changeAnalysis?.rowSkipConsent)
    }

    func testWeekdayConsentAndResultCommitTogetherAndRollbackTogether() throws {
        let example = try fixture(); let (db, library) = try runtimeStore()
        defer { try? db.close() }
        try acquire(library, kind: .changes)
        var analysis = try XCTUnwrap(example.changeAnalysis)
        let consent = ChangeWeekdayConsent(digest: analysis.sourceDigest, defaultYear: analysis.defaultYear, parserVersion: ChangeAnalysis.parserVersion)
        analysis.weekdayConsent = consent
        db.beforeCommit = { throw MaterialError.invalidState }
        XCTAssertThrowsError(try library.saveChangeAnalysis(analysis, authorizeWeekdayCorrection: true))
        XCTAssertNil(library.state.changeAnalysis); XCTAssertNil(library.state.record(for: .changes)?.source.weekdayConsent)
        XCTAssertNil(try db.load().record(for: .changes)?.source.weekdayConsent)
        db.beforeCommit = {}
        try library.saveChangeAnalysis(analysis, authorizeWeekdayCorrection: true)
        XCTAssertEqual(try db.load().changeAnalysis?.weekdayConsent, consent)
        XCTAssertEqual(try db.load().record(for: .changes)?.source.weekdayConsent, consent)
        try library.recordParseFailure(.init(code: .year, row: 3), defaultYear: analysis.defaultYear)
        XCTAssertEqual(try db.load().changeParseAttempt?.failure?.code, .year)
        try acquire(library, kind: .changes, suffix: "updated")
        XCTAssertNil(try db.load().changeParseAttempt)
        XCTAssertNil(try db.load().record(for: .changes)?.source.weekdayConsent)
        XCTAssertEqual(try db.load().changeAnalysis?.weekdayConsent, consent) // Previous normal result remains.
    }

    func testRuntimeRoundTripAndRecordReordering() throws {
        let example = try fixture()
        let (db, library) = try runtimeStore()
        defer { try? db.close() }
        for kind in MaterialKind.allCases { try acquire(library, kind: kind) }
        for analysis in try XCTUnwrap(example.pdfAnalyses).values { try library.savePDFAnalysis(analysis) }
        try library.saveChangeAnalysis(try XCTUnwrap(example.changeAnalysis))
        try library.recordParseFailure(ChangeParseError(code: .storage), defaultYear: 2033)
        try library.recordPDFFailure(PDFParseError(code: .storage), kind: .timetable)
        try library.recordFailure(.events, message: "架空の失敗")
        // Replacement moves timetable to the end, preserving both other kinds.
        try acquire(library, kind: .timetable, suffix: "new")
        let reopened = try LocalMaterialDatabase(url: runtime.appendingPathComponent("library.sqlite"))
        defer { try? reopened.close() }
        XCTAssertEqual(try LocalMaterialDatabase.encode(reopened.load()), try LocalMaterialDatabase.encode(library.state))
        XCTAssertEqual(library.state.records.last?.kind, .timetable)
        XCTAssertEqual(library.state.pdfAnalyses?["timetable"]?.lessons.count, 2)
    }

    func testSameDigestAutomaticRefreshReusesOriginalAndPersistsUpdatedModificationDate() throws {
        let (db,library) = try runtimeStore(); defer { try? db.close() }
        let bytes = Data("entirely synthetic same PDF".utf8)
        func commit(_ date: Date) throws {
            let staged = library.newStagingURL(); try bytes.write(to:staged)
            try library.commit(staged:staged,kind:.timetable,source:MaterialSource(),originalName:"架空資料.pdf",byteCount:bytes.count,digest:"synthetic-same",modifiedAt:date,reuseUnchanged:true)
        }
        try commit(time)
        let firstName = try XCTUnwrap(library.state.record(for:.timetable)?.storedName)
        let firstAcquisition = try XCTUnwrap(library.state.record(for:.timetable)?.lastAcquiredAt)
        let updated = time.addingTimeInterval(30)
        try commit(updated)
        XCTAssertEqual(library.state.record(for:.timetable)?.storedName,firstName)
        XCTAssertEqual(library.state.record(for:.timetable)?.sourceModifiedAt,updated)
        XCTAssertEqual(try db.load().record(for:.timetable)?.sourceModifiedAt,updated)
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(library.state.record(for:.timetable)?.lastAcquiredAt), firstAcquisition)
        XCTAssertEqual(try db.load().record(for:.timetable)?.lastAcquiredAt, library.state.record(for:.timetable)?.lastAcquiredAt)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath:runtime.appendingPathComponent("files").path),[firstName])
        let reopened = try LocalMaterialDatabase(url:runtime.appendingPathComponent("library.sqlite")); defer { try? reopened.close() }
        XCTAssertEqual(try reopened.load().record(for:.timetable)?.storedName,firstName)
        XCTAssertEqual(try reopened.load().record(for:.timetable)?.sourceModifiedAt,updated)
    }

    func testRuntimeKeepsOriginalForPreviousGoodAnalysisAndCollectsOnlyAfterRestart() throws {
        let example = try fixture()
        let (db, library) = try runtimeStore()
        defer { try? db.close() }
        try acquire(library, kind: .timetable)
        let oldFile = try XCTUnwrap(library.localURL(for: .timetable))
        try library.savePDFAnalysis(try XCTUnwrap(example.pdfAnalyses?["timetable"]))
        try acquire(library, kind: .timetable, suffix: "new")
        try library.recordPDFFailure(PDFParseError(code: .storage), kind: .timetable)
        XCTAssertTrue(try db.retainedStoredNames().contains(oldFile.lastPathComponent))
        var next = try XCTUnwrap(example.pdfAnalyses?["timetable"])
        next.sourceDigest += "new"
        next.parsedAt = time.addingTimeInterval(1)
        try library.savePDFAnalysis(next)
        XCTAssertFalse(try db.retainedStoredNames().contains(oldFile.lastPathComponent))
        XCTAssertTrue(FileManager.default.fileExists(atPath: oldFile.path)) // A view may still use it.
        try db.close()
        let restarted = try LocalMaterialDatabase.openLibrary(root: runtime)
        XCTAssertFalse(FileManager.default.fileExists(atPath: oldFile.path))
        XCTAssertEqual(restarted.state.pdfAnalyses?["timetable"]?.sourceDigest, next.sourceDigest)
    }

    func testRuntimeAcquisitionRollbackKeepsMemoryDatabaseAndOriginal() throws {
        let (db, library) = try runtimeStore()
        defer { try? db.close() }
        try acquire(library, kind: .timetable)
        let before = try LocalMaterialDatabase.encode(library.state)
        let oldFile = try XCTUnwrap(library.localURL(for: .timetable))
        db.beforeCommit = { throw MaterialError.cancelled }
        XCTAssertThrowsError(try acquire(library, kind: .timetable, suffix: "failed"))
        XCTAssertEqual(try LocalMaterialDatabase.encode(library.state), before)
        XCTAssertEqual(try LocalMaterialDatabase.encode(db.load()), before)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: runtime.appendingPathComponent("files").path),
                       [oldFile.lastPathComponent])
        db.beforeCommit = {}
        try acquire(library, kind: .timetable, suffix: "retry")
        XCTAssertEqual(library.state.record(for: .timetable)?.digest, "synthetic-timetableretry")
    }

    func testRuntimeAnalysisRollbackPreservesLastGoodRows() throws {
        let example = try fixture()
        let (db, library) = try runtimeStore()
        defer { try? db.close() }
        try acquire(library, kind: .timetable)
        var analysis = try XCTUnwrap(example.pdfAnalyses?["timetable"])
        try library.savePDFAnalysis(analysis)
        let before = try LocalMaterialDatabase.encode(library.state)
        analysis.parsedAt = time.addingTimeInterval(1)
        analysis.lessons.removeLast()
        db.beforeCommit = { throw MaterialError.cancelled }
        XCTAssertThrowsError(try library.savePDFAnalysis(analysis))
        XCTAssertEqual(try LocalMaterialDatabase.encode(library.state), before)
        XCTAssertEqual(try LocalMaterialDatabase.encode(db.load()), before)
    }

    func testRuntimeRejectsChangedLessonsUnderTheSameAnalysisEditionKey() throws {
        let example = try fixture()
        let (db, library) = try runtimeStore()
        defer { try? db.close() }
        try acquire(library, kind: .timetable)
        let initial = try XCTUnwrap(example.pdfAnalyses?["timetable"])
        try library.savePDFAnalysis(initial)
        let saved = try LocalMaterialDatabase.encode(db.load())

        var rewritten = initial
        rewritten.lessons.removeLast()
        XCTAssertThrowsError(try library.savePDFAnalysis(rewritten)) { error in
            XCTAssertEqual((error as? DatabaseError)?.extendedResultCode, .SQLITE_CONSTRAINT_UNIQUE)
        }
        XCTAssertEqual(try LocalMaterialDatabase.encode(db.load()), saved)
        XCTAssertEqual(library.state.pdfAnalyses?["timetable"]?.lessons, initial.lessons)
    }

    func testRuntimeRejectsStaleWriter() throws {
        let (db, library) = try runtimeStore()
        defer { try? db.close() }
        let other = try LocalMaterialDatabase(url: runtime.appendingPathComponent("library.sqlite"))
        defer { try? other.close() }
        var stale = try other.load()
        try acquire(library, kind: .timetable)
        stale.attempts["changes"] = AcquisitionAttempt(date: time, failure: "架空の失敗")
        XCTAssertThrowsError(try other.save(stale)) {
            guard case LocalMaterialDatabase.StoreError.staleState = $0 else { return XCTFail("wrong error") }
        }
        XCTAssertEqual(try db.load().record(for: .timetable)?.digest, "synthetic-timetable")
    }

    func testRuntimeReparseAndChangedYearPreserveDistinctInputConditions() throws {
        let example = try fixture()
        let (db, library) = try runtimeStore()
        defer { try? db.close() }
        try acquire(library, kind: .changes)
        var analysis = try XCTUnwrap(example.changeAnalysis)
        try library.saveChangeAnalysis(analysis)
        analysis.parsedAt = time.addingTimeInterval(1)
        try library.saveChangeAnalysis(analysis)
        analysis.defaultYear = 2034
        analysis.parsedAt = time.addingTimeInterval(2)
        try library.saveChangeAnalysis(analysis)
        XCTAssertEqual(try db.load().changeAnalysis?.defaultYear, 2034)
        XCTAssertEqual(try db.load().changeAnalysis?.parsedAt, analysis.parsedAt)
    }

    func testRuntimeUnchangedResponseUpdatesValidatorsWithoutReplacingOriginal() throws {
        let (db, library) = try runtimeStore()
        defer { try? db.close() }
        try acquire(library, kind: .events)
        let old = try XCTUnwrap(library.state.record(for: .events))
        var source = old.source
        source.remoteETag = "synthetic-etag"
        try library.recordUnchanged(.events, source: source)
        let current = try XCTUnwrap(db.load().record(for: .events))
        XCTAssertEqual(current.storedName, old.storedName)
        XCTAssertEqual(current.acquiredAt, old.acquiredAt)
        XCTAssertEqual(current.source.remoteETag, source.remoteETag)
        XCTAssertNotNil(current.lastCheckedAt)
    }

    func testFreshSQLiteCutoverIgnoresLegacyAndReopensWithoutReset() throws {
        _ = try fixture()
        let legacyBytes = try Data(contentsOf: legacy.appendingPathComponent("library.json"))
        do {
            let library = try LocalMaterialDatabase.openLibrary(root: runtime)
            XCTAssertTrue(library.state.records.isEmpty)
            try acquire(library, kind: .changes)
        }
        let restarted = try LocalMaterialDatabase.openLibrary(root: runtime)
        XCTAssertEqual(restarted.state.record(for: .changes)?.digest, "synthetic-changes")
        XCTAssertEqual(try Data(contentsOf: legacy.appendingPathComponent("library.json")), legacyBytes)
        XCTAssertFalse(FileManager.default.fileExists(atPath: runtime.appendingPathComponent("library.json").path))
    }

    func testIncompleteInitializationAndOrphanFilesAreRecovered() throws {
        let pending = root.appendingPathComponent("runtime.initializing")
        try FileManager.default.createDirectory(at: pending, withIntermediateDirectories: false)
        try Data("interrupted initializer".utf8).write(to: pending.appendingPathComponent("library.sqlite"))
        do { _ = try LocalMaterialDatabase.openLibrary(root: runtime) }
        XCTAssertFalse(FileManager.default.fileExists(atPath: pending.path))
        let staged = runtime.appendingPathComponent("staging/owned-interrupted-copy")
        let orphan = runtime.appendingPathComponent("files/\(UUID().uuidString).pdf")
        try Data([1]).write(to: staged)
        try Data([2]).write(to: orphan)
        _ = try LocalMaterialDatabase.openLibrary(root: runtime)
        XCTAssertFalse(FileManager.default.fileExists(atPath: staged.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: orphan.path))
    }

    func testMissingOrCorruptCurrentDatabaseDoesNotResetOrCollectFiles() throws {
        try FileManager.default.createDirectory(at: runtime.appendingPathComponent("files"), withIntermediateDirectories: true)
        let file = runtime.appendingPathComponent("files/\(UUID().uuidString).pdf")
        try Data([1, 2]).write(to: file)
        XCTAssertThrowsError(try LocalMaterialDatabase.openLibrary(root: runtime))
        let url = runtime.appendingPathComponent("library.sqlite")
        let corrupt = Data("corrupt synthetic database".utf8)
        try corrupt.write(to: url)
        XCTAssertThrowsError(try LocalMaterialDatabase.openLibrary(root: runtime))
        XCTAssertEqual(try Data(contentsOf: url), corrupt)
        XCTAssertEqual(try Data(contentsOf: file), Data([1, 2]))
    }

    func testRuntimeRejectsMissingCurrentOriginalWithoutErasingAnalysis() throws {
        let example = try fixture()
        let (db, library) = try runtimeStore()
        try acquire(library, kind: .timetable)
        try library.savePDFAnalysis(try XCTUnwrap(example.pdfAnalyses?["timetable"]))
        try FileManager.default.removeItem(at: XCTUnwrap(library.localURL(for: .timetable)))
        try db.close()
        XCTAssertThrowsError(try LocalMaterialDatabase.openLibrary(root: runtime))
        let saved = try LocalMaterialDatabase(url: runtime.appendingPathComponent("library.sqlite"))
        defer { try? saved.close() }
        XCTAssertEqual(try saved.load().pdfAnalyses?["timetable"]?.lessons.count, 2)
    }

    func testSecondRuntimeOwnerCannotCollectActiveStaging() throws {
        let library = try LocalMaterialDatabase.openLibrary(root: runtime)
        let staged = library.newStagingURL()
        try Data([1, 2, 3]).write(to: staged)
        XCTAssertThrowsError(try LocalMaterialDatabase.openLibrary(root: runtime))
        XCTAssertEqual(try Data(contentsOf: staged), Data([1, 2, 3]))
        library.discardStaging(staged)
    }

    func testRuntimeBindsReparseToExactAcquisitionEvenWhenBytesMatch() throws {
        let example = try fixture()
        let (db, library) = try runtimeStore()
        defer { try? db.close() }
        try acquire(library, kind: .timetable)
        var analysis = try XCTUnwrap(example.pdfAnalyses?["timetable"])
        try library.savePDFAnalysis(analysis)
        try acquire(library, kind: .timetable) // Same digest, different acquisition/file.
        analysis.parsedAt = time.addingTimeInterval(1)
        try library.savePDFAnalysis(analysis)
        let raw = try DatabaseQueue(path: runtime.appendingPathComponent("library.sqlite").path)
        defer { try? raw.close() }
        try raw.read { connection in
            let name = try String.fetchOne(connection, sql: """
                SELECT o.storedName FROM currentAnalysis c
                JOIN analysis a ON a.id = c.analysisID JOIN original o ON o.id = a.originalID
                WHERE c.kind = 'timetable'
                """)
            XCTAssertEqual(name, library.state.record(for: .timetable)?.storedName)
            XCTAssertEqual(try Int.fetchOne(connection, sql: "SELECT count(*) FROM analysis"), 1)
            XCTAssertEqual(try Int.fetchOne(connection, sql: "SELECT count(*) FROM original"), 1)
        }
    }

    func testRuntimeProjectionCorruptionRefusesLoadAndWrite() throws {
        let example = try fixture()
        let (db, library) = try runtimeStore()
        defer { try? db.close() }
        try acquire(library, kind: .timetable)
        try library.savePDFAnalysis(try XCTUnwrap(example.pdfAnalyses?["timetable"]))
        let raw = try DatabaseQueue(path: runtime.appendingPathComponent("library.sqlite").path)
        defer { try? raw.close() }
        try raw.write { connection in
            try connection.execute(sql: "DELETE FROM lesson WHERE ordinal = 0")
        }
        XCTAssertThrowsError(try db.load())
        XCTAssertThrowsError(try library.recordFailure(.timetable, message: "架空の失敗"))
        XCTAssertEqual(library.state.pdfAnalyses?["timetable"]?.lessons.count, 2)
    }
}

extension LocalDatabaseTests {
    func testFirstYearMoveCommitsOnlyDestinationAndRollbackKeepsOriginalLessons() throws {
        let example = try fixture(), (db,library) = try runtimeStore()
        defer { try? db.close() }
        try acquire(library,kind:.timetable)
        var old = try XCTUnwrap(example.pdfAnalyses?["timetable"])
        old.version = 32
        old.lessons = [PDFLesson(className:"1_1",weekday:1,period:1,names:TimetableLessonNames(subject:"架空科目（CN）",teacher:"架空教員",room:"架空室"),sourceText:"架空原文",page:1),
                       PDFLesson(className:"1_1",weekday:1,period:2,names:TimetableLessonNames(subject:"架空共通科目",teacher:"",room:""),sourceText:"架空共通原文",page:1)]
        try library.savePDFAnalysis(old)
        let before = try LocalMaterialDatabase.encode(db.load())
        var migrated = old; migrated.version = PDFAnalysis.parserVersion
        migrated.lessons = old.lessons.map(PDFClassAssignment.assign)
        db.beforeCommit = { throw MaterialError.invalidState }
        XCTAssertThrowsError(try library.savePDFAnalysis(migrated))
        XCTAssertEqual(try LocalMaterialDatabase.encode(db.load()),before)
        XCTAssertEqual(library.state.pdfAnalyses?["timetable"]?.lessons,old.lessons)
        db.beforeCommit = {}
        try library.savePDFAnalysis(migrated)
        XCTAssertEqual(try db.load().pdfAnalyses?["timetable"]?.lessons,migrated.lessons)
        let sql = try DatabaseQueue(path:runtime.appendingPathComponent("library.sqlite").path)
        try sql.read { db in
            XCTAssertEqual(try String.fetchAll(db,sql:"SELECT className FROM lesson ORDER BY ordinal"),["1_CN","1_1"])
            XCTAssertEqual(try Int.fetchOne(db,sql:"SELECT count(*) FROM analysis"),1)
        }
        var forged = migrated; forged.lessons[0].className = "1_IT"
        XCTAssertThrowsError(try library.savePDFAnalysis(forged))
        XCTAssertEqual(try db.load().pdfAnalyses?["timetable"]?.lessons,migrated.lessons)
    }
}
