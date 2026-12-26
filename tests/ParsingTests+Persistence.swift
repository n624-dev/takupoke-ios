import XCTest
import Foundation
import ZIPFoundation
@testable import TakupokeParsing

extension ParsingTests {
    func testSQLiteReparsesRetainedWorkbookAfterVersion15And16UnknownAll() throws {
        try temporary { root in
            for legacyVersion in [15, 16] {
                try verifyWorkbookRecovery(from: legacyVersion, root: root)
            }
        }
    }

    private func verifyWorkbookRecovery(from legacyVersion: Int, root: URL) throws {
        let db = root.appendingPathComponent("library-\(legacyVersion)")
        let header = ["学 年", "学科・クラス", "月日", "時限", "変更後"]
        let explicit = ["3", "IT", "2026/6/3", "1", "架空科目D"]
        let original = [header] + (2...8).map { ["1", "全", "2026/6/\($0)", "2", "架空科目A"] }
            + [["1〜3", "全", "2026/6/9", "3", "架空科目B"],
               ["2〜5", "全", "2026/6/10", "4", "架空科目C"], explicit]
        do {
            let library = try LocalMaterialDatabase.openLibrary(root: db)
            func acquire(_ content: [[String]], digest: String) throws {
                let file = library.newStagingURL()
                try write(workbook(content), to: file)
                try library.commit(staged: file, kind: .changes, source: MaterialSource(), originalName: "fictional.xlsx",
                    byteCount: try Data(contentsOf: file).count, digest: digest, modifiedAt: nil, reuseUnchanged: true)
            }
            let previous = [header, explicit]
            try acquire(previous, digest: "previous")
            var baseline = library.state
            baseline.changeAnalysis = ChangeAnalysis(version: legacyVersion, sourceDigest: "previous", sourceName: "fictional.xlsx",
                defaultYear: 2026, parsedAt: Date(), records: try ChangeNormalizer.parse(previous, defaultYear: 2026))
            try library.persist(baseline)
            try acquire(original + [["AI", "全", "2026/6/11", "5", "架空科目E"]], digest: "current")
            var legacy = library.state
            legacy.changeParseAttempt = .init(date: Date(), sourceDigest: "current", defaultYear: 2026,
                failure: .init(code: .unknownAll, row: 2), parserVersion: legacyVersion)
            try library.persist(legacy)
        }
        do {
            let library = try LocalMaterialDatabase.openLibrary(root: db)
            XCTAssertTrue(library.needsStoredChangeAnalysis(defaultYear: 2026))
            // A file that waits for the person's confirmation is not read again at every launch.
            var waiting = library.state
            waiting.changeParseAttempt = .init(date: Date(), sourceDigest: "current", defaultYear: 2026,
                failure: .init(code: .staleConfirmation), parserVersion: ChangeAnalysis.parserVersion)
            XCTAssertTrue(MaterialLibrary.needsStoredChangeAnalysis(waiting, defaultYear: 2026), "no corrections to confirm")
            let index = try XCTUnwrap(waiting.records.firstIndex { $0.kind == .changes })
            waiting.records[index].source.personalChanges = PersonalChangeSettings(year: 2026,
                layout: try library.changeEditor(year: 2026).layout, rows: nil, history: [])
            XCTAssertFalse(MaterialLibrary.needsStoredChangeAnalysis(waiting, defaultYear: 2026))
            XCTAssertTrue(MaterialLibrary.needsStoredChangeAnalysis(waiting, defaultYear: 2027))
            XCTAssertNil(library.state.record(for: .timetable))
            XCTAssertNil(library.state.record(for: .changes)?.source.grant)
            XCTAssertThrowsError(try library.reanalyzeChanges(defaultYear: 2026, check: { throw CancellationError() }))
            XCTAssertEqual(library.state.changeAnalysis?.sourceDigest, "previous")
            try library.reanalyzeChanges(defaultYear: 2026)
        }
        let recovered = try LocalMaterialDatabase.openLibrary(root: db)
        let result = try XCTUnwrap(recovered.state.changeAnalysis)
        XCTAssertTrue(result.matches(record: try XCTUnwrap(recovered.state.record(for: .changes)), defaultYear: 2026))
        XCTAssertEqual(ScheduleChange.sourceRowGroups(result.records).map(\.count), [6, 6, 6, 6, 6, 6, 6, 12, 12, 1, 2])
        XCTAssertTrue(result.pendingTargets.isEmpty)
        XCTAssertEqual(result.records.first?.allTargets?.classes, ["1_1", "1_2", "1_3", "1_CN", "1_ES", "1_IT"])
        XCTAssertEqual(result.records.suffix(2).map(\.class_name), ["AI_1", "AI_2"])
        XCTAssertFalse(recovered.needsStoredChangeAnalysis(defaultYear: 2026))
        XCTAssertNil(recovered.state.changeParseAttempt?.failure)
    }

    func testSQLiteAdoptsPartialWorkbookAndKeepsOnlyAffectedPreviousResults() throws {
        typealias Notifications = ScheduleNotificationSnapshot
        try temporary { root in
            let db = root.appendingPathComponent("library")
            let header = ["学 年", "学科・クラス", "月日", "時限", "変更内容", "変更後"]
            let priorRows = [header,
                ["6", "IT", "2026/6/4", "1,3", "休講", "架空科目A"],
                ["6", "IT", "2026/6/4", "2", "補講", "架空科目B"],
                ["6", "IT", "2026/6/4", "4", "補講", "架空科目C"],
                ["3", "IT", "2026/6/4", "1", "変更", "架空科目D"]]
            let currentRows = [header,
                ["5〜6", "全", "2026/6/4", "1〜2", "変更", "架空科目E"],
                ["3", "IT", "2026/6/4", "1", "変更", "架空科目F"],
                ["6", "IT", "2026/6/4", "2", "教室変更", "架空科目G"]]
            func acquire(_ rows: [[String]], digest: String, into library: MaterialLibrary) throws {
                let file = library.newStagingURL()
                try write(workbook(rows), to: file)
                try library.commit(staged: file, kind: .changes, source: .init(), originalName: "架空資料.xlsx",
                    byteCount: try Data(contentsOf: file).count, digest: digest, modifiedAt: nil, reuseUnchanged: true)
            }
            let day = try XCTUnwrap(SchoolDate(iso8601: "2026-06-04"))
            var comparison = Notifications()
            do {
                let library = try LocalMaterialDatabase.openLibrary(root: db)
                try acquire(priorRows, digest: "fictional-prior", into: library)
                try library.reanalyzeChanges(defaultYear: 2026)
                let prior = try XCTUnwrap(library.state.changeAnalysis)
                comparison.changes = Set(prior.records.map(Notifications.Change.from))
                comparison.changeParserVersion = ChangeAnalysis.parserVersion
                try acquire(currentRows, digest: "fictional-current", into: library)
                XCTAssertThrowsError(try library.reanalyzeChanges(defaultYear: 2026, check: { throw CancellationError() }))
                XCTAssertEqual(library.state.changeAnalysis?.sourceDigest, prior.sourceDigest)
                XCTAssertFalse(library.state.changeAnalysis?.isPartial == true)
            }
            do {
                let database = try LocalMaterialDatabase(url: db.appendingPathComponent("library.sqlite"))
                defer { try? database.close() }
                let library = try MaterialLibrary(root: db, persistence: database)
                let before = try LocalMaterialDatabase.encode(library.state)
                database.beforeCommit = { throw MaterialError.invalidState }
                assertCode(.storage) { try library.reanalyzeChanges(defaultYear: 2026) }
                XCTAssertEqual(try LocalMaterialDatabase.encode(library.state), before)
                XCTAssertEqual(try LocalMaterialDatabase.encode(database.load()), before)
                database.beforeCommit = {}
                let other = try LocalMaterialDatabase(url: db.appendingPathComponent("library.sqlite"))
                defer { try? other.close() }
                let competing = try other.load()
                try library.reanalyzeChanges(defaultYear: 2026)
                XCTAssertThrowsError(try other.save(competing)) {
                    guard case LocalMaterialDatabase.StoreError.staleState = $0 else { return XCTFail("Wrong error: \($0)") }
                }
            }
            do {
                let library = try LocalMaterialDatabase.openLibrary(root: db)
                let state = library.state
                let report = try XCTUnwrap(state.changeAnalysis)
                XCTAssertEqual(report.sourceDigest, "fictional-current")
                XCTAssertEqual(report.records.map(\.displayClassName), ["5_CN", "5_ES", "5_IT", "3_IT", "6_IT"])
                XCTAssertEqual(report.pendingTargets.map(\.sourceRow), [2])
                XCTAssertEqual(report.pendingTargets.map(\.scope.grades), [["6"]])
                XCTAssertEqual(report.pendingTargets.first?.confirmed, ["5_CN", "5_ES", "5_IT"])
                XCTAssertEqual(report.retainedRecords.first?.sourceDigest, "fictional-prior")
                XCTAssertEqual(report.retainedRecords.flatMap { $0.records.map(\.period) }, ["1,3", "2"])
                XCTAssertEqual(report.pendingTargets(for: ["3_IT"], dates: day...day), [])
                XCTAssertEqual(report.pendingTargets(for: ["6_IT"], dates: day...day).count, 1)
                XCTAssertEqual(FileStatusPresentation.material(state, kind: .changes, year: 2026).status.title, "一部確認待ち")
                let schedule = TimetableDaySchedule(timetable: nil, changes: report, events: nil, specials: [], includesChanges: true)
                let pendingClass = schedule.changePlan(on: day, classes: ["6_IT"], international: false)
                XCTAssertEqual(pendingClass.applications.map(\.period), [1, 2])
                XCTAssertEqual(pendingClass.applications[0].memberships["6_IT"]?.retainedFrom?.sourceDigest, "fictional-prior")
                XCTAssertEqual(pendingClass.applications[0].memberships["6_IT"]?.detailPeriods, [1])
                XCTAssertEqual(pendingClass.applications[1].memberships["6_IT"]?.after_subject, "架空科目G")
                XCTAssertNil(pendingClass.applications[1].memberships["6_IT"]?.retainedFrom)
                let confirmed = try XCTUnwrap(Notifications.acceptedChanges(in: state))
                let changeScope = PendingChangeCoverage(report.pendingTargets)
                let next = try comparison.reconciling(changes: Set(confirmed.map(Notifications.Change.from)),
                    specials: [:], availability: .init(changes: .available, specials: [:]), today: day,
                    classes: ["5_IT", "3_IT", "6_IT"], changesEnabled: true, specialsEnabled: false, unresolved: changeScope)
                XCTAssertEqual(next.pending["changes"]?.changeTargets?.map(\.key), [
                    "2026-06-04|3_IT|1", "2026-06-04|5_IT|1,2", "2026-06-04|6_IT|2", "2026-06-04|6_IT|3", "2026-06-04|6_IT|4"
                ])
                XCTAssertFalse(library.needsStoredChangeAnalysis(defaultYear: 2026))
                let preview = try library.previewChanges(defaultYear: 2026)
                XCTAssertEqual(preview.records, report.records)
                XCTAssertEqual(preview.unresolvedTargets, report.pendingTargets)
            }
            let first = try LocalMaterialDatabase.openLibrary(root: root.appendingPathComponent("first"))
            try acquire([header, ["6", "全", "2026/6/4", "1", "変更", "架空科目H"]], digest: "fictional-first", into: first)
            try first.reanalyzeChanges(defaultYear: 2026)
            let heldOnly = try XCTUnwrap(first.state.changeAnalysis)
            XCTAssertTrue(heldOnly.isPartial)
            XCTAssertTrue(heldOnly.records.isEmpty)
            XCTAssertTrue(heldOnly.retainedRecords.isEmpty)
            XCTAssertNil(heldOnly.excludedSourceRowCount)
        }
    }

