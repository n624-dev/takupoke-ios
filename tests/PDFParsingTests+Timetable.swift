import Foundation
import XCTest
import ZIPFoundation
@testable import TakupokeParsing
#if canImport(PDFKit)
import PDFKit
import CoreGraphics
import CoreText
#endif

extension PDFParsingTests {
    func testStrictReviewRoundTripKeepsOnlyProvenEmptyTimetableSlots() throws {
        let analysis = try PDFSchoolParser.parse([timetable()], kind: .timetable, digest: "fictional", name: "fictional.pdf")
        let encoded = try JSONEncoder().encode(analysis)
        var restored = try JSONDecoder().decode(PDFAnalysis.self, from: encoded)
        let previous = try XCTUnwrap(restored.strictComparisonSnapshot())
        XCTAssertEqual(previous.scope.slots.count, 120)
        XCTAssertTrue(previous.complete)
        let blank = RecoveryManualComparison.Slot(className: "1_ZZ", day: "1", period: 3)
        let filled = RecoveryManualComparison.Slot(className: "1_ZZ", day: "1", period: 1)
        let parallel = RecoveryManualComparison.Slot(className: "2_YY", day: "1", period: 1)
        XCTAssertEqual(previous.entries[blank], [])
        let existing = try XCTUnwrap(previous.entries[filled]?.first)
        XCTAssertEqual(previous.entries[parallel]?.count, 2)
        var entries = previous.entries
        entries[blank] = [existing]
        entries[filled] = []
        entries[parallel] = Array(try XCTUnwrap(previous.entries[parallel]).prefix(1))
        let new = RecoveryManualComparison.Snapshot(scope: previous.scope, entries: entries)
        let changes = RecoveryManualComparison.compare(new, previous: previous)
        XCTAssertTrue(changes.available)
        XCTAssertEqual(Set(changes.changes.map(\.slot)), Set([blank, filled, parallel]))
        XCTAssertEqual(changes.changes.first { $0.slot == blank }?.before, [])
        XCTAssertEqual(changes.changes.first { $0.slot == filled }?.after, [])
        XCTAssertThrowsError(try restored.strictComparisonSnapshot { throw CancellationError() })

        restored.strictTimetableSlots?.removeLast()
        XCTAssertNil(try restored.strictComparisonSnapshot())
        restored.strictTimetableSlots = nil
        let old = try XCTUnwrap(restored.strictComparisonSnapshot())
        XCTAssertNil(old.entries[blank])
        XCTAssertFalse(RecoveryManualComparison.compare(new, previous: old).available)
    }

    func testStrictTimetableMayParseWithoutProvingAnUnsampledStripIsEmpty() throws {
        let complete = try PDFSchoolParser.parse([timetable()], kind: .timetable, digest: "fictional", name: "fictional.pdf")
        var separated = timetable()
        // The strip is between the row label and the first period's center.
        separated.lines.append(v(103, 100, 160))
        separated.glyphs += text("未", x: 100.4, y: 112, step: 1)
        let partial = try PDFSchoolParser.parse([separated], kind: .timetable, digest: "fictional", name: "fictional.pdf")
        XCTAssertNotNil(complete.strictTimetableSlots)
        XCTAssertEqual(partial.lessons, complete.lessons)
        XCTAssertNil(partial.strictTimetableSlots)
    }

    /// A lesson above a line that divides the first period's cell above the class name was read by nobody.
    func testLessonAboveADivisionOverTheClassNameIsKept() throws {
        let parsers: [(PDFPageLayout) throws -> PDFAnalysis] = [
            { try PDFSchoolParser.parse([$0], kind: .timetable, digest: "fictional", name: "fictional.pdf") },
            { try self.parse([$0], kind: .timetable) }
        ]
        let complete = try PDFSchoolParser.parse([timetable()], kind: .timetable, digest: "fictional", name: "fictional.pdf")
        // The first class with and without the supplementary period header, and a later class. The line can divide all periods.
        for (name, top, band, right) in [("1_ZZ", 100.0, false, 140.0), ("1_ZZ", 100, true, 140), ("2_YY", 160, false, 140), ("1_ZZ", 100, false, 900), ("1_ZZ", 100, true, 900)] {
            var page = timetable()
            page.glyphs.removeAll { $0.x >= 100 && $0.x < 140 && $0.cy > top && $0.cy < top + 60 }
            for (line, y) in [("架空科目S", 6.0), ("架空教員S", 13), ("架空室S", 20), ("架空科目T", 33), ("架空教員T", 42), ("架空室T", 51)] {
                page.glyphs += text(line, x: 104, y: top + y)
            }
            page.lines.append(h(top + 25, 100, right))
            if band {
                page.lines.removeAll { $0.horizontal && $0.y1 == 100 }
                // Each period draws its own part of the band's lower line.
                page.lines += (0..<20).map { h(100 + Double($0 % 2) * 0.3, 100 + Double($0) * 40, 140 + Double($0) * 40) }
                page.glyphs += text("架空時限", x: 104, y: 84)
            }
            for (index, parser) in parsers.enumerated() {
                let result = try parser(page)
                let lessons = result.lessons.filter { $0.className == name && $0.period == 1 }
                XCTAssertEqual(lessons.map(\.names.subject), ["架空科目S", "架空科目T"], "\(name) band \(band) parser \(index)")
                XCTAssertEqual(result.lessons.filter { $0.className != name }.map(\.names),
                               complete.lessons.filter { $0.className != name }.map(\.names))
            }
            if !band {
                XCTAssertEqual(try parsers[0](page).strictTimetableSlots?.count, 120)
            }
        }
    }

    /// The header band of the first class is not a lesson even when its lower line is uneven or has gaps.
    func testUnevenHeaderBandOfTheFirstClassIsNotALesson() throws {
        let complete = try PDFSchoolParser.parse([timetable()], kind: .timetable, digest: "fictional", name: "fictional.pdf")
        // Each part of the lower line covers two periods. The band's text stands over the second part.
        for (offset, gaps, divided) in [(0.6, [Int](), false), (0.6, [], true), (0, [16, 17, 18, 19], false), (0, [16, 17, 18, 19], true),
                                        (0, [1], false), (0, [1], true), (1.25, [2], true)] {
            var page = timetable()
            page.lines.removeAll { $0.horizontal && $0.y1 == 100 }
            for i in 0..<20 where !gaps.contains(i) {
                page.lines.append(h(100 + Double(i % 2) * offset, 100 + Double(i) * 40, 140 + Double(i) * 40))
            }
            page.glyphs += text("架空時限", x: 144, y: 90)
            if divided { page.lines += (0...20).map { v(100 + Double($0) * 40, 80, 100) } }
            let result = try PDFSchoolParser.parse([page], kind: .timetable, digest: "fictional", name: "fictional.pdf")
            XCTAssertEqual(result.lessons.map(\.names), complete.lessons.map(\.names), "offset \(offset) gaps \(gaps) divided \(divided)")
            if gaps.isEmpty {
                XCTAssertEqual(try parse([page], kind: .timetable).lessons.map(\.names), complete.lessons.map(\.names))
            }
        }
    }

    /// The upper lesson of a divided cell is kept where the header band has no lower line.
    func testDividedLessonUnderAGapOfTheHeaderBandIsKept() throws {
        var page = timetable()
        page.lines.removeAll { $0.horizontal && $0.y1 == 100 }
        page.lines += [h(100, 100, 140), h(100, 180, 900), h(118, 140, 180)]
        page.glyphs += text("架空時限", x: 144, y: 90) + text("架空科目U", x: 144, y: 109) + text("架空科目V", x: 144, y: 139)
        let result = try PDFSchoolParser.parse([page], kind: .timetable, digest: "fictional", name: "fictional.pdf")
        XCTAssertEqual(result.lessons.filter { $0.className == "1_ZZ" && $0.period == 3 && $0.weekday == 1 }.map(\.names.subject), ["架空科目U", "架空科目V"])
        XCTAssertFalse(result.lessons.contains { $0.sourceText.contains("時限") })
        // Half of the periods or more are divided at one height, with or without the first one.
        for (from, to) in [(180.0, 580.0), (180, 740), (100, 580)] {
            var divided = timetable()
            // The first class cell spans the header band, whose lower line all periods have.
            divided.lines.removeAll { $0.horizontal && $0.y1 == 100 }
            divided.lines += [h(100, 100, 900), h(124, from, to)]
            divided.glyphs.removeAll { abs($0.cy - 130) < 1 && $0.x > 100 }
            divided.glyphs += text("架空科目U", x: 184, y: 112) + text("架空科目V", x: 184, y: 140)
            let names = try PDFSchoolParser.parse([divided], kind: .timetable, digest: "fictional", name: "fictional.pdf").lessons
                .filter { $0.className == "1_ZZ" }.map(\.names.subject)
            XCTAssertTrue(names.contains("架空科目U") && names.contains("架空科目V"), "\(from)-\(to)")
        }
    }

