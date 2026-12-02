import XCTest
import Foundation
import ZIPFoundation
@testable import TakupokeParsing

extension ParsingTests {
    func testCancellationWhileMigratingLegacyChangeEditsLeavesOriginalAndDecisionsIntact() throws {
        try temporary { root in
            var failWrite = false
            let library = try MaterialLibrary(root:root) { data, url in
                if failWrite { throw CocoaError(.fileWriteOutOfSpace) }
                try data.write(to:url,options:.atomic)
            }
            let staged = library.newStagingURL()
            try write(workbook(skipRowsFixture), to:staged)
            let size = try XCTUnwrap(staged.resourceValues(forKeys:[.fileSizeKey]).fileSize)
            try library.commit(staged:staged,kind:.changes,source:MaterialSource(),originalName:"完全架空変更.xlsx",
                byteCount:size,digest:"previous",modifiedAt:nil)
            try library.recordParseFailure(ChangeParseError(code:.weekdayMismatch,row:3),defaultYear:2032)
            try library.applyRowSkips(library.previewChanges(),rows:[4],defaultYear:2032,correctWeekdays:true)
            let original = try XCTUnwrap(library.state.record(for:.changes))
            let originalFile = try XCTUnwrap(library.localURL(for:.changes))
            let originalBytes = try Data(contentsOf:originalFile)
            XCTAssertNotNil(original.source.weekdayConsent)
            XCTAssertNotNil(original.source.rowSkipConsent)
            XCTAssertNil(original.source.personalChanges)
            var reviewChecks = 0
            let review = try library.changeEditor(year:2032,check:{ reviewChecks += 1 })
            XCTAssertFalse(review.edits.isEmpty)
            var checks = 0
            assertCode(.cancelled) {
                try library.captureLegacyChangeEdits {
                    checks += 1
                    if checks == reviewChecks + 2 { throw ChangeParseError(code:.cancelled) }
                }
            }
            XCTAssertEqual(library.state.record(for:.changes)?.storedName,original.storedName)
            XCTAssertEqual(library.state.record(for:.changes)?.source.rowSkipConsent,original.source.rowSkipConsent)
            XCTAssertNil(library.state.record(for:.changes)?.source.personalChanges)
            let settings = try XCTUnwrap(library.legacyChangeSettings())
            XCTAssertNil(library.state.record(for:.changes)?.source.personalChanges)
            func replace() throws {
                let replacement = library.newStagingURL()
                var rows = skipRowsFixture
                rows.append([])
                try write(workbook(rows),to:replacement)
                let updatedSize = try XCTUnwrap(replacement.resourceValues(forKeys:[.fileSizeKey]).fileSize)
                try library.commit(staged:replacement,kind:.changes,source:MaterialSource(),originalName:"架空の新版.xlsx",
                    byteCount:updatedSize,digest:"replacement",modifiedAt:nil,reuseUnchanged:true,legacyChangeSettings:settings)
            }
            failWrite = true
            XCTAssertThrowsError(try replace())
            XCTAssertEqual(library.state.record(for:.changes)?.storedName,original.storedName)
            XCTAssertEqual(try Data(contentsOf:originalFile),originalBytes)
            XCTAssertEqual(library.state.record(for:.changes)?.source.rowSkipConsent,original.source.rowSkipConsent)
            XCTAssertNil(library.state.record(for:.changes)?.source.personalChanges)
            failWrite = false
            try replace()
            XCTAssertEqual(library.state.record(for:.changes)?.digest,"replacement")
            let migrated = try XCTUnwrap(library.state.record(for:.changes)?.source.personalChanges)
            XCTAssertEqual(migrated.rows?.entries.first { $0.row == 4 }?.edit.excluded,true)
            XCTAssertTrue(migrated.rows?.entries.contains { $0.edit.deriveWeekday } == true)
        }
    }

