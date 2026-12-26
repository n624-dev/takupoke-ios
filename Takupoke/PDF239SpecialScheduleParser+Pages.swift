// Strict parsing contract from 239.1 (bfc599fd5a552ced0c140497c703199547c30fd4).
// Return-only: separate column headings from class-table content.
// Exam scope is discovered from headers and ruled rows; no recovery proof is implied.
import Foundation

extension PDF239SpecialScheduleParser {
    /// Spreadsheet exporters often draw one top edge per cell, not one path
    /// across the entire table. Sweep aligned rule segments over period centres.
    static func examBodyTop(_ page: PDFPageLayout, periods: [PDFGlyph]) -> Double? {
        guard let first=periods.first else { return nil }
        let rules=page.lines.filter { $0.horizontal && $0.y1 > first.cy }.sorted { $0.y1 < $1.y1 }
        var start=0
        while start < rules.count {
            let y=rules[start].y1
            var end=start+1
            while end < rules.count && rules[end].y1-y <= 0.8 { end += 1 }
            var column=0
            for rule in rules[start..<end].sorted(by:{ $0.x1 < $1.x1 }) {
                if column == periods.count { break }
                if rule.x1-0.8 > periods[column].cx { break }
                while column < periods.count && rule.x1-0.8 <= periods[column].cx && periods[column].cx <= rule.x2+0.8 { column += 1 }
            }
            if column == periods.count { return y }
            start=end
        }
        return nil
    }

    static func examRowsReachBoundaries(_ page: PDFPageLayout, periods: [PDFGlyph], rows: [PDFBox]) -> Bool {
        guard periods.count >= 6, let first=rows.first, let last=rows.last,
              let top=examBodyTop(page,periods:periods) else { return false }
        var bottom=first.top
        for rule in page.lines.filter({ $0.vertical && abs($0.x1-first.right)<0.8 }).sorted(by:{ $0.y1 < $1.y1 }) {
            if rule.y1 <= bottom+0.8 && rule.y2 > bottom { bottom=rule.y2 }
        }
        return (abs(first.top-top) <= 1 || blankBand(page,from:top,above:first,periods:periods)) && abs(last.bottom-bottom) <= 1 &&
            zip(rows,rows.dropFirst()).allSatisfy { abs($0.bottom-$1.top) <= 1 }
    }

    /// A band without any text between the heading and the first day. It is only a gap, not a day whose label was lost:
    /// either no column divides it, or it is far too low for a day.
    private static func blankBand(_ page: PDFPageLayout, from top: Double, above first: PDFBox, periods: [PDFGlyph]) -> Bool {
        guard top < first.top, let last=periods.last else { return false }
        let border=page.lines.filter { $0.horizontal && abs($0.y1-first.top) <= 0.8 }
        guard periods.allSatisfy({ period in border.contains { $0.x1-0.8 <= period.cx && period.cx <= $0.x2+0.8 } }),
              !page.glyphs.contains(where: { top < $0.cy && $0.cy < first.top }) else { return false }
        let divided=page.lines.contains { $0.vertical && first.right-0.8 <= $0.x1 && $0.x1 < last.cx &&
            min($0.y2,first.top)-max($0.y1,top) > 1 }
        return !divided || (first.top-top)*3 <= first.bottom-first.top
    }

    /// A line between two periods which covers at least half of a cell but not its middle does not tell
    /// whether the cell is one lesson of both periods. Merging them would certify a lesson nobody wrote.
    static func requireUndividedPeriods(_ box: PDFBox, on page: PDFPageLayout, periods: [PDFGlyph], pageNumber: Int) throws {
        let inside=periods.map(\.cx).filter { box.left < $0 && $0 < box.right }
        guard let first=inside.min(), let last=inside.max(), first < last else { return }
        let rules=page.lines.filter { $0.vertical && first < $0.x1 && $0.x1 < last && $0.y1 < box.bottom && $0.y2 > box.top }
        for rule in rules {
            var covered=0.0, end=box.top
            for part in rules.filter({ abs($0.x1-rule.x1) <= 0.5 }).sorted(by:{ $0.y1 < $1.y1 }) {
                let bottom=min(part.y2,box.bottom)
                covered += max(0,bottom-max(part.y1,end))
                end=max(end,bottom)
            }
            guard covered*2 < box.bottom-box.top else {
                throw PDFParseError(code:.ambiguous,page:pageNumber,stage:.gridCell,branch:.b442)
            }
        }
    }