    /// Most periods can be divided at one height while the first ones are not. That line is no header band.
    func testLessonsDividedOnMostDaysKeepTheirUpperParts() throws {
        for band in [false, true] {
            for left in [140.0, 180, 220, 260, 300] {
                for height in [110.0, 112, 124] {
                    var page = timetable()
                    if band {
                        page.lines.removeAll { $0.horizontal && $0.y1 == 100 }
                        page.lines.append(h(100, 100, 900))
                    }
                    page.lines.append(h(height, left, 900))
                    page.glyphs += text("架空科目U", x: 304, y: height - 6) + text("架空科目V", x: 304, y: 140)
                    let lessons = try PDFSchoolParser.parse([page], kind: .timetable, digest: "fictional", name: "fictional.pdf").lessons
                        .filter { $0.className == "1_ZZ" }
                    let message = "\(band) \(left) \(height)"
                    XCTAssertEqual(lessons.filter { $0.names.subject == "架空科目Q" && $0.names.teacher == "架空教員Q" }.count, 2, message)
                    for subject in ["架空科目U", "架空科目V"] { XCTAssertEqual(lessons.filter { $0.names.subject == subject }.count, 2, "\(subject) \(message)") }
                }
            }
        }
    }

    /// Under a low header band the divider can be nearer to the top than to the class name.
    func testShortUpperLessonsUnderALowHeaderBandAreKept() throws {
        var page = timetable()
        page.lines.removeAll { $0.horizontal && $0.y1 == 100 }
        page.lines += (0...20).map { v(100 + Double($0) * 40, 80, 100) } + [h(90, 100, 900), h(104, 260, 900)]
        page.glyphs += text("架空時限", x: 144, y: 85)
        for i in 0..<16 { page.glyphs += text("架空科目U", x: 264 + Double(i) * 40, y: 97) + text("架空科目V", x: 264 + Double(i) * 40, y: 140) }
        let lessons = try PDFSchoolParser.parse([page], kind: .timetable, digest: "fictional", name: "fictional.pdf").lessons.filter { $0.className == "1_ZZ" }
        for subject in ["架空科目U", "架空科目V"] { XCTAssertEqual(lessons.filter { $0.names.subject == subject }.count, 32, subject) }
        XCTAssertFalse(lessons.contains { $0.sourceText.contains("時限") })
        // Without the lower line of the band in the first period nothing tells it from a divider. No lesson is lost.
        var gap = page
        gap.lines.removeAll { $0.horizontal && $0.y1 == 90 }
        gap.lines.append(h(90, 140, 900))
        let upper = try PDFSchoolParser.parse([gap], kind: .timetable, digest: "fictional", name: "fictional.pdf").lessons.filter { $0.className == "1_ZZ" }
        for subject in ["架空科目U", "架空科目V"] { XCTAssertEqual(upper.filter { $0.names.subject == subject }.count, 32, subject) }
        // Without that band the divider ends no header either.
        page.lines.removeAll { $0.horizontal && $0.y1 == 90 }
        page.glyphs.removeAll { abs($0.cy - 85) < 1 }
        let plain = try PDFSchoolParser.parse([page], kind: .timetable, digest: "fictional", name: "fictional.pdf").lessons.filter { $0.className == "1_ZZ" }
        for subject in ["架空科目U", "架空科目V"] { XCTAssertEqual(plain.filter { $0.names.subject == subject }.count, 32, subject) }
    }