    func testUndoOfPersonalTargetLeavesUnknownOriginalPending() throws {
        typealias Snapshot = ScheduleNotificationSnapshot
        try temporary { root in
            let library = try LocalMaterialDatabase.openLibrary(root: root.appendingPathComponent("library"))
            let headers = ["学 年", "学科・クラス", "月日", "時限", "変更後"]
            let rows = [headers, ["3", "全", "2032/6/4", "1", "架空科目A"],
                                 ["4", "ES", "2032/6/4", "2", "架空科目B"]]
            let file = library.newStagingURL()
            try write(workbook(rows), to: file)
            try library.commit(staged: file, kind: .changes, source: .init(), originalName: "架空資料.xlsx",
                byteCount: try Data(contentsOf: file).count, digest: "fictional-undo", modifiedAt: nil)
            try library.reanalyzeChanges(defaultYear: 2032)
            let source = try XCTUnwrap(library.state.record(for: .changes))
            let identity = source.source.selectionID ?? source.storedName
            let firstReview = try library.changeEditor(year: 2032)
            try library.saveChangeEditor(firstReview, year: 2032, expectedIdentity: identity, expectedDigest: source.digest,
                edits: [2: .init(values: [1: "IT"])], manual: true, check: {})
            let edited = try XCTUnwrap(library.state.changeAnalysis)
            XCTAssertEqual(edited.records.map(\.displayClassName), ["3_IT", "4_ES"])
            XCTAssertFalse(edited.isPartial)

            let undoReview = try library.changeEditor(year: 2032)
            XCTAssertEqual(undoReview.edits[2]?.values[1], "IT")
            try library.saveChangeEditor(undoReview, year: 2032, expectedIdentity: identity, expectedDigest: source.digest,
                edits: [:], manual: true, check: {})
            let undone = try XCTUnwrap(library.state.changeAnalysis)
            XCTAssertEqual(undone.pendingTargets.map(\.sourceRow), [2])
            XCTAssertEqual(undone.scheduleRecords.map(\.displayClassName), ["4_ES"])
            XCTAssertTrue(undone.retainedRecords.isEmpty)
            let day = try XCTUnwrap(SchoolDate(iso8601: "2032-06-04"))
            let coverage = PendingChangeCoverage(undone.pendingTargets)
            let active = Set(undone.records.map(Snapshot.Change.from))
            var baseline = Snapshot()
            baseline.changeDocument = source.digest
            baseline.changeParserVersion = ChangeAnalysis.parserVersion
            baseline.changes = Set(edited.records.map(Snapshot.Change.from))
            let next = try baseline.reconciling(changes: active, specials: [:], availability: .init(changes: .available, specials: [:]),
                today: day, classes: ["3_IT", "4_ES"], changesEnabled: true, specialsEnabled: false,
                changeDocument: source.digest, personalEdit: true, unresolved: coverage,
                undonePersonalRows: Set(undone.undonePersonalNoticeFingerprints ?? []))
            XCTAssertEqual(next.changes, active)
            XCTAssertNil(next.pending["changes"])
        }
    }

    func testWithdrawnOrReplacedPeriodCorrectionDoesNotStayWhileAnotherRowIsPending() throws {
        let headers = ["学 年", "学科・クラス", "月日", "校時", "変更後"]
        let unknown = ["3", "全", "2032/6/4", "1", "架空科目A"], known = ["3", "IT", "2032/6/4", "2", "架空科目B"]
        // The same file, and an updated file whose rows moved.
        for moved in [false, true] {
            for (replacement, period) in [(nil, "2"), ("4", "4")] as [(String?, String)] {
                try temporary { root in
                    let library = try LocalMaterialDatabase.openLibrary(root: root.appendingPathComponent("library"))
                    func acquire(_ rows: [[String]], digest: String) throws -> MaterialRecord {
                        let file = library.newStagingURL()
                        try write(workbook([headers] + rows), to: file)
                        try library.commit(staged: file, kind: .changes, source: .init(), originalName: "架空資料.xlsx",
                            byteCount: try Data(contentsOf: file).count, digest: digest, modifiedAt: nil, reuseUnchanged: true)
                        return try XCTUnwrap(library.state.record(for: .changes))
                    }
                    var record = try acquire([unknown, known], digest: "fictional-before")
                    let identity = try XCTUnwrap(record.source.selectionID)
                    try library.saveChangeEditor(library.changeEditor(year: 2032), year: 2032, expectedIdentity: identity,
                        expectedDigest: record.digest, edits: [3: .init(values: [3: "1"])], manual: true, check: {})
                    XCTAssertEqual(library.state.changeAnalysis?.scheduleRecords.map(\.period), ["1"])
                    var row = 3
                    if moved {
                        record = try acquire([known, unknown], digest: "fictional-after")
                        row = 2
                    }
                    let review = try library.changeEditor(year: 2032)
                    XCTAssertEqual(review.edits[row]?.values[3], "1")
                    try library.saveChangeEditor(review, year: 2032, expectedIdentity: identity, expectedDigest: record.digest,
                        edits: replacement.map { [row: .init(values: [3: $0])] } ?? [:], manual: true, check: {})
                    let current = try XCTUnwrap(library.state.changeAnalysis)
                    XCTAssertTrue(current.isPartial)
                    XCTAssertEqual(current.scheduleRecords.map(\.period), [period], "moved \(moved)")
                }
            }
        }
    }

    func testWithdrawnCorrectionsOfIdenticalRowsDoNotStayAfterTheFileChanged() throws {
        let headers = ["学 年", "学科・クラス", "月日", "時限", "変更後"]
        let unknown = ["3", "全", "2032/6/4", "1", "架空科目A"], known = ["3", "IT", "2032/6/4", "2", "架空科目B"]
        let edit = ChangeRowEdit(values: [3: "1"])
        // Moved or unchanged rows, equal text in different cell types, and corrections withdrawn together or one by one.
        for (moved, numeric) in [(true, false), (true, true), (false, false)] {
            for steps in [[[Int]()], [[0], []], [[1], []]] {
                try temporary { root in
                    let library = try LocalMaterialDatabase.openLibrary(root: root.appendingPathComponent("library"))
                    func acquire(_ rows: [[String]], digest: String) throws {
                        let file = library.newStagingURL()
                        var sheet = workbook([headers] + rows)
                        if numeric {
                            let path = "xl/worksheets/sheet1.xml", cell = "D\(rows.firstIndex(of: known)! + 2)"
                            let xml = String(decoding: try XCTUnwrap(sheet[path]), as: UTF8.self)
                            let number = xml.replacingOccurrences(of: "<c r=\"\(cell)\" t=\"inlineStr\"><is><t xml:space=\"preserve\">2</t></is></c>",
                                                                  with: "<c r=\"\(cell)\"><v>2</v></c>")
                            XCTAssertNotEqual(number, xml)
                            sheet[path] = Data(number.utf8)
                        }
                        try write(sheet, to: file)
                        try library.commit(staged: file, kind: .changes, source: .init(), originalName: "架空資料.xlsx",
                            byteCount: try Data(contentsOf: file).count, digest: digest, modifiedAt: nil, reuseUnchanged: true)
                    }
                    func save(_ edits: [Int: ChangeRowEdit]) throws -> [String] {
                        let record = try XCTUnwrap(library.state.record(for: .changes))
                        try library.saveChangeEditor(library.changeEditor(year: 2032), year: 2032,
                            expectedIdentity: try XCTUnwrap(record.source.selectionID), expectedDigest: record.digest,
                            edits: edits, manual: true, check: {})
                        return try XCTUnwrap(library.state.changeAnalysis).scheduleRecords.map(\.period)
                    }
                    try acquire([unknown, known, known], digest: "fictional-before")
                    XCTAssertEqual(try save([3: edit, 4: edit]), ["1", "1"])
                    if moved { try acquire([known, known, unknown], digest: "fictional-after") }
                    let first = moved ? 2 : 3
                    for kept in steps {
                        let edits = Dictionary(uniqueKeysWithValues: kept.map { (first + $0, edit) })
                        XCTAssertEqual(try save(edits), [0, 1].map { kept.contains($0) ? "1" : "2" }, "moved \(moved) numeric \(numeric) \(steps)")
                    }
                }
            }
        }
    }