    static func examStructure(_ page: PDFPageLayout, schoolYear: Int, pageNumber: Int) throws
        -> ([PDFGlyph], [String], [(Run, SchoolDate)]) {
        let periods = try periodHeader(page, sequence: "123456")
        let columns = periods.count / 6
        let headerY = periods[0].cy
        let labels = runs(page.glyphs.filter { $0.cy < headerY - 3 && $0.cy > headerY - page.height / 10 })
            .filter { run in
                return run.text.range(of: "^(?:[12]年|[1-5]-(?:[1-3]|[A-Z]{2}))$", options: .regularExpression) != nil
            }.sorted { $0.cx < $1.cx }
        guard labels.count == columns else { throw PDFParseError(code: .unsupported, page: pageNumber, stage: .classLabel, branch:.b404) }
        let names = labels.map { $0.text.hasSuffix("年") ? "AI_" + String($0.text.prefix(1)) : $0.text.replacingOccurrences(of: "-", with: "_") }
        guard let bodyBottom = page.lines.filter({ $0.vertical && $0.x1 >= periods[0].cx - (periods[1].cx-periods[0].cx) && $0.x1 <= periods.last!.cx && $0.y2 > headerY }).map(\.y2).max() else {
            throw PDFParseError(code:.unsupported,page:pageNumber,stage:.gridRow,branch:.b429)
        }
        let dateRuns = runs(page.glyphs.filter { $0.cy > headerY + 5 && $0.cy < bodyBottom })
            .compactMap { run -> (Run, SchoolDate)? in
                guard run.cx < periods[0].cx, let day = date(run.text, schoolYear: schoolYear, slash: false) else { return nil }
                return (run, day)
            }.sorted { $0.0.cy < $1.0.cy }
        guard !dateRuns.isEmpty, dateRuns.count <= 31, Set(dateRuns.map { $0.1 }).count == dateRuns.count else {
            throw PDFParseError(code: .unsupported, page: pageNumber, stage: .calendarDates, branch:.b403)
        }
        let grid = PDF239Grid(page:page)
        let rows = try dateRuns.map { try grid.box($0.0.cx,$0.0.cy) }
        for ((_, day), row) in zip(dateRuns,rows) {
            let text = PDF239SchoolParser.key(try grid.timetableRows(row).flatMap { $0.map(\.text) }.joined())
            guard date(text,schoolYear:schoolYear,slash:false) == day else {
                throw PDFParseError(code:.ambiguous,page:pageNumber,stage:.calendarDates,branch:.b438)
            }
        }
        // Follow the date-column boundary of this table. A separate notes or
        // clock table lower on the page must not extend the lesson body.
        var tableBottom = rows[0].top
        for rule in page.lines.filter({ $0.vertical && abs($0.x1-rows[0].right)<0.8 }).sorted(by:{ $0.y1 < $1.y1 }) {
            if rule.y1 <= tableBottom+0.8 && rule.y2 > tableBottom { tableBottom=rule.y2 }
        }
        let left = periods[0].cx - (periods[1].cx-periods[0].cx)/2
        let right = periods.last!.cx + (periods.last!.cx-periods[periods.count-2].cx)/2
        let bodyTop = examBodyTop(page,periods:periods) ?? rows[0].top
        guard zip(rows,rows.dropFirst()).allSatisfy({ abs($0.bottom-$1.top) <= 1 }),
              page.glyphs.filter({ left < $0.cx && $0.cx < right && bodyTop < $0.cy && $0.cy < tableBottom }).allSatisfy({ g in rows.contains { $0.top < g.cy && g.cy < $0.bottom } }) else {
            throw PDFParseError(code:.ambiguous,page:pageNumber,stage:.calendarDates,branch:.b430)
        }
        guard examRowsReachBoundaries(page,periods:periods,rows:rows) else {
            throw PDFParseError(code:.ambiguous,page:pageNumber,stage:.calendarDates,branch:.b435)
        }
        for column in 0..<columns {
            let xs = Array(periods[(column*6)..<((column+1)*6)]).map(\.cx)
            guard zip(xs,xs.dropFirst()).allSatisfy({ $0 < $1 }),
                  xs[0]-(xs[1]-xs[0])/2 <= labels[column].cx,
                  labels[column].cx <= xs[5]+(xs[5]-xs[4])/2 else {
                throw PDFParseError(code:.ambiguous,page:pageNumber,stage:.classLabel,branch:.b431)
            }
        }
        return (periods,names,dateRuns)
    }