    /// A lesson line off the class line does not give a class the lessons of its neighbour.
    func testLessonLinesOffTheClassLineDoNotCopyTheNeighboursLessons() throws {
        let complete = try PDFSchoolParser.parse([timetable()], kind: .timetable, digest: "fictional", name: "fictional.pdf")
        for offset in [-8, -2.5, 2.5, 5, 8] {
            var page = timetable()
            page.lines.removeAll { $0.horizontal && $0.y1 == 160 }
            page.lines += [h(160, 10, 100), h(160 + offset, 100, 1100)]
            let result = try PDFSchoolParser.parse([page], kind: .timetable, digest: "fictional", name: "fictional.pdf")
            XCTAssertEqual(result.lessons.map(\.className), complete.lessons.map(\.className), "offset \(offset)")
            XCTAssertEqual(result.lessons.map(\.names), complete.lessons.map(\.names), "offset \(offset)")
            // The certified reader refuses a table whose lines disagree.
            XCTAssertThrowsError(try parse([page], kind: .timetable))
        }
        // A short lesson beside the boundary belongs to the class above it.
        for divider in [152.0, 154] {
            var page = timetable()
            page.lines.removeAll { $0.horizontal && $0.y1 == 160 }
            page.lines += [h(160, 10, 100), h(168, 100, 1100), h(divider, 180, 220)]
            page.glyphs += text("架空科目U", x: 184, y: 120) + text("架空科目V", x: 184, y: (divider + 168) / 2)
            let result = try PDFSchoolParser.parse([page], kind: .timetable, digest: "fictional", name: "fictional.pdf")
            XCTAssertEqual(result.lessons.filter { $0.names.subject == "架空科目V" }.map(\.className), ["1_ZZ", "1_ZZ"], "divider \(divider)")
            XCTAssertEqual(result.lessons.filter { !["架空科目U", "架空科目V"].contains($0.names.subject) }.map(\.names), complete.lessons.map(\.names))
        }
        // The same with a line whose halves differ slightly, and with lines which most or no periods agree on.
        for (parts, owners) in [([(168.0, 100.0, 500.0), (168.6, 500, 1100)], ["1_ZZ", "1_ZZ"]), ([(168, 100, 660)], ["1_ZZ", "1_ZZ"])] {
            var page = timetable()
            page.lines.removeAll { $0.horizontal && $0.y1 == 160 }
            page.lines += [h(160, 10, 100), h(154, 180, 220)] + parts.map { h($0.0, $0.1, $0.2) }
            page.glyphs += text("架空科目U", x: 184, y: 120) + text("架空科目V", x: 184, y: 161)
            let result = try PDFSchoolParser.parse([page], kind: .timetable, digest: "fictional", name: "fictional.pdf")
            XCTAssertEqual(result.lessons.filter { $0.names.subject == "架空科目V" }.map(\.className), owners)
        }
        // The cells end at the nearest shared line, also when it is further away.
        var far = timetable()
        far.lines.removeAll { $0.horizontal && $0.y1 == 160 }
        far.lines += [h(160, 10, 100), h(170.1, 100, 1100), h(154, 180, 220)]
        far.glyphs += text("架空科目U", x: 184, y: 120) + text("架空科目V", x: 184, y: 162)
        let distant = try PDFSchoolParser.parse([far], kind: .timetable, digest: "fictional", name: "fictional.pdf")
        XCTAssertEqual(distant.lessons.filter { $0.names.subject == "架空科目V" }.map(\.className), ["1_ZZ", "1_ZZ"])
        XCTAssertEqual(distant.lessons.filter { $0.className == "2_YY" }.map(\.names), complete.lessons.filter { $0.className == "2_YY" }.map(\.names))
        // Half of the periods have their line on the class line and the others 8 points lower.
        var halves = timetable()
        halves.lines.removeAll { $0.horizontal && $0.y1 == 160 }
        halves.lines += [h(160, 10, 100), h(168, 100, 500), h(160, 500, 900), h(154, 180, 220)]
        halves.glyphs += text("架空科目U", x: 184, y: 120) + text("架空科目V", x: 184, y: 161)
        XCTAssertEqual(try PDFSchoolParser.parse([halves], kind: .timetable, digest: "fictional", name: "fictional.pdf").lessons
            .filter { $0.names.subject == "架空科目V" }.map(\.className), ["1_ZZ", "1_ZZ"])
        // Also when more than half of the periods have it on the class line.
        var most = timetable()
        most.lines.removeAll { $0.horizontal && $0.y1 == 160 }
        most.lines += [h(160, 10, 100), h(168, 100, 420), h(160, 420, 900), h(154, 180, 220)]
        most.glyphs += text("架空科目U", x: 184, y: 120) + text("架空科目V", x: 184, y: 161)
        XCTAssertEqual(try PDFSchoolParser.parse([most], kind: .timetable, digest: "fictional", name: "fictional.pdf").lessons
            .filter { $0.names.subject == "架空科目V" }.map(\.className), ["1_ZZ", "1_ZZ"])
        // More than 10 points away, while the other periods have it on the class line.
        var mixed = timetable()
        mixed.lines.removeAll { $0.horizontal && $0.y1 == 160 }
        mixed.lines += [h(160, 10, 100), h(171, 100, 580), h(160, 580, 900)]
        mixed.glyphs.removeAll { abs($0.cy - 172) < 1 }
        mixed.glyphs += text("架空X・架空Y", x: 104, y: 178) + text("架空科目U", x: 184, y: 130) + text("架空科目V", x: 184, y: 163)
        mixed.lines.append(h(155, 180, 220))
        let separate = try PDFSchoolParser.parse([mixed], kind: .timetable, digest: "fictional", name: "fictional.pdf")
        XCTAssertEqual(Set(separate.lessons.filter { $0.names.subject == "架空科目Q" }.map(\.className)), ["1_ZZ"])
        XCTAssertEqual(Set(separate.lessons.filter { $0.names.subject == "架空科目V" }.map(\.className)), ["1_ZZ"])
        // Below the last class is no other one: a lesson which ends a little lower stays.
        var last = timetable()
        last.lines.removeAll { $0.horizontal && $0.y1 == 280 }
        last.lines += [h(280, 10, 180), h(274, 180, 260), h(284, 180, 220), h(288, 220, 260), h(280, 260, 900)]
        last.lines += [180.0, 220, 260].map { v($0, 280, 288) }
        last.glyphs += text("架空科目U", x: 184, y: 240) + text("架空科目V", x: 184, y: 279)
        XCTAssertEqual(Set(try PDFSchoolParser.parse([last], kind: .timetable, digest: "fictional", name: "fictional.pdf").lessons
            .filter { $0.names.subject == "架空科目V" }.map(\.className)), ["AI_3"])
        // Also when it ends further down, but a line or a box below the table is not a part of it.
        for (bottom, enclosed, box) in [(292.0, true, false), (300, true, false), (292, false, false), (292, false, true), (290, false, true)] {
            var low = timetable()
            low.lines.removeAll { $0.horizontal && $0.y1 == 280 }
            low.lines += [h(280, 10, 180), h(274, 180, 220), h(280, 220, 900), h(bottom, 180, 220)]
            low.lines += [180.0, 220].flatMap { [v($0, enclosed ? 280 : 284, 286), v($0, 286, bottom)] }
            if box { low.lines.append(h(284, 180, 220)) }
            // The outer borders can go on below the table.
            if !enclosed { low.lines += [100.0, 900].map { v($0, 280, 304) } }
            low.glyphs += text("架空科目U", x: 184, y: 240) + text("架空科目V", x: 184, y: 287)
            XCTAssertEqual(try PDFSchoolParser.parse([low], kind: .timetable, digest: "fictional", name: "fictional.pdf").lessons
                .filter { $0.names.subject == "架空科目V" }.map(\.className), enclosed ? ["AI_3", "AI_3"] : [], "\(bottom) \(enclosed) \(box)")
        }
        // Two periods can share the cell below the line, and its borders can be drawn a little beside the ones above.
        // A box between the outer borders and a band over all periods are not a part of the table.
        for (shift, middle, below) in [(0.0, true, "cell"), (0.6, false, "cell"), (0.6, true, "cell"), (0, true, "gap"), (0, true, "parts"), (0, true, "lines"), (0, true, "band"), (0, true, "near band"), (0, true, "overrun"), (0, true, "early gap"), (0, true, "wide gap"), (0, true, "inset"), (0, true, "late gap"), (0, true, "later gap"), (0, true, "divided band")] {
            var merged = timetable()
            merged.lines.removeAll { $0.horizontal && $0.y1 == 280 }
            merged.lines += [h(280, 10, 180), h(274, 180, 220), h(280, 220, 900)]
            if middle { merged.lines.append(v(200, 220, 274)) }
            switch below {
            case "cell": merged.lines += [h(292, 180, 220), v(180 + shift, 280, 292), v(220 - shift, 280, 292)]
            case "gap": merged.lines += [h(292, 180, 220), v(180, 280, 290.9), v(180, 291.1, 292), v(220, 280, 292)]
            case "parts": merged.lines += [h(292, 180, 200), h(292.4, 200, 220), v(180, 280, 292), v(220, 280, 292)]
            case "near band":
                merged.lines.removeAll { $0.horizontal && $0.y1 == 280 }
                merged.lines += [h(280, 10, 100), h(274, 100, 900), h(288, 100, 900), v(100, 280, 288), v(900, 280, 288)]
            case "lines": merged.lines += [h(292, 180, 220), v(100, 280, 304), v(900, 280, 304)]
            case "early gap": merged.lines += [h(292, 180, 220), v(180, 280, 282.4), v(180, 283.1, 292), v(220, 280, 292)]
            case "wide gap": merged.lines += [h(292, 180, 220), v(180, 280, 281.5), v(180, 282.75, 292), v(220, 280, 292)]
            case "inset": merged.lines += [h(292, 181.25, 218.75), v(180, 280, 292), v(220, 280, 292)]
            case "late gap": merged.lines += [h(292, 180, 220), v(180, 280, 282), v(180, 284, 292), v(220, 280, 292)]
            case "later gap": merged.lines += [h(292, 180, 220), v(180, 280, 282.25), v(180, 285, 292), v(220, 280, 292)]
            case "divided band":
                merged.lines.removeAll { $0.horizontal && $0.y1 == 280 }
                merged.lines += [h(280, 10, 100), h(274, 100, 900), h(288, 100, 499.4), h(288, 500.6, 900), v(100, 280, 288), v(900, 280, 288)]
            case "overrun":
                // One border of the table ends a little below the class line.
                merged.lines.removeAll { $0.vertical && $0.x1 == 180 && $0.y1 == 100 }
                merged.lines += [v(180, 100, 280.6), h(292, 100, 900), v(100, 280, 292), v(900, 280, 292)]
            default: merged.lines += [h(292, 100, 900), v(100, 280, 292), v(900, 280, 292)]
            }
            merged.glyphs += text("架空科目U", x: 184, y: 240) + text("架空科目V", x: 184, y: 283)
            XCTAssertEqual(try PDFSchoolParser.parse([merged], kind: .timetable, digest: "fictional", name: "fictional.pdf").lessons
                .filter { $0.names.subject == "架空科目V" }.map(\.className), ["cell", "gap", "parts", "early gap", "wide gap", "inset", "late gap", "later gap"].contains(below) ? ["AI_3", "AI_3"] : [], "\(shift) \(middle) \(below)")
        }
        // The same in a low row, whose lesson ends as far below as half of the row.
        for (top, label, bottom) in [(250.0, 265.0, 294.0), (250, 265, 295), (250, 265, 300), (256, 271, 300), (244, 265, 312)] {
            var short = timetable()
            short.lines.removeAll { ($0.horizontal && [220, 280].contains($0.y1)) || ($0.vertical && $0.y1 == 100) }
            short.lines += [h(top, 10, 900), h(280, 10, 180), h(274, 180, 220), h(280, 220, 900), h(bottom, 180, 220)]
            short.lines += (0...20).map { v(100 + Double($0) * 40, 100, 2...3 ~= $0 ? bottom : 280) }
            short.glyphs.removeAll { $0.cy > 224 }
            short.glyphs += text("AI", x: 30, y: label) + text("3", x: 70, y: label) + text("架空科目V", x: 184, y: 284)
            XCTAssertEqual(try PDFSchoolParser.parse([short], kind: .timetable, digest: "fictional", name: "fictional.pdf").lessons
                .filter { $0.names.subject == "架空科目V" }.map(\.className), ["AI_3", "AI_3"], "\(top) \(bottom)")
        }
        // The cell below the line in many forms.
        for divider in [272.0, 276] { for bottom in [284.0, 292, 300] { for merged in [false, true] { for shift in [0.0, 0.8] { for gap in [0.0, 1] { for split in [false, true] {
            var page = timetable()
            page.lines.removeAll { $0.horizontal && $0.y1 == 280 }
            page.lines += [h(280, 10, 180), h(divider, 180, 220), h(280, 220, 900)]
            page.lines += split ? [h(bottom, 180, 200), h(bottom + 0.5, 200.5, 220)] : [h(bottom, 180, 220)]
            if merged { page.lines.append(v(200, 220, divider)) }
            page.lines += [v(180 + shift, 280 + gap, bottom), v(220 - shift, 280 + gap, bottom)]
            page.glyphs += text("架空科目V", x: 184, y: (divider + bottom) / 2)
            XCTAssertEqual(try PDFSchoolParser.parse([page], kind: .timetable, digest: "fictional", name: "fictional.pdf").lessons
                .filter { $0.names.subject == "架空科目V" }.map(\.className), ["AI_3", "AI_3"], "\(divider) \(bottom) \(merged) \(shift) \(gap) \(split)")
        } } } } } }
        // The line inside its cell can be as high as the lower line of the other periods.
        for (other, inner) in [(274.0, 274.0), (274, 273.4)] {
            for bottom in [280.0, 286, 292] {
                var level = timetable()
                level.lines.removeAll { ($0.horizontal && $0.y1 == 280) || ($0.vertical && $0.y1 == 100) }
                level.lines += [h(280, 10, 100), h(other, 100, 180), h(inner, 180, 220), h(other, 220, 900), h(bottom, 180, 220)]
                level.lines += (0...20).map { v(100 + Double($0) * 40, 100, 2...3 ~= $0 ? bottom : other) }
                level.glyphs += text("架空科目U", x: 184, y: 232) + text("架空科目V", x: 184, y: (inner + bottom) / 2)
                let lessons = try PDFSchoolParser.parse([level], kind: .timetable, digest: "fictional", name: "fictional.pdf").lessons
                for subject in ["架空科目U", "架空科目V"] {
                    XCTAssertEqual(Set(lessons.filter { $0.names.subject == subject }.map(\.className)), ["AI_3"], "\(subject) \(other) \(inner) \(bottom)")
                }
            }
        }
        // A nearer line of fewer periods and a longer one contradict each other: the class line decides, and no lesson belongs to both classes.
        var two = timetable()
        two.lines.removeAll { $0.horizontal && $0.y1 == 160 }
        two.lines += [h(160, 10, 100), h(163, 100, 580), h(169, 100, 860)]
        two.glyphs += text("架空科目V", x: 184, y: 166)
        XCTAssertEqual(Set(try PDFSchoolParser.parse([two], kind: .timetable, digest: "fictional", name: "fictional.pdf").lessons
            .filter { $0.names.subject == "架空科目V" }.map(\.className)), ["2_YY"])
        XCTAssertEqual(Set(try PDFSchoolParser.parse([two], kind: .timetable, digest: "fictional", name: "fictional.pdf").lessons
            .filter { $0.names.subject == "架空科目Q" }.map(\.className)), ["1_ZZ"])
        // Every period has its line at another height, so none is shared.
        var uneven = timetable()
        uneven.lines.removeAll { $0.horizontal && $0.y1 == 160 }
        uneven.lines.append(h(160, 10, 100))
        for i in 0..<20 {
            let left = 100 + Double(i) * 40, y = 158 + Double(i * 7 % 20) * 0.35
            uneven.lines.append(h(y, left, left + 40))
        }
        uneven.glyphs += text("架空科目U", x: 184, y: 130) + text("架空科目V", x: 184, y: 190)
        let once = try PDFSchoolParser.parse([uneven], kind: .timetable, digest: "fictional", name: "fictional.pdf").lessons
        XCTAssertEqual(Set(once.filter { $0.names.subject == "架空科目U" }.map(\.className)), ["1_ZZ"])
        XCTAssertEqual(Set(once.filter { $0.names.subject == "架空科目V" }.map(\.className)), ["2_YY"])
        // Some periods of the first class have the lower edge of the header band 2.5 points lower.
        for lower in [4, 6, 8, 9, 12] {
            var page = timetable()
            page.lines.removeAll { $0.horizontal && $0.y1 == 100 }
            page.lines += (0..<20).map { h($0 < lower ? 102.5 : 100, 100 + Double($0) * 40, 140 + Double($0) * 40) }
            page.lines += (0...20).map { v(100 + Double($0) * 40, 80, 100) }
            page.glyphs += text("架空時限", x: 104, y: 90)
            let result = try PDFSchoolParser.parse([page], kind: .timetable, digest: "fictional", name: "fictional.pdf")
            XCTAssertEqual(result.lessons.map(\.names), complete.lessons.map(\.names), "\(lower)")
        }
    }