    func testCorrectionMadeAgainAfterItsWithdrawalIsKeptWhileItsRowIsPending() throws {
        try temporary { root in
            let library = try LocalMaterialDatabase.openLibrary(root: root.appendingPathComponent("library"))
            let headers = ["学 年", "学科・クラス", "月日", "時限", "変更後"]
            let file = library.newStagingURL()
            try write(workbook([headers, ["3", "全", "2032/6/4", "1〜3", "架空科目A"], ["3", "IT", "2032/6/4", "3", "架空科目B"]]), to: file)
            try library.commit(staged: file, kind: .changes, source: .init(), originalName: "架空資料.xlsx",
                byteCount: try Data(contentsOf: file).count, digest: "fictional", modifiedAt: nil, reuseUnchanged: true)
            let identity = try XCTUnwrap(library.state.record(for: .changes)?.source.selectionID)
            try library.reanalyzeChanges(defaultYear: 2032)
            XCTAssertEqual(library.state.changeAnalysis?.scheduleRecords.map(\.period), ["3"])
            for (edit, periods) in [([3: "1"], ["1"]), ([:], ["3"]), ([1: "全"], ["3"])] as [([Int: String], [String])] {
                try library.saveChangeEditor(library.changeEditor(year: 2032), year: 2032, expectedIdentity: identity,
                    expectedDigest: "fictional", edits: edit.isEmpty ? [:] : [3: .init(values: edit)], manual: true, check: {})
                XCTAssertEqual(library.state.changeAnalysis?.scheduleRecords.map(\.period), periods)
            }
        }
    }

    func testExcludingARowKeepsAnotherRowWhoseValueDiffersOnlyInSpacing() throws {
        try temporary { root in
            let library = try LocalMaterialDatabase.openLibrary(root: root.appendingPathComponent("library"))
            let headers = ["学　年", "学科・クラス", "月日", "時限", "変更後"]
            let file = library.newStagingURL()
            try write(workbook([headers, ["3", "全", "2032/6/4", "1〜3", "架空科目X"], ["3", "IT", "2032/6/4", "3", "架空科目A B"],
                                ["3", "IT", "2032/6/4", "3", "架空科目AB"]]), to: file)
            try library.commit(staged: file, kind: .changes, source: .init(), originalName: "架空資料.xlsx",
                byteCount: try Data(contentsOf: file).count, digest: "fictional", modifiedAt: nil, reuseUnchanged: true)
            let identity = try XCTUnwrap(library.state.record(for: .changes)?.source.selectionID)
            try library.reanalyzeChanges(defaultYear: 2032)
            for edits in [[3: ChangeRowEdit(excluded: true)], [3: ChangeRowEdit(excluded: true), 4: ChangeRowEdit(values: [1: "全"])]] {
                try library.saveChangeEditor(library.changeEditor(year: 2032), year: 2032, expectedIdentity: identity,
                    expectedDigest: "fictional", edits: edits, manual: true, check: {})
                XCTAssertEqual(library.state.changeAnalysis?.scheduleRecords.map(\.after_subject), ["架空科目AB"])
            }
        }
    }

    func testExcludingARowKeepsAnotherRowWhoseValueLooksLikeAColumn() throws {
        try temporary { root in
            let library = try LocalMaterialDatabase.openLibrary(root: root.appendingPathComponent("library"))
            let headers = ["学　年", "学科・クラス", "月日", "時限", "変更後", "備考"]
            let file = library.newStagingURL()
            try write(workbook([headers, ["3", "全", "2032/6/4", "1〜3", "架空科目X", ""],
                                ["3", "IT", "2032/6/4", "3", "架空科目A", "集合 | A 10:00"],
                                ["3", "IT", "2032/6/4", "3", "架空科目A", "集合 | A10:00"]]), to: file)
            try library.commit(staged: file, kind: .changes, source: .init(), originalName: "架空資料.xlsx",
                byteCount: try Data(contentsOf: file).count, digest: "fictional", modifiedAt: nil, reuseUnchanged: true)
            let identity = try XCTUnwrap(library.state.record(for: .changes)?.source.selectionID)
            try library.reanalyzeChanges(defaultYear: 2032)
            for edits in [[3: ChangeRowEdit(excluded: true)], [3: ChangeRowEdit(excluded: true), 4: ChangeRowEdit(values: [1: "全"])]] {
                try library.saveChangeEditor(library.changeEditor(year: 2032), year: 2032, expectedIdentity: identity,
                    expectedDigest: "fictional", edits: edits, manual: true, check: {})
                XCTAssertEqual(library.state.changeAnalysis?.scheduleRecords.map(\.note), ["集合 | A10:00"])
            }
        }
        let headings: Set<String> = [ChangeNormalizer.headingKey("学　年"), ChangeNormalizer.headingKey("備考")]
        XCTAssertEqual(ChangeNormalizer.originalKey("学　年:3 | 備考:A 10:00 | B 10:00", headings: headings),
                       ChangeNormalizer.originalKey("学 年:3 | 備 考:A 10:00 | B 10:00", headings: headings))
        XCTAssertNotEqual(ChangeNormalizer.originalKey("備考:A | B 10:00", headings: headings),
                          ChangeNormalizer.originalKey("備考:A | B10:00", headings: headings))
        // A value which looks like another column stays a value.
        let names = ["学 年", "備考", "教室"], cells = ["3", "集合 | 教 室:架空室A", ""]
        XCTAssertTrue(ChangeNormalizer.isOriginal("学　年:3 | 備 考:集合 | 教 室:架空室A", cells: cells, headers: names))
        for other in ["学 年:3 | 備考:集合 | 教室:架空室A", "学 年:3 | 備考:集合 | 教 室:架空室AB", "学 年:3"] {
            XCTAssertFalse(ChangeNormalizer.isOriginal(other, cells: cells, headers: names), other)
        }
    }

    /// In a new version of the file, the note of a row changes to one which only looks the same as a heading.
    func testExcludingAChangedRowKeepsTheEarlierRowWithAnotherNote() throws {
        try temporary { root in
            let library = try LocalMaterialDatabase.openLibrary(root: root.appendingPathComponent("library"))
            let headers = ["学 年", "学科・クラス", "月日", "時限", "変更後", "備考", "教室"]
            func acquire(_ note: String, digest: String) throws {
                let file = library.newStagingURL()
                try write(workbook([headers, ["3", "全", "2032/6/4", "1", "架空科目X", "", ""], ["3", "IT", "2032/6/4", "1", "架空科目A", note, ""]]), to: file)
                try library.commit(staged: file, kind: .changes, source: .init(), originalName: "架空資料.xlsx",
                    byteCount: try Data(contentsOf: file).count, digest: digest, modifiedAt: nil, reuseUnchanged: true)
                try library.reanalyzeChanges(defaultYear: 2032)
            }
            for (note, kept) in [("集合 | 教 室:架空室A", ["集合 | 教室:架空室A"]), ("集合 | 教室:架空室A", [])] {
                try acquire("集合 | 教室:架空室A", digest: "fictional-before-\(kept.count)")
                XCTAssertEqual(library.state.changeAnalysis?.scheduleRecords.map(\.note), ["集合 | 教室:架空室A"])
                try acquire(note, digest: "fictional-after-\(kept.count)")
                let record = try XCTUnwrap(library.state.record(for: .changes))
                try library.saveChangeEditor(library.changeEditor(year: 2032), year: 2032, expectedIdentity: try XCTUnwrap(record.source.selectionID),
                    expectedDigest: record.digest, edits: [3: ChangeRowEdit(excluded: true)], manual: true, check: {})
                XCTAssertEqual(library.state.changeAnalysis?.scheduleRecords.map(\.note), kept)
            }
        }
    }