    static func parseExamPage(_ page: PDFPageLayout, schoolYear: Int, pageNumber: Int,
                                      times: Times, check: () throws -> Void) throws -> ParsedPage {
        let (periods, names, dateRuns) = try examStructure(page,schoolYear:schoolYear,pageNumber:pageNumber)
        let grid = PDF239Grid(page: page)
        var result: [SpecialScheduleLesson] = []
        var fullScopeProven = true
        for (dayRun, day) in dateRuns {
            try check()
            let row = try grid.box(dayRun.cx, dayRun.cy)
            var rowRegions = Set<PDFBox>()
            for (column, name) in names.enumerated() {
                let periodXs = (0..<6).map { periods[column * 6 + $0].cx }
                for period in 1...6 {
                    let x = periodXs[period - 1]
                    let cuts = Set(page.lines.filter { $0.horizontal && $0.x1 - 0.5 <= x && x <= $0.x2 + 0.5 &&
                        row.top + 1 < $0.y1 && $0.y1 < row.bottom - 1 }.map { ($0.y1 * 100).rounded() / 100 }).sorted()
                    let edges = [row.top] + cuts + [row.bottom]
                    var seen: Set<PDFBox> = []
                    for i in 0..<(edges.count - 1) where edges[i + 1] - edges[i] >= 2 {
                        let box = try grid.box(x, (edges[i] + edges[i + 1]) / 2)
                        guard box.top >= row.top-0.8, box.bottom <= row.bottom+0.8,
                              !periods.enumerated().contains(where:{ index,g in
                                  index/6 != column && box.left+0.5 < g.cx && g.cx < box.right-0.5
                              }) else { throw PDFParseError(code:.ambiguous,page:pageNumber,stage:.gridCell,branch:.b432) }
                        guard seen.insert(box).inserted else { continue }
                        try requireUndividedPeriods(box,on:page,periods:periods,pageNumber:pageNumber)
                        result += try lessons(in: page, box: box, date: day, className: name,
                                              period: period, periodXs: periodXs,
                                              times: times, pageNumber: pageNumber)
                    }
                    if fullScopeProven { rowRegions.formUnion(seen) }
                }
            }
            if fullScopeProven {
                fullScopeProven = coversTableRow(page, row: row, headings: periods, regions: rowRegions)
            }
        }
        return ParsedPage(dates: dateRuns.map { $0.1.iso8601 }, classes: names, lessons: result, fullScopeProven: fullScopeProven)
    }

