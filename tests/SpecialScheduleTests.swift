import Foundation
import XCTest
import ZIPFoundation
import GRDB
@testable import TakupokeParsing

// Added acquisition/role safety checks use the certified Recovery contract.
// Explicit testStrict239 cases and StrictPDFCompatibilityTests exercise app Strict.

final class SpecialScheduleTests: XCTestCase {
    func testStrictExamReviewKeepsBlankScopeThroughSQLiteAndRejectsLegacyMissingProof() throws {
        let pages = (1...6).map { examPage($0) }
        let analysis = try SpecialScheduleParser.parse(pages, kind: .exam, digest: "fictional", name: "fictional.pdf")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let bytes = Data("%PDF-fictional".utf8)
        do {
            let store = try SpecialScheduleStore(root: root)
            let staged = store.newStagingURL()
            try bytes.write(to: staged)
            try store.save(staged: staged, analysis: analysis, originalName: "fictional.pdf",
                           byteCount: bytes.count, digest: "fictional")
        }
        let store = try SpecialScheduleStore(root: root)
        var restored = try XCTUnwrap(store.records[.exam]?.analysis)
        XCTAssertTrue(restored.validStrictComparisonCoverage)
        let previous = try XCTUnwrap(restored.strictComparisonSnapshot())
        XCTAssertEqual(previous.scope.slots.count, 17 * 5 * 6)
        let blank = RecoveryManualComparison.Slot(className: "1_1", day: "2026-04-01", period: 2)
        let occupied = RecoveryManualComparison.Slot(className: "1_1", day: "2026-04-01", period: 1)
        XCTAssertEqual(previous.entries[blank], [])
        var entries = previous.entries
        entries[blank] = try XCTUnwrap(previous.entries[occupied])
        let next = RecoveryManualComparison.Snapshot(scope: previous.scope, entries: entries)
        let comparison = RecoveryManualComparison.compare(next, previous: previous)
        XCTAssertTrue(comparison.available)
        XCTAssertEqual(comparison.changes.map(\.slot), [blank])

        restored.strictComparisonCoverage = nil
        let legacy = try XCTUnwrap(restored.strictComparisonSnapshot())
        XCTAssertNil(legacy.entries[blank])
        XCTAssertFalse(RecoveryManualComparison.compare(next, previous: legacy).available)
    }

    func testStrictExamMayParseWithoutProvingAnUnsampledStripIsEmpty() throws {
        var pages = (1...6).map { examPage($0) }
        let complete = try SpecialScheduleParser.parse(pages, kind: .exam, digest: "fictional", name: "fictional.pdf")
        pages[0].lines.append(PDFRule(x1: 105, y1: 110, x2: 105, y2: 310))
        pages[0].glyphs.append(PDFGlyph(text: "未", x: 101, y: 156, width: 3, height: 4))
        let partial = try SpecialScheduleParser.parse(pages, kind: .exam, digest: "fictional", name: "fictional.pdf")
        XCTAssertTrue(complete.validStrictComparisonCoverage)
        XCTAssertEqual(partial.lessons, complete.lessons)
        XCTAssertNil(partial.strictComparisonCoverage)
    }

    func testStrictExamRequiresEachDateLabelToDescribeOneWholeDay() throws {
        for (label, expected) in [("4月1日","2026-04-01"), ("４ 月 １ 日 （ 水 ）","2026-04-01"),
                                  ("4月1日水曜日","2026-04-01"), ("1月5日(火)","2027-01-05")] {
            let page = flexibleExamPage(["3-IT"],days:[1],dateLabels:[label])
            let result = try SpecialScheduleParser.parse([page],kind:.exam,digest:"fictional",name:"fictional.pdf")
            XCTAssertEqual(result.coveredDates,[expected],label)
            XCTAssertEqual(result.lessons.map(\.date),[expected],label)
        }
        for ambiguous in ["4月1日〜4月3日", "4月1日・4月3日", "4月1日(取消・4月3日へ変更)", "4月1日(任意)"] {
            let page = flexibleExamPage(["3-IT"],days:[1],dateLabels:[ambiguous])
            XCTAssertThrowsError(try SpecialScheduleParser.parse([page],kind:.exam,digest:"fictional",name:"fictional.pdf")) {
                XCTAssertEqual(($0 as? PDFParseError)?.stage,.calendarDates,ambiguous)
            }
            var mixed = flexibleExamPage(["3-IT"],days:[1,2],dateLabels:[ambiguous,"4月2日"])
            mixed.glyphs.removeAll { $0.x >= 90 && 170 < $0.y && $0.y < 215 }
            XCTAssertThrowsError(try SpecialScheduleParser.parse([mixed],kind:.exam,digest:"fictional",name:"fictional.pdf"))
        }
        for extra in ["（水）","取消"] {
            var page = flexibleExamPage(["3-IT"],days:[1])
            for (index, character) in extra.enumerated() {
                page.glyphs.append(PDFGlyph(text:String(character),x:55+Double(index)*3,y:182,width:3,height:4,
                    sourceLine:9000,sourceOrder:10000+index))
            }
            if extra == "（水）" {
                let valid = try SpecialScheduleParser.parse([page],kind:.exam,digest:"fictional",name:"fictional.pdf")
                XCTAssertEqual(valid.coveredDates,["2026-04-01"])
            } else {
                XCTAssertThrowsError(try SpecialScheduleParser.parse([page],kind:.exam,digest:"fictional",name:"fictional.pdf")) {
                    XCTAssertEqual(($0 as? PDFParseError)?.branch,.b438)
                }
            }
        }
        XCTAssertTrue(PDFParseAttempt.needsAnalysis(digest:"fictional",parserVersion:SpecialScheduleAnalysis.parserVersion,
            analysisDigest:"fictional",analysisVersion:36,attemptDigest:nil,failure:nil,attemptVersion:nil))
    }

    func testPrintedExamWeekdayMustAgreeInStrictCertifiedAndRecovery() async throws {
        let hash = String(repeating:"a",count:64)
        func separateWeekday(_ text: String) -> PDFPageLayout {
            var page = flexibleExamPage(["3-IT"],days:[1])
            for (index, character) in text.enumerated() {
                page.glyphs.append(PDFGlyph(text:String(character),x:55+Double(index)*3,y:182,width:3,height:4,
                    sourceLine:9000,sourceOrder:10000+index))
            }
            return page
        }
        let validLabels = [("4月1日", "2026-04-01"), ("4月1日(水)", "2026-04-01"),
                           ("4月1日水曜日", "2026-04-01"), ("1月5日（火曜）", "2027-01-05")]
        let valid = validLabels.map { (label,day) in
            (flexibleExamPage(["3-IT"],days:[1],dateLabels:[label]),[day],label)
        } + [(separateWeekday("（水）"),["2026-04-01"],"separate correct weekday"),
             (flexibleExamPage(["3-IT"],days:[1,2,3],dateLabels:["4月1日(水)","4月2日(木)","4月3日(金)"]),
              ["2026-04-01","2026-04-02","2026-04-03"],"three correct rows")]
        for (page,days,label) in valid {
            let strict = try SpecialScheduleParser.parse([page],kind:.exam,digest:hash,name:"fictional.pdf")
            let certified = try SpecialScheduleParser.parseCertified([page],kind:.exam,digest:hash,name:"fictional.pdf")
            let document = try RecoveryDocumentBuilder.build([page],kind:.exam,hash:hash)
            let run = try await RecoveryEngine.run(document,os:"test",osMajor:26,foreground:true,providers:[],rule:{_ in nil},check:{})
            let result = try XCTUnwrap(run.result)
            XCTAssertEqual(strict.coveredDates,days,label)
            XCTAssertEqual(certified.coveredDates,days,label)
            XCTAssertEqual(document.days,days,label)
            XCTAssertTrue(RecoveryValidator.validate(document,result).canAdopt,label)
        }
        let contradictions = ["4月1日(火)", "4月1日火曜日", "1月5日（水曜）"].map {
            flexibleExamPage(["3-IT"],days:[1],dateLabels:[$0])
        } + [separateWeekday("（火）"),
             flexibleExamPage(["3-IT"],days:[1,2,3],dateLabels:["4月1日(水)","4月2日(水)","4月3日(金)"])]
        for page in contradictions {
            XCTAssertThrowsError(try SpecialScheduleParser.parse([page],kind:.exam,digest:hash,name:"fictional.pdf")) {
                XCTAssertEqual(($0 as? PDFParseError)?.stage,.calendarDates)
            }
            XCTAssertThrowsError(try SpecialScheduleParser.parseCertified([page],kind:.exam,digest:hash,name:"fictional.pdf")) {
                XCTAssertEqual(($0 as? PDFParseError)?.stage,.calendarDates)
            }
            XCTAssertThrowsError(try RecoveryDocumentBuilder.build([page],kind:.exam,hash:hash)) {
                XCTAssertEqual(($0 as? PDFParseError)?.stage,.calendarDates)
            }
        }
    }

    func testSegmentedCellTopBordersDefineTheCompleteExamBody() throws {
        var page=flexibleExamPage(["2-CN"],days:[1,2])
        page.lines=page.lines.flatMap { rule -> [PDFRule] in
            guard rule.horizontal else { return [rule] }
            return [PDFRule(x1:0,y1:rule.y1,x2:90,y2:rule.y2)] + (0..<6).map { i in
                PDFRule(x1:90+Double(i)*40,y1:rule.y1,x2:130+Double(i)*40,y2:rule.y2)
            }
        }
        let result=try SpecialScheduleParser.parse([page],kind:.exam,digest:"fictional",name:"fictional.pdf")
        XCTAssertEqual(result.coveredDates,["2026-04-01","2026-04-02"])
        XCTAssertEqual(result.lessons.count,2)
        page.glyphs.removeAll { 170 < $0.cy && $0.cy < 215 }
        XCTAssertThrowsError(try SpecialScheduleParser.parse([page],kind:.exam,digest:"fictional",name:"fictional.pdf"))
    }

    func testBlankRuledExamEdgeRowsCannotDisappearFromScope() throws {
        for row in [0,2] {
            var page=flexibleExamPage(["2-CN"],days:[1,2,3])
            page.glyphs.removeAll { 170+Double(row)*45 < $0.cy && $0.cy < 215+Double(row)*45 }
            XCTAssertThrowsError(try SpecialScheduleParser.parse([page],kind:.exam,digest:"fictional",name:"fictional.pdf"))
            XCTAssertThrowsError(try SpecialScheduleParser.parseCertified([page],kind:.exam,digest:"fictional",name:"fictional.pdf"))
        }
    }