    /// The same heading row can stand twice in a sheet. The confirmed one stays chosen in the same file (#267).
    func testConfirmedHeadingRowStaysChosenWhenItsTextIsRepeated() throws {
        try temporary { root in
            let library = try LocalMaterialDatabase.openLibrary(root: root.appendingPathComponent("library"))
            let headers = ["学 年", "学科・クラス", "月日", "時限", "変更後"]
            let file = library.newStagingURL()
            try write(workbook([headers, ["3", "IT", "2032/6/4", "3", "架空科目A"], headers, ["3", "IT", "2032/6/5", "2", "架空科目B"]]), to: file)
            try library.commit(staged: file, kind: .changes, source: .init(), originalName: "架空資料.xlsx",
                byteCount: try Data(contentsOf: file).count, digest: "fictional", modifiedAt: nil, reuseUnchanged: true)
            let identity = try XCTUnwrap(library.state.record(for: .changes)?.source.selectionID)
            var view = try library.changeEditor(year: 2032, headerRow: 3)
            XCTAssertEqual(view.layout.headerRow, 3)
            view.requiresLayoutConfirmation = false
            try library.saveChangeEditor(view, year: 2032, expectedIdentity: identity, expectedDigest: "fictional",
                edits: [4: .init(values: [3: "1"])], manual: true, check: {})
            let reopened = try library.changeEditor(year: 2032)
            XCTAssertEqual(reopened.layout.headerRow, 3)
            XCTAssertFalse(reopened.requiresLayoutConfirmation)
            XCTAssertEqual(reopened.edits[4]?.values[3], "1")
            // An earlier version could note a new file as reviewed before its heading row was confirmed.
            var state = library.state
            let index = try XCTUnwrap(state.records.firstIndex { $0.kind == .changes })
            state.records[index].source.personalChanges?.layoutConfirmed = nil
            try library.persist(state)
            XCTAssertTrue(try library.changeEditor(year: 2032).requiresLayoutConfirmation)
            state.records[index].source.personalChanges?.layoutConfirmed = true
            try library.persist(state)
            // Another file is not confirmed yet: its heading row is found again.
            let url = try XCTUnwrap(library.localURL(for: .changes))
            var next = try XLSXReader.editableWorkbook(url, layout: view.layout, check: {})
            XCTAssertEqual(next.layout.headerRow, 1)
            // While it waits for the confirmation, the saved corrections keep their rows and their file.
            let changed = library.newStagingURL()
            try write(workbook([headers, ["3", "IT", "2032/6/4", "4", "架空科目A"], headers, ["3", "IT", "2032/6/5", "2", "架空科目B"]]), to: changed)
            try library.commit(staged: changed, kind: .changes, source: try XCTUnwrap(library.state.record(for: .changes)).source, originalName: "架空資料.xlsx",
                byteCount: try Data(contentsOf: changed).count, digest: "fictional-next", modifiedAt: nil, reuseUnchanged: true)
            for _ in 0..<2 {
                next = try library.changeEditor(year: 2032)
                XCTAssertTrue(next.requiresLayoutConfirmation)
                try library.reconcileChangeEdits(next, year: 2032)
                XCTAssertEqual(library.state.record(for: .changes)?.source.personalChanges?.reviewedDigest, "fictional")
                XCTAssertEqual(library.state.record(for: .changes)?.source.personalChanges?.rows?.entries.map(\.edit.values), [[3: "1"]])
            }
        }
    }

    func testCorrectionEndsWhenItsColumnGetsAnotherHeading() throws {
        for grade in ["学 年", "学　年"] { try temporary { root in
            let library = try LocalMaterialDatabase.openLibrary(root: root.appendingPathComponent("library"))
            let headers = [grade, "学科・クラス", "月日", "時限", "変更後", "架空番号"]
            let file = library.newStagingURL()
            try write(workbook([headers, ["3", "全", "2032/6/4", "1〜3", "架空科目A", "1〜3"], ["3", "IT", "2032/6/4", "3", "架空科目B", "2"]]), to: file)
            try library.commit(staged: file, kind: .changes, source: .init(), originalName: "架空資料.xlsx",
                byteCount: try Data(contentsOf: file).count, digest: "fictional", modifiedAt: nil, reuseUnchanged: true)
            let identity = try XCTUnwrap(library.state.record(for: .changes)?.source.selectionID)
            // The first result comes from the import, which keeps the spacing of headings differently.
            try library.reanalyzeChanges(defaultYear: 2032)
            XCTAssertEqual(library.state.changeAnalysis?.scheduleRecords.map(\.period), ["3"])
            for (period, number, expected) in [(5, 3, "2"), (3, 5, "3")] {
                var moved = try library.changeEditor(year: 2032)
                moved.table.headers[number] = "架空番号"
                moved.table.headers[period] = "時限"
                moved.layout.headers = moved.table.headers
                try library.saveChangeEditor(moved, year: 2032, expectedIdentity: identity, expectedDigest: "fictional",
                    edits: [:], manual: true, check: {})
                XCTAssertEqual(library.state.changeAnalysis?.scheduleRecords.map(\.period), [expected])
            }
            try library.saveChangeEditor(library.changeEditor(year: 2032), year: 2032, expectedIdentity: identity,
                expectedDigest: "fictional", edits: [3: .init(values: [3: "1"])], manual: true, check: {})
            XCTAssertEqual(library.state.changeAnalysis?.scheduleRecords.map(\.period), ["1"])
            var review = try library.changeEditor(year: 2032)
            review.table.headers[3] = "架空番号"
            review.table.headers[5] = "時限"
            review.layout.headers = review.table.headers
            try library.saveChangeEditor(review, year: 2032, expectedIdentity: identity, expectedDigest: "fictional",
                edits: [:], manual: true, check: {})
            XCTAssertEqual(library.state.changeAnalysis?.scheduleRecords.map(\.period), ["2"])
            // Moving only the heading, without any edited cell, replaces the earlier result as well.
            review = try library.changeEditor(year: 2032)
            review.table.headers[3] = "時限"
            review.table.headers[5] = "架空番号"
            review.layout.headers = review.table.headers
            try library.saveChangeEditor(review, year: 2032, expectedIdentity: identity, expectedDigest: "fictional",
                edits: [:], manual: true, check: {})
            XCTAssertEqual(library.state.changeAnalysis?.scheduleRecords.map(\.period), ["3"])
        } }
    }

    func testEmptiedOptionalHeadingKeepsSavedCorrectionsOnTheNextAnalysis() throws {
        try temporary { root in
            let library = try LocalMaterialDatabase.openLibrary(root: root.appendingPathComponent("library"))
            let headers = ["学 年", "学科・クラス", "月日", "時限", "変更後", "備考"]
            func acquire(_ rows: [[String]], digest: String) throws -> MaterialRecord {
                let file = library.newStagingURL()
                try write(workbook([headers] + rows), to: file)
                try library.commit(staged: file, kind: .changes, source: .init(), originalName: "架空資料.xlsx",
                    byteCount: try Data(contentsOf: file).count, digest: digest, modifiedAt: nil, reuseUnchanged: true)
                return try XCTUnwrap(library.state.record(for: .changes))
            }
            let row = ["3", "IT", "2032/6/4", "2", "架空科目A", "架空備考"]
            let first = try acquire([row], digest: "fictional-before")
            var editor = try library.changeEditor(year: 2032)
            editor.table.headers[5] = ""
            editor.layout.headers = editor.table.headers
            try library.saveChangeEditor(editor, year: 2032, expectedIdentity: try XCTUnwrap(first.source.selectionID),
                expectedDigest: first.digest, edits: [2: .init(values: [3: "4"])], manual: true, check: {})
            for step in 0..<3 {
                if step == 2 { _ = try acquire([row, ["4", "ES", "2032/6/4", "1", "架空科目B", ""]], digest: "fictional-after") }
                let review = try library.changeEditor(year: 2032)
                XCTAssertFalse(review.requiresLayoutConfirmation)
                XCTAssertEqual(review.table.headers[5], "")
                XCTAssertEqual(review.edits[2]?.values, [3: "4"], "step \(step)")
                let record = try XCTUnwrap(library.state.record(for: .changes))
                try library.saveChangeEditor(review, year: 2032, expectedIdentity: try XCTUnwrap(record.source.selectionID),
                    expectedDigest: record.digest, edits: review.edits, manual: false, check: {})
                XCTAssertEqual(library.state.changeAnalysis?.records.first?.period, "4")
            }
        }
    }

    func testRepeatedAnalysisOfAPendingFileKeepsTheNewestRetainedChange() throws {
        let headers = ["学 年", "学科・クラス", "月日", "時限", "変更後"]
        var clock = Date(timeIntervalSinceReferenceDate: 0)
        func version(_ rows: [[String]], _ digest: String) throws -> ChangeAnalysis {
            clock += 60
            return .init(sourceDigest: digest, sourceName: "架空資料.xlsx", defaultYear: 2032, parsedAt: clock,
                         resolution: try ChangeNormalizer.resolve([headers] + rows, defaultYear: 2032))
        }
        let pending = ["3", "全", "2032/6/4", "1", "架空科目X"]
        let first = try version([["3", "IT", "2032/6/4", "1", "架空科目A"]], "fictional-a")
        var second = try version([["3", "IT", "2032/6/4", "1", "架空科目B"], pending], "fictional-b")
        try second.retainLastKnown(from: first, check: {})
        var current = second
        // A saved analysis in the wrong order is read correctly before it is analysed again.
        var saved = try version([pending], "fictional-c")
        try saved.retainLastKnown(from: second, check: {})
        saved.retainedEditions?.reverse()
        XCTAssertEqual(saved.retainedEditions?.map(\.sourceDigest), ["fictional-a", "fictional-b"])
        let reopened = try JSONDecoder().decode(ChangeAnalysis.self, from: JSONEncoder().encode(saved))
        XCTAssertEqual(reopened.scheduleRecords.map(\.after_subject), ["架空科目A", "架空科目B"])
        for step in 0..<4 {
            var next = try version([pending], "fictional-c")
            if step == 3 { current.retainedEditions?.reverse() } // As earlier versions saved it.
            try next.retainLastKnown(from: current, check: {})
            XCTAssertEqual(next.retainedRecords.map(\.sourceDigest), ["fictional-b", "fictional-a"], "step \(step)")
            // The last change of a period wins.
            XCTAssertEqual(next.scheduleRecords.map(\.after_subject), ["架空科目A", "架空科目B"], "step \(step)")
            current = next
        }
    }