    /// A lesson of two classes can take only a part of a divided cell in one of them.
    func testLessonSharedWithAPartOfTheNeighbouringRowStaysInBothClasses() throws {
        // The class line is at 160 and the rows are 60 points high.
        for (top, bottom, owners) in [(140.0, 220.0, ["1_ZZ", "2_YY"]), (130, 220, ["1_ZZ", "2_YY"]), (100, 180, ["1_ZZ", "2_YY"]), (142, 220, ["1_ZZ", "2_YY"]),
                                      (140, 190, ["1_ZZ", "2_YY"]), (130, 180, ["1_ZZ", "2_YY"]),
                                      (150, 220, ["2_YY"]), (100, 170, ["1_ZZ"]), (154, 170, ["2_YY"])] {
            var page = timetable()
            page.lines.removeAll { $0.horizontal && $0.y1 == 160 }
            page.lines += [h(160, 10, 180), h(160, 220, 900)]
            if top > 100 { page.lines.append(h(top, 180, 220)) }
            if bottom < 220 { page.lines.append(h(bottom, 180, 220)) }
            page.glyphs += text("架空科目W", x: 184, y: (top + bottom) / 2)
            let result = try PDFSchoolParser.parse([page], kind: .timetable, digest: "fictional", name: "fictional.pdf")
            XCTAssertEqual(Set(result.lessons.filter { $0.names.subject == "架空科目W" }.map(\.className)), Set(owners), "\(top)-\(bottom)")
        }
        // The class name is not exactly at the middle of its row, the first class cell spans the header band, or the
        // parts of the dividing line differ slightly.
        for (label, band, other) in [(127.0, false, 142.0), (129, false, 142), (130, false, 142.2), (131, false, 142.2), (133, false, 142), (127, true, 142), (130, true, 141.8)] {
            var page = timetable()
            for i in page.glyphs.indices where page.glyphs[i].x < 100 && abs(page.glyphs[i].cy - 130) < 1 { page.glyphs[i].y += label - 130 }
            page.lines.removeAll { $0.horizontal && $0.y1 == 160 }
            page.lines += [h(160, 10, 180), h(160, 220, 900), h(142, 180, 200), h(other, 200, 220)]
            if band {
                page.lines.removeAll { $0.horizontal && $0.y1 == 100 }
                page.lines.append(h(100, 100, 900))
            }
            page.glyphs += text("架空科目W", x: 184, y: 181)
            let result = try PDFSchoolParser.parse([page], kind: .timetable, digest: "fictional", name: "fictional.pdf")
            XCTAssertEqual(Set(result.lessons.filter { $0.names.subject == "架空科目W" }.map(\.className)), ["1_ZZ", "2_YY"], "\(label) \(band) \(other)")
        }
        // Three of the four parts are a little nearer than the first one.
        var uneven = timetable()
        uneven.lines.removeAll { $0.horizontal && $0.y1 == 160 }
        uneven.lines += [h(160, 10, 180), h(160, 260, 900), h(142.5, 180, 200), h(143.4, 200, 260)]
        uneven.glyphs += text("架空科目W", x: 184, y: 181)
        let both = try PDFSchoolParser.parse([uneven], kind: .timetable, digest: "fictional", name: "fictional.pdf").lessons
            .filter { $0.names.subject == "架空科目W" }
        XCTAssertEqual(both.map(\.className).sorted(), ["1_ZZ", "1_ZZ", "2_YY", "2_YY"])
        XCTAssertEqual(Set(both.filter { $0.className == "1_ZZ" }.map(\.period)).count, 2)
        // In a low row the furthest part can be more than 10 points off.
        var low = timetable()
        low.lines.removeAll { $0.horizontal && [160, 220].contains($0.y1) }
        low.lines += [h(160, 10, 180), h(160, 260, 900), h(170.5, 180, 200), h(169.5, 200, 260), h(196)]
        low.glyphs.removeAll { $0.cy > 162 && $0.cy < 220 }
        low.glyphs += text("2", x: 30, y: 178) + text("YY", x: 70, y: 178) + text("架空科目W", x: 184, y: 135)
        XCTAssertEqual(try PDFSchoolParser.parse([low], kind: .timetable, digest: "fictional", name: "fictional.pdf").lessons
            .filter { $0.names.subject == "架空科目W" }.map(\.className).sorted(), ["1_ZZ", "1_ZZ", "2_YY", "2_YY"])
    }