    /// A low empty band between the period numbers and the first day belongs to no day and hides no lesson.
    func testBlankBandBelowTheExamHeadingIsNotAMissingDay() throws {
        let original=flexibleExamPage(["2-CN","3-IT"],days:[1,2,3])
        let usual=try SpecialScheduleParser.parse([original],kind:.exam,digest:"fictional",name:"fictional.pdf")
        for divided in [true,false] {
            var page=original
            page.lines=page.lines.map { rule in
                guard rule.vertical, divided || rule.x1 == 0 || rule.x1 == 570 else { return rule }
                return PDFRule(x1:rule.x1,y1:160,x2:rule.x2,y2:rule.y2)
            }
            page.lines.append(PDFRule(x1:0,y1:160,x2:570,y2:160))
            let result=try SpecialScheduleParser.parse([page],kind:.exam,digest:"fictional",name:"fictional.pdf")
            XCTAssertEqual(result.lessons,usual.lessons,"\(divided)")
            XCTAssertEqual(result.coveredDates,usual.coveredDates,"\(divided)")
            XCTAssertEqual(try SpecialScheduleParser.parseCertified([page],kind:.exam,digest:"fictional",name:"fictional.pdf").lessons,
                           usual.lessons,"\(divided)")
            // Any text in the band can be a day or a lesson which would be lost.
            page.glyphs.append(PDFGlyph(text:"架",x:200,y:163,width:3,height:3))
            XCTAssertThrowsError(try SpecialScheduleParser.parse([page],kind:.exam,digest:"fictional",name:"fictional.pdf"),"\(divided)")
        }
    }

    /// An export can leave a small gap in the border between two periods, also exactly at the middle of a cell.
    func testInterruptedBorderBetweenExamPeriodsDoesNotMergeThem() throws {
        let original=flexibleExamPage(["2-CN"],days:[1,2])
        let usual=try SpecialScheduleParser.parse([original],kind:.exam,digest:"fictional",name:"fictional.pdf")
        func page(gap: Double) -> PDFPageLayout {
            var page=original
            page.lines=page.lines.flatMap { rule -> [PDFRule] in
                guard rule.vertical, rule.x1 == 130 else { return [rule] }
                return [PDFRule(x1:130,y1:170,x2:130,y2:192.5-gap/2),PDFRule(x1:130,y1:192.5+gap/2,x2:130,y2:260)]
            }
            return page
        }
        for gap in [0.5,2,3] {
            let result=try SpecialScheduleParser.parse([page(gap:gap)],kind:.exam,digest:"fictional",name:"fictional.pdf")
            XCTAssertEqual(result.lessons,usual.lessons,"\(gap)")
            XCTAssertEqual(result.strictComparisonCoverage,usual.strictComparisonCoverage,"\(gap)")
            XCTAssertEqual(try SpecialScheduleParser.parseCertified([page(gap:gap)],kind:.exam,digest:"fictional",name:"fictional.pdf").lessons,
                           usual.lessons,"\(gap)")
        }
        // A larger gap does not tell whether the lesson takes one period or two.
        for parse in [SpecialScheduleParser.parse,SpecialScheduleParser.parseCertified] {
            XCTAssertThrowsError(try parse([page(gap:12)],.exam,"fictional","fictional.pdf",{})) {
                XCTAssertEqual(($0 as? PDFParseError)?.branch,.b442)
            }
        }
    }

    /// Two exams next to each other can be divided by a row of small squares instead of a line.
    func testDottedDividerSeparatesTwoExams() throws {
        var solid=flexibleExamPage(["2-CN"],days:[1,2])
        for (row,text) in ["架空科目丁","架空教員戊","架空教室己"].enumerated() {
            for (index,character) in text.enumerated() {
                solid.glyphs.append(PDFGlyph(text:String(character),x:134+Double(index)*3,y:182+Double(row)*9,width:3,height:4,
                                             sourceLine:900+row,sourceOrder:9000+row*10+index))
            }
        }
        var open=solid
        open.lines=open.lines.map { $0.vertical && $0.x1 == 130 ? PDFRule(x1:130,y1:215,x2:130,y2:$0.y2) : $0 }
        var dotted=open
        dotted.lines += PDFDottedRules.dividers(PDFDottedRules.rules(in:(0..<36).map {
            .init(left:129.7,top:170+Double($0)*1.25,right:130.3,bottom:170.6+Double($0)*1.25)
        }),in:open.lines)
        XCTAssertEqual(dotted.lines.count,open.lines.count+1)
        for parse in [SpecialScheduleParser.parse,SpecialScheduleParser.parseCertified] {
            let expected=try parse([solid],.exam,"fictional","fictional.pdf",{}).lessons
            XCTAssertEqual(Set(expected.filter { $0.date == "2026-04-01" }.map(\.subject)),["架空科目甲","架空科目丁"])
            XCTAssertEqual(try parse([dotted],.exam,"fictional","fictional.pdf",{}).lessons,expected)
            XCTAssertNotEqual(try? parse([open],.exam,"fictional","fictional.pdf",{}).lessons,expected)
        }
    }

    /// Two exams of one period lie above each other in one cell, divided by a row of small squares.
    func testDottedDividerSeparatesTwoExamsOfOnePeriod() throws {
        var open=flexibleExamPage(["2-CN"],days:[1,2])
        open.glyphs.removeAll { $0.x >= 90 && 170 < $0.cy && $0.cy < 215 }
        for (row,text) in [(173.0,"架空科目甲"),(180,"架空教員乙"),(187,"架空教室丙"),
                            (195.5,"架空科目丁"),(202.5,"架空教員戊"),(209.5,"架空教室己")].enumerated() {
            for (index,character) in text.1.enumerated() {
                open.glyphs.append(PDFGlyph(text:String(character),x:94+Double(index)*3,y:text.0,width:3,height:4,
                                            sourceLine:900+row,sourceOrder:9000+row*10+index))
            }
        }
        var solid=open, dotted=open
        solid.lines.append(PDFRule(x1:90,y1:192.5,x2:130,y2:192.5))
        // The row starts and ends a little inside the cell.
        dotted.lines += PDFDottedRules.dividers(PDFDottedRules.rules(in:(0..<31).map {
            .init(left:91+Double($0)*1.25,top:192.2,right:91.6+Double($0)*1.25,bottom:192.8)
        }),in:open.lines)
        XCTAssertEqual(dotted.lines.count,open.lines.count+1)
        for parse in [SpecialScheduleParser.parse,SpecialScheduleParser.parseCertified] {
            func subjects(_ page: PDFPageLayout) throws -> [String] {
                try parse([page],.exam,"fictional","fictional.pdf",{}).lessons.filter { $0.date == "2026-04-01" && $0.period == 1 }.map(\.subject).sorted()
            }
            let expected=["架空科目甲","架空科目丁"].sorted()
            XCTAssertEqual(try subjects(solid),expected)
            XCTAssertEqual(try subjects(dotted),expected)
            XCTAssertNotEqual(try? subjects(open),expected)
        }
    }

    /// The rule below the period words of the return table can be drawn in parts, one for every day.
    func testInterruptedRuleBelowTheReturnHeadingsKeepsThemOutOfTheLessons() throws {
        let usual=try SpecialScheduleParser.parse([returnPageWithMergedClassHeader()],kind:.examReturn,digest:"fictional",name:"fictional.pdf")
        // With small gaps, and with parts which only touch or overlap.
        for end in [458.0,460,461] {
            var page=returnPageWithMergedClassHeader()
            page.lines=page.lines.flatMap { rule -> [PDFRule] in
                guard rule.horizontal, rule.y1 == 120, rule.x1 == 140 else { return [rule] }
                return (0..<5).map { PDFRule(x1:140+Double($0)*320,y1:120,x2:$0 == 4 ? 1740 : end+Double($0)*320,y2:120) }
            }
            let result=try SpecialScheduleParser.parse([page],kind:.examReturn,digest:"fictional",name:"fictional.pdf")
            XCTAssertEqual(result.lessons,usual.lessons,"\(end)")
            XCTAssertFalse(result.lessons.contains { $0.lines.contains { $0.contains("ｺﾏ") || $0.contains("コマ") } },"\(end)")
        }
    }

    func testDeclaredExamPageCountMustMatchTheSelectedDocument() throws {
        let page=flexibleExamPage(["2-CN"],days:[1,2],declaredPages:1)
        XCTAssertNoThrow(try SpecialScheduleParser.parse([page],kind:.exam,digest:"fictional",name:"fictional.pdf"))
        let missing=flexibleExamPage(["2-CN"],days:[1,2],declaredPages:2)
        XCTAssertThrowsError(try SpecialScheduleParser.parse([missing],kind:.exam,digest:"fictional",name:"fictional.pdf"))
    }

    func testExamUsesHeadersForPageOrderColumnsDaysAndScope() throws {
        let pages = [flexibleExamPage(["1年","2年"],days:[4,5]),
                     flexibleExamPage(["1-1","1-2"],days:[1,2,3]),
                     flexibleExamPage(["2-CN"],days:[1,2,3]),
                     flexibleExamPage(["1-1"],days:[4,5])]
        let result = try SpecialScheduleParser.parse(pages,kind:.exam,digest:"fictional",name:"fictional.pdf")
        XCTAssertEqual(result.coveredClasses,["1_1","1_2","2_CN","AI_1","AI_2"])
        XCTAssertEqual(result.coveredDates.count,5)
        XCTAssertEqual(result.lessons.count,15)
        XCTAssertTrue(result.applies(date:"2026-04-04",className:"1_1"))
        XCTAssertFalse(result.applies(date:"2026-04-04",className:"1_2"))
        XCTAssertFalse(result.applies(date:"2026-04-01",className:"AI_1"))
        XCTAssertTrue(result.validScopes)
        let restored = try JSONDecoder().decode(SpecialScheduleAnalysis.self,from:JSONEncoder().encode(result))
        XCTAssertEqual(restored,result)
        XCTAssertFalse(restored.applies(date:"2026-04-04",className:"1_2"))
    }

    func testExamRejectsDuplicateScopeAndMissingHeadersWithoutDiscardingBody() throws {
        let original=flexibleExamPage(["2-CN"],days:[1,2,3])
        var crossClass=flexibleExamPage(["2-CN","3-IT"],days:[1])
        crossClass.lines.removeAll { $0.vertical && $0.x1 == 330 }
        XCTAssertThrowsError(try SpecialScheduleParser.parse([crossClass],kind:.exam,digest:"fictional",name:"fictional.pdf"))
        var crossDay=original
        crossDay.lines.removeAll { $0.horizontal && $0.y1 == 215 }
        XCTAssertThrowsError(try SpecialScheduleParser.parse([crossDay],kind:.exam,digest:"fictional",name:"fictional.pdf"))
        XCTAssertThrowsError(try SpecialScheduleParser.parse([original,original],kind:.exam,digest:"fictional",name:"fictional.pdf"))
        for y in [110.0,227.0] {
            var broken=original
            broken.glyphs.removeAll { $0.x < (y == 110 ? 240 : 90) && $0.y == y }
            XCTAssertThrowsError(try SpecialScheduleParser.parse([broken],kind:.exam,digest:"fictional",name:"fictional.pdf"))
        }
    }