    /// Match printed grade bands to the independently identified class labels.
    /// Some exports rule each individual row even when the grade is printed once.
    static func returnGrades(_ grades: [Run], for classes: [Run], in page: PDFPageLayout) -> [Run]? {
        var owners: [Run] = []
        for grade in grades.sorted(by: { $0.cy < $1.cy }) {
            let rules = page.lines.filter {
                $0.horizontal && $0.x1 - 0.8 <= grade.cx && grade.cx <= $0.x2 + 0.8
            }.map(\.y1).sorted()
            func members(at y: Double) -> [Int] {
                guard let top = rules.last(where: { $0 < y - 0.5 }),
                      let bottom = rules.first(where: { $0 > y + 0.5 }) else { return [] }
                return classes.indices.filter { top < classes[$0].cy && classes[$0].cy < bottom }
            }

            let labelledBand = members(at: grade.cy)
            if labelledBand.count > 1 {
                // Physical bounds establish membership without a fixed class list.
                guard labelledBand == Array(owners.count..<(owners.count + labelledBand.count)) else { return nil }
                owners.append(contentsOf: repeatElement(grade, count: labelledBand.count))
            } else {
                // Unmerged printouts label just one row of each three-row grade
                // (two for the advanced course). Confirm a rule around every row.
                let count = grade.text == "AI" ? 2 : 3
                let end = owners.count + count
                guard end <= classes.count, labelledBand.count == 1 else { return nil }
                let group = owners.count..<end
                guard group.contains(labelledBand[0]),
                      group.allSatisfy({ members(at: classes[$0].cy) == [$0] }) else { return nil }
                owners.append(contentsOf: repeatElement(grade, count: count))
            }
        }
        return owners.count == classes.count ? owners : nil
    }

    /// Whether the note says this, also over two rows. A date must not be the end of another one, as 2月 is in 12月.
    static func states(_ phrase: String, in rows: [[PDFGlyph]]) -> Bool {
        let text = rows.map { row in
            var parts = [""], last: PDFGlyph?
            for glyph in row {
                // What stands apart in the same row is another text. A number such as ① is no digit of a date.
                let isDigit = glyph.text.unicodeScalars.allSatisfy { $0.properties.generalCategory == .decimalNumber }
                let isApart = !isDigit && (PDF239SchoolParser.key(glyph.text).isEmpty || PDF239SchoolParser.key(glyph.text).contains { $0.isNumber })
                if isApart || last.map({ glyph.x - $0.x - $0.width > $0.height / 2 }) == true { parts.append("") }
                parts[parts.count - 1] += glyph.text
                if isApart { parts.append("") }
                last = glyph
            }
            return parts.map(PDF239SchoolParser.key).joined(separator: "\n")
        }.joined(separator: "\n").replacingOccurrences(of: "～", with: "~").replacingOccurrences(of: "〜", with: "~")
        let pattern = phrase.map { NSRegularExpression.escapedPattern(for: String($0)) }.joined(separator: "\\n*")
        // A month over two rows is not looked for: what ends the row before is mostly another text.
        return text.range(of: "(?<![0-9])" + pattern, options: .regularExpression) != nil
    }