    func testAnEarlierParsersAnswerForTheSameFileIsNotKept() throws {
        let headers = ["学 年", "学科・クラス", "月日", "時限", "変更後"]
        func version(_ row: [String], _ digest: String) throws -> ChangeAnalysis {
            .init(sourceDigest: digest, sourceName: "架空資料.xlsx", defaultYear: 2032, parsedAt: Date(),
                  resolution: try ChangeNormalizer.resolve([headers, row], defaultYear: 2032))
        }
        let pending = ["3", "全", "2032/6/4", "1", "架空科目X"]
        for (digest, older, edited, kept) in [("same", true, false, false), ("same", false, false, true),
                                              ("same", true, true, true), ("other", true, false, true)] {
            var previous = try version(["3", "IT", "2032/6/4", "1", "架空科目A"], digest)
            if older { previous.version = ChangeAnalysis.parserVersion - 1 }
            if edited { previous.records = previous.records.map { var row = $0; row.personallyEdited = true; return row } }
            var next = try version(pending, "same")
            try next.retainLastKnown(from: previous, check: {})
            XCTAssertEqual(next.scheduleRecords.map(\.after_subject), kept ? ["架空科目A"] : [], "\(digest) \(older) \(edited)")
        }
    }

    func testRetainedPeriodsFollowUnknownTimesAndCannotReturnAfterWithdrawal() throws {
        let headers = ["学 年", "学科・クラス", "月日", "時限", "変更後"]
        let known = ["6", "IT", "2026/6/4", "1,3", "架空科目A"]
        func version(_ rows: [[String]], _ digest: String) throws -> ChangeAnalysis {
            let resolution = try ChangeNormalizer.resolve([headers] + rows, defaultYear: 2026)
            return .init(sourceDigest: digest, sourceName: "架空資料.xlsx", defaultYear: 2026, parsedAt: Date(), resolution: resolution)
        }
        var original = try version([known, known], "fictional-prior")
        let originalRecords = original.records
        original.retainedEditions = (1...2).map { number in
            .init(sourceDigest: "fictional-old-\(number)", sourceName: "架空資料.xlsx", parserVersion: 17,
                  defaultYear: 2026, parsedAt: Date(), sourceModifiedAt: nil, records: originalRecords)
        }
        for period in ["", "架空時限"] {
            var unknownTime = try version([["6", "全", "2026/6/4", period, "架空科目B"]], "fictional-unbounded")
            try unknownTime.retainLastKnown(from: original, check: {})
            XCTAssertEqual(unknownTime.retainedRecords.map(\.sourceDigest), ["fictional-prior"])
            XCTAssertEqual(unknownTime.scheduleRecords.compactMap(\.detailPeriods), [[1, 3], [1, 3]])
        }

        var first = try version([["6", "全", "2026/6/4", "1", "架空科目C"]], "fictional-first")
        try first.retainLastKnown(from: original, check: {})
        XCTAssertEqual(first.retainedRecords.flatMap { $0.records.compactMap(\.detailPeriods) }, [[1], [1]])
        var second = try version([["6", "全", "2026/6/4", "3", "架空科目D"]], "fictional-second")
        try second.retainLastKnown(from: first, check: {})
        XCTAssertTrue(second.retainedRecords.isEmpty)
        XCTAssertTrue(second.scheduleRecords.isEmpty)
    }

    func testExplicitExclusionDoesNotReturnFromTheSamePendingSlot() throws {
        typealias Snapshot = ScheduleNotificationSnapshot
        try temporary { root in
            let library = try LocalMaterialDatabase.openLibrary(root: root.appendingPathComponent("library"))
            let headers = ["学 年", "学科・クラス", "月日", "時限", "変更後"]
            let date = "2032/6/4"
            let rows = [headers, ["3", "全", date, "1", "架空科目A"],
                ["3", "IT", date, "1", "架空科目B"], ["3", "IT", date, "1", "架空科目C"]]
            let file = library.newStagingURL()
            try write(workbook(rows), to: file)
            try library.commit(staged: file, kind: .changes, source: .init(), originalName: "架空資料.xlsx",
                byteCount: try Data(contentsOf: file).count, digest: "fictional-exclusion", modifiedAt: nil)
            try library.reanalyzeChanges(defaultYear: 2032)
            let previous = try XCTUnwrap(library.state.changeAnalysis)
            let source = try XCTUnwrap(library.state.record(for: .changes))
            let view = try library.changeEditor(year: 2032)
            try library.saveChangeEditor(view, year: 2032, expectedIdentity: source.source.selectionID ?? source.storedName,
                expectedDigest: source.digest, edits: [3: .init(excluded: true)], manual: true, check: {})
            let partial = try XCTUnwrap(library.state.changeAnalysis)
            XCTAssertEqual(partial.pendingTargets.map(\.sourceRow), [2])
            XCTAssertEqual(partial.scheduleRecords.map(\.after_subject), ["架空科目C"])
            let current = Set(partial.records.map(Snapshot.Change.from))
            var baseline = Snapshot()
            baseline.changeDocument = source.digest
            baseline.changeParserVersion = ChangeAnalysis.parserVersion
            baseline.changes = Set(previous.records.map(Snapshot.Change.from))
            let next = try baseline.reconciling(changes: current, specials: [:], availability: .init(changes: .available, specials: [:]),
                today: try XCTUnwrap(SchoolDate(iso8601: "2032-06-04")), classes: ["3_IT"],
                changesEnabled: true, specialsEnabled: false, changeDocument: source.digest, personalEdit: true,
                unresolved: PendingChangeCoverage(partial.pendingTargets),
                undonePersonalRows: Set(partial.undonePersonalNoticeFingerprints ?? []))
            XCTAssertEqual(next.changes, current)
            XCTAssertNil(next.pending["changes"])
        }
    }

    func testUndoFollowsARestoredPersonalTargetAcrossWorkbookDigests() throws {
        try temporary { root in
            let library = try LocalMaterialDatabase.openLibrary(root: root.appendingPathComponent("library"))
            let headers = ["学 年", "学科・クラス", "月日", "時限", "変更後"]
            let date = "2032/6/4"
            let unknown = ["3", "全", date, "1", "架空科目A"]
            func acquire(_ rows: [[String]], digest: String) throws -> MaterialRecord {
                let file = library.newStagingURL()
                try write(workbook([headers] + rows), to: file)
                try library.commit(staged: file, kind: .changes, source: .init(), originalName: "架空資料.xlsx",
                    byteCount: try Data(contentsOf: file).count, digest: digest, modifiedAt: nil, reuseUnchanged: true)
                return try XCTUnwrap(library.state.record(for: .changes))
            }
            let first = try acquire([unknown, ["3", "IT", date, "1", "架空科目B"]], digest: "fictional-before")
            let identity = try XCTUnwrap(first.source.selectionID)
            let editor = try library.changeEditor(year: 2032)
            try library.saveChangeEditor(editor, year: 2032, expectedIdentity: identity, expectedDigest: first.digest,
                edits: [2: .init(values: [1: "IT"])], manual: true, check: {})
            let previous = try XCTUnwrap(library.state.changeAnalysis)
            XCTAssertEqual(previous.records.map(\.after_subject), ["架空科目A", "架空科目B"])
            let second = try acquire([["4", "ES", date, "2", "架空科目C"], unknown], digest: "fictional-after")
            XCTAssertEqual(second.source.selectionID, identity)
            let restored = try library.changeEditor(year: 2032)
            XCTAssertEqual(restored.edits[3]?.values[1], "IT")
            try library.saveChangeEditor(restored, year: 2032, expectedIdentity: identity, expectedDigest: second.digest,
                edits: [:], manual: true, check: {})
            let current = try XCTUnwrap(library.state.changeAnalysis)
            XCTAssertEqual(current.pendingTargets.map(\.sourceRow), [3])
            XCTAssertEqual(current.scheduleRecords.map(\.after_subject), ["架空科目B", "架空科目C"])
            XCTAssertEqual(current.retainedRecords.map(\.sourceDigest), [first.digest])
        }
    }

    func testMovedExplicitExclusionDoesNotRestorePreviousConfirmedRowAcrossDigests() throws {
        typealias Snapshot = ScheduleNotificationSnapshot
        try temporary { root in
            let library = try LocalMaterialDatabase.openLibrary(root: root.appendingPathComponent("library"))
            let headers = ["学 年", "学科・クラス", "月日", "時限", "変更後"]
            let date = "2032/6/4"
            let unknown = ["3", "全", date, "1", "架空科目A"]
            let excluded = ["3", "IT", date, "1", "架空科目B"]
            let independent = ["3", "IT", date, "1", "架空科目C"]
            let invalid = ["", "IT", date, "2", "架空科目D"]
            func acquire(_ rows: [[String]], digest: String) throws -> MaterialRecord {
                let file = library.newStagingURL()
                try write(workbook([headers] + rows), to: file)
                try library.commit(staged: file, kind: .changes, source: .init(), originalName: "架空資料.xlsx",
                    byteCount: try Data(contentsOf: file).count, digest: digest, modifiedAt: nil, reuseUnchanged: true)
                return try XCTUnwrap(library.state.record(for: .changes))
            }
            let first = try acquire([unknown, excluded, independent], digest: "fictional-before")
            try library.reanalyzeChanges(defaultYear: 2032)
            let previous = try XCTUnwrap(library.state.changeAnalysis)
            let second = try acquire([unknown, invalid, excluded], digest: "fictional-after")
            assertCode(.year) { try library.reanalyzeChanges(defaultYear: 2032) }
            XCTAssertEqual(library.state.changeAnalysis?.sourceDigest, first.digest)
            let review = try library.changeEditor(year: 2032)
            try library.saveChangeEditor(review, year: 2032,
                expectedIdentity: try XCTUnwrap(second.source.selectionID), expectedDigest: second.digest,
                edits: [3: .init(excluded: true), 4: .init(excluded: true)], manual: true, check: {})
            let accepted = try XCTUnwrap(library.state.changeAnalysis)
            XCTAssertEqual(accepted.pendingTargets.map(\.sourceRow), [2])
            XCTAssertEqual(accepted.scheduleRecords.map(\.after_subject), ["架空科目C"])
            let previousChanges = Set(previous.records.map(Snapshot.Change.from))
            let baseline = Snapshot(changeParserVersion: ChangeAnalysis.parserVersion, changeDocument: first.digest, changes: previousChanges)
            let next = try baseline.reconciling(changes: [], specials: [:], availability: .init(changes: .available, specials: [:]),
                today: try XCTUnwrap(SchoolDate(iso8601: "2032-06-04")), classes: ["3_IT"], changesEnabled: true, specialsEnabled: false,
                changeDocument: second.digest, personalEdit: true, unresolved: PendingChangeCoverage(accepted.pendingTargets),
                undonePersonalRows: Set(accepted.undonePersonalNoticeFingerprints ?? []))
            XCTAssertEqual(next.changes, Set(accepted.retainedRecords.flatMap(\.records).map(Snapshot.Change.from)))
            XCTAssertNil(next.pending["changes"])
        }
    }