    func testFivePageExamAndReorderedSixPageExamKeepEveryLesson() throws {
        let five=try SpecialScheduleParser.parse((1...5).map { examPage($0) },kind:.exam,digest:"fictional",name:"fictional.pdf")
        XCTAssertEqual(five.coveredClasses.count,15); XCTAssertEqual(five.lessons.count,75)
        let six=try SpecialScheduleParser.parse([6,3,1,5,2,4].map { examPage($0) },kind:.exam,digest:"fictional",name:"fictional.pdf")
        XCTAssertEqual(six.coveredClasses.count,17); XCTAssertEqual(six.lessons.count,85)
        XCTAssertEqual(Set(six.lessons.filter { $0.className.hasPrefix("AI_") }.map(\.page)),[1])
    }

    private func replacingFirstExamTime(_ pages: [PDFPageLayout], with text: String,
                                        consecutive: Bool = false) -> [PDFPageLayout] {
        pages.map { original in
            var page = original
            page.glyphs.removeAll { $0.y == 470 && (consecutive ? $0.x >= 300 : $0.x < 280) }
            for (index, character) in text.enumerated() {
                page.glyphs.append(PDFGlyph(text: String(character),
                    x: (consecutive ? 300 : 20) + Double(index) * 4, y: 470, width: 4, height: 8,
                    sourceLine: 9000, sourceOrder: 90000 + index))
            }
            return page
        }
    }

    func testSpecialPeriodHeadingsDoNotTruncateNumericTokens() throws {
        let original = (1...6).map { examPage($0) }
        let firstHeadings = ["11時限目8:50~9:35", "1時限目7:00~8:500",
                             "١1時限目8:50~9:35", "\u{104A1}1時限目8:50~9:35"]
        let examples = firstHeadings.map { ($0, replacingFirstExamTime(original, with: $0)) }
            + ["9:50~10:35:30", "9:50~10:35 : 30", "９：５０〜１０：３５．５"].map { invalid in
                let clocks = ["8:50~9:35", invalid, "10:50~11:35", "11:50~12:35", "13:20~14:05", "14:20~15:05"]
                return (invalid, (1...6).map { examPage($0, timingOverride: clocks) })
            }
        for (text, pages) in examples {
            XCTAssertThrowsError(try SpecialScheduleParser.parse(pages, kind: .exam,
                digest: "fictional", name: "fictional.pdf"), text) {
                XCTAssertEqual(($0 as? PDFParseError)?.stage, .periodHeading)
            }
            XCTAssertThrowsError(try SpecialScheduleParser.parseCertified(pages, kind: .exam,
                digest: "fictional", name: "fictional.pdf"), text) {
                XCTAssertEqual(($0 as? PDFParseError)?.stage, .periodHeading)
            }
            XCTAssertThrowsError(try RecoveryDocumentBuilder.build(pages, kind: .exam,
                hash: String(repeating: "a", count: 64)), text) {
                XCTAssertEqual(($0 as? PDFParseError)?.stage, .periodHeading)
            }
        }
        let decomposed = (1...6).map { number in
            var page = examPage(number, timingOverride: ["8:50~9:35", "9:50~10:35:5", "10:50~11:35",
                                                         "11:50~12:35", "13:20~14:05", "14:20~15:05"])
            for index in 0..<2 {
                page.glyphs.append(PDFGlyph(text: "e\u{0301}", x: 12 + Double(index) * 4, y: 485, width: 4, height: 8,
                                            sourceLine: 9200, sourceOrder: 92000 + index))
            }
            return page
        }
        XCTAssertThrowsError(try RecoveryDocumentBuilder.build(decomposed, kind: .exam,
            hash: String(repeating: "a", count: 64)), "canonically equal prefix shifts UTF-16 offsets") {
            XCTAssertEqual(($0 as? PDFParseError)?.stage, .periodHeading)
        }
    }

    func testSpecialConsecutiveHeadingsDoNotAdoptNumericSuffix() throws {
        let original = (1...6).map { examPage($0, mergedFirstTwo: $0 == 1) }
        for text in ["11・2時限連続7:00~8:00", "1・2時限連続7:00~8:500", "1・2時限連続8:50~10:20:30",
                     "9・1・2時限連続8:50~10:20", "9 ･ 1･2時限連続8:50~10:20"] {
            let pages = replacingFirstExamTime(original, with: text, consecutive: true)
            XCTAssertThrowsError(try SpecialScheduleParser.parse(pages, kind: .exam,
                digest: "fictional", name: "fictional.pdf"), text) {
                XCTAssertEqual(($0 as? PDFParseError)?.stage, .periodHeading)
                XCTAssertEqual(($0 as? PDFParseError)?.branch, .b424)
            }
            XCTAssertThrowsError(try SpecialScheduleParser.parseCertified(pages, kind: .exam,
                digest: "fictional", name: "fictional.pdf"), text) {
                XCTAssertEqual(($0 as? PDFParseError)?.stage, .periodHeading)
                XCTAssertEqual(($0 as? PDFParseError)?.branch, .b425)
            }
            XCTAssertThrowsError(try RecoveryDocumentBuilder.build(pages, kind: .exam,
                hash: String(repeating: "a", count: 64)), text) {
                XCTAssertEqual(($0 as? PDFParseError)?.stage, .periodHeading)
            }
        }
    }

    func testReturnMergedLessonRejectsAPartialPeriodList() async throws {
        let hash = String(repeating: "a", count: 64)
        func page(_ heading: String) -> [PDFPageLayout] {
            var result = returnPageWithSplitCell()
            for (index, character) in heading.enumerated() {
                result.glyphs.append(PDFGlyph(text: String(character), x: 20 + Double(index) * 4,
                    y: 910, width: 4, height: 4, sourceLine: 9001, sourceOrder: 90000 + index))
            }
            return [result]
        }
        for heading in ["4・5・6時限連続9:30~11:50", "4･5・6時限連続9:30~11:50", "3・4・5・6時限連続9:30~11:50"] {
            let pages = page(heading)
            XCTAssertThrowsError(try SpecialScheduleParser.parse(pages, kind: .examReturn, digest: hash, name: "fictional.pdf"), heading) {
                XCTAssertEqual(($0 as? PDFParseError)?.branch, .b424)
            }
            XCTAssertThrowsError(try SpecialScheduleParser.parseCertified(pages, kind: .examReturn, digest: hash, name: "fictional.pdf"), heading) {
                XCTAssertEqual(($0 as? PDFParseError)?.branch, .b425)
            }
            XCTAssertThrowsError(try RecoveryDocumentBuilder.build(pages, kind: .return, hash: hash), heading) {
                XCTAssertEqual(($0 as? PDFParseError)?.stage, .periodHeading)
            }
        }
        let valid = page("5・6時限連続10:30~11:50")
        let document = try RecoveryDocumentBuilder.build(valid, kind: .return, hash: hash)
        let source = RecoverySelectedSource(kind: .return, url: URL(fileURLWithPath: "/fictional.pdf"), digest: hash,
            originalName: "fictional.pdf", storedName: "fictional.pdf", period: SchoolDataPeriod(day: SchoolDate(iso8601: "2026-04-01")!))
        let run = try await RecoveryEngine.run(document, os: "test", osMajor: 27, foreground: true, providers: [], rule: { _ in nil }, check: {})
        let result = try XCTUnwrap(run.result)
        let analyses = [
            try SpecialScheduleParser.parse(valid, kind: .examReturn, digest: hash, name: "fictional.pdf"),
            try SpecialScheduleParser.parseCertified(valid, kind: .examReturn, digest: hash, name: "fictional.pdf"),
            try RecoveryConversion.special(.init(document: document, result: result, source: source)),
        ]
        for analysis in analyses {
            let merged = analysis.lessons.filter { $0.date == "2026-04-01" && $0.className == "1_1" && $0.spanStart == 5 && $0.spanEnd == 6 }
            XCTAssertEqual(merged.map(\.period).sorted(), [5, 6])
            XCTAssertTrue(merged.allSatisfy { $0.timeRange == "10:30〜11:50" })
        }
    }

    func testMissingContinuousHeadingKeepsVerifiedSinglePeriodFallback() throws {
        let original = (1...6).map { examPage($0, mergedFirstTwo: $0 == 1) }
        let pages = replacingFirstExamTime(original, with: "", consecutive: true)
        let analyses = [
            try SpecialScheduleParser.parse(pages, kind: .exam, digest: "fictional", name: "fictional.pdf"),
            try SpecialScheduleParser.parseCertified(pages, kind: .exam, digest: "fictional", name: "fictional.pdf"),
        ]
        for analysis in analyses {
            XCTAssertEqual(analysis.lessons.count, 86)
            let lesson = try XCTUnwrap(analysis.lessons.first { $0.className == "1_1" && $0.spanEnd == 2 })
            XCTAssertEqual(lesson.timeRange, "08:50〜10:35")
        }
    }

    func testSpecialWholeNumericTokensRetainAdjacentAndWidthNormalizedHeadings() throws {
        let original = (1...6).map { examPage($0, mergedFirstTwo: $0 == 1) }
        for text in ["1時限目8:50~9:35", "１ 時限目 ８：５０〜９：３５"] {
            // The same geometric row also contains the independent continuous
            // chart at x=300. Normalization must not join their numeric tokens.
            let pages = replacingFirstExamTime(original, with: text)
            let analyses = [
                try SpecialScheduleParser.parse(pages, kind: .exam, digest: "fictional", name: "fictional.pdf"),
                try SpecialScheduleParser.parseCertified(pages, kind: .exam, digest: "fictional", name: "fictional.pdf"),
            ]
            for analysis in analyses {
                XCTAssertEqual(analysis.lessons.count, 86)
                XCTAssertEqual(analysis.periodTimes[1], "08:50〜09:35")
                XCTAssertEqual(analysis.lessons.first { $0.className == "1_1" && $0.spanEnd == 2 }?.timeRange, "08:50〜10:20")
            }
        }
    }

