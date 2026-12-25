import Foundation
import XCTest
import ZIPFoundation
import GRDB
@testable import TakupokeParsing

extension SpecialScheduleTests {
    func returnPageWithMergedClassHeader(includeHeadings: Bool = true, repeatedDays: Bool = true,
                                        fullSeparator: Bool = true, centerOnlySeparator: Bool = false) -> PDFPageLayout {
        // Extend an existing independently fictional table, not a transformed
        // or renamed school document. The class cell begins ABOVE this band.
        var page = returnPageWithSplitCell()
        page.lines = page.lines.map { rule in
            guard rule.horizontal, rule.y1 == 120 else { return rule }
            return PDFRule(x1:centerOnlySeparator ? 152 : 140,y1:120,
                x2:centerOnlySeparator ? 1712 : (fullSeparator ? 1740 : 460),y2:120)
        }
        page.lines.append(PDFRule(x1:0,y1:110,x2:1740,y2:110))
        func write(_ value: String, x: Double, y: Double) {
            for (i,c) in value.enumerated() {
                page.glyphs.append(PDFGlyph(text:String(c),x:x+Double(i)*3,y:y,width:3,height:3))
            }
        }
        if includeHeadings {
            write("3ｺﾏ",x:230,y:113); write("4コマ目",x:270,y:113)
            if repeatedDays { write("2コマ(仮想注記)",x:590,y:113) }
        }
        write("架空追加科目",x:266,y:125)
        write("架空追加教員",x:266,y:132)
        write("架空追加教室",x:266,y:139)
        return page
    }

    func returnPageWithColumnHeadings(_ heading: String = "4ｺﾏ",
                                      includeHeadings: Bool = true) -> PDFPageLayout {
        var page = returnPageWithSplitCell()
        // An independently drawn header band; its rule stops at periods 3/4.
        // The class-column border still establishes the body starting at y=120.
        page.lines.append(PDFRule(x1: 110, y1: 110, x2: 1740, y2: 110))
        page.lines = page.lines.flatMap { rule -> [PDFRule] in
            guard rule.horizontal, rule.y1 == 120 else { return [rule] }
            return [PDFRule(x1: rule.x1, y1: 120, x2: 220, y2: 120),
                    PDFRule(x1: 300, y1: 120, x2: rule.x2, y2: 120)]
        }
        func write(_ text: String, x: Double, y: Double, height: Double = 3) {
            for (offset, character) in text.enumerated() {
                page.glyphs.append(PDFGlyph(text: String(character), x: x + Double(offset) * 3,
                    y: y, width: 3, height: height))
            }
        }
        if includeHeadings {
            write("3ｺﾏ", x: 232, y: 113)
            write(heading, x: 272, y: 113)
        }
        write("架空科目L", x: 266, y: 126)
        write("架空教員L", x: 266, y: 133)
        write("架空教室L", x: 266, y: 140)
        return page
    }

    /// Independently authored small tables, unrelated to any school document.
    func flexibleExamPage(_ classes: [String], days: [Int], declaredPages: Int? = nil,
                          dateLabels: [String]? = nil) -> PDFPageLayout {
        var glyphs: [PDFGlyph] = [], lines: [PDFRule] = []
        var line = 0, order = 0
        func write(_ text: String, _ x: Double, _ y: Double) {
            for (i,c) in text.enumerated() {
                glyphs.append(PDFGlyph(text:String(c),x:x+Double(i)*3,y:y,width:3,height:4,sourceLine:line,sourceOrder:order))
                order += 1
            }
            line += 1
        }
        write("令和8年度 試験時間割",20,20)
        if let declaredPages { write("全\(declaredPages)ページ",20,36) }
        for (column, cls) in classes.enumerated() {
            write(cls,170+Double(column)*240,110)
            for period in 0..<6 { write(String(period+1),108+Double(column*6+period)*40,150) }
        }
        let bottom = 170+Double(days.count)*45, right = 90+Double(classes.count)*240
        for i in 0...classes.count*6 { let x=90+Double(i)*40; lines.append(PDFRule(x1:x,y1:170,x2:x,y2:bottom)) }
        lines.append(PDFRule(x1:0,y1:170,x2:0,y2:bottom))
        for i in 0...days.count { let y=170+Double(i)*45; lines.append(PDFRule(x1:0,y1:y,x2:right,y2:y)) }
        for (row,day) in days.enumerated() {
            let y=182+Double(row)*45
            write(dateLabels?[row] ?? "4月\(day)日",12,y)
            for column in classes.indices {
                let x=94+Double(column)*240
                write("架空科目甲",x,y); write("架空教員乙",x,y+9); write("架空教室丙",x,y+18)
            }
        }
        for p in 1...6 { write("\(p)時限目\(p+7):00~\(p+7):40",20,480+Double(p)*16) }
        return PDFPageLayout(width:max(850,right+20),height:650,glyphs:glyphs,lines:lines)
    }