    func testSuccessfulExclusionsCanBeReviewedAndExplicitlyRemovedWithWeekdayCorrection() throws {
        try temporary { root in
            let library = try MaterialLibrary(root: root.appendingPathComponent("library"))
            var rows = skipRowsFixture; rows.remove(at: 3)
            let staged = library.newStagingURL()
            try write(workbook(rows), to: staged)
            try library.commit(staged: staged, kind: .changes, source: MaterialSource(), originalName: "完全架空変更.xlsx",
                byteCount: try staged.resourceValues(forKeys: [.fileSizeKey]).fileSize!, digest: "fictional", modifiedAt: nil)
            try library.recordParseFailure(ChangeParseError(code: .weekdayMismatch, row: 3), defaultYear: 2032)
            try library.applyRowSkips(library.previewChanges(), rows: [3], defaultYear: 2032)
            let review = try library.previewChanges(defaultYear: 2032)
            XCTAssertEqual(review.excludedRows, [3])
            XCTAssertNil(library.state.changeParseAttempt?.failure)
            try library.applyRowSkips(review, rows: [], defaultYear: 2032, correctWeekdays: true)
            XCTAssertEqual(library.state.changeAnalysis?.records.count, 3)
            XCTAssertNil(library.state.changeAnalysis?.rowSkipConsent)
            XCTAssertNil(library.state.record(for: .changes)?.source.rowSkipConsent)
            XCTAssertNotNil(library.state.changeAnalysis?.weekdayConsent)
            XCTAssertTrue(library.state.changeAnalysis!.matches(record: library.state.record(for: .changes)!, defaultYear: 2032))
            try library.applyRowSkips(review, rows: [3], defaultYear: 2032)
            let correctedReview = try library.previewChanges(defaultYear: 2032)
            XCTAssertTrue(correctedReview.usesDateDerivedWeekdays)
            XCTAssertEqual(correctedReview.excludedRows, [3])
            try library.applyRowSkips(correctedReview, rows: [], defaultYear: 2032)
            XCTAssertEqual(library.state.changeAnalysis?.records.count, 3)
            XCTAssertNil(library.state.changeAnalysis?.rowSkipConsent)
            XCTAssertNotNil(library.state.changeAnalysis?.weekdayConsent)
        }
    }
    func testSkipAndExplicitWeekdayCorrectionReparseAllRemainingRowsAndRetainDecisions() throws {
        try temporary { root in
            let library = try MaterialLibrary(root: root.appendingPathComponent("library"))
            let staged = library.newStagingURL()
            try write(workbook(skipRowsFixture), to: staged)
            try library.commit(staged: staged, kind: .changes, source: MaterialSource(), originalName: "完全架空変更.xlsx",
                byteCount: try staged.resourceValues(forKeys: [.fileSizeKey]).fileSize!, digest: "fictional", modifiedAt: nil)
            try library.recordParseFailure(ChangeParseError(code: .weekdayMismatch, row: 3), defaultYear: 2032)
            let preview = try library.previewChanges()
            assertCode(.weekdayMismatch) { try library.applyRowSkips(preview, rows: [4], defaultYear: 2032) }
            try library.applyRowSkips(preview, rows: [4], defaultYear: 2032, correctWeekdays: true)
            XCTAssertEqual(library.state.changeAnalysis?.records.count, 3)
            XCTAssertEqual(library.state.changeAnalysis?.rowSkipConsent?.rows, [4])
            XCTAssertNotNil(library.state.changeAnalysis?.weekdayConsent)
            let record = try XCTUnwrap(library.state.record(for: .changes))
            XCTAssertTrue(library.state.changeAnalysis!.matches(record: record, defaultYear: 2032))
            XCTAssertFalse(library.state.changeAnalysis!.matches(record: record, defaultYear: 2033))
            try library.recordParseFailure(ChangeParseError(code: .cancelled), defaultYear: 2032)
            let reopenedPreview = try library.previewChanges()
            XCTAssertEqual(reopenedPreview.excludedRows, [4])
            XCTAssertEqual(library.state.changeAnalysis?.records.count, 3)
            try library.applyRowSkips(reopenedPreview, rows: [3, 4], defaultYear: 2032)
            XCTAssertEqual(library.state.changeAnalysis?.records.count, 2)
            XCTAssertEqual(library.state.changeAnalysis?.rowSkipConsent?.rows, [3, 4])
        }
    }