    /// Shared lessons in rows of three equal parts can have the same line in most periods.
    func testSharedLessonsOfEqualPartsStayWhenMostPeriodsHaveTheirLine() throws {
        for right in [580.0, 620, 660, 740] {
            var page = timetable()
            page.lines.removeAll { $0.horizontal && $0.y1 == 160 }
            page.lines += [h(160, 10, 140), h(160, right, 900), h(120, 140, 180), h(140, 140, 180), h(180, 180, right), h(200, 180, right)]
            page.glyphs += text("架空科目A", x: 184, y: 140) + text("架空科目B", x: 144, y: 180)
            let lessons = try PDFSchoolParser.parse([page], kind: .timetable, digest: "fictional", name: "fictional.pdf").lessons
            for subject in ["架空科目A", "架空科目B"] {
                XCTAssertEqual(Set(lessons.filter { $0.names.subject == subject }.map(\.className)), ["1_ZZ", "2_YY"], "\(right) \(subject)")
            }
        }
    }

    /// The lower line of the table and the upper line of a note below it can be interrupted at the same place.
    func testANoteBelowAnInterruptedTableLineIsNoPartOfTheLastLesson() throws {
        for offset in [-2.0, 0, 2] {
            var page = timetable()
            page.lines.removeAll { ($0.horizontal && $0.y1 == 280) || ($0.vertical && $0.y1 == 100 && $0.x1 > 100 && $0.x1 < 900) }
            page.lines += (0..<19).map { v(140 + Double($0) * 40, 100, 220) }
            page.lines += [h(280, 10, 100), h(280 + offset, 100, 188.75), h(280 + offset, 191.25, 900), h(284, 100, 188.75), h(284, 191.25, 900), h(300, 100, 900), v(100, 280, 300), v(900, 280, 300)]
            page.glyphs += text("架空注記", x: 480, y: 292)
            let last = try PDFSchoolParser.parse([page], kind: .timetable, digest: "fictional", name: "fictional.pdf").lessons.filter { $0.className == "AI_3" }
            XCTAssertEqual(last.count, 40, "\(offset)")
            XCTAssertTrue(last.allSatisfy { $0.names == TimetableLessonNames(subject: "架空科目Z", teacher: "", room: "") }, "\(offset)")
        }
    }

    /// Periods whose line lies on the class line keep it although most periods share another one.
    func testEachPeriodKeepsItsOwnBoundary() {
        let columns = (0..<40).map { Double($0) * 10 + 5 }
        let mixed = PDFTimetableRowTop.boundary(near: 160, labelY: 190, columns: columns, lines: [h(160, 0, 80), h(174, 0, 10), h(168, 80, 400)])
        XCTAssertEqual(mixed, Array(repeating: 160, count: 8) + Array(repeating: 168, count: 32))
        // Two equal halves each keep their own line.
        let halves = PDFTimetableRowTop.boundary(near: 160, labelY: 190, columns: columns, lines: [h(160, 0, 200), h(168, 200, 400)])
        XCTAssertEqual(halves, Array(repeating: 160, count: 20) + Array(repeating: 168, count: 20))
        let most = PDFTimetableRowTop.boundary(near: 160, labelY: 190, columns: columns, lines: [h(160, 0, 240), h(168, 240, 400)])
        XCTAssertEqual(most, Array(repeating: 160, count: 24) + Array(repeating: 168, count: 16))
        // Without a line of their own, the remaining periods end on the class line of the others.
        let few = PDFTimetableRowTop.boundary(near: 160, labelY: 190, columns: columns, lines: [h(160, 0, 360)])
        XCTAssertEqual(few, Array(repeating: 160, count: 40))
        // A line which only 28 of the 40 periods have is still the one most periods share.
        let partial = PDFTimetableRowTop.boundary(near: 160, labelY: 130, columns: columns, lines: [h(168, 0, 280)])
        XCTAssertEqual(partial, Array(repeating: 168, count: 40))
        // Two lines at the same distance, or lines of few periods, do not decide.
        for lines in [[h(156, 0, 400), h(164, 0, 400)], [h(163, 0, 240), h(169, 0, 380)], [h(164, 0, 200)], []] {
            let undecided = PDFTimetableRowTop.boundary(near: 160, labelY: 190, columns: columns, lines: lines)
            XCTAssertEqual(undecided, Array(repeating: 160, count: 40))
        }
    }

    func testRulesOutsideTheClippedAreaAreNotVisible() {
        var clip = PDFRuleClip()
        func seen(_ rule: PDFRule) -> [Double]? { clip.visible(rule).map { [$0.x1, $0.y1, $0.x2, $0.y2] } }
        XCTAssertEqual(seen(v(900, 0, 5000)), [900, 0, 900, 5000])
        clip.intersect(left: 100, top: 100, right: 200, bottom: 160)
        XCTAssertNil(seen(v(220, 100, 160)))
        XCTAssertNil(seen(v(150, 170, 200)))
        XCTAssertNil(seen(h(90, 100, 200)))
        // The table's own rules lie on the edge of the area. Along its length a rule ends exactly at the area.
        XCTAssertEqual(seen(v(200, 100, 160)), [200, 100, 200, 160])
        XCTAssertEqual(seen(v(201, 100, 160)), [201, 100, 201, 160])
        XCTAssertEqual(seen(v(150, 0, 500)), [150, 100, 150, 160])
        XCTAssertEqual(seen(h(120, 0, 500)), [100, 120, 200, 120])
        // A wide line reaches into the area from outside; a line of unknown width is kept.
        XCTAssertNil(clip.visible(v(202, 100, 160), reach: 1.9))
        XCTAssertNotNil(clip.visible(v(202, 100, 160), reach: 3))
        XCTAssertEqual(clip.visible(v(900, 0, 5000), reach: .infinity)?.y2, 160)
        clip.intersect(left: 300, top: 0, right: 400, bottom: 500)
        XCTAssertNil(seen(h(120, 0, 500)))
        XCTAssertNil(clip.visible(h(120, 0, 500), reach: .infinity))
    }

    func testARowOfSmallSquaresIsADivider() {
        typealias Dot = PDFDottedRules.Dot
        func dot(_ x: Double, _ y: Double, _ width: Double = 0.6, _ height: Double = 0.6) -> Dot {
            Dot(left: x, top: y, right: x + width, bottom: y + height)
        }
        func column(_ count: Int, x: Double = 130, step: Double = 1.25) -> [Dot] { (0..<count).map { dot(x, 170 + Double($0) * step) } }
        func row(_ count: Int, y: Double = 170, step: Double = 1.25) -> [Dot] { (0..<count).map { dot(130 + Double($0) * step, y) } }
        func seen(_ shapes: [Dot]) -> [[Double]] {
            PDFDottedRules.rules(in: shapes).map { [$0.rule.x1, $0.rule.y1, $0.rule.x2, $0.rule.y2, $0.reach].map { ($0 * 100).rounded() / 100 } }
        }
        // The order of the squares does not matter, and the table's own thin boxes in the same fill are no squares.
        let grid = [Dot(left: 90, top: 170, right: 90.6, bottom: 350), Dot(left: 90, top: 170, right: 330, bottom: 170.6)]
        XCTAssertEqual(seen(grid + column(20).reversed()), [[130.3, 170, 130.3, 194.35, 0.3]])
        XCTAssertEqual(seen(row(20).reversed() + grid), [[130, 170.3, 154.35, 170.3, 0.3]])
        // A few squares, squares far apart, larger squares and small boxes which are no squares divide nothing.
        XCTAssertEqual(seen(column(8)).count, 1)
        XCTAssertEqual(seen(column(7)), [])
        XCTAssertEqual(seen(column(20, step: 1.8)).count, 1)
        XCTAssertEqual(seen((0..<21).map { dot(91.7 + Double($0) * 1.8, 192.2) }).count, 1)
        XCTAssertEqual(seen(column(20, step: 1.9)), [])
        XCTAssertEqual(seen((0..<20).map { dot(130, 170 + Double($0) * 4, 2.5, 2.5) }), [])
        XCTAssertEqual(seen((0..<20).map { dot(130, 170 + Double($0) * 2, 0.6, 1.2) }), [])
        // Two dividers on one line stay apart. Two crossing dividers are both read.
        XCTAssertEqual(seen(column(10) + (0..<10).map { dot(130, 200 + Double($0) * 1.25) }).map { [$0[1], $0[3]] }, [[170, 181.85], [200, 211.85]])
        XCTAssertEqual(seen(column(20) + (1..<20).map { dot(130 + Double($0) * 1.25, 180) }).count, 2)
        // Nothing is read when the limit of the work is reached.
        XCTAssertTrue(PDFDottedRules.rules(in: column(20), work: { false }).isEmpty)
    }