    func examPage(_ number: Int, omitLastTime: Bool = false,
                          mergedFirstTwo: Bool = false,
                          metadataOnFirstCell: Bool = false, timingOverride: [String]? = nil,
                          separateContinuousExam: Bool = false) -> PDFPageLayout {
        var glyphs: [PDFGlyph] = []
        var lines: [PDFRule] = []
        var sourceLine = 0
        var order = 0
        func write(_ value: String, x: Double, y: Double, step: Double = 4, height: Double = 8) {
            for (index, character) in value.enumerated() {
                glyphs.append(PDFGlyph(text: String(character), x: x + Double(index) * step,
                                       y: y, width: step, height: height,
                                       sourceLine: sourceLine, sourceOrder: order))
                order += 1
            }
            sourceLine += 1
        }
        let columns = number == 6 ? 2 : 3
        let labels: [String]
        switch number {
        case 1: labels = ["1-1", "1-2", "1-3"]
        case 2: labels = ["2-CN", "2-ES", "2-IT"]
        case 3: labels = ["3-CN", "3-ES", "3-IT"]
        case 4: labels = ["4-CN", "4-ES", "4-IT"]
        case 5: labels = ["5-CN", "5-ES", "5-IT"]
        default: labels = ["1年", "2年"]
        }
        write("令和8年度 試験時間割", x: 20, y: 20)
        for column in 0..<columns {
            write(labels[column], x: 200 + Double(column) * 240, y: 70)
            for period in 0..<6 {
                write("\(period + 1)", x: 118 + Double(column * 6 + period) * 40, y: 100)
            }
        }
        for index in 0...columns * 6 {
            let x = 100 + Double(index) * 40
            lines.append(PDFRule(x1: x, y1: mergedFirstTwo && index == 1 ? 150 : 110,
                                 x2: x, y2: 310))
        }
        lines.append(PDFRule(x1: 0, y1: 110, x2: 0, y2: 310))
        for index in 0...5 {
            let y = 110 + Double(index) * 40
            lines.append(PDFRule(x1: 0, y1: y, x2: 100 + Double(columns * 6) * 40, y2: y))
        }
        for index in 0..<5 {
            write("4月\(index + 1)日", x: 16, y: 126 + Double(index) * 40)
            for column in 0..<columns {
                if separateContinuousExam, number == 1, index == 0, column == 0 {
                    for x in [146.0, 186.0] {
                        write("架空科目A", x: x, y: 126, step: 6)
                        write("架空教員A", x: x, y: 136, step: 5)
                        write("架空教室A", x: x, y: 145, step: 5, height: 4)
                    }
                    continue
                }
                write("架空科目A", x: 106 + Double(column) * 240,
                      y: 126 + Double(index) * 40, step: 6)
            }
            if index == 0 && !(separateContinuousExam && number == 1) {
                write("架空教員A", x: 106, y: 136, step: 5)
                write("架空教室A", x: 106, y: 145, step: 5, height: 4)
            }
        }
        let times = timingOverride ?? ["8:50~9:35", "9:50~10:35", "10:50~11:35",
                     "11:50~12:35", "13:20~14:05", "14:20~15:05"]
        for (index, time) in times.enumerated() where !omitLastTime || index != 5 {
            write("\(index + 1)時限目\(time)", x: 20, y: 470 + Double(index) * 15)
        }
        write(separateContinuousExam ? "2・3時限連続9:20~10:40" : "1・2時限連続8:50~10:20", x: 300, y: 470)
        return PDFPageLayout(width: 850, height: 600, glyphs: glyphs, lines: lines)
    }