    func testTruncatedSpecialClockCannotReplaceSavedGoodAnalysis() throws {
        let original = (1...6).map { examPage($0) }
        let accepted = try SpecialScheduleParser.parse(original, kind: .exam, digest: "accepted", name: "fictional.pdf")
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("takupoke-token-store-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try SpecialScheduleStore(root: root)
        func save(_ analysis: SpecialScheduleAnalysis) throws {
            let bytes = Data("%PDF-fictional-\(analysis.sourceDigest)".utf8)
            let staged = store.newStagingURL()
            try bytes.write(to: staged)
            try store.save(staged: staged, analysis: analysis, originalName: "fictional.pdf",
                byteCount: bytes.count, digest: analysis.sourceDigest)
        }
        try save(accepted)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let previous = try encoder.encode(XCTUnwrap(store.records[.exam]))
        let invalidTimes = [replacingFirstExamTime(original, with: "1時限目7:00~8:500"),
                            replacingFirstExamTime(original, with: "1・2時限連続8:50~10:20:30", consecutive: true)]
        for invalid in invalidTimes {
            XCTAssertThrowsError(try save(SpecialScheduleParser.parse(invalid, kind: .exam,
                digest: "invalid", name: "fictional.pdf"))) {
                XCTAssertEqual(($0 as? PDFParseError)?.stage, .periodHeading)
            }
        }
        XCTAssertEqual(try encoder.encode(XCTUnwrap(SpecialScheduleStore(root: root).records[.exam])), previous)
    }

    func testParsedMergedCellRetainsRawClockButItsRemainingFragmentUsesPeriodClock() throws {
        let parsed = try SpecialScheduleParser.parse((1...6).map { examPage($0, mergedFirstTwo: $0 == 1) }, kind: .exam, digest: "fictional", name: "fictional.pdf")
        let original = try XCTUnwrap(parsed.lessons.first { $0.date == "2026-04-01" && $0.className == "1_1" && $0.period == 2 })
        XCTAssertEqual(original.spanStart, 1); XCTAssertEqual(original.spanEnd, 2)
        XCTAssertEqual(original.timeRange, "08:50〜10:20")
        let day = try XCTUnwrap(SchoolDate(iso8601: original.date))
        let row = ScheduleChange(change_date: day.iso8601, class_name: "1_1", period: "1", before_subject: "", after_subject: "架空変更科目A", teacher: "", room: "", note: "補講", raw_text: "", canonical_text: "")
        let schedule = TimetableDaySchedule(timetable: nil, changes: ChangeAnalysis(sourceDigest: "fictional", sourceName: "fictional.xlsx", defaultYear: 2026, parsedAt: Date(), records: [row]), events: nil, specials: [parsed], includesChanges: true)
        let fragment = try XCTUnwrap(schedule.blocks(on: day, className: "1_1", international: false).first { $0.startPeriod == 2 })
        XCTAssertEqual(schedule.cardTime(fragment, on: day, className: "1_1"), "09:50〜10:35")
        XCTAssertFalse(schedule.isInProgress(fragment, on: day, className: "1_1", now: ISO8601DateFormatter().date(from: "2026-04-01T09:00:00+09:00")!))
        XCTAssertEqual(parsed.lessons.first { $0 == original }?.timeRange, "08:50〜10:20")
    }

    func testExplicitClockForSeparateExamCellsSurvivesStoreReload() throws {
        let times = ["8:10~8:55", "9:20~10:00", "10:15~10:55", "11:50~12:35", "13:20~14:05", "14:20~15:05"]
        let pages = (1...6).map { examPage($0, timingOverride: times, separateContinuousExam: true) }
        let day = try XCTUnwrap(SchoolDate(iso8601: "2026-04-01"))
        let bytes = Data("%PDF-fictional-separate-exam".utf8)
        let digest = "fictional-separate-exam"
        let analyses = [
            try SpecialScheduleParser.parse(pages, kind: .exam, digest: digest, name: "fictional.pdf"),
            try SpecialScheduleParser.parseCertified(pages, kind: .exam, digest: digest, name: "fictional.pdf"),
        ]
        for parsed in analyses {
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: root) }
            do {
                let store = try SpecialScheduleStore(root: root)
                let staged = store.newStagingURL()
                try bytes.write(to: staged)
                try store.save(staged: staged, analysis: parsed, originalName: "fictional.pdf", byteCount: bytes.count, digest: digest)
            }
            let reopened = try SpecialScheduleStore(root: root)
            let analysis = try XCTUnwrap(reopened.records[.exam]?.analysis)
            XCTAssertEqual(analysis.consecutiveTimes, ["2-3": "09:20〜10:40"])
            try assertIndependentExamClock(analysis, on: day, printed: true)
            XCTAssertEqual(analysis.periodTime(on: day.iso8601, period: 3), "10:15〜10:55")

            let schedule = TimetableDaySchedule(timetable: nil, changes: nil, events: nil, specials: [analysis], includesChanges: true)
            let block = try XCTUnwrap(schedule.blocks(on: day, className: "1_1", international: false).first { $0.startPeriod == 2 })
            for (time, ongoing) in [("09:19", false), ("09:20", true), ("10:39", true), ("10:40", false)] {
                let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "\(day.iso8601)T\(time):00+09:00"))
                XCTAssertEqual(schedule.isInProgress(block, on: day, className: "1_1", now: now), ongoing, time)
            }
            let change = ScheduleChange(change_date: day.iso8601, class_name: "1_1", period: "3", before_subject: "", after_subject: "架空変更科目", teacher: "", room: "", note: "補講", raw_text: "", canonical_text: "")
            let changed = TimetableDaySchedule(timetable: nil, changes: ChangeAnalysis(sourceDigest: "fictional", sourceName: "fictional.xlsx", defaultYear: 2026, parsedAt: Date(), records: [change]), events: nil, specials: [analysis], includesChanges: true)
            let first = try XCTUnwrap(changed.blocks(on: day, className: "1_1", international: false).first { $0.startPeriod == 2 })
            XCTAssertEqual(first.endPeriod, 2)
            XCTAssertEqual(changed.cardTime(first, on: day, className: "1_1"), "09:20〜10:00")
        }
    }

    func testIndependentExamWithoutPrintedContinuousTimeUsesSeparatePeriods() throws {
        let times = ["8:10~8:55", "9:20~10:00", "10:15~10:55", "11:50~12:35", "13:20~14:05", "14:20~15:05"]
        let original = (1...6).map { examPage($0, timingOverride: times, separateContinuousExam: true) }
        let pages = replacingFirstExamTime(original, with: "", consecutive: true)
        let day = try XCTUnwrap(SchoolDate(iso8601: "2026-04-01"))
        let strict = try SpecialScheduleParser.parse(pages, kind: .exam, digest: "fictional", name: "fictional.pdf")
        let certified = try SpecialScheduleParser.parseCertified(pages, kind: .exam, digest: "fictional", name: "fictional.pdf")
        for analysis in [strict, certified] {
            try assertIndependentExamClock(analysis, on: day, printed: false)
        }
    }

    private func assertIndependentExamClock(_ analysis: SpecialScheduleAnalysis, on day: SchoolDate,
                                            printed: Bool, fixture: String = "fictional.pdf") throws {
        let cells = analysis.lessons.filter { $0.date == day.iso8601 && $0.className == "1_1" }
            .sorted { $0.period < $1.period }
        XCTAssertEqual(cells.map(\.period), [2, 3], fixture)
        XCTAssertEqual(cells.map(\.spanStart), [2, 3], fixture)
        XCTAssertEqual(cells.map(\.spanEnd), [2, 3], fixture)
        XCTAssertEqual(analysis.consecutiveTimes?["2-3"], printed ? "09:20〜10:40" : nil, fixture)
        let schedule = TimetableDaySchedule(timetable: nil, changes: nil, events: nil, specials: [analysis], includesChanges: true)
        let block = try XCTUnwrap(schedule.blocks(on: day, className: "1_1", international: false).first)
        XCTAssertEqual(block.startPeriod, 2, fixture)
        XCTAssertEqual(block.endPeriod, 3, fixture)
        if printed {
            XCTAssertEqual(schedule.cardTime(block, on: day, className: "1_1"), "09:20〜10:40", fixture)
        }
        for (time, expected) in [("10:05", printed), ("10:45", !printed)] {
            let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "\(day.iso8601)T\(time):00+09:00"))
            XCTAssertEqual(schedule.isInProgress(block, on: day, className: "1_1", now: now), expected, fixture)
        }
    }

    func testRepeatedLowerHeaderBandBelowMergedClassBorderUsesItsOwnRule() throws {
        let original = try SpecialScheduleParser.parse([returnPageWithMergedClassHeader(includeHeadings:false)],
            kind:.examReturn,digest:"fictional",name:"fictional.pdf")
        for scale in [1.0,1.3] {
            var page = returnPageWithMergedClassHeader()
            page.glyphs = page.glyphs.map { g in
                var n=g; n.x=17+g.x*scale; n.y=9+g.y*scale; n.width*=scale; n.height*=scale; return n
            }
            page.lines = page.lines.map { PDFRule(x1:17+$0.x1*scale,y1:9+$0.y1*scale,x2:17+$0.x2*scale,y2:9+$0.y2*scale) }
            page.width=17+page.width*scale; page.height=9+page.height*scale
            let result = try SpecialScheduleParser.parse([page],kind:.examReturn,digest:"fictional",name:"fictional.pdf")
            XCTAssertEqual(result.lessons,original.lessons)
            XCTAssertEqual(result.coveredClasses,original.coveredClasses)
            XCTAssertEqual(result.periodTimes,original.periodTimes)
            let target = try XCTUnwrap(result.lessons.first { $0.className == "1_1" && $0.period == 4 })
            let recorder = PDFReturnGeometryRecorder(lesson:target)
            _ = try PDF239SpecialScheduleParser.parse([page],kind:.examReturn,digest:"fictional",name:"fictional.pdf",geometry:recorder)
            let snapshot = try XCTUnwrap(recorder.snapshot)
            XCTAssertEqual(snapshot.firstClassCell.top,9+110*scale,accuracy:0.001)
            XCTAssertEqual(snapshot.contentTop,9+120*scale,accuracy:0.001)
            let headings = Set(snapshot.periodHeadingIDs)
            XCTAssertGreaterThan(headings.count,40)
            XCTAssertTrue(snapshot.cells.flatMap(\.adoptedRows).flatMap { $0 }.allSatisfy { !headings.contains($0) })
        }
    }

    func testSingleDayPeriodWordAndPartialSeparatorDoNotMoveTheBodyBoundary() throws {
        for page in [returnPageWithMergedClassHeader(repeatedDays:false),
                     returnPageWithMergedClassHeader(fullSeparator:false),
                     returnPageWithMergedClassHeader(centerOnlySeparator:true)] {
            let result = try SpecialScheduleParser.parse([page],kind:.examReturn,digest:"fictional",name:"fictional.pdf")
            XCTAssertTrue(result.lessons.contains { $0.lines.contains("3ｺﾏ") })
            let target = try XCTUnwrap(result.lessons.first { $0.className == "1_1" && $0.period == 3 })
            let recorder = PDFReturnGeometryRecorder(lesson:target)
            _ = try PDF239SpecialScheduleParser.parse([page],kind:.examReturn,digest:"fictional",name:"fictional.pdf",geometry:recorder)
            XCTAssertEqual(recorder.snapshot?.contentTop,110)
        }
    }

    func testReturnColumnHeadingsAreExcludedWithoutChangingLessonFields() throws {
        let original = try SpecialScheduleParser.parse([returnPageWithColumnHeadings(includeHeadings: false)],
            kind: .examReturn, digest: "fictional", name: "fictional.pdf")
        for text in ["4ｺﾏ", "４コマ", "4コマ目"] {
            let page = returnPageWithColumnHeadings(text)
            let rawBox = try PDF239Grid(page: page).box(270, 132)
            XCTAssertEqual(rawBox.top, 110)
            XCTAssertTrue(try PDF239Grid(page: page).timetableText(rawBox).first?.contains(text) == true)
            let result = try SpecialScheduleParser.parse([page], kind: .examReturn,
                digest: "fictional", name: "fictional.pdf")
            XCTAssertEqual(result.lessons, original.lessons)
            XCTAssertEqual(result.coveredClasses, original.coveredClasses)
            XCTAssertEqual(result.coveredDates, original.coveredDates)
            XCTAssertEqual(result.periodTimes, original.periodTimes)
            let lesson = try XCTUnwrap(result.lessons.first {
                $0.className == "1_1" && $0.date == "2026-04-01" && $0.period == 4
            })
            XCTAssertEqual(lesson.lines, ["架空科目L", "架空教員L", "架空教室L"])
            XCTAssertNil(result.recovery)
        }
    }

    func testMatchingPeriodWordsInsideTheClassTableAreRetained() throws {
        for text in ["4ｺﾏ", "４コマ", "架空4コマ科目"] {
            var page = returnPageWithSplitCell()
            page.glyphs.append(PDFGlyph(text: text, x: 265, y: 210, width: 28, height: 6))
            let result = try SpecialScheduleParser.parse([page], kind: .examReturn,
                digest: "fictional", name: "fictional.pdf")
            let lesson = try XCTUnwrap(result.lessons.first {
                $0.className == "2_CN" && $0.date == "2026-04-01" && $0.period == 4
            })
            XCTAssertEqual(lesson.lines, [text])
        }
    }