    static func parseReturnPage(_ page: PDFPageLayout, schoolYear: Int,
                                        times: Times, geometry: PDFReturnGeometryRecorder? = nil, check: () throws -> Void) throws -> ParsedPage {
        let periods = try periodHeader(page, sequence: "12345678", repeats: 5)
        let headerY = periods[0].cy
        let step = periods[1].cx - periods[0].cx
        guard step > 5 else { throw PDFParseError(code: .unsupported, page: 1, stage: .periodHeading, branch:.b402) }
        let dates = runs(page.glyphs.filter { $0.cy < headerY && $0.cy > headerY - page.height / 20 })
            .compactMap { run -> (Run, SchoolDate)? in
                guard let day = date(run.text, schoolYear: schoolYear, slash: true) else { return nil }
                return (run, day)
            }.sorted { $0.0.cx < $1.0.cx }
        guard dates.count == 5, Set(dates.map { $0.1 }).count == 5 else {
            throw PDFParseError(code: .unsupported, page: 1, stage: .calendarDates, branch:.b401)
        }
        let note = PDF239Grid.rows(page.glyphs)
        guard let specialDay = dates.first?.1, let ordinaryStart = dates.dropFirst().first?.1,
              let ordinaryEnd = dates.last?.1,
              ordinaryStart.month == ordinaryEnd.month,
              // The columns can be in another order, but the note must speak of every one of them.
              dates.dropFirst().allSatisfy({ ordinaryStart <= $0.1 && $0.1 <= ordinaryEnd }),
              states("\(specialDay.month)月\(specialDay.day)日の時間割は以下のとおり", in: note),
              states("\(ordinaryStart.month)月\(ordinaryStart.day)日~\(ordinaryEnd.day)日は通常の授業日どおりの授業時間", in: note) else {
            throw PDFParseError(code: .unsupported, page: 1, stage: .periodHeading, branch:.b400)
        }
        let ordinaryTimes = Times(single: Dictionary(uniqueKeysWithValues:
            TimetableSchedule.normalPeriodTimes.enumerated().map { ($0.offset + 1, $0.element) }),
            consecutive: [:])
        let left = runs(page.glyphs.filter { $0.cx < periods[0].cx - step * 0.15 &&
            $0.cy > headerY + 5 && $0.cy < page.height * 0.7 })
        let gradeMax = periods[0].cx - step * 0.8
        let grades = left.filter { $0.cx < gradeMax &&
            $0.text.range(of: "^(?:[1-5]|AI)$", options: .regularExpression) != nil }
        let classRuns = left.filter { $0.cx >= gradeMax &&
            $0.text.range(of: "^(?:[1-3]|CN|ES|IT)$", options: .regularExpression) != nil }
            .sorted { $0.cy < $1.cy }
        guard grades.count == 6, classRuns.count == 17 else {
            throw PDFParseError(code: .unsupported, page: 1, stage: .classLabel, branch:.b399)
        }
        let grid = PDF239Grid(page: page)
        var seenClasses: Set<String> = []
        var result: [SpecialScheduleLesson] = []
        var fullScopeProven = true
        let firstClass = classRuns[0]
        let firstClassCell = try grid.box(firstClass.cx, firstClass.cy)
        let (contentTop, lowerHeadings) = try returnContentBand(page, firstClass: firstClass,
            classCell: firstClassCell, periods: periods, check: check)
        guard let gradeOwners = returnGrades(grades, for: classRuns, in: page) else {
            if classRuns.contains(where: { row in !grades.contains { abs($0.cy - row.cy) < step * 2.5 } }) {
                throw PDFParseError(code: .ambiguous, page: 1, stage: .gradeLabel, branch:.b398)
            }
            throw PDFParseError(code: .ambiguous, page: 1, stage: .gradeLabel, branch:.b436)
        }
        let classRows = try returnClassRows(page, grid: grid, classes: classRuns, periods: periods)
        for (classIndex, run) in classRuns.enumerated() {
            try check()
            let grade = gradeOwners[classIndex]
            let name = grade.text + "_" + run.text
            guard seenClasses.insert(name).inserted else { throw PDFParseError(code: .ambiguous, page: 1, stage: .duplicateClass, branch:.b397) }
            let row = classRows[classIndex]
            var rowRegions = Set<PDFBox>()
            for (dayIndex, (_, day)) in dates.enumerated() {
                let dayTimes = dayIndex == 0 ? times : ordinaryTimes
                let periodXs = (0..<8).map { periods[dayIndex * 8 + $0].cx }
                for period in 1...8 {
                    let x = periodXs[period - 1]
                    let cuts = Set(page.lines.filter { $0.horizontal && $0.x1 - 0.5 <= x && x <= $0.x2 + 0.5 &&
                        row.top + 1 < $0.y1 && $0.y1 < row.bottom - 1 }.map { ($0.y1 * 100).rounded() / 100 }).sorted()
                    let edges = [row.top] + cuts + [row.bottom]
                    var seen: Set<PDFBox> = []
                    for i in 0..<(edges.count - 1) where edges[i + 1] - edges[i] >= 2 {
                        let box = try grid.box(x, (edges[i] + edges[i + 1]) / 2)
                        guard seen.insert(box).inserted else { continue }
                        try requireUndividedPeriods(box,on:page,periods:periods,pageNumber:1)
                        let target = geometry.flatMap {
                            $0.className == name && $0.date == day.iso8601 && $0.period == period ? $0 : nil
                        }
                        target?.begin(page:page,firstClass:firstClass.box,firstClassCell:firstClassCell,label:run.box,grade:grade.box,
                            row:row,original:box,classRow:classIndex+1,contentTop:contentTop,headings:periods+lowerHeadings,day:dayIndex,periodXs:periodXs)
                        result += try lessons(in: page, box: box, date: day, className: name,
                                              period: period, periodXs: periodXs,
                                              times: dayTimes, pageNumber: 1, contentTop: contentTop,
                                              geometry:target, dayIndex:dayIndex)
                    }
                    if fullScopeProven { rowRegions.formUnion(seen) }
                }
            }
            if fullScopeProven {
                fullScopeProven = coversTableRow(page, row: row, headings: periods, regions: rowRegions)
            }
        }
        return ParsedPage(dates: dates.map { $0.1.iso8601 },
                          classes: seenClasses.sorted(), lessons: result, fullScopeProven: fullScopeProven)
    }