    /// Independently vary a fictional table's row heights and merge its grade
    /// column. One class is closer to the next grade's title than to its own.
    func returnPageWithUnevenGradeBands() -> PDFPageLayout {
        var page = returnPageWithSplitCell()
        for index in page.glyphs.indices where page.glyphs[index].x < 60 && page.glyphs[index].y == 532 {
            page.glyphs[index].y -= 25
        }
        for (row, subject) in [(14, "架空科目甲"), (15, "架空科目乙"), (16, "架空科目丙")] {
            for (offset, text) in [(0, subject), (6, "架空教員"), (11, "架空教室")] {
                page.glyphs.append(PDFGlyph(text: text, x: 150, y: 130 + Double(row * 25 + offset), width: 18, height: 4))
            }
        }
        let gradeEdges = Set([0, 3, 6, 9, 12, 15, 17].map { 120 + Double($0) * 25 })
        for index in page.lines.indices where page.lines[index].horizontal && page.lines[index].x1 == 0 {
            if !gradeEdges.contains(page.lines[index].y1) { page.lines[index].x1 = 110 }
        }
        func stretch(_ y: Double) -> Double {
            y + min(25, max(0, y - 445))
        }
        for index in page.lines.indices {
            page.lines[index].y1 = stretch(page.lines[index].y1)
            page.lines[index].y2 = stretch(page.lines[index].y2)
        }
        for index in page.glyphs.indices {
            let y = page.glyphs[index].y
            page.glyphs[index].height = stretch(y + page.glyphs[index].height) - stretch(y)
            page.glyphs[index].y = stretch(y)
        }
        return page
    }