    func testChangedWorkbookManualRescueNotifiesOnlyVerifiedSchoolUpdates() throws {
        typealias Snapshot = ScheduleNotificationSnapshot
        try temporary { root in
            let libraryRoot = root.appendingPathComponent("library")
            let headers = ["学 年", "学科・クラス", "月日", "時限", "変更後", "教室", "管理欄"]
            let date = "2032/6/4"
            func row(_ period: String, _ subject: String, grade: String = "3") -> [String] {
                [grade, "IT", date, period, subject, "架空教室A"]
            }
            func acquire(_ rows: [[String]], digest: String, into library: MaterialLibrary) throws -> MaterialRecord {
                let file = library.newStagingURL()
                try write(workbook([headers] + rows), to: file)
                try library.commit(staged: file, kind: .changes, source: .init(), originalName: "架空資料.xlsx",
                    byteCount: try Data(contentsOf: file).count, digest: digest, modifiedAt: nil, reuseUnchanged: true)
                return try XCTUnwrap(library.state.record(for: .changes))
            }
            func apply(_ baseline: Snapshot, analysis: ChangeAnalysis, digest: String) throws -> Snapshot {
                let current = Dictionary(analysis.records.map { (Snapshot.Change.from($0), $0) },
                                         uniquingKeysWith: { first, _ in first })
                return try baseline.reconciling(changes: Set(current.keys), specials: [:],
                    availability: .init(changes: .available, specials: [:]), today: try XCTUnwrap(SchoolDate(iso8601: "2032-06-04")),
                    classes: ["3_IT"], changesEnabled: true, specialsEnabled: false, changeDocument: digest,
                    personalEdit: analysis.personalEdit == true, scope: .init(visibility: .init(rows: current, mapping: nil),
                        international: false, manualEvidence: analysis.manualNoticeEvidence))
            }

            let missingGrade = row("1", "架空科目A", grade: "")
            let correctedRoom = row("2", "架空科目B")
            let excluded = row("3", "架空科目C")
            let priorExcluded = row("8", "架空科目I")
            let duplicateA = row("8", "架空科目L") + ["架空行A"]
            let duplicateB = row("8", "架空科目L") + ["架空行B"]
            let baseline: Snapshot
            let second: MaterialRecord
            do {
                let library = try LocalMaterialDatabase.openLibrary(root: libraryRoot)
                let first = try acquire([row("1", "架空科目A"), correctedRoom, excluded, row("4", "架空科目D"),
                    row("4", "架空科目J"), row("5", "架空科目E"), row("6", "架空科目F"), priorExcluded, duplicateA, duplicateB],
                    digest: "fictional-before", into: library)
                let firstView = try library.changeEditor(year: 2032)
                let identity = try XCTUnwrap(first.source.selectionID)
                try library.saveChangeEditor(firstView, year: 2032, expectedIdentity: identity, expectedDigest: first.digest,
                    edits: [9: .init(excluded: true), 10: .init(excluded: true)], manual: true, check: {})
                let previous = try XCTUnwrap(library.state.changeAnalysis)
                baseline = try apply(Snapshot(), analysis: previous, digest: first.digest)
                XCTAssertNil(baseline.pending["changes"])

                second = try acquire([correctedRoom, missingGrade, row("4", "架空科目H"), excluded,
                    row("7", "架空科目G"), row("6", "架空科目K"), priorExcluded, duplicateA, duplicateB],
                    digest: "fictional-after", into: library)
                assertCode(.year) { try library.reanalyzeChanges(defaultYear: 2032) }
                let editor = try library.changeEditor(year: 2032)
                XCTAssertEqual(editor.edits[8]?.excluded, true)
                XCTAssertEqual(editor.edits[9]?.excluded, true)
                try library.saveChangeEditor(editor, year: 2032, expectedIdentity: identity, expectedDigest: second.digest,
                    edits: [2: .init(values: [5: "架空教室B"]), 3: .init(values: [0: "3", 4: "架空科目修正A"]),
                            5: .init(excluded: true), 7: .init(values: [5: "架空教室C"])], manual: true, check: {})
            }
            let reopened = try LocalMaterialDatabase.openLibrary(root: libraryRoot)
            let accepted = try XCTUnwrap(reopened.state.changeAnalysis)
            XCTAssertEqual(accepted.records.map(\.after_subject),
                ["架空科目B", "架空科目修正A", "架空科目H", "架空科目G", "架空科目K", "架空科目I", "架空科目L", "架空科目L"])
            let next = try apply(baseline, analysis: accepted, digest: second.digest)
            let targets = try XCTUnwrap(next.pending["changes"]?.changeTargets)
            XCTAssertEqual(Set(targets.map(\.period)), ["4", "5", "6", "7"])
            XCTAssertEqual(targets.first { $0.period == "5" }?.expectedFingerprints, [])
            XCTAssertEqual(next.changes, Set(accepted.records.map(Snapshot.Change.from)))
            var delivered = next
            delivered.pending = [:]
            XCTAssertNil(try apply(delivered, analysis: accepted, digest: second.digest).pending["changes"])
        }
    }

    func testInvalidWeekdayRescueDoesNotWithdrawThePreviousPersonalSubject() throws {
        typealias Snapshot = ScheduleNotificationSnapshot
        try temporary { root in
            let library = try LocalMaterialDatabase.openLibrary(root: root.appendingPathComponent("library"))
            let headers = ["学 年", "学科・クラス", "月日", "曜日", "時限", "変更後"]
            let date = "2032-06-04"
            let weekday = try XCTUnwrap(ChangeNormalizer.weekday(date))
            let wrong = weekday == "月" ? "火" : "月"
            func stage(_ rows: [[String]], digest: String) throws -> String {
                let file = library.newStagingURL()
                try write(workbook([headers] + rows), to: file)
                try library.commit(staged: file, kind: .changes, source: .init(), originalName: "架空資料.xlsx",
                    byteCount: try Data(contentsOf: file).count, digest: digest, modifiedAt: nil, reuseUnchanged: true)
                return try XCTUnwrap(library.state.record(for: .changes)?.source.selectionID)
            }
            func compare(_ baseline: Snapshot, with analysis: ChangeAnalysis) throws -> Snapshot {
                let rows = Dictionary(uniqueKeysWithValues: analysis.records.map { (Snapshot.Change.from($0), $0) })
                return try baseline.reconciling(changes: Set(rows.keys), specials: [:],
                    availability: .init(changes: .available, specials: [:]), today: try XCTUnwrap(SchoolDate(iso8601: date)),
                    classes: ["3_IT"], changesEnabled: true, specialsEnabled: false, changeDocument: analysis.sourceDigest,
                    personalEdit: true, scope: .init(visibility: .init(rows: rows, mapping: nil), international: false,
                        manualEvidence: analysis.manualNoticeEvidence))
            }
            let previous = "fictional-before", current = "fictional-after"
            let oldSource = try stage([["3", "IT", date, weekday, "1", "架空科目A"],
                ["3", "IT", date, weekday, "2", "架空科目C"]], digest: previous)
            try library.saveChangeEditor(library.changeEditor(year: 2032), year: 2032, expectedIdentity: oldSource,
                expectedDigest: previous, edits: [2: .init(values: [5: "架空科目B"])], manual: true, check: {})
            let old = try XCTUnwrap(library.state.changeAnalysis)
            XCTAssertEqual(old.records.map(\.after_subject), ["架空科目B", "架空科目C"])
            let baseline = try compare(Snapshot(), with: old)

            let currentSource = try stage([["3", "IT", date, wrong, "1", "架空科目A"],
                ["3", "IT", date, weekday, "2", "架空科目D"]], digest: current)
            assertCode(.weekdayMismatch) { try library.reanalyzeChanges(defaultYear: 2032) }
            try library.saveChangeEditor(library.changeEditor(year: 2032), year: 2032, expectedIdentity: currentSource,
                expectedDigest: current, edits: [2: .init(deriveWeekday: true)], manual: true, check: {})
            let adopted = try XCTUnwrap(library.state.changeAnalysis)
            XCTAssertEqual(adopted.records.map(\.after_subject), ["架空科目A", "架空科目D"])
            let next = try compare(baseline, with: adopted)
            XCTAssertEqual(next.pending["changes"]?.changeTargets?.map(\.period), ["2"])
            XCTAssertEqual(next.changes, Set(adopted.records.map(Snapshot.Change.from)))
        }
    }