    func testOnlyADottedRowFromRuleToRuleDividesACell() {
        let table = [v(90, 100, 300), v(130, 100, 300), h(100, 90, 130), h(300, 90, 130)]
        func divides(_ rule: PDFRule) -> Bool { PDFDottedRules.dividers([(rule, 0.3)], in: table).count == 1 }
        XCTAssertTrue(divides(h(200, 90, 130)))
        XCTAssertTrue(divides(h(200, 91.8, 128.2)))
        XCTAssertTrue(divides(v(110, 101.8, 298.2)))
        // Under a text, from one side only, or beside the table.
        XCTAssertFalse(divides(h(200, 102, 117.6)))
        XCTAssertFalse(divides(h(200, 92.3, 127.7)))
        XCTAssertFalse(divides(h(200, 90, 120)))
        XCTAssertFalse(divides(h(200, 100, 130)))
        XCTAssertFalse(divides(v(110, 150, 300)))
        XCTAssertFalse(divides(h(310, 90, 130)))
        XCTAssertTrue(PDFDottedRules.dividers([(h(200, 90, 130), 0.3)], in: []).isEmpty)
        XCTAssertTrue(PDFDottedRules.dividers([(h(200, 90, 130), 0.3)], in: table, work: { false }).isEmpty)
        // Rows beside each other are shading, painted together or one by one. Dividers further apart, or on one line, are none.
        func rows(_ rules: [PDFRule]) -> Int { PDFDottedRules.dividers(rules.map { ($0, 0.3) }, in: table + [v(170, 100, 300)]).count }
        for count in [2, 3, 12] { XCTAssertEqual(rows((0..<count).map { h(200 + Double($0) * 1.25, 91, 129) }), 0, "\(count)") }
        XCTAssertEqual(rows([h(187.3, 91, 128.8), h(189.7, 91.6, 129.4)]), 0)
        XCTAssertEqual(rows((0..<3).map { v(110 + Double($0) * 1.25, 101, 299) }), 0)
        XCTAssertEqual(rows([h(200, 91, 129), h(210, 91, 129)]), 2)
        XCTAssertEqual(rows([h(192.5, 90.75, 130.1), h(195.5, 129.9, 169.25)]), 2)
        XCTAssertEqual(rows([h(200, 91, 129), h(200, 131, 169), h(201, 131, 169)]), 1)
    }

    func testStrict239RetainsFirstYearMarkerAndOriginalCoordinateContract() throws {
        var page = timetable()
        page.glyphs += text("2040年度",x:500,y:20)
        let result = try PDFSchoolParser.parse([page],kind:.timetable,digest:"fictional",name:"fictional.pdf")
        XCTAssertEqual(result.schoolYear,2032)
        XCTAssertEqual(result.lessons.count,8)
        XCTAssertThrowsError(try PDFSchoolParser.parseCertified([page],kind:.timetable,digest:"fictional",name:"fictional.pdf"))
        var shifted = timetable()
        for index in shifted.glyphs.indices { shifted.glyphs[index].x += 2000 }
        for index in shifted.lines.indices { shifted.lines[index].x1 += 2000; shifted.lines[index].x2 += 2000 }
        let shiftedResult = try PDFSchoolParser.parse([shifted],kind:.timetable,digest:"fictional",name:"fictional.pdf")
        XCTAssertEqual(shiftedResult.lessons.map(\.names),try PDFSchoolParser.parse([timetable()],kind:.timetable,digest:"fictional",name:"fictional.pdf").lessons.map(\.names))
        XCTAssertThrowsError(try PDFSchoolParser.parseCertified([shifted],kind:.timetable,digest:"fictional",name:"fictional.pdf"))
    }

    func testStrict239RestoresTrailingEmptyFieldsWithoutRoleCalibration() throws {
        let page = timetableReplacingParallelFields(["架空項目A","架空項目B"])
        let result = try PDFSchoolParser.parse([page],kind:.timetable,digest:"fictional",name:"fictional.pdf")
        let lesson = try XCTUnwrap(result.lessons.first { $0.className == "2_YY" && $0.period == 1 })
        XCTAssertEqual(lesson.names.subject,"架空項目A")
        XCTAssertEqual(lesson.names.teacher,"架空項目B")
        XCTAssertEqual(lesson.names.room,"")
        XCTAssertEqual(lesson.sourceText,"架空項目A\n架空項目B")
        XCTAssertNil(result.recovery)
    }

    func testRelativeTimetableOutsideViewportCannotBecomeStrictSuccess() {
        for shift in [-2000.0,2000.0] {
            var page = timetable()
            for index in page.glyphs.indices { page.glyphs[index].x += shift }
            for index in page.lines.indices { page.lines[index].x1 += shift; page.lines[index].x2 += shift }
            XCTAssertThrowsError(try parse([page],kind:.timetable)) { XCTAssertEqual(($0 as? PDFParseError)?.stage,.rasterInput) }
        }
    }
    func testTimetablePeriodsParallelLessonsAndEmptyRoom() throws {
        let result = try parse([timetable()], kind: .timetable)
        XCTAssertEqual(result.version, PDFAnalysis.currentVersion(for: .timetable))
        XCTAssertEqual(result.version, PDFAnalysis.parserVersion)
        XCTAssertEqual(result.schoolYear, 2032)
        XCTAssertEqual(result.term, "前期")
        XCTAssertEqual(result.lessons.count, 8)
        let parallel = result.lessons.filter { $0.className == "2_YY" }
        XCTAssertEqual(parallel.map(\.period), [1, 1, 2, 2])
        XCTAssertEqual(parallel.map(\.names.room), ["", "架空室Y", "", "架空室Y"])
        XCTAssertEqual(parallel.map(\.names.subject), ["架空X", "架空Y", "架空X", "架空Y"])
        XCTAssertTrue(parallel.allSatisfy { $0.names.roomFullName == nil && $0.sourceText.contains("・架空室Y") })
        XCTAssertEqual(result.lessons.filter { $0.className == "AI_3" }.map(\.weekday), [2, 2])
    }
    private func timetableReplacingParallelFields(_ fields: [String]) -> PDFPageLayout {
        var page = timetable()
        page.glyphs.removeAll { $0.x >= 100 && $0.x < 140 && $0.cy > 160 && $0.cy < 220 }
        for (index, value) in fields.enumerated() {
            page.glyphs += text(value, x: 104, y: 172 + Double(index) * 18, step: 2)
        }
        return page
    }
    func testTimetableRejectsUnalignedParallelEvidenceAcrossAnyTwoRoles() {
        let single = ["架空科目A", "架空教員A", "架空室A"]
        let paired = ["架空科目A・架空科目B", "架空教員A・架空教員B", "架空室A・架空室B"]
        for unchangedRole in 0..<3 {
            var fields = paired
            fields[unchangedRole] = single[unchangedRole]
            XCTAssertThrowsError(try parse([timetableReplacingParallelFields(fields)], kind: .timetable)) {
                XCTAssertEqual(($0 as? PDFParseError)?.code, .ambiguous)
                XCTAssertEqual(($0 as? PDFParseError)?.stage, .parallelLessons)
                XCTAssertEqual(($0 as? PDFParseError)?.cell?.classRow, 2)
            }
        }
    }
    func testTimetableKeepsOneCompoundRoleLiteralWithoutInventingParallelTuples() throws {
        let single = ["架空科目A", "架空教員A", "架空室A"]
        let compound = ["架空科目A・架空科目B", "架空教員A・架空教員B", "架空室A・架空室B"]
        for compoundRole in 0..<3 {
            var fields = single
            fields[compoundRole] = compound[compoundRole]
            let result = try parse([timetableReplacingParallelFields(fields)], kind: .timetable)
            let lessons = result.lessons.filter { $0.className == "2_YY" }
            XCTAssertEqual(lessons.map(\.period), [1, 2])
            XCTAssertEqual(lessons.map(\.names.subject), Array(repeating: fields[0], count: 2))
            XCTAssertEqual(lessons.map(\.names.teacher), Array(repeating: fields[1], count: 2))
            XCTAssertEqual(lessons.map(\.names.room), Array(repeating: fields[2], count: 2))
        }
    }
    func testTimetableRoomCollapsesOnlyRepeatedHalfwidthVoicingMarks() throws {
        var page = timetable()
        page.glyphs.removeAll { $0.x >= 100 && $0.x < 140 && $0.cy > 100 && $0.cy < 160 }
        page.glyphs += text("架空科目ｶﾞﾞ", x: 104, y: 112)
        page.glyphs += text("架空担当ﾊﾟﾟ", x: 104, y: 130)
        page.glyphs += text("架空室ｶﾞﾞとﾊﾟﾟ", x: 104, y: 148)
        let parsed = try parse([page], kind: .timetable)
        let lesson = try XCTUnwrap(parsed.lessons.first { $0.className == "1_ZZ" })
        XCTAssertEqual(lesson.names.subject, "架空科目ｶﾞﾞ")
        XCTAssertEqual(lesson.names.teacher, "架空担当ﾊﾟﾟ")
        XCTAssertEqual(lesson.names.room, "架空室ｶﾞとﾊﾟ")
        XCTAssertEqual(lesson.sourceText, "架空科目ｶﾞﾞ\n架空担当ﾊﾟﾟ\n架空室ｶﾞﾞとﾊﾟﾟ")

        for (input, expected) in [
            ("架空室ｶﾞﾞﾞ", "架空室ｶﾞ"),
            ("架空室ﾊﾟﾟ", "架空室ﾊﾟ"),
            ("架空室ﾞﾞ", "架空室ﾞﾞ"),
            ("架空室ｶﾞﾟﾟ", "架空室ｶﾞﾟﾟ"),
            ("架空室ｶﾞXﾞﾞ", "架空室ｶﾞXﾞﾞ"),
            ("架空室か\u{3099}\u{3099}", "架空室か\u{3099}\u{3099}"),
        ] {
            XCTAssertEqual(PDFTimetableRoomText.collapsingRepeatedVoicingMarks(input), expected)
        }
    }
    func testMixedHeightTimetableLinesKeepEstablishedVerticalOrder() throws {
        let expected = ["架空科目A", "架空教員B", "架空教室C"]
        for split in [false, true] {
            var page = timetable()
            page.glyphs.removeAll { $0.x >= 100 && $0.x < 140 && $0.cy > 100 && $0.cy < 160 }
            // Centres establish subject/teacher/room order. The teacher's tall
            // font bounds begin above the subject without changing that order.
            for (row, value) in expected.enumerated() {
                let top = [114.0, 110.0, 142.0][row]
                let height = [4.0, 30.0, 6.0][row]
                for (index, character) in value.enumerated() {
                    page.glyphs.append(PDFGlyph(text: String(character), x: 104 + Double(index) * 4,
                        y: top, width: 4, height: height,
                        sourceLine: row * 10 + (split && index >= 2 ? 1 : 0),
                        sourceOrder: row * 100 + index))
                }
            }
            let cell = PDFBox(left: 100, top: 100, right: 140, bottom: 160)
            XCTAssertEqual(try PDF239Grid(page: page).timetableText(cell), expected)
            XCTAssertEqual(try PDFGrid(page: page).timetableText(cell), expected)
            let analyses = [
                try PDFSchoolParser.parse([page], kind: .timetable, digest: "fictional", name: "fictional.pdf"),
                try PDFSchoolParser.parseCertified([page], kind: .timetable, digest: "fictional", name: "fictional.pdf"),
            ]
            for analysis in analyses {
                let lesson = try XCTUnwrap(analysis.lessons.first { $0.className == "1_ZZ" && $0.period == 1 })
                XCTAssertEqual(lesson.names.subject, expected[0])
                XCTAssertEqual(lesson.names.teacher, expected[1])
                XCTAssertEqual(lesson.names.room, expected[2])
                XCTAssertEqual(lesson.sourceText, expected.joined(separator: "\n"))
            }
        }
    }