    func testLegacyChangeIdentitySurvivesRenamedLocalCopyWithoutWeakeningStaleChecks() throws {
        try temporary { root in
            let library = try MaterialLibrary(root: root.appendingPathComponent("library"))
            func acquire(_ name: String, reuse: Bool) throws {
                let staged = library.newStagingURL()
                try write(workbook(skipRowsFixture), to: staged)
                try library.commit(staged: staged, kind: .changes, source: MaterialSource(), originalName: name,
                    byteCount: try staged.resourceValues(forKeys: [.fileSizeKey]).fileSize!, digest: "fictional", modifiedAt: nil, reuseUnchanged: reuse)
            }
            try acquire("架空旧名.xlsx", reuse: false)
            var legacy = library.state; legacy.records[0].source.selectionID = nil
            try library.persist(legacy)
            try library.recordParseFailure(ChangeParseError(code: .weekdayMismatch, row: 3), defaultYear: 2032)
            let old = try library.previewChanges()
            try library.stabilizeLegacyChangeSelection()
            try acquire("架空新名.xlsx", reuse: true)
            XCTAssertNotEqual(old.sourceIdentity, library.state.records[0].storedName)
            try library.applyRowSkips(old, rows: [3, 4], defaultYear: 2032)
            XCTAssertEqual(library.state.changeAnalysis?.records.count, 2)
            try acquire("別の明示選択.xlsx", reuse: false)
            assertCode(.staleConfirmation) { try library.applyRowSkips(old, rows: [3, 4], defaultYear: 2032) }
        }
    }
    func testConsecutiveIdenticalWeekdayPlaceholdersGroupWithoutHidingPopulatedOrSeparatedRows() throws {
        func row(_ id: Int, _ day: String, populated: Bool = false) -> ChangeReviewRow {
            ChangeReviewRow(id:id,warning:ChangeParseError(code:populated ? .weekdayMismatch : .weekdayOnly,row:id,printedWeekday:day),
                            fields:[ChangeReviewField(title:"曜日",value:day)] + (populated ? [ChangeReviewField(title:"備考",value:"架空備考")] : []))
        }
        let block = (200...300).map { row($0,"土") }
        let rows = [row(198,"土",populated:true)] + block +
            [row(301,"日"),row(302,"土",populated:true),row(303,"土"),row(305,"土")]
        let groups = ChangeReviewGroup.group(rows)
        XCTAssertEqual(groups.map { $0.rows.count },[1,101,1,1,1,1])
        XCTAssertEqual(groups[1].rowIDs,Set(200...300))
        XCTAssertEqual(groups[1].rangeLabel,"200〜300行目")
        XCTAssertEqual(groups[1].accessibilityID,"change-skip-group-200-300")
        XCTAssertEqual(groups[0].accessibilityID,"change-skip-row-198")
        XCTAssertEqual(groups.flatMap(\.rows),rows)
        XCTAssertEqual(ChangeReviewGroup.rangeLabel([300,200,201,203,203]),"200〜201行目、203行目、300行目")
        XCTAssertEqual(ChangeReviewGroup.rangeLabel([]),"")
        var malformed = row(304,"土")
        malformed.fields.append(ChangeReviewField(title:"備考",value:"架空備考"))
        XCTAssertEqual(ChangeReviewGroup.group([row(303,"土"),malformed,row(305,"土")]).count,3)
    }

    func testGroupedWeekdayPlaceholdersStillRequireExplicitFullRowConsent() throws {
        try temporary { root in
            var rows = [skipRowsFixture[0],skipRowsFixture[1]]
            rows += Array(repeating:[],count:197)
            rows += Array(repeating:["","","","土"],count:101)
            let url = root.appendingPathComponent("fictional-long-weekday-block.xlsx")
            try write(workbook(rows),to:url)
            let table = try XLSXReader.readForPreview(url,defaultYear:2032)
            let groups = ChangeReviewGroup.group(table.reviewRows)
            XCTAssertEqual(groups.count,1)
            XCTAssertEqual(groups[0].rowIDs,Set(200...300))
            assertCode(.weekdayOnly) { _ = try XLSXReader.read(url,defaultYear:2032) }
            assertCode(.weekdayOnly) { _ = try XLSXReader.read(url,defaultYear:2032,skippingRows:Set(200...299)) }
            let records = try ChangeNormalizer.parse(XLSXReader.read(url,defaultYear:2032,skippingRows:groups[0].rowIDs),defaultYear:2032)
            XCTAssertEqual(records.count,1)
            XCTAssertEqual(records[0].change_date,"2032-07-10")
            XCTAssertEqual(records[0].class_name,"1_ZZ")
        }
    }