    func testFirstPendingOnlyImportExposesOnlyExistingSelectableClasses() throws {
        let header = ["学 年", "学科・クラス", "月日", "時限", "変更後"]
        let rows = [header, ["3〜6", "全", "2032/6/4", "1", "架空科目A"]]
        let resolution = try ChangeNormalizer.resolve(rows, defaultYear: 2032)
        XCTAssertTrue(resolution.records.isEmpty)
        let analysis = ChangeAnalysis(sourceDigest: "fictional-pending", sourceName: "架空資料.xlsx",
            defaultYear: 2032, parsedAt: Date(), resolution: resolution)
        let expected = ["3_CN", "3_ES", "3_IT", "4_CN", "4_ES", "4_IT", "5_CN", "5_ES", "5_IT"]
        XCTAssertEqual(ChangeUnresolvedTargets.selectableClasses(in: resolution.unresolved), expected)
        var state = MaterialLibraryState()
        state.changeAnalysis = analysis
        XCTAssertEqual(TimetableSchedule.classes(in: state), expected)
        XCTAssertEqual(analysis.pendingTargets(for: ["3_IT"]).map(\.sourceRow), [2])
        XCTAssertTrue(analysis.pendingTargets(for: ["2_IT"]).isEmpty)
    }

    func testPersistenceFailureAndNewSourceKeepLastGoodResult() throws {
        try temporary { root in
            var fail = false
            let library = try MaterialLibrary(root: root) { data, url in
                if fail { throw ChangeParseError(code: .storage) }
                try data.write(to: url, options: .atomic)
            }
            func acquire(_ digest: String) throws {
                let staged = library.newStagingURL()
                try Data("PK synthetic".utf8).write(to: staged)
                try library.commit(staged: staged, kind: .changes, source: MaterialSource(), originalName: "架空資料.xlsx",
                                   byteCount: 12, digest: digest, modifiedAt: nil)
            }
            try acquire("source-a")
            let records = try ChangeNormalizer.parse(example, defaultYear: nil)
            let good = ChangeAnalysis(sourceDigest: "source-a", sourceName: "架空資料.xlsx", defaultYear: nil, parsedAt: Date(), records: records)
            try library.saveChangeAnalysis(good)
            XCTAssertEqual(try MaterialLibrary(root: root).state.changeAnalysis?.records, records)
            try acquire("source-b")
            XCTAssertEqual(library.state.changeAnalysis?.sourceDigest, "source-a")
            try library.recordParseFailure(ChangeParseError(code: .date, row: 2), defaultYear: 2032)
            XCTAssertEqual(library.state.changeAnalysis?.records, records)
            XCTAssertEqual(try MaterialLibrary(root: root).state.changeParseAttempt?.failure?.code, .date)
            fail = true
            var next = good
            next.sourceDigest = "source-b"
            XCTAssertThrowsError(try library.saveChangeAnalysis(next))
            XCTAssertEqual(library.state.changeAnalysis?.sourceDigest, "source-a")
            XCTAssertEqual(try MaterialLibrary(root: root).state.changeAnalysis?.sourceDigest, "source-a")
            fail = false
            try library.saveChangeAnalysis(next)
            XCTAssertNil(library.state.changeParseAttempt?.failure)
            XCTAssertEqual(try MaterialLibrary(root: root).state.changeAnalysis?.sourceDigest, "source-b")
            var legacy = library.state
            legacy.changeAnalysis?.version = 1
            legacy.changeParseAttempt?.failure = ChangeParseError(code: .unsupported, row: 3)
            try JSONEncoder().encode(legacy).write(to: root.appendingPathComponent("library.json"), options: .atomic)
            let reopened = try MaterialLibrary(root: root)
            XCTAssertEqual(reopened.state.changeAnalysis?.version, 1)
            XCTAssertEqual(reopened.state.changeAnalysis?.records, records)
            XCTAssertEqual(reopened.state.changeParseAttempt?.failure?.code, .unsupported)
        }
    }
    func testInvalidYearCannotReplaceAcceptedSqliteDatesAndFreshnessUsesYearAndConsents() throws {
        try temporary { root in
            let rows = [headers, ["1", "ZZ", "7/10", "1", "補講", "架空科目A"], ["1", "ZZ", "1/10", "2", "休講", "架空科目B"]]
            let file = root.appendingPathComponent("fictional.xlsx")
            try write(workbook(rows), to: file)
            let table = try XLSXReader.read(file)
            do {
            let library = try LocalMaterialDatabase.openLibrary(root: root.appendingPathComponent("db"))
            let staged = library.newStagingURL(), bytes = try Data(contentsOf: file)
            try bytes.write(to: staged)
            try library.commit(staged: staged, kind: .changes, source: MaterialSource(), originalName: "fictional.xlsx", byteCount: bytes.count, digest: "fictional", modifiedAt: nil)
            let records = try ChangeNormalizer.parse(table, defaultYear: 2032)
            let analysis = ChangeAnalysis(sourceDigest: "fictional", sourceName: "fictional.xlsx", defaultYear: 2032, parsedAt: Date(), records: records)
            try library.saveChangeAnalysis(analysis)
            for invalid in [203, 1899, 9999] {
                assertCode(.defaultYear) { try library.reanalyzeChanges(defaultYear: invalid) }
                XCTAssertEqual(library.state.changeAnalysis?.records.map(\.change_date), ["2032-07-10", "2033-01-10"])
            }
            let source = try XCTUnwrap(library.state.record(for: .changes))
            XCTAssertTrue(analysis.matches(record: source, defaultYear: 2032))
            XCTAssertFalse(analysis.matches(record: source, defaultYear: 2033))
            XCTAssertFalse(analysis.matches(record: source, defaultYear: nil))
            var changed = source; changed.digest = "other"
            XCTAssertFalse(analysis.matches(record: changed, defaultYear: 2032))
            changed = source; changed.source.weekdayConsent = ChangeWeekdayConsent(digest: source.digest, defaultYear: 2032, parserVersion: ChangeAnalysis.parserVersion)
            XCTAssertFalse(analysis.matches(record: changed, defaultYear: 2032))
            var stale = analysis; stale.version -= 1
            XCTAssertFalse(stale.matches(record: source, defaultYear: 2032))
            }
            XCTAssertEqual(try LocalMaterialDatabase.openLibrary(root: root.appendingPathComponent("db")).state.changeAnalysis?.records.map(\.change_date), ["2032-07-10", "2033-01-10"])
        }
    }


    func testPersonalCorrectionSurvivesInsertedRowsAndYieldsToSchoolCorrection() throws {
        try temporary { root in
            let directory = root.appendingPathComponent("personal")
            let library = try MaterialLibrary(root: directory)
            let blank = ["", "IT", "2032/7/10", "3", "変更", "架空科目A"]
            let other = ["2", "CN", "2032/7/11", "2", "変更", "架空科目B"]
            func acquire(_ rows: [[String]], _ digest: String, reuse: Bool) throws {
                let staged = library.newStagingURL()
                try write(workbook([headers] + rows), to: staged)
                try library.commit(staged: staged, kind: .changes, source: MaterialSource(), originalName: "架空資料.xlsx",
                    byteCount: try staged.resourceValues(forKeys: [.fileSizeKey]).fileSize!, digest: digest,
                    modifiedAt: nil, reuseUnchanged: reuse)
            }
            try acquire([blank], "a", reuse: false)
            let id = try XCTUnwrap(library.state.record(for: .changes)?.source.selectionID)
            var view = try library.changeEditor(year: 2032)
            XCTAssertEqual(try view.table.review(edits: [:], defaultYear: 2032)[2]?.first?.code, .year)
            try library.saveChangeEditor(view, year: 2032, expectedIdentity: id, expectedDigest: "a",
                edits: [2: ChangeRowEdit(values: [0:"3"])], manual: true, check: {})
            try acquire([other, blank], "b", reuse: true)
            assertCode(.staleConfirmation) {
                try library.saveChangeEditor(view, year: 2032, expectedIdentity: id, expectedDigest: "a", edits: [:], manual: true, check: {})
            }
            view = try library.changeEditor(year: 2032)
            XCTAssertEqual(view.edits[3]?.values[0], "3")
            try library.saveChangeEditor(view, year: 2032, expectedIdentity: id, expectedDigest: "b", edits: view.edits, manual: false, check: {})
            let reopened = try MaterialLibrary(root: directory)
            XCTAssertEqual(reopened.state.changeAnalysis?.records.map(\.class_name), ["2_CN", "3_IT"])
            XCTAssertEqual(try reopened.changeEditor(year: 2032).edits[3]?.values[0], "3")
            var official = blank
            official[0] = "2"
            try acquire([other, official], "c", reuse: true)
            view = try library.changeEditor(year: 2032)
            XCTAssertTrue(view.edits.isEmpty)
            XCTAssertEqual(view.previous.count, 1)
            try library.saveChangeEditor(view, year: 2032, expectedIdentity: id, expectedDigest: "c", edits: [:], manual: false, check: {})
            XCTAssertEqual(library.state.changeAnalysis?.records.last?.class_name, "2_IT")
            try acquire([blank], "d", reuse: true)
            XCTAssertTrue(try library.changeEditor(year: 2032).edits.isEmpty)
        }
    }
}