    func testSourceOrderKeepsMixedSizeLessonNamesAndMetadataSeparate() throws {
        var page = timetable()
        page.glyphs.removeAll { $0.x >= 100 && $0.x < 140 && $0.cy > 100 && $0.cy < 160 }
        // Same glyph centres / different heights can occur in selection bounds.
        // These fictional rows have their own reading order, unrelated to school data.
        for (row, value) in ["架空αQⅣ", "架空担当R", "架空部屋S"].enumerated() {
            for (i, character) in value.enumerated() {
                page.glyphs.append(PDFGlyph(text: String(character), x: 109, y: 110 + Double(row) * 1.5,
                    width: 5, height: i % 2 == 0 ? 7 : 3, sourceLine: row, sourceOrder: (2 - row) * 100 + i))
            }
        }
        let result = try parse([page], kind: .timetable)
        let lesson = try XCTUnwrap(result.lessons.first { $0.className == "1_ZZ" })
        XCTAssertEqual(lesson.names.subject, "架空αQⅣ")
        XCTAssertEqual(lesson.names.teacher, "架空担当R")
        XCTAssertEqual(lesson.names.room, "架空部屋S")
        XCTAssertEqual(lesson.sourceText, "架空αQⅣ\n架空担当R\n架空部屋S")
    }
    func testTimetableJoinsAlignedNonoverlappingLineFragments() throws {
        var page = timetable()
        page.glyphs.removeAll { $0.x >= 100 && $0.x < 140 && $0.cy > 100 && $0.cy < 160 }
        for (row, value) in ["架空科目Q", "架空教員R", "架空部屋S"].enumerated() {
            for (i, character) in value.enumerated() {
                page.glyphs.append(PDFGlyph(text: String(character), x: 104 + Double(i) * 4,
                    y: 108 + Double(row) * 18, width: 4, height: 6,
                    sourceLine: row * 10 + (i < 2 ? 0 : 1), sourceOrder: (2 - row) * 100 + i))
            }
        }
        let parsed = try parse([page], kind: .timetable)
        let lesson = try XCTUnwrap(parsed.lessons.first { $0.className == "1_ZZ" })
        XCTAssertEqual(lesson.names.subject, "架空科目Q")
        XCTAssertEqual(lesson.names.teacher, "架空教員R")
        XCTAssertEqual(lesson.names.room, "架空部屋S")
    }
    func testTimetableFragmentsDoNotMergeOverlapsOrNearbyDifferentLines() throws {
        let box = PDFBox(left: 0, top: 0, right: 100, bottom: 100)
        let left = PDFGlyph(text: "架空", x: 10, y: 10, width: 8, height: 6, sourceLine: 0, sourceOrder: 2)
        var right = PDFGlyph(text: "Q", x: 19, y: 10, width: 4, height: 6, sourceLine: 1, sourceOrder: 1)
        func layout(_ glyphs: [PDFGlyph]) -> PDFGrid {
            PDFGrid(page: PDFPageLayout(width: 100, height: 100, glyphs: glyphs, lines: []))
        }
        XCTAssertEqual(try layout([right, left]).timetableText(box), ["架空Q"])
        // Calendar extraction keeps the two native lines; coalescing is timetable-only.
        XCTAssertEqual(try layout([right, left]).text(box).count, 2)
        right.x = 12
        XCTAssertThrowsError(try layout([left, right]).timetableText(box)) {
            XCTAssertEqual(($0 as? PDFParseError)?.stage, .fragmentOverlap)
        }
        right.x = 19; right.y = 11.2
        XCTAssertEqual(try layout([right, left]).timetableText(box), ["架空", "Q"])
        right.y = 10; right.height = 4
        XCTAssertEqual(try layout([right, left]).timetableText(box).count, 2)
    }
    func testTimetableBoundaryOverhangRequiresForwardTextAndGeometry() throws {
        var page = timetable()
        page.glyphs.removeAll { $0.x >= 100 && $0.x < 140 && $0.cy > 100 && $0.cy < 160 }
        for (row, value) in ["架空科目Q", "架空教員R", "架空部屋S"].enumerated() {
            for (i, character) in value.enumerated() {
                page.glyphs.append(PDFGlyph(text: String(character), x: 104 + Double(i) * 4,
                    y: 108 + Double(row) * 18, width: 5, height: 6,
                    sourceLine: row * 10 + (i < 3 ? 0 : 1), sourceOrder: row * 100 + i))
            }
        }
        let result = try parse([page], kind: .timetable)
        let lesson = try XCTUnwrap(result.lessons.first { $0.className == "1_ZZ" })
        XCTAssertEqual(lesson.names.subject, "架空科目Q")
        XCTAssertEqual(lesson.names.teacher, "架空教員R")
        XCTAssertEqual(lesson.names.room, "架空部屋S")

        // The same rectangles do not authorize overriding a contrary reading order.
        for index in page.glyphs.indices where page.glyphs[index].sourceLine == 0 {
            page.glyphs[index].sourceOrder! += 10
        }
        XCTAssertThrowsError(try parse([page], kind: .timetable)) {
            XCTAssertEqual(($0 as? PDFParseError)?.stage, .fragmentOverlap)
            XCTAssertEqual(($0 as? PDFParseError)?.cell?.classRow, 1)
        }
    }
    func testCharacterBoundsKeepNeighbouringCellsOutOfTimetable() throws {
        var page = timetable()
        page.glyphs.removeAll { $0.x >= 100 && $0.x < 140 && $0.cy > 100 && $0.cy < 160 }
        // The independent single-line cell uses another complete reference's
        // baseline; it must not depend on this target cell's deliberate offsets.
        page.glyphs += text("架空担当Z", x: 264, y: 250)
        page.glyphs += text("架空教室Z", x: 264, y: 268)
        for (line,value,y) in [(98,"架空隣科目",112.0),(100,"架空隣教室",148.0)] {
            page.glyphs += text(value,x:144,y:y).enumerated().map { index,glyph in
                var g = glyph; g.sourceLine = line; g.sourceOrder = line*100+index; return g
            }
        }
        var actual: [CGRect] = []
        var selections: [CGRect] = []
        var content: [(String, Int)] = []
        for (row, value) in ["架空科目M", "架空教員N", "架空部屋O"].enumerated() {
            for (i, character) in value.enumerated() {
                let rect = CGRect(x: 104 + i * 4, y: 108 + row * 18, width: 4, height: 6)
                actual.append(rect)
                selections.append(rect)
                content.append((String(character), row))
            }
        }
        // Independently invented adjacent-cell character and a wide highlight.
        // The highlight centre falls in the teacher cell, but the character does not.
        actual.append(CGRect(x: 148, y: 126, width: 4, height: 6))
        selections.append(CGRect(x: 87, y: 126, width: 86, height: 6))
        content.append(("隣", 99))
        func layout(_ bounds: [CGRect]) throws -> PDFPageLayout {
            var result = page
            for (index, entry) in content.enumerated() {
                let rect = try PDFCharacterGeometry.bounds(for: NSRange(location: index, length: 1), count: content.count) { bounds[$0] }
                result.glyphs.append(PDFGlyph(text: entry.0, x: rect.minX, y: rect.minY, width: rect.width, height: rect.height,
                    sourceLine: entry.1, sourceOrder: index))
            }
            return result
        }
        XCTAssertThrowsError(try parse([layout(selections)], kind: .timetable)) {
            XCTAssertEqual(($0 as? PDFParseError)?.stage, .fragmentOverlap)
        }
        let result = try parse([layout(actual)], kind: .timetable)
        let lesson = try XCTUnwrap(result.lessons.first { $0.className == "1_ZZ" && $0.period == 1 })
        XCTAssertEqual(lesson.names.subject, "架空科目M")
        XCTAssertEqual(lesson.names.teacher, "架空教員N")
        XCTAssertEqual(lesson.names.room, "架空部屋O")
        XCTAssertFalse(lesson.sourceText.contains("隣"))
    }
    func testCharacterGeometryValidatesUTF16RangesAndDoesNotDropInvalidBounds() throws {
        let text = "Aか\u{3099}B" as NSString
        let range = text.rangeOfComposedCharacterSequence(at: 1)
        XCTAssertEqual(range, NSRange(location: 1, length: 2))
        var indices: [Int] = []
        let bounds = try PDFCharacterGeometry.bounds(for: range, count: text.length) { index in
            indices.append(index)
            return index == 1 ? CGRect(x: 10, y: 20, width: 5, height: 8) : CGRect(x: 14, y: 25, width: 2, height: 4)
        }
        XCTAssertEqual(indices, [1, 2])
        XCTAssertEqual(bounds, CGRect(x: 10, y: 20, width: 6, height: 9))
        for bad in [NSRange(location: NSNotFound, length: 1), NSRange(location: 1, length: Int.max),
                    NSRange(location: 4, length: 1), NSRange(location: 0, length: 0)] {
            XCTAssertThrowsError(try PDFCharacterGeometry.bounds(for: bad, count: text.length) { _ in
                XCTFail("Out-of-range access"); return .zero
            })
        }
        for bad in [CGRect.null, CGRect.zero, CGRect.infinite] {
            XCTAssertThrowsError(try PDFCharacterGeometry.bounds(for: range, count: text.length) { index in
                index == 1 ? CGRect(x: 10, y: 20, width: 5, height: 8) : bad
            }) {
                XCTAssertEqual(($0 as? PDFParseError)?.stage, .characterMapping)
            }
        }
    }
    func testRemovingDisplayBreaksPreservesStoredLessonFields() throws {
        let source = "架空\r\n科目Q\n架空教員R\u{2028}架空部屋S"
        let lesson = PDFLesson(className: "1_ZZ", weekday: 2, period: 5,
            names: TimetableLessonNames(subject: "架空\r\n科目Q", teacher: "架空教員R", room: "架空部屋S"),
            sourceText: source, page: 1)
        XCTAssertEqual(PDFDisplayText.continuous(lesson.sourceText), "架空科目Q架空教員R架空部屋S")
        XCTAssertEqual(PDFDisplayText.continuous(lesson.names.subject), "架空科目Q")
        XCTAssertEqual(lesson.sourceText, source)
        let restored = try JSONDecoder().decode(PDFLesson.self, from: JSONEncoder().encode(lesson))
        XCTAssertEqual(restored, lesson)
    }
    func testAmbiguousSourceOrderStopsInsteadOfFallingBackToCoordinates() throws {
        let a = PDFGlyph(text: "架", x: 10, y: 10, width: 5, height: 6, sourceLine: 0, sourceOrder: 1)
        var b = a; b.text = "空"
        XCTAssertThrowsError(try PDFGrid.contentRows([a, b]))
        b.sourceOrder = nil
        XCTAssertThrowsError(try PDFGrid.contentRows([a, b]))
        b.sourceOrder = 2; b.sourceLine = nil
        XCTAssertThrowsError(try PDFGrid.contentRows([a, b]))
    }
    func testDamagedClassAndUnalignedParallelFieldsStopWholeTable() throws {
        var damaged = timetable()
        let label = try XCTUnwrap(damaged.glyphs.firstIndex { $0.cx > 50 && $0.cx < 100 && $0.text == "Y" })
        damaged.glyphs[label].text = "?"
        XCTAssertThrowsError(try parse([damaged], kind: .timetable))
        var parallel = timetable()
        parallel.glyphs.removeAll { $0.cy == 208 && $0.text == "・" }
        XCTAssertThrowsError(try parse([parallel], kind: .timetable))
    }
}