#if canImport(PDFKit)
    func testIndependentExamCellsUseOnlyExplicitClockThroughNativePDFKit() throws {
        let path = try XCTUnwrap(ProcessInfo.processInfo.environment["TAKUPOKE_STRICT_COMPATIBILITY_FIXTURES"])
        let day = try XCTUnwrap(SchoolDate(iso8601: "2032-04-01"))
        for (filename, printed) in [("independent-cell-clock-exam.pdf", true), ("independent-cell-no-clock-exam.pdf", false)] {
            let original = URL(fileURLWithPath: path).appendingPathComponent(filename)
            let strict = try PDFKitReader.readSpecial(original)
            let certified = try PDFKitReader.readCertifiedSpecial(original)
            for analysis in [
                try SpecialScheduleParser.parse(strict, kind: .exam, digest: "independent", name: filename),
                try SpecialScheduleParser.parseCertified(certified, kind: .exam, digest: "independent", name: filename)
            ] {
                try assertIndependentExamClock(analysis, on: day, printed: printed, fixture: filename)
            }
        }
    }

    func testReturnColumnHeadingSeparationThroughNativePDFKit() throws {
        let path = try XCTUnwrap(ProcessInfo.processInfo.environment["TAKUPOKE_STRICT_COMPATIBILITY_FIXTURES"])
        for filename in ["heading-return.pdf","merged-class-heading-return.pdf"] {
        let pages = try PDFKitReader.readSpecial(URL(fileURLWithPath: path)
            .appendingPathComponent(filename))
        let page = try XCTUnwrap(pages.first), grid = PDF239Grid(page: page)
        let header = try grid.timetableText(PDFBox(left: 356, top: 108, right: 428, bottom: 120)).joined()
        XCTAssertEqual(PDF239SchoolParser.key(header), "4コマ")
        let result = try SpecialScheduleParser.parse(pages, kind: .examReturn,
            digest: "independent", name: "fictional.pdf")
        XCTAssertEqual(result.lessons.count, 4)
        XCTAssertEqual(result.lessons.map(\.lines), Array(repeating:
            ["架空科目甲", "架空教員乙", "仮想教室丙"], count: 4))
        XCTAssertEqual(Set(result.lessons.map { "\($0.className)/\($0.date)/\($0.period)" }),
            ["1_1/2032-04-01/1", "1_1/2032-04-01/4", "2_ES/2032-04-02/2", "AI_2/2032-04-05/8"])
        XCTAssertNil(result.recovery)
        let target = try XCTUnwrap(result.lessons.first { $0.className == "1_1" && $0.period == 4 })
        let recorder = PDFReturnGeometryRecorder(lesson:target)
        let reread = try PDF239SpecialScheduleParser.parse(pages,kind:.examReturn,digest:"independent",name:"fictional.pdf",geometry:recorder)
        XCTAssertEqual(reread.lessons,result.lessons)
        let snapshot = try XCTUnwrap(recorder.snapshot)
        XCTAssertFalse(snapshot.limited)
        if filename == "merged-class-heading-return.pdf" {
            XCTAssertEqual(snapshot.firstClassCell.top,108,accuracy:0.1)
            XCTAssertEqual(snapshot.contentTop,120,accuracy:0.1)
            XCTAssertEqual(snapshot.cells.count,2)
            XCTAssertTrue(snapshot.cells[0].adoptedRows.isEmpty)
            XCTAssertEqual(snapshot.cells[1].adoptedRows.count,3)
            XCTAssertTrue(Set(snapshot.cells.flatMap(\.adoptedRows).flatMap { $0 }).isDisjoint(with:Set(snapshot.periodHeadingIDs)))
        } else {
            XCTAssertEqual(snapshot.cells.count,1)
            XCTAssertEqual(snapshot.cells[0].adoptedRows.count,3)
        }
        XCTAssertNotNil(recorder.report())
        }
    }