    /// The table row of every class. A label can stand in one part of a divided class cell: a blank part belongs to the
    /// same class until a rule crosses every period column. Text that would be left outside every row is an error,
    /// so that lessons never disappear.
    private static func returnClassRows(_ page: PDFPageLayout, grid: PDF239Grid, classes: [Run],
                                        periods: [PDFGlyph]) throws -> [PDFBox] {
        var rows = try classes.map { try grid.box($0.cx, $0.cy) }
        let rules = page.lines.filter(\.horizontal)
        // By the columns, because exports interrupt a border at the thick lines between the days.
        func crossesPeriods(_ y: Double) -> Bool {
            let border = rules.filter { abs($0.y1 - y) <= 0.5 }
            return periods.allSatisfy { period in border.contains { $0.x1 - 0.5 <= period.cx && period.cx <= $0.x2 + 0.5 } }
        }
        /// The class rows a cell reaches, and is read with. The reader skips strips lower than 2 pt.
        func reach(_ x: Double, _ y: Double, _ top: Double, _ bottom: Double) -> (upper: Bool, lower: Bool) {
            guard let cell = try? grid.box(x, y) else { return (false, false) }
            return (cell.top <= top - 2, cell.bottom >= bottom + 2)
        }
        /// `lower` is false below the last class, where no other row can read a cell.
        func requireNoLostText(from top: Double, to bottom: Double, beside row: PDFBox, lower hasLower: Bool = true) throws {
            let right = PDF239SchoolParser.rightTableEdge(on: page, row: row, after: periods[periods.count - 1].cx) ?? page.width
            let cells = periods.map { (x: $0.cx, reach: reach($0.cx, (top + bottom) / 2, top, bottom)) }
            let someUpper = cells.contains { $0.reach.upper && !$0.reach.lower }
            let someLower = cells.contains { $0.reach.lower && !$0.reach.upper }
            // Where the blank part is one class's in some columns and the other's in others, a lesson of both classes
            // would be read for only one of them. Its text can stand anywhere in the cell.
            let divided = hasLower && someUpper && someLower && cells.contains { cell in
                cell.reach.upper != cell.reach.lower && !((try? grid.box(cell.x, (top + bottom) / 2)).map(grid.glyphs(in:)) ?? []).isEmpty
            }
            let lost = divided || page.glyphs.contains { glyph in
                guard top < glyph.cy, glyph.cy < bottom, row.right < glyph.cx, glyph.cx < right else { return false }
                let cell = reach(glyph.cx, glyph.cy, top, bottom)
                return !cell.upper && !(hasLower && cell.lower)
            }
            if lost { throw PDFParseError(code: .ambiguous, page: 1, stage: .classLabel, branch:.b439) }
        }
        for index in rows.indices.dropLast() {
            let upper = rows[index].bottom, lower = rows[index + 1].top
            // Neighbouring labels, as in a table without divided class cells.
            guard lower - upper >= 2 else { continue }
            let x = classes[index].cx
            let borders = Set(rules.filter { $0.x1 - 0.8 <= x && x <= $0.x2 + 0.8 &&
                upper - 0.5 <= $0.y1 && $0.y1 <= lower + 0.5 }.map(\.y1)).sorted().filter(crossesPeriods)
            try requireNoLostText(from: borders.first ?? upper, to: borders.last ?? lower, beside: rows[index])
            if let first = borders.first, let last = borders.last {
                rows[index].bottom = first
                rows[index + 1].top = last
            }
        }
        // Below the last label, only blank parts of the same class column can follow: cells closed on all sides, because
        // verticals can end a little below the table, and without text, which would be a row of its own.
        let end = rows.count - 1, label = rows[end], x = classes[end].cx
        func blankPart(below bottom: Double) -> PDFBox? {
            guard let part = try? grid.box(x, bottom + 1), abs(part.left - label.left) <= 0.8, abs(part.right - label.right) <= 0.8,
                  part.bottom - part.top >= 2, (try? grid.box(x, (part.top + part.bottom) / 2)) == part,
                  (try? grid.box(x, part.bottom - 1)) == part, grid.glyphs(in: part).isEmpty else { return nil }
            return part
        }
        var bottoms = [label.bottom]
        while let part = blankPart(below: bottoms[bottoms.count - 1]), part.bottom > bottoms[bottoms.count - 1] + 1 {
            bottoms.append(part.bottom)
        }
        if bottoms.count > 1 {
            let border = bottoms.first(where: crossesPeriods)
            try requireNoLostText(from: border ?? label.bottom, to: bottoms[bottoms.count - 1], beside: label, lower: false)
            if let border { rows[end].bottom = border }
        }
        return rows
    }