extension PDFParsingTests {
    func testFirstYearPDFClassAssignmentUsesOnlyTheUnconvertedRawSubject() throws {
        let cases: [(String,String)] = [
            ("架空科目（CN）","1_CN"),("CN架空CN","1_CN"),("架空IT演習","1_IT"),
            ("架空科目 ES","1_ES"),("架空CN／IT","1_1"),("CN ES IT","1_1"),
            ("架空科目","1_1"),("架空 DESIGN","1_1"),("架空科目 it","1_1")]
        for (subject, expected) in cases {
            for source in ["1_1","1_2","1_3","2_CN","AI_1"] {
                let original = PDFLesson(className:source,weekday:1,period:1,
                    names:TimetableLessonNames(subject:subject,teacher:"架空CN",room:"架空IT",subjectFullName:"架空正式ES"),
                    sourceText:subject+"\n架空CN\n架空IT",page:1)
                let moved = PDFClassAssignment.assign(original)
                XCTAssertEqual(moved.className,source.hasPrefix("1_") && expected != "1_1" ? expected:source)
                XCTAssertEqual(moved.names,original.names); XCTAssertEqual(moved.sourceText,original.sourceText)
                XCTAssertEqual(PDFClassAssignment.assign(moved),moved)
                XCTAssertEqual(moved.sourceClassName,moved.className == source ? nil:source)
            }
        }
        var page = timetable()
        let index = try XCTUnwrap(page.glyphs.firstIndex { $0.x == 104 && $0.y == 109 })
        page.glyphs[index].text += "（CN）"
        for parse in [PDFSchoolParser.parse, PDFSchoolParser.parseCertified] {
            let result = try parse([page],.timetable,"fictional","fictional.pdf",{})
            let first = try XCTUnwrap(result.lessons.first { $0.weekday == 1 && $0.period == 1 })
            XCTAssertEqual(first.className,"1_CN"); XCTAssertEqual(first.sourceClassName,"1_ZZ")
            XCTAssertTrue(first.names.subject.contains("CN"))
        }
    }
}