#endif

    func testStrict239RetainsEightCellLinesAndNonFixedSeventeenClassSet() throws {
        var pages = (1...6).map { examPage($0) }
        // A independently invented first cell with eight explicit PDF rows.
        pages[0].glyphs.removeAll { $0.x >= 100 && $0.x < 140 && $0.y >= 110 && $0.y < 150 }
        for row in 0..<8 {
            for (offset, character) in "架空行\(row)".enumerated() {
                pages[0].glyphs.append(PDFGlyph(text:String(character),x:106+Double(offset)*3,
                    y:112+Double(row)*4,width:3,height:2,sourceLine:1000+row,sourceOrder:10000+row*100+offset))
            }
        }
        // 3-ES -> 3-XX is syntactically valid in 239.1; retain count/uniqueness.
        for index in pages[2].glyphs.indices where pages[2].glyphs[index].y == 70 &&
            [448.0,452.0].contains(pages[2].glyphs[index].x) {
            pages[2].glyphs[index].text = "X"
        }
        let result = try SpecialScheduleParser.parse(pages,kind:.exam,digest:"fictional",name:"fictional.pdf")
        let lesson = try XCTUnwrap(result.lessons.first { $0.date == "2026-04-01" && $0.className == "1_1" && $0.period == 1 })
        XCTAssertEqual(lesson.lines,(0..<8).map { "架空行\($0)" })
        XCTAssertEqual(result.coveredClasses.count,17)
        XCTAssertTrue(result.coveredClasses.contains("3_XX"))
        XCTAssertFalse(result.coveredClasses.contains("3_ES"))
        XCTAssertThrowsError(try SpecialScheduleParser.parseCertified(pages,kind:.exam,digest:"fictional",name:"fictional.pdf"))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("takupoke-strict239-store-"+UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:root) }
        let store = try SpecialScheduleStore(root:root), bytes = Data("%PDF-fictional".utf8)
        let staging = store.newStagingURL()
        try bytes.write(to:staging)
        try store.save(staged:staging,analysis:result,originalName:"fictional.pdf",byteCount:bytes.count,digest:"fictional")
        XCTAssertEqual(try SpecialScheduleStore(root:root).records[.exam]?.analysis,result)
        pages[0].glyphs.append(PDFGlyph(text:"架空行8",x:106,y:146,width:15,height:1,sourceLine:1008,sourceOrder:10800))
        XCTAssertThrowsError(try SpecialScheduleParser.parse(pages,kind:.exam,digest:"fictional",name:"fictional.pdf")) {
            XCTAssertEqual(($0 as? PDFParseError)?.stage,.lessonLines)
        }
    }
    func testStrict239RetainsPDFPeriodOrderAndReturnDateOrder() throws {
        let times = ["9:00~10:00","9:30~10:30","10:50~11:35","11:50~12:35","13:20~14:05","14:20~15:05"]
        let pages = (1...6).map { examPage($0,timingOverride:times) }
        let result = try SpecialScheduleParser.parse(pages,kind:.exam,digest:"fictional",name:"fictional.pdf")
        XCTAssertEqual(result.periodTimes[1],"09:00〜10:00")
        XCTAssertEqual(result.periodTimes[2],"09:30〜10:30")
        XCTAssertEqual(result.coveredClasses.count,17)
        XCTAssertNil(result.recovery)
        XCTAssertThrowsError(try SpecialScheduleParser.parseCertified(pages,kind:.exam,digest:"fictional",name:"fictional.pdf"))
        let returned = returnPageWithSplitCell(dateDays:[2,1,3,4,5])
        let returnedResult = try SpecialScheduleParser.parse([returned],kind:.examReturn,digest:"fictional",name:"fictional.pdf")
        XCTAssertEqual(returnedResult.coveredDates,["2026-04-01","2026-04-02","2026-04-03","2026-04-04","2026-04-05"])
        XCTAssertThrowsError(try SpecialScheduleParser.parseCertified([returned],kind:.examReturn,digest:"fictional",name:"fictional.pdf"))
    }

    func testRelativeSpecialSchedulesOutsideViewportCannotBecomeStrictSuccess() {
        for kind: SpecialScheduleKind in [.exam,.examReturn] {
            var pages = kind == .exam ? (1...6).map { examPage($0) } : [returnPageWithSplitCell()]
            for index in pages[0].glyphs.indices { pages[0].glyphs[index].x += 3000 }
            for index in pages[0].lines.indices { pages[0].lines[index].x1 += 3000; pages[0].lines[index].x2 += 3000 }
            XCTAssertThrowsError(try SpecialScheduleParser.parseCertified(pages,kind:kind,digest:"fictional",name:"fictional.pdf")) {
                XCTAssertEqual(($0 as? PDFParseError)?.stage,.rasterInput)
            }
        }
    }
    func testReturnColumnsMustBeInDateOrderBeforeSelectingFirstDayTimes() {
        for days in [[3,4,2,5,6], [1,2,6,4,5]] {
            XCTAssertThrowsError(try SpecialScheduleParser.parseCertified([returnPageWithSplitCell(dateDays:days)],kind:.examReturn,digest:"fictional",name:"fictional.pdf")) {
                XCTAssertEqual(($0 as? PDFParseError)?.stage,.calendarDates)
            }
        }
    }
    /// A day which the note about the usual times does not name has unknown times.
    func testAReturnDayOutsideTheNotedDaysIsRefused() throws {
        for (days, valid) in [([1, 2, 3, 6, 5], false), ([3, 4, 2, 5, 6], false), ([1, 2, 4, 3, 5], true)] {
            let page = returnPageWithSplitCell(dateDays: days)
            func parse() throws -> SpecialScheduleAnalysis {
                try SpecialScheduleParser.parse([page], kind: .examReturn, digest: "fictional", name: "fictional.pdf")
            }
            if valid { XCTAssertEqual(try parse().coveredDates.count, 5) } else { XCTAssertThrowsError(try parse(), "\(days)") }
        }
    }

    /// 2月 stands at the end of 12月 too, but that note speaks of other days.
    func testANoteAboutDecemberDoesNotGiveTheTimesOfFebruary() throws {
        for (scope, usual, before, valid) in [("2", "2", "", true), ("2", "12", "", false), ("12", "2", "", false), ("2", "2", "1", true), ("2", "2", "①", true), ("2", "１２", "", false), ("2", "02", "", true)] {
            var page = returnPageWithSplitCell()
            page.glyphs.removeAll { ($0.y == 70 && $0.x >= 140) || $0.y == 650 || $0.y == 670 }
            func write(_ value: String, x: Double, y: Double) {
                for (index, character) in value.enumerated() {
                    page.glyphs.append(PDFGlyph(text: String(character), x: x + Double(index) * 4, y: y, width: 4, height: 4))
                }
            }
            for day in 0..<5 { write("2/\(day + 1)", x: 150 + Double(day * 8) * 40, y: 70) }
            write("\(scope)月1日の時間割は以下のとおりです。", x: 1300, y: 650)
            write("\(usual)月2日~5日は通常の授業日どおりの授業時間です。", x: 1300, y: 670)
            // A number further left in the same row belongs to another text, and so does the number of a note.
            write(before, x: before == "①" ? 1296 : 1200, y: 670)
            func parse() throws -> SpecialScheduleAnalysis {
                try SpecialScheduleParser.parse([page], kind: .examReturn, digest: "fictional", name: "fictional.pdf")
            }
            if valid { XCTAssertEqual(try parse().coveredDates.count, 5) } else { XCTAssertThrowsError(try parse(), "\(scope) \(usual)") }
        }
    }

    func testUnevenReturnGradeBandsBindTheLastDepartmentAndBothAdvancedRows() throws {
        let page = returnPageWithUnevenGradeBands()
        for result in [
            try SpecialScheduleParser.parse([page], kind: .examReturn, digest: "fixture", name: "fictional.pdf"),
            try SpecialScheduleParser.parseCertified([page], kind: .examReturn, digest: "fixture", name: "fictional.pdf")
        ] {
            XCTAssertEqual(result.coveredClasses.count, 17)
            XCTAssertTrue(result.validScopes)
            let subjects = result.lessons.filter { $0.date == "2026-04-01" && $0.period == 1 }
            for (name, subject) in [("5_IT", "架空科目甲"), ("AI_1", "架空科目乙"), ("AI_2", "架空科目丙")] {
                XCTAssertEqual(subjects.filter { $0.className == name }.map(\.subject), [subject])
            }
        }
    }

    func testPartiallyMergedReturnGradeCannotClaimAClassAcrossItsBorder() {
        var page = returnPageWithUnevenGradeBands()
        page.lines.append(PDFRule(x1: 0, y1: 495, x2: 100, y2: 495))
        func check(_ expected: PDFParseError.Branch, _ parse: () throws -> SpecialScheduleAnalysis) {
            XCTAssertThrowsError(try parse()) { error in
                XCTAssertEqual((error as? PDFParseError)?.stage, .gradeLabel)
                XCTAssertEqual((error as? PDFParseError)?.branch, expected)
            }
        }
        check(.b436) { try SpecialScheduleParser.parse([page], kind: .examReturn, digest: "fixture", name: "fictional.pdf") }
        check(.b437) { try SpecialScheduleParser.parseCertified([page], kind: .examReturn, digest: "fixture", name: "fictional.pdf") }
    }

    func testSameReturnPDFRetriesTheLastScopeFailureAfterGradeBandFix() {
        let failure = PDFParseError(code: .ambiguous, page: 1, stage: .duplicateClass, branch: .b427)
        XCTAssertTrue(PDFParseAttempt.needsAnalysis(digest: "fixture", parserVersion: SpecialScheduleAnalysis.parserVersion,
            analysisDigest: "fixture", analysisVersion: 34, attemptDigest: "fixture", failure: failure, attemptVersion: 35))
        XCTAssertFalse(PDFParseAttempt.needsAnalysis(digest: "fixture", parserVersion: SpecialScheduleAnalysis.parserVersion,
            analysisDigest: "fixture", analysisVersion: 34, attemptDigest: "fixture", failure: failure,
            attemptVersion: SpecialScheduleAnalysis.parserVersion))
        XCTAssertFalse(PDFParseAttempt.needsAnalysis(digest: "fixture", parserVersion: SpecialScheduleAnalysis.parserVersion,
            analysisDigest: "fixture", analysisVersion: SpecialScheduleAnalysis.parserVersion, attemptDigest: nil, failure: nil, attemptVersion: nil))
    }

    /// A class label can stand in one part of a divided cell. The lessons beside the blank part belong to the same class.
    func testBlankPartOfADividedReturnClassCellBelongsToTheSameClass() throws {
        let hash = String(repeating: "a", count: 64)
        let usual = try SpecialScheduleParser.parse([returnPageWithSplitCell()], kind: .examReturn, digest: hash, name: "fictional.pdf")
        for part in [DividedClassCell(row: 13, labelBelow: false), DividedClassCell(row: 13, labelBelow: true),
                     DividedClassCell(row: 16, labelBelow: false)] {
            let result = try SpecialScheduleParser.parse([returnPage(dividing: part)], kind: .examReturn, digest: hash, name: "fictional.pdf")
            let added = result.lessons.filter { $0.subject.hasSuffix("段科目") }
            XCTAssertEqual(added.map(\.subject), ["架空上段科目", "架空下段科目"], "\(part)")
            XCTAssertEqual(Set(added.map(\.className)), [part.row == 13 ? "5_ES" : "AI_2"], "\(part)")
            XCTAssertTrue(added.allSatisfy { $0.date == "2026-04-01" && $0.period == 1 }, "\(part)")
            // Nothing else changes: no lesson moves to a neighbouring class.
            XCTAssertEqual(result.lessons.filter { !$0.subject.hasSuffix("段科目") }.map { "\($0.className) \($0.date) \($0.period) \($0.lines)" },
                           usual.lessons.map { "\($0.className) \($0.date) \($0.period) \($0.lines)" }, "\(part)")
            XCTAssertEqual(result.coveredClasses.count, 17)
            XCTAssertTrue(result.validScopes)
        }
    }

    func testLastReturnClassCellCanHaveSeveralBlankParts() throws {
        var page = returnPage(dividing: DividedClassCell(row: 16, labelBelow: false))
        // The lower lesson is beside the third part.
        page.lines.append(PDFRule(x1: 110, y1: 548, x2: 180, y2: 548))
        let result = try SpecialScheduleParser.parse([page], kind: .examReturn, digest: "fictional", name: "fictional.pdf")
        XCTAssertEqual(result.lessons.filter { $0.subject.hasSuffix("段科目") }.map { "\($0.className) \($0.subject)" },
                       ["AI_2 架空上段科目", "AI_2 架空下段科目"])
    }

    /// An incomplete border alone is no error: a table whose lessons are all read keeps its result.
    func testBlankReturnClassCellWithoutALostLessonKeepsTheTable() throws {
        var page = returnPage(dividing: DividedClassCell(row: 13, labelBelow: false, border: .incomplete))
        page.glyphs.removeAll { $0.x >= 142 && $0.y == 475 }
        // One lesson for this class and the next one, where the border is interrupted, and a note beside the table.
        page.glyphs.append(PDFGlyph(text: "合", x: 470, y: 480, width: 4, height: 4))
        page.glyphs.append(PDFGlyph(text: "注", x: 1760, y: 475, width: 4, height: 4))
        let result = try SpecialScheduleParser.parse([page], kind: .examReturn, digest: "fictional", name: "fictional.pdf")
        XCTAssertEqual(result.lessons.filter { $0.subject.hasSuffix("段科目") }.map(\.subject), ["架空上段科目"])
        XCTAssertEqual(result.lessons.filter { $0.subject == "合" }.map { "\($0.className) \($0.date) \($0.period)" },
                       ["5_ES 2026-04-02 1", "5_IT 2026-04-02 1"])
        XCTAssertEqual(result.coveredClasses.count, 17)
    }

    /// A lesson of two classes beside a blank part that is otherwise the upper class's would be read only for the lower class.
    func testLessonAcrossTheBorderOfADividedReturnClassCellIsAmbiguous() throws {
        var page = returnPage(dividing: DividedClassCell(row: 13, labelBelow: false, border: .incomplete))
        page.glyphs.removeAll { $0.x >= 142 && $0.y == 475 }
        XCTAssertNoThrow(try SpecialScheduleParser.parse([page], kind: .examReturn, digest: "fictional", name: "fictional.pdf"))
        page.lines.append(PDFRule(x1: 460, y1: 470, x2: 500, y2: 470))
        // In the blank part, in the middle of the merged cell, and in the lower class's part.
        for y in [480.0, 493, 505] {
            var merged = page
            merged.glyphs.append(PDFGlyph(text: "合", x: 470, y: y, width: 4, height: 4))
            XCTAssertThrowsError(try SpecialScheduleParser.parse([merged], kind: .examReturn, digest: "fictional", name: "fictional.pdf"), "\(y)") {
                XCTAssertEqual(($0 as? PDFParseError)?.branch, .b439, "\(y)")
            }
        }
    }

    /// Notes and their rules below the table are no part of the last class, even where the table's verticals end below it.
    func testRulesAndNotesBelowTheReturnTableKeepTheLastClass() throws {
        let page = returnPageWithSplitCell()
        let usual = try SpecialScheduleParser.parse([page], kind: .examReturn, digest: "fictional", name: "fictional.pdf")
        var overhanging = page
        for index in page.lines.indices where page.lines[index].vertical { overhanging.lines[index].y2 = 545.5 }
        overhanging.lines.append(PDFRule(x1: 0, y1: 740, x2: 1740, y2: 740))
        var remarks = page
        for index in page.lines.indices where page.lines[index].vertical { remarks.lines[index].y2 = 570 }
        remarks.lines.append(PDFRule(x1: 0, y1: 570, x2: 1740, y2: 570))
        for x in [120.0, 230] { remarks.glyphs.append(PDFGlyph(text: "注", x: x, y: 555, width: 4, height: 4)) }
        for (name, page) in [("overhanging", overhanging), ("remarks", remarks)] {
            let result = try SpecialScheduleParser.parse([page], kind: .examReturn, digest: "fictional", name: "fictional.pdf")
            XCTAssertEqual(result.lessons, usual.lessons, name)
        }
    }

    /// Lessons beside a blank class cell are never dropped in silence when the rules do not tell whose they are.
    func testBlankReturnClassCellOfAnUnknownClassIsAmbiguous() throws {
        let hash = String(repeating: "a", count: 64)
        for part in [DividedClassCell(row: 13, labelBelow: false, border: .incomplete),
                     DividedClassCell(row: 13, labelBelow: true, border: .incomplete),
                     DividedClassCell(row: 13, labelBelow: false, border: .bothSides),
                     DividedClassCell(row: 13, labelBelow: true, border: .bothSides),
                     DividedClassCell(row: 16, labelBelow: false, border: .incomplete),
                     DividedClassCell(row: 16, labelBelow: false, border: .bothSides)] {
            let page = returnPage(dividing: part)
            XCTAssertThrowsError(try SpecialScheduleParser.parse([page], kind: .examReturn, digest: hash, name: "fictional.pdf"), "\(part)") {
                XCTAssertEqual(($0 as? PDFParseError)?.code, .ambiguous, "\(part)")
                XCTAssertEqual(($0 as? PDFParseError)?.stage, .classLabel, "\(part)")
                XCTAssertEqual(($0 as? PDFParseError)?.branch, .b439, "\(part)")
            }
            XCTAssertThrowsError(try RecoveryDocumentBuilder.build([page], kind: .return, hash: hash), "\(part)")
        }
    }

    func testReturnScheduleTreatsHorizontallyDividedCellAsTwoLessons() throws {
        let result = try SpecialScheduleParser.parseCertified([returnPageWithSplitCell()], kind: .examReturn,
                                                     digest: "fictional", name: "fictional.pdf")
        let lessons = result.lessons.filter { $0.className == "3_IT" && $0.date == "2026-04-01" && $0.period == 3 }
        XCTAssertEqual(lessons.count, 2)
        XCTAssertEqual(Set(lessons.map(\.subject)), ["架空科目A", "架空科目B"])
        XCTAssertEqual(Set(lessons.map(\.teacher)), ["架空教員A", "架空教員B"])
        XCTAssertTrue(lessons.allSatisfy { $0.room.isEmpty })
        XCTAssertEqual(result.periodTime(on: "2026-04-01", period: 6), "11:10〜11:50")
        XCTAssertEqual(result.periodTime(on: "2026-04-02", period: 2), "09:35〜10:20")
        XCTAssertEqual(result.periodTime(on: "2026-04-02", period: 6), "13:35〜14:20")
        let ordinary = try XCTUnwrap(result.lessons.first { $0.className == "3_IT" &&
            $0.date == "2026-04-02" && $0.period == 2 })
        XCTAssertEqual(ordinary.timeRange, "09:35〜10:20")
        let specialPair = result.lessons.filter { $0.className == "1_1" &&
            $0.date == "2026-04-01" && [5, 6].contains($0.period) }
        XCTAssertEqual(specialPair.count, 2)
        XCTAssertTrue(specialPair.allSatisfy { $0.timeRange == "10:30〜11:50" })
        let ordinaryPair = result.lessons.filter { $0.className == "1_1" &&
            $0.date == "2026-04-02" && [5, 6].contains($0.period) }
        XCTAssertEqual(ordinaryPair.count, 2)
        XCTAssertTrue(ordinaryPair.allSatisfy { $0.timeRange == "12:50〜14:20" })
        let oldSingle = SpecialScheduleLesson(date: "2026-04-02", className: "3_IT", period: 6,
            spanStart: 6, spanEnd: 6, timeRange: "11:10〜11:50", lines: ["架空科目F"], page: 1)
        let oldPair = SpecialScheduleLesson(date: "2026-04-02", className: "3_IT", period: 5,
            spanStart: 5, spanEnd: 6, timeRange: nil, lines: ["架空科目G"], page: 1)
        // A recorded source range remains authoritative even on a later sorted date.
        XCTAssertEqual(result.timeRange(for: oldSingle), "11:10〜11:50")
        XCTAssertEqual(result.timeRange(for: oldPair), "12:50〜14:20")
    }

    func testSeventeenExamHeadingsCannotReplaceARequiredClassWithAnUnknownClass() {
        var pages = (1...6).map { examPage($0,mergedFirstTwo:$0 == 1) }
        var replaced = 0
        for glyph in pages[2].glyphs.indices where pages[2].glyphs[glyph].y == 70 && [448.0,452.0].contains(pages[2].glyphs[glyph].x) {
            pages[2].glyphs[glyph].text = "X"; replaced += 1
        }
        XCTAssertEqual(replaced,2)
        XCTAssertThrowsError(try SpecialScheduleParser.parseCertified(pages,kind:.exam,digest:"fictional",name:"fictional.pdf"))
    }

    func testSpecialSinglePeriodTimesCannotOverlapOrReversePeriodOrder() {
        for early in [["9:00~10:00", "9:30~10:30"], ["9:00~10:00", "8:00~8:30"]] {
            let times = early + ["10:50~11:35", "11:50~12:35", "13:20~14:05", "14:20~15:05"]
            let pages = (1...6).map { examPage($0,timingOverride:times) }
            XCTAssertThrowsError(try SpecialScheduleParser.parseCertified(pages,kind:.exam,digest:"fictional",name:"fictional.pdf")) {
                XCTAssertEqual(($0 as? PDFParseError)?.code,.ambiguous)
                XCTAssertEqual(($0 as? PDFParseError)?.stage,.periodHeading)
            }
        }
        let times = ["7:00~8:00", "7:50~8:30", "8:40~9:20", "9:30~10:10", "10:30~11:10", "11:10~11:50", "12:00~12:40", "12:40~13:20"]
        XCTAssertThrowsError(try SpecialScheduleParser.parseCertified([returnPageWithSplitCell(timingOverride:times)],kind:.examReturn,digest:"fictional",name:"fictional.pdf")) {
            XCTAssertEqual(($0 as? PDFParseError)?.stage,.periodHeading)
        }
    }
    func testAdjacentPeriodTimesAndIndependentConsecutiveChartRemainValid() throws {
        let times = ["8:50~9:35", "9:35~10:35", "10:50~11:35", "11:50~12:35", "13:20~14:05", "14:20~15:05"]
        let pages = (1...6).map { examPage($0,mergedFirstTwo:$0 == 1,timingOverride:times) }
        let result = try SpecialScheduleParser.parseCertified(pages,kind:.exam,digest:"fictional",name:"fictional.pdf")
        XCTAssertEqual(result.periodTimes[2],"09:35〜10:35")
        XCTAssertEqual(result.lessons.first { $0.spanEnd == 2 }?.timeRange,"08:50〜10:20")

        let separate = replacingFirstExamTime(pages, with: "1時限目\(times[0])・2時限目\(times[1])").map { input in
            var page = input
            page.glyphs.removeAll { $0.y == 485 && $0.x < 280 }
            return page
        }
        let hash = String(repeating: "a", count: 64)
        XCTAssertEqual(try SpecialScheduleParser.parse(separate, kind: .exam, digest: hash, name: "fictional.pdf").periodTimes[2], "09:35〜10:35")
        XCTAssertEqual(try SpecialScheduleParser.parseCertified(separate, kind: .exam, digest: hash, name: "fictional.pdf").periodTimes[2], "09:35〜10:35")
        XCTAssertNoThrow(try RecoveryDocumentBuilder.build(separate, kind: .exam, hash: hash))
    }
    func testExamParsesDatesClassesAndDocumentTimes() throws {
        let pages = (1...6).map { examPage($0, mergedFirstTwo: $0 == 1) }
        let result = try SpecialScheduleParser.parseCertified(pages, kind: .exam,
                                                      digest: "fictional", name: "fictional.pdf")
        XCTAssertEqual(result.lessons.count, 86)
        XCTAssertEqual(Set(result.lessons.map(\.date)).count, 5)
        XCTAssertEqual(result.coveredDates.count, 5)
        XCTAssertEqual(result.coveredClasses.count, 17)
        XCTAssertTrue(result.lessons.contains { $0.className == "AI_1" })
        XCTAssertTrue(result.lessons.contains { $0.className == "AI_2" })
        XCTAssertEqual(result.lessons.first?.subject, "架空科目A")
        XCTAssertEqual(result.periodTimes[2], "09:50〜10:35")
        XCTAssertEqual(result.periodTimes[6], "14:20〜15:05")
        let merged = result.lessons.filter { $0.date == "2026-04-01" &&
            $0.className == "1_1" && [1, 2].contains($0.period) }
        XCTAssertEqual(merged.count, 2)
        XCTAssertTrue(merged.allSatisfy { $0.spanEnd == 2 && $0.timeRange == "08:50〜10:20" })
    }

    func testSpecialLessonSeparatesDocumentSubjectTeacherAndRoom() throws {
        let pages = (1...6).map { examPage($0, metadataOnFirstCell: $0 == 1) }
        let result = try SpecialScheduleParser.parseCertified(pages, kind: .exam,
                                                     digest: "fictional", name: "fictional.pdf")
        let lesson = try XCTUnwrap(result.lessons.first { $0.date == "2026-04-01" &&
            $0.className == "1_1" && $0.period == 1 })
        XCTAssertEqual(lesson.subject, "架空科目A")
        XCTAssertEqual(lesson.teacher, "架空教員A")
        XCTAssertEqual(lesson.room, "架空教室A")
        XCTAssertEqual(lesson.lines, ["架空科目A", "架空教員A", "架空教室A"])
    }