    var skipRowsFixture: [[String]] {
        [
            ["学 年", "学科・クラス", "月日", "曜日", "時限", "変更内容", "科目(担当教員)"],
            ["1", "ZZ", "2032/7/10", "土", "1", "休講", "架空科目A(架空教員A)"],
            ["1", "ZZ", "2032/7/11", "月", "2", "補講", "架空科目B(架空教員B)"],
            ["", "", "", "火"],
            ["1", "ZZ", "2032/7/12", "月", "3", "補講", "架空科目C(架空教員C)"],
        ]
    }

    func testRowSkipsAreExplicitKeepRowNumbersAndExcludeWholeExpandedRow() throws {
        try temporary { root in
            for shared in [false, true] {
                let url = root.appendingPathComponent("skip-\(shared).xlsx")
                var rows = skipRowsFixture
                rows[2][0] = "1～2"
                rows[2][1] = "ZZ,YY"
                try write(workbook(rows, shared: shared), to: url)
                assertCode(.weekdayMismatch) { _ = try XLSXReader.read(url, defaultYear: 2032) }
                let preview = try XLSXReader.readForPreview(url, defaultYear: 2032)
                XCTAssertEqual(preview.reviewRows.map(\.id), [3, 4])
                XCTAssertEqual(preview.warnings.map(\.code), [.weekdayMismatch, .weekdayOnly])
                XCTAssertEqual(preview.reviewRows[0].fields.first?.value, "1～2")
                assertCode(.weekdayOnly) {
                    _ = try XLSXReader.read(url, defaultYear: 2032, skippingRows: [3])
                }
                assertCode(.weekdayMismatch) {
                    _ = try XLSXReader.read(url, defaultYear: 2032, skippingRows: [4])
                }
                for excluded: Set<Int> in [[1, 3, 4], [2, 3, 4], [3, 4, 99]] {
                    assertCode(.unsupported) {
                        _ = try XLSXReader.read(url, defaultYear: 2032, skippingRows: excluded)
                    }
                }
                let filtered = try XLSXReader.read(url, defaultYear: 2032, skippingRows: [3, 4])
                XCTAssertEqual(filtered.count, 5)
                XCTAssertEqual(filtered[2], [])
                XCTAssertEqual(filtered[3], [])
                let changes = try ChangeNormalizer.parse(filtered, defaultYear: 2032)
                XCTAssertEqual(changes.map(\.change_date), ["2032-07-10", "2032-07-12"])
                XCTAssertEqual(changes.map(\.period), ["1", "3"])
                XCTAssertEqual(changes.map(\.after_subject), ["", "架空科目C(架空教員C)"])
            }
        }
    }

    func testExcludedClassCannotBecomeEvidenceForRemainingAllRow() throws {
        try temporary { root in
            let url = root.appendingPathComponent("all-classes.xlsx")
            var rows = skipRowsFixture
            rows[1][1] = "YY"
            rows[4][1] = "全"
            try write(workbook(rows), to: url)
            let withExplicit = try ChangeNormalizer.resolve(
                XLSXReader.read(url, defaultYear: 2032, skippingRows: [3, 4]), defaultYear: 2032)
            XCTAssertEqual(withExplicit.records.map(\.class_name), ["1_YY"])
            XCTAssertEqual(withExplicit.unresolved.map(\.sourceRow), [5])
            let missing = root.appendingPathComponent("all-without-evidence.xlsx")
            rows[1] = []
            try write(workbook(rows), to: missing)
            let withoutExplicit = try ChangeNormalizer.resolve(
                XLSXReader.read(missing, defaultYear: 2032, skippingRows: [3, 4]), defaultYear: 2032)
            XCTAssertTrue(withoutExplicit.records.isEmpty)
            XCTAssertEqual(withoutExplicit.unresolved, withExplicit.unresolved)
        }
    }

    func testWeekdayOnlyFormulaWithOrWithoutCacheCanBeInspectedButNeverAutoSkipped() throws {
        try temporary { root in
            for cached in [nil, "火", ""] as [String?] {
                var files = workbook(skipRowsFixture)
                let formula =
                    "<c r=\"D4\" t=\"str\"><f>TEXT(A4,&quot;aaa&quot;)</f>"
                    + (cached.map { "<v>\($0)</v>" } ?? "") + "</c>"
                mutate(
                    &files, "xl/worksheets/sheet1.xml",
                    "<c r=\"D4\" t=\"inlineStr\"><is><t xml:space=\"preserve\">火</t></is></c>", formula)
                let url = root.appendingPathComponent("formula-\(UUID().uuidString).xlsx")
                try write(files, to: url)
                let table = try XLSXReader.readForPreview(url, defaultYear: 2032)
                XCTAssertEqual(table.warnings.last?.code, .weekdayOnly)
                assertCode(.weekdayOnly) {
                    _ = try XLSXReader.read(url, defaultYear: 2032, dateDerivedWeekdays: true)
                }
                XCTAssertEqual(
                    try ChangeNormalizer.parse(
                        XLSXReader.read(url, defaultYear: 2032, skippingRows: [3, 4]), defaultYear: 2032
                    ).count, 2)
            }
        }
    }