extension ParsingTests {
    func testSameBytesFromDifferentSelectionDoNotCertifyPersonalResult() throws {
        try temporary { root in
            let library = try MaterialLibrary(root: root)
            let archive = root.appendingPathComponent("copy.xlsx")
            try write(workbook([headers, ["", "ZZ", "2032/4/1", "2"]]), to: archive)
            let bytes = try Data(contentsOf: archive)
            func select(_ name: String) throws {
                let staged = library.newStagingURL()
                try bytes.write(to: staged)
                try library.commit(staged: staged, kind: .changes, source: MaterialSource(),
                    originalName: name, byteCount: bytes.count, digest: "identical", modifiedAt: nil)
            }
            try select("one.xlsx")
            let first = try XCTUnwrap(library.state.record(for: .changes))
            let view = try library.changeEditor(year: 2032)
            try library.saveChangeEditor(view, year: 2032, expectedIdentity: try XCTUnwrap(first.source.selectionID),
                expectedDigest: first.digest, edits: [2: .init(values: [0: "2"])], manual: true, check: {})
            let analysis = try XCTUnwrap(library.state.changeAnalysis)
            XCTAssertTrue(analysis.matches(record: try XCTUnwrap(library.state.record(for: .changes)), defaultYear: 2032))
            try library.recordParseFailure(.init(code: .year, row: 2), defaultYear: 2032)
            XCTAssertNotNil(library.state.changeParseAttempt?.failure)
            try select("two.xlsx")
            XCTAssertNil(try MaterialLibrary(root: root).state.changeParseAttempt)
            let second = try XCTUnwrap(library.state.record(for: .changes))
            XCTAssertNotEqual(first.source.selectionID, second.source.selectionID)
            assertCode(.year) { try library.reanalyzeChanges(defaultYear: 2032) }
            XCTAssertEqual(library.state.changeAnalysis?.records.first?.class_name, "2_ZZ")
            XCTAssertFalse(analysis.matches(record: second, defaultYear: 2032))
            XCTAssertTrue(ChangeParseAttempt.needsAnalysis(digest: second.digest, defaultYear: 2032,
                analysis: analysis, attempt: nil, personalSourceIdentity: second.personalChangeIdentity(for: 2032)))
        }
    }
}

extension ParsingTests {
    func testLegacyAmbiguousWeekdayExclusionsCanBeConfirmedAndSavedAfterReopen() throws {
        try temporary { root in
            let library = try MaterialLibrary(root: root)
            let headers = ["学 年", "学科・クラス", "月日", "曜日", "教室"]
            let saturday = ["", "", "", "土"]
            var rows = [headers, ["2", "ZZ", "4/1", "", "架空教室A"]] + Array(repeating: saturday, count: 46)
            func load(_ digest: String, reuse: Bool) throws {
                let staged = library.newStagingURL()
                try write(workbook(rows), to: staged)
                try library.commit(staged: staged, kind: .changes, source: MaterialSource(), originalName: "架空曜日.xlsx",
                    byteCount: try XCTUnwrap(staged.resourceValues(forKeys: [.fileSizeKey]).fileSize),
                    digest: digest, modifiedAt: nil, reuseUnchanged: reuse)
            }
            try load("one", reuse: false)
            let id = try XCTUnwrap(library.state.record(for: .changes)?.source.selectionID)
            let old = try library.changeEditor(year: 2032)
            let all = Dictionary(uniqueKeysWithValues: (3...48).map { ($0, ChangeRowEdit(excluded: true)) })
            try library.saveChangeEditor(old, year: 2032, expectedIdentity: id, expectedDigest: "one",
                edits: all, manual: true, check: {})
            let oldResult = try XCTUnwrap(library.state.changeAnalysis)
            rows[2] = ["3", "ZZ", "4/2", "", "架空教室B"]
            try load("two", reuse: true)
            let automaticallyRestored = try library.changeEditor(year: 2032)
            XCTAssertEqual(Set(automaticallyRestored.edits.keys), Set(4...48))
            XCTAssertTrue(automaticallyRestored.conflicts.isEmpty)

            // An earlier app already moved the active exclusions into its merged history.
            var legacy = library.state
            let index = try XCTUnwrap(legacy.records.firstIndex { $0.kind == .changes })
            var personal = try XCTUnwrap(legacy.records[index].source.personalChanges)
            personal.history = try XCTUnwrap(personal.rows).entries
            personal.rows = nil
            personal.reviewedDigest = "two"
            personal.ambiguousRows = Array(4...48)
            personal.ambiguousOriginals = (4...48).map(automaticallyRestored.table.original(at:))
            personal.ambiguousLayout = automaticallyRestored.layout
            legacy.records[index].source.personalChanges = personal
            try library.persist(legacy)

            let reopened = try MaterialLibrary(root: root)
            var view = try reopened.changeEditor(year: 2032)
            XCTAssertTrue(view.edits.isEmpty)
            XCTAssertEqual(view.conflicts, Set(4...48))
            let remaining = try view.table.review(edits: view.edits, defaultYear: 2032)
            XCTAssertEqual(Set(remaining.keys).union(view.conflicts).count, 45)
            let groups = ChangeIssueGroup.groups(remaining, table: view.table, conflicts: view.conflicts, previous: view.previous)
            let group = try XCTUnwrap(groups.first)
            XCTAssertEqual(groups.count, 1)
            XCTAssertEqual(group.rows, Array(4...48))
            XCTAssertEqual(group.carryover?.offersPriorExclusion, true)
            group.confirmExclusions(selecting: [4, 49], table: view.table, defaultYear: 2032,
                edits: &view.edits, conflicts: &view.conflicts)
            XCTAssertEqual(Set(view.edits.keys), [4])
            XCTAssertEqual(view.conflicts, Set(5...48))
            assertCode(.staleConfirmation) {
                try reopened.saveChangeEditor(view, year: 2032, expectedIdentity: id, expectedDigest: "two",
                    edits: view.edits, manual: true, check: {})
            }
            XCTAssertEqual(try reopened.changeEditor(year: 2032).conflicts, Set(4...48))

            group.confirmExclusions(selecting: Set(group.rows), table: view.table, defaultYear: 2032,
                edits: &view.edits, conflicts: &view.conflicts)
            XCTAssertTrue(view.conflicts.isEmpty)
            XCTAssertThrowsError(try reopened.saveChangeEditor(view, year: 2032, expectedIdentity: id, expectedDigest: "two",
                edits: view.edits, manual: true, check: { throw CancellationError() }))
            let encoder = JSONEncoder()
            encoder.outputFormatting = .sortedKeys
            XCTAssertEqual(try encoder.encode(MaterialLibrary(root: root).state.changeAnalysis), try encoder.encode(oldResult))
            XCTAssertEqual(try reopened.changeEditor(year: 2032).conflicts, Set(4...48))

            try reopened.saveChangeEditor(view, year: 2032, expectedIdentity: id, expectedDigest: "two",
                edits: view.edits, manual: true, check: {})
            let accepted = try MaterialLibrary(root: root)
            let stored = try accepted.changeEditor(year: 2032)
            XCTAssertTrue(stored.conflicts.isEmpty)
            XCTAssertEqual(Set(stored.edits.keys), Set(4...48))
            XCTAssertEqual(accepted.state.changeAnalysis?.records.map(\.room), ["架空教室A", "架空教室B"])
            XCTAssertEqual(stored.previous.count, 46)
        }
    }

    func testUnresolvedDuplicateDecisionsBelongToChosenSheet() throws {
        try temporary { root in
            let library = try MaterialLibrary(root: root)
            let item = ["2", "ZZ", "4/1", "2"]
            var files = workbook([headers, item, item])
            files["xl/worksheets/other.xml"] = workbook([headers, item])["xl/worksheets/sheet1.xml"]
            mutate(&files, "xl/workbook.xml", "</sheets>",
                #"<sheet name="架空別表" q:id="s2"/></sheets>"#)
            mutate(&files, "xl/_rels/workbook.xml.rels", "</Relationships>",
                "<Relationship Id=\"s2\" Type=\"" + rel + "/worksheet\" Target=\"worksheets/other.xml\"/></Relationships>")
            func load(_ digest: String, reuse: Bool) throws {
                let staged = library.newStagingURL()
                try write(files, to: staged)
                try library.commit(staged: staged, kind: .changes, source: MaterialSource(), originalName: "架空.xlsx",
                    byteCount: try XCTUnwrap(staged.resourceValues(forKeys: [.fileSizeKey]).fileSize),
                    digest: digest, modifiedAt: nil, reuseUnchanged: reuse)
            }
            try load("one", reuse: false)
            let id = try XCTUnwrap(library.state.record(for: .changes)?.source.selectionID)
            let first = try library.changeEditor(year: 2032)
            try library.saveChangeEditor(first, year: 2032, expectedIdentity: id, expectedDigest: "one",
                edits: [2: .init(excluded: true)], manual: true, check: {})
            mutate(&files, "xl/worksheets/sheet1.xml", "</sheetData>", #"<row r="4"/></sheetData>"#)
            try load("two", reuse: true)
            let conflicted = try library.changeEditor(year: 2032)
            XCTAssertEqual(conflicted.conflicts, [2, 3])
            try library.reconcileChangeEdits(conflicted, year: 2032)
            XCTAssertEqual(try library.changeEditor(year: 2032).conflicts, [2, 3])
            var other = try library.changeEditor(year: 2032, sheet: "架空別表")
            XCTAssertTrue(other.conflicts.isEmpty)
            XCTAssertTrue(other.requiresLayoutConfirmation)
            other.requiresLayoutConfirmation = false
            try library.saveChangeEditor(other, year: 2032, expectedIdentity: id, expectedDigest: "two",
                edits: [:], manual: true, check: {})
            XCTAssertEqual(library.state.changeAnalysis?.records.count, 1)
        }
    }
}