#if DEBUG && TAKUPOKE_INTERNAL_DIAGNOSTICS
    func testFullCopyIncludesSpecialKindContentAndFailure() throws {
        var full = PDFFullReadDiagnostic()
        var page = PDFFullReadDiagnostic.Page(number: 1)
        page.text = "架空科目A\n架空教員A"
        page.lines = [.init(text: "架空科目A", ranges: [],
                            bounds: .init(CGRect(x: 1, y: 2, width: 3, height: 4)))]
        full.pages = [page]
        let failure = PDFParseError(code: .unsupported, page: 1, stage: .periodHeading)
        let recorder = PDFDiagnosticRecorder(parserVersion: SpecialScheduleAnalysis.parserVersion)
        recorder.record(.parse)
        for kind in SpecialScheduleKind.allCases {
            let report = try XCTUnwrap(SpecialScheduleDiagnosticReport.make(full, kind: kind,
                sourceName: "fictional.pdf", succeeded: false, failure: failure,
                trace: recorder.snapshot))
            XCTAssertTrue(report.hasPrefix("TAKUPOKE-PDF-FULL-ZIP-1\n"))
            let encoded = String(report.split(separator: "\n", maxSplits: 1)[1])
            let bytes = try XCTUnwrap(Data(base64Encoded: encoded, options: .ignoreUnknownCharacters))
            let archive = try Archive(data: bytes, accessMode: .read)
            let entry = try XCTUnwrap(archive["diagnostic.json"])
            var json = Data()
            _ = try archive.extract(entry) { json.append($0) }
            let restored = try JSONDecoder().decode(PDFFullReadDiagnostic.self, from: json)
            XCTAssertEqual(restored.materialKind, kind.rawValue)
            XCTAssertEqual(restored.parserVersion, SpecialScheduleAnalysis.parserVersion)
            XCTAssertEqual(restored.pages[0].text, "架空科目A\n架空教員A")
            XCTAssertEqual(restored.pages[0].lines[0].bounds.x, 1)
            XCTAssertEqual(restored.attemptFailure?.stage, .periodHeading)
            XCTAssertEqual(restored.trace?.parserVersion, SpecialScheduleAnalysis.parserVersion)
        }
    }