    func testRowSkipsCannotHideDateClassFormulaOrStructuralErrors() throws {
        try temporary { root in
            var variants: [([String: Data], ChangeParseError.Code)] = []
            for (column, value, code) in [
                (2, "2032/2/30", ChangeParseError.Code.date), (0, "", .year), (1, "", .classes),
            ] {
                var rows = skipRowsFixture
                rows[2][column] = value
                variants.append((workbook(rows), code))
            }
            var rows = skipRowsFixture
            rows[3].append(contentsOf: ["", "", "", "見出し外の架空値"])
            variants.append((workbook(rows), .headers))
            var files = workbook(skipRowsFixture)
            mutate(
                &files, "xl/worksheets/sheet1.xml", "</worksheet>",
                "<mergeCells><mergeCell ref=\"A3:B3\"/></mergeCells></worksheet>")
            variants.append((files, .mergedCells))
            files = workbook(skipRowsFixture)
            mutate(
                &files, "xl/worksheets/sheet1.xml", "<c r=\"E3\" t=\"inlineStr\"><is>",
                "<c r=\"E3\" t=\"inlineStr\"><f>1+1</f><is>")
            variants.append((files, .formula))
            // A normal populated row with a missing weekday cache stays outside this feature.
            files = weekdayWorkbook(cached: nil)
            variants.append((files, .unsupported))
            for (index, variant) in variants.enumerated() {
                let url = root.appendingPathComponent("blocked-\(index).xlsx")
                try write(variant.0, to: url)
                assertCode(variant.1) {
                    _ = try XLSXReader.read(
                        url, defaultYear: 2032, skippingRows: variant.1 == .unsupported ? [5] : [3, 4])
                }
            }
        }
    }

    func testRowSkipConsentPersistsOnlyForSameSelectedContentAndNeverResurrects() throws {
        try temporary { root in
            let library = try MaterialLibrary(root: root.appendingPathComponent("library"))
            func acquire(_ digest: String, reuse: Bool = true) throws {
                let staged = library.newStagingURL()
                try write(workbook(skipRowsFixture), to: staged)
                try library.commit(
                    staged: staged, kind: .changes, source: MaterialSource(), originalName: "完全架空変更.xlsx",
                    byteCount: try staged.resourceValues(forKeys: [.fileSizeKey]).fileSize!, digest: digest,
                    modifiedAt: nil, reuseUnchanged: reuse)
            }
            try acquire("first")
            try library.recordParseFailure(
                ChangeParseError(code: .weekdayMismatch, row: 3), defaultYear: 2032)
            let preview = try library.previewChanges()
            try library.applyRowSkips(preview, rows: [3, 4], defaultYear: 2032)
            let consent = try XCTUnwrap(library.state.record(for: .changes)?.source.rowSkipConsent)
            XCTAssertEqual(library.state.changeAnalysis?.rowSkipConsent, consent)
            XCTAssertEqual(library.state.changeAnalysis?.records.count, 2)
            XCTAssertFalse(
                ChangeParseAttempt.needsAnalysis(
                    digest: "first", defaultYear: 2032, analysis: library.state.changeAnalysis,
                    attempt: library.state.changeParseAttempt, rowSkipConsent: consent))
            XCTAssertTrue(
                ChangeParseAttempt.needsAnalysis(
                    digest: "first", defaultYear: 2033, analysis: library.state.changeAnalysis,
                    attempt: library.state.changeParseAttempt, rowSkipConsent: consent))
            XCTAssertFalse(
                consent.matches(sourceIdentity: consent.sourceIdentity, digest: "first", defaultYear: 2033))
            var old = consent
            old.parserVersion -= 1
            XCTAssertFalse(
                old.matches(sourceIdentity: consent.sourceIdentity, digest: "first", defaultYear: 2032))
            try acquire("first")
            let reopened = try MaterialLibrary(root: root.appendingPathComponent("library"))
            XCTAssertEqual(reopened.state.record(for: .changes)?.source.rowSkipConsent, consent)
            try acquire("second")
            XCTAssertNil(library.state.record(for: .changes)?.source.rowSkipConsent)
            assertCode(.staleConfirmation) { try library.applyRowSkips(preview, rows: [3, 4], defaultYear: 2032) }
            try acquire("first")
            XCTAssertNil(library.state.record(for: .changes)?.source.rowSkipConsent)
            XCTAssertEqual(library.state.changeAnalysis?.rowSkipConsent, consent)  // Last successful result is kept.
            try acquire("first", reuse: false)
            assertCode(.staleConfirmation) { try library.applyRowSkips(preview, rows: [3, 4], defaultYear: 2032) }
        }
    }