    private static func coversTableRow(_ page: PDFPageLayout, row: PDFBox, headings: [PDFGlyph], regions: Set<PDFBox>) -> Bool {
        guard let last = headings.last, let right = PDF239SchoolParser.rightTableEdge(on: page, row: row, after: last.cx) else {
            return false
        }
        return PDF239SchoolParser.coversFullRow(row, from: row.right, to: right, regions: regions)
    }

    /// The class-label cell can extend upwards through a second header band.
    /// Use its actual lower rule only when it crosses all period columns and
    /// the intervening band has explicit koma headings in multiple day groups.
    /// This does not filter lesson strings or alter original cell/span geometry.
    static func returnContentBand(_ page: PDFPageLayout, firstClass: Run,
                                  classCell: PDFBox, periods: [PDFGlyph],
                                  check: () throws -> Void) throws -> (Double, [PDFGlyph]) {
        let grid = PDF239Grid(page:page)
        guard let firstColumn = try? grid.column(periods[0].cx,firstClass.cy),
              let lastColumn = try? grid.column(periods.last!.cx,firstClass.cy) else { return (classCell.top,[]) }
        let rules = page.lines.filter { $0.horizontal && classCell.top + 0.3 < $0.y1 && $0.y1 < firstClass.box.top }
        // The rule can be drawn in parts which only touch, one for every cell or day.
        let separators = Set(rules.map(\.y1)).sorted().filter { y in
            let end = rules.filter { abs($0.y1 - y) <= 0.5 }.sorted { $0.x1 < $1.x1 }.reduce(firstColumn.left) { end, rule in
                rule.x1 - 0.8 <= end ? max(end, rule.x2) : end
            }
            return lastColumn.right <= end + 0.8
        }
        for bottom in separators {
            try check()
            let glyphs = grid.glyphs(in:PDFBox(left:firstColumn.left,top:classCell.top,
                right:lastColumn.right,bottom:bottom))
            let annotations = runs(glyphs).filter {
                $0.text.range(of:"^[1-8]コマ(?:目)?(?:\\([^\\r\\n]*\\))?$",options:.regularExpression) != nil
            }
            let days = Set(annotations.map { run in
                periods.indices.min { abs(periods[$0].cx-run.cx) < abs(periods[$1].cx-run.cx) }! / 8
            })
            if days.count > 1 { return (bottom,glyphs) }
        }
        return (classCell.top,[])
    }
}