#endif
}

extension SpecialScheduleTests {
    func testReturnPositionsExportUsesExactAdoptedRowsAndContainsOnlyNumbers() throws {
        let page = returnPageWithColumnHeadings()
        let analysis = try SpecialScheduleParser.parse([page],kind:.examReturn,digest:"secret-digest",name:"private-name.pdf")
        let lesson = try XCTUnwrap(analysis.lessons.first { $0.className == "1_1" && $0.period == 4 })
        let recorder = PDFReturnGeometryRecorder(lesson:lesson)
        let direct = try PDF239SpecialScheduleParser.parse([page],kind:.examReturn,digest:"secret-digest",name:"private-name.pdf",geometry:recorder)
        XCTAssertEqual(direct.lessons,analysis.lessons)
        let snapshot = try XCTUnwrap(recorder.snapshot)
        XCTAssertEqual(snapshot.classRow,1); XCTAssertEqual(snapshot.contentTop,120)
        let cell = try XCTUnwrap(snapshot.cells.first)
        XCTAssertLessThan(cell.original.top,cell.content.top)
        XCTAssertEqual(cell.content.top,120)
        let ids = cell.adoptedRows.flatMap { $0 }
        XCTAssertFalse(ids.isEmpty)
        XCTAssertEqual(Set(ids).count,ids.count)
        XCTAssertTrue(Set(ids).isSubset(of:Set(snapshot.contextGlyphs.map(\.id))))
        XCTAssertFalse(snapshot.limited)
        let report = try XCTUnwrap(recorder.report())
        for value in ["secret-digest","private-name.pdf","架空科目","架空教員","架空教室","3ｺﾏ","4ｺﾏ","1_1",lesson.date] {
            XCTAssertFalse(report.contains(value))
        }
        let json = try JSONSerialization.jsonObject(with:Data(report.split(separator:"\n",maxSplits:1)[1].utf8))
        func check(_ value: Any) {
            if let object = value as? [String:Any] { object.values.forEach(check) }
            else if let array = value as? [Any] { array.forEach(check) }
            else { XCTAssertTrue(value is NSNumber || value is NSNull,"Unexpected serialized value") }
        }
        check(json)
        // A diagnostic request does not change any parse result or add a filter.
        let ordinary = try SpecialScheduleParser.parse([page],kind:.examReturn,digest:"secret-digest",name:"private-name.pdf")
        XCTAssertEqual(ordinary.lessons,analysis.lessons)
    }

    func testSpecialFirstYearMovesOnlyTheLessonAndKeepsSeventeenSourceClasses() throws {
        for kind: SpecialScheduleKind in [.exam,.examReturn] {
            let pages = kind == .exam ? (1...6).map { examPage($0) } : [returnPageWithSplitCell()]
            var analysis = try SpecialScheduleParser.parse(pages,kind:kind,digest:"fictional",name:"fictional.pdf")
            let original = try XCTUnwrap(analysis.lessons.first { $0.className == "1_1" })
            let marked = SpecialScheduleLesson(date:original.date,className:original.className,period:original.period,
                spanStart:original.spanStart,spanEnd:original.spanEnd,timeRange:original.timeRange,
                lines:["架空科目（CN）","架空教員IT","架空教室ES"],page:original.page)
            let assigned = PDFClassAssignment.assign(marked)
            XCTAssertEqual(assigned.className,"1_CN"); XCTAssertEqual(assigned.sourceClassName,"1_1")
            XCTAssertEqual(assigned.lines,marked.lines)
            analysis.lessons = [assigned]
            XCTAssertEqual(analysis.coveredClasses.count,17)
            XCTAssertTrue(analysis.applies(date:original.date,className:"1_CN"))
            XCTAssertNotNil(analysis.timeRange(for:assigned))
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            defer { try? FileManager.default.removeItem(at:root) }
            let store = try SpecialScheduleStore(root:root), staged = store.newStagingURL()
            let bytes = Data("%PDF-fictional".utf8); try bytes.write(to:staged)
            try store.save(staged:staged,analysis:analysis,originalName:"fictional.pdf",byteCount:bytes.count,digest:"fictional")
            let saved = try XCTUnwrap(SpecialScheduleStore(root:root).records[kind]?.analysis)
            XCTAssertEqual(saved.lessons,[assigned]); XCTAssertFalse(saved.lessons.contains { $0.className == "1_1" })
            // Blank special cells suppress ordinary lessons for both affiliations.
            let day = try XCTUnwrap(SchoolDate(iso8601:original.date))
            let names = ["1_1","1_CN","1_ES","1_IT"]
            let base = PDFAnalysis(kind:.timetable,sourceDigest:"t",sourceName:"fictional.pdf",parsedAt:Date(),schoolYear:2026,term:"前期",lessons:names.map {
                PDFLesson(className:$0,weekday:day.schoolWeekday,period:8,names:TimetableLessonNames(subject:"架空通常",teacher:"",room:""),sourceText:"架空通常",page:1)
            },events:[],notices:[])
            for name in names {
                let ordinary = TimetableSchedule.slot(on:day,period:8,className:name,timetable:base,changes:nil,includesChanges:false)
                XCTAssertEqual(ordinary.baseLessons.count,1)
                let slot = TimetableSchedule.slot(on:day,period:8,className:name,timetable:base,changes:nil,includesChanges:false,specials:[saved])
                XCTAssertTrue(slot.baseLessons.isEmpty); XCTAssertTrue(slot.specialLessons.isEmpty)
            }
            var invalid = saved
            invalid.lessons = [SpecialScheduleLesson(date:assigned.date,className:"1_IT",period:assigned.period,spanStart:assigned.spanStart,spanEnd:assigned.spanEnd,timeRange:assigned.timeRange,lines:assigned.lines,page:assigned.page,sourceClassName:"1_1")]
            XCTAssertThrowsError(try store.saveAnalysis(invalid))
            XCTAssertEqual(try SpecialScheduleStore(root:root).records[kind]?.analysis.lessons,[assigned])
        }
    }
    func testReturnColumnClockDateSurvivesSortedDatesCardsChangesAndPersistence() throws {
        let dedicated = ["07:00〜07:40", "07:50〜08:30", "08:40〜09:20", "09:30〜10:10", "10:30〜11:10", "11:10〜11:50", "12:00〜12:40", "12:40〜13:20"]
        let ordinary = ["08:50〜09:35", "09:35〜10:20", "10:30〜11:15", "11:15〜12:00", "12:50〜13:35", "13:35〜14:20", "14:30〜15:15", "15:15〜16:00"]
        for order in [[1,2,3,4,5], [2,1,3,4,5]] {
            let result = try SpecialScheduleParser.parse([returnPageWithSplitCell(dateDays: order)], kind: .examReturn, digest: "fictional", name: "fictional.pdf")
            XCTAssertEqual(result.dedicatedTimeDate, "2026-04-0\(order[0])")
            XCTAssertEqual(result.coveredDates, (1...5).map { "2026-04-0\($0)" })
            let restored = try JSONDecoder().decode(SpecialScheduleAnalysis.self, from: JSONEncoder().encode(result))
            XCTAssertEqual(restored, result)
            for date in restored.coveredDates {
                let first = date == "2026-04-0\(order[0])"
                let day = try XCTUnwrap(SchoolDate(iso8601: date))
                let schedule = TimetableDaySchedule(timetable: nil, changes: nil, events: nil, specials: [restored], includesChanges: true)
                for period in 1...8 {
                    let expected = (first ? dedicated : ordinary)[period - 1]
                    XCTAssertEqual(restored.periodTime(on: date, period: period), expected)
                    let empty = ScheduleChange(change_date: date, class_name: "2_CN", period: String(period), before_subject: "", after_subject: "架空変更科目A", teacher: "", room: "", note: "変更", raw_text: "", canonical_text: "")
                    XCTAssertEqual(schedule.changeTimeRanges(empty), [expected])
                }
                if ["2026-04-01", "2026-04-02"].contains(date) {
                    let block = try XCTUnwrap(schedule.blocks(on: day, className: "1_1", international: false).first { $0.startPeriod == 5 && $0.endPeriod == 6 })
                    XCTAssertEqual(schedule.cardTime(block, on: day, className: "1_1"), first ? "10:30〜11:50" : "12:50〜14:20")
                    let now = try XCTUnwrap(ISO8601DateFormatter().date(from: date + "T10:45:00+09:00"))
                    XCTAssertEqual(schedule.isInProgress(block, on: day, className: "1_1", now: now), first)
                    let row = try XCTUnwrap(restored.lessons.first { $0.date == date && $0.className == "1_1" && $0.period == 5 })
                    XCTAssertEqual(restored.timeRange(for: row), row.timeRange)
                    let fragment = TimetableSchedule.GridBlock(startPeriod: 6, endPeriod: 6, content: block.content)
                    XCTAssertEqual(schedule.cardTime(fragment, on: day, className: "1_1"), first ? "11:10〜11:50" : "13:35〜14:20")
                }
            }
        }
    }

}