    func testRowSkipsRejectStalePreviewCancellationAndAllExcludedWithoutSaving() throws {
        try temporary { root in
            let library = try MaterialLibrary(root: root.appendingPathComponent("library"))
            let staged = library.newStagingURL()
            try write(workbook(skipRowsFixture), to: staged)
            try library.commit(
                staged: staged, kind: .changes, source: MaterialSource(), originalName: "完全架空変更.xlsx",
                byteCount: try staged.resourceValues(forKeys: [.fileSizeKey]).fileSize!, digest: "first",
                modifiedAt: nil)
            try library.recordParseFailure(
                ChangeParseError(code: .weekdayMismatch, row: 3), defaultYear: 2032)
            let preview = try library.previewChanges()
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let before = try encoder.encode(library.state)
            var changed = preview
            changed.reviewRows[0].fields[0].value = "架空の別値"
            assertCode(.staleConfirmation) { try library.applyRowSkips(changed, rows: [3, 4], defaultYear: 2032) }
            changed = preview
            changed.parserVersion -= 1
            assertCode(.staleConfirmation) { try library.applyRowSkips(changed, rows: [3, 4], defaultYear: 2032) }
            assertCode(.staleConfirmation) { try library.applyRowSkips(preview, rows: [3, 4], defaultYear: 2033) }
            assertCode(.cancelled) {
                try library.applyRowSkips(
                    preview, rows: [3, 4], defaultYear: 2032,
                    check: { throw ChangeParseError(code: .cancelled) })
            }
            XCTAssertEqual(try encoder.encode(library.state), before)
            let only = root.appendingPathComponent("only.xlsx")
            try write(workbook([skipRowsFixture[0], ["", "", "", "火"]]), to: only)
            assertCode(.weekdayOnly) { _ = try XLSXReader.read(only, defaultYear: 2032) }
            assertCode(.empty) {
                _ = try ChangeNormalizer.parse(
                    XLSXReader.read(only, defaultYear: 2032, skippingRows: [2]), defaultYear: 2032)
            }
        }
    }