    func returnPageWithSplitCell(timingOverride: [String]? = nil, dateDays: [Int] = [1,2,3,4,5]) -> PDFPageLayout {
        var glyphs: [PDFGlyph] = []
        var lines: [PDFRule] = []
        func write(_ value: String, x: Double, y: Double, step: Double = 4, height: Double = 4) {
            for (index, character) in value.enumerated() {
                glyphs.append(PDFGlyph(text: String(character), x: x + Double(index) * step,
                                       y: y, width: step, height: height))
            }
        }
        write("令和8年度 試験返却時間割", x: 20, y: 20)
        for day in 0..<5 {
            write("4/\(dateDays[day])", x: 150 + Double(day * 8) * 40, y: 70)
            for period in 0..<8 {
                write("\(period + 1)", x: 150 + Double(day * 8 + period) * 40, y: 100)
            }
        }
        let classGroups: [(String, [String])] = [
            ("1", ["1", "2", "3"]), ("2", ["CN", "ES", "IT"]),
            ("3", ["CN", "ES", "IT"]), ("4", ["CN", "ES", "IT"]),
            ("5", ["CN", "ES", "IT"]), ("AI", ["1", "2"]),
        ]
        var rowIndex = 0
        for (grade, classes) in classGroups {
            write(grade, x: 30, y: 132 + Double(rowIndex + classes.count / 2) * 25)
            for className in classes {
                write(className, x: 124, y: 132 + Double(rowIndex) * 25)
                rowIndex += 1
            }
        }
        for index in 0...40 {
            let x = 140 + Double(index) * 40
            lines.append(PDFRule(x1: x, y1: index == 5 || index == 13 ? 145 : 110,
                                 x2: x, y2: 545))
        }
        lines.append(PDFRule(x1: 110, y1: 110, x2: 110, y2: 545))
        for index in 0...17 {
            let y = 120 + Double(index) * 25
            lines.append(PDFRule(x1: 0, y1: y, x2: 1740, y2: y))
        }
        // Two independent lessons in the same 3-IT period cell, divided by a
        // short horizontal rule. Names are fictional and unrelated to the PDF.
        lines.append(PDFRule(x1: 220, y1: 332.5, x2: 260, y2: 332.5))
        write("架空科目A", x: 222, y: 322, step: 3)
        write("架空教員A", x: 222, y: 327, step: 3)
        write("架空科目B", x: 222, y: 335, step: 3)
        write("架空教員B", x: 222, y: 340, step: 3)
        lines.append(PDFRule(x1: 260, y1: 332.5, x2: 300, y2: 332.5))
        write("架空基準科目H", x: 262, y: 322, step: 3)
        write("架空基準教員H", x: 262, y: 327, step: 3)
        write("架空基準教室H", x: 262, y: 331.4, step: 3, height: 0.8)
        write("架空基準科目I", x: 262, y: 335, step: 3)
        write("架空基準教員I", x: 262, y: 340, step: 3)
        write("架空基準教室I", x: 262, y: 344, step: 3, height: 0.6)
        write("架空基準教員J", x: 502, y: 327, step: 3)
        write("架空基準教室J", x: 502, y: 337, step: 3)
        write("架空科目C", x: 502, y: 322, step: 3)
        write("架空科目D", x: 302, y: 130, step: 3)
        write("架空基準教員K", x: 342, y: 136, step: 3)
        write("架空基準教室K", x: 342, y: 141, step: 3)
        write("架空基準科目K", x: 342, y: 130, step: 3)
        write("架空科目E", x: 622, y: 130, step: 3)
        write("4月\(dateDays[0])日の時間割は以下のとおりです。", x: 1300, y: 650)
        write("4月\(dateDays[1])日~\(dateDays[4])日は通常の授業日どおりの授業時間です。", x: 1300, y: 670)
        let times = timingOverride ?? ["7:00~7:40", "7:50~8:30", "8:40~9:20", "9:30~10:10",
                     "10:30~11:10", "11:10~11:50", "12:00~12:40", "12:40~13:20"]
        for (index, time) in times.enumerated() {
            write("\(index + 1)時限目\(time)", x: 20, y: 760 + Double(index + 1) * 15)
        }
        return PDFPageLayout(width: 1800, height: 1000, glyphs: glyphs, lines: lines)
    }

    struct DividedClassCell {
        enum Border { case complete, incomplete, bothSides }
        var row: Int
        var labelBelow: Bool
        var border = Border.complete
    }

    /// Divides the class cell of one row and its first period. The other periods stay undivided, except with `bothSides`,
    /// where the dividing rule crosses the whole table and leaves a row of its own without a class.
    func returnPage(dividing part: DividedClassCell) -> PDFPageLayout {
        var page = returnPageWithSplitCell()
        let top = 120 + Double(part.row) * 25, middle = top + 25
        func stretch(_ y: Double) -> Double { y >= middle ? y + 25 : y }
        for index in page.glyphs.indices {
            let glyph = page.glyphs[index]
            let isLabel = glyph.x >= 110 && glyph.x < 140 && glyph.y == top + 12
            page.glyphs[index].y = isLabel && part.labelBelow ? glyph.y + 25 : stretch(glyph.y)
        }
        let border = part.labelBelow ? top : middle + 25
        page.lines = page.lines.flatMap { line -> [PDFRule] in
            var line = line
            line.y1 = stretch(line.y1); line.y2 = stretch(line.y2)
            guard line.horizontal, line.y1 == border, line.x1 == 0 else { return [line] }
            // Exported borders are interrupted between the days.
            var left = line, right = line
            left.x2 = 458; right.x1 = part.border == .incomplete ? 500 : 462
            return [left, right]
        }
        page.lines.append(PDFRule(x1: 110, y1: middle, x2: part.border == .bothSides ? 1740 : 180, y2: middle))
        for (text, y) in [("架空上段科目", top + 5), ("架空下段科目", middle + 5)] {
            for (index, character) in text.enumerated() {
                page.glyphs.append(PDFGlyph(text: String(character), x: 142 + Double(index) * 3, y: y, width: 3, height: 4))
            }
        }
        return page
    }
}