    func testOldRowSkipDecisionSurvivesSQLiteUpgradeAndCurrentRevalidation() throws {
        try temporary { root in
            let databaseURL = root.appendingPathComponent("library.sqlite")
            let db = try LocalMaterialDatabase(url: databaseURL, create: true)
            try db.initializeCurrentLibrary()
            let library = try MaterialLibrary(root: root, persistence: db)
            let staged = library.newStagingURL()
            try write(workbook(skipRowsFixture), to: staged)
            let size = try XCTUnwrap(staged.resourceValues(forKeys: [.fileSizeKey]).fileSize)
            try library.commit(staged: staged, kind: .changes, source: MaterialSource(),
                originalName: "完全架空変更.xlsx", byteCount: size, digest: "first", modifiedAt: nil)
            try library.recordParseFailure(ChangeParseError(code: .weekdayMismatch, row: 3), defaultYear: 2032)
            try library.applyRowSkips(library.previewChanges(), rows: [3, 4], defaultYear: 2032)
            let records = try XCTUnwrap(library.state.changeAnalysis?.records)
            var old = library.state
            old.records[0].source.rowSkipConsent?.parserVersion -= 1
            old.changeAnalysis?.version -= 1
            old.changeAnalysis?.rowSkipConsent = old.records[0].source.rowSkipConsent
            old.changeParseAttempt?.parserVersion = ChangeAnalysis.parserVersion - 1
            try library.persist(old)
            try db.close()

            let reopenedDB = try LocalMaterialDatabase(url: databaseURL)
            defer { try? reopenedDB.close() }
            let reopened = try MaterialLibrary(root: root, persistence: reopenedDB)
            XCTAssertEqual(reopened.state.records[0].source.rowSkipConsent?.parserVersion,
                           ChangeAnalysis.parserVersion - 1)
            try reopened.reanalyzeChanges(defaultYear: 2032)
            let consent = try XCTUnwrap(reopened.state.records[0].source.rowSkipConsent)
            XCTAssertEqual(consent.rows, [3, 4])
            XCTAssertEqual(consent.parserVersion, ChangeAnalysis.parserVersion)
            XCTAssertEqual(reopened.state.changeAnalysis?.records, records)
            XCTAssertEqual(reopened.state.changeAnalysis?.rowSkipConsent, consent)
            XCTAssertEqual(try reopenedDB.load().records[0].source.rowSkipConsent, consent)

            let refresh = reopened.newStagingURL()
            try write(workbook(skipRowsFixture), to: refresh)
            defer { reopened.discardStaging(refresh) }
            try reopened.commit(staged: refresh, kind: .changes, source: MaterialSource(),
                originalName: "完全架空変更.xlsx", byteCount: size, digest: "first",
                modifiedAt: nil, reuseUnchanged: true)
            try reopened.reanalyzeChanges(defaultYear: 2032)
            XCTAssertEqual(try reopenedDB.load().records[0].source.rowSkipConsent, consent)
        }
    }

    func testRowSkipRevalidationFailureCancellationAndSaveFailureKeepDecision() throws {
        try temporary { root in
            var failSave = false
            let library = try MaterialLibrary(root: root) { data, url in
                if failSave { throw ChangeParseError(code: .storage) }
                try data.write(to: url, options: .atomic)
            }
            let staged = library.newStagingURL()
            try write(workbook(skipRowsFixture), to: staged)
            try library.commit(staged: staged, kind: .changes, source: MaterialSource(),
                originalName: "完全架空変更.xlsx",
                byteCount: try staged.resourceValues(forKeys: [.fileSizeKey]).fileSize!,
                digest: "first", modifiedAt: nil)
            try library.recordParseFailure(ChangeParseError(code: .weekdayMismatch, row: 3), defaultYear: 2032)
            try library.applyRowSkips(library.previewChanges(), rows: [3, 4], defaultYear: 2032)
            var old = library.state
            old.records[0].source.rowSkipConsent?.parserVersion -= 1
            old.changeAnalysis?.version -= 1
            old.changeAnalysis?.rowSkipConsent = old.records[0].source.rowSkipConsent
            try library.persist(old)
            let before = try LocalMaterialDatabase.encode(library.state)
            assertCode(.weekdayMismatch) { try library.reanalyzeChanges(defaultYear: 2033) }
            assertCode(.cancelled) {
                try library.reanalyzeChanges(defaultYear: 2032, check: { throw ChangeParseError(code: .cancelled) })
            }
            failSave = true
            assertCode(.storage) { try library.reanalyzeChanges(defaultYear: 2032) }
            failSave = false
            XCTAssertEqual(try LocalMaterialDatabase.encode(library.state), before)
            XCTAssertEqual(try LocalMaterialDatabase.encode(MaterialLibrary(root: root).state), before)
        }
    }

    #if os(macOS)
    func testRenewedBookmarkMatchesOnlyTheSelectedOriginal() throws {
        try temporary { root in
            let original = root.appendingPathComponent("one/完全架空変更.xlsx")
            let other = root.appendingPathComponent("two/完全架空変更.xlsx")
            for url in [original, other] {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try write(workbook(skipRowsFixture), to: url)
            }
            let grant = SourceGrant(bookmark: try original.bookmarkData(options: .minimalBookmark,
                includingResourceValuesForKeys: nil, relativeTo: nil), name: original.lastPathComponent, isFolder: false)
            XCTAssertTrue(grant.references(original))
            XCTAssertFalse(grant.references(other))
            var invalid = grant
            invalid.bookmark = Data([0, 1, 2])
            XCTAssertFalse(invalid.references(original))
            var folder = grant
            folder.isFolder = true
            XCTAssertFalse(folder.references(original))
        }
    }
    #endif
}
