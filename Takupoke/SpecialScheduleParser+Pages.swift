import Foundation

extension SpecialScheduleParser {
    static func parseExamPage(_ page: PDFPageLayout, schoolYear: Int, pageNumber: Int,
                                      times: Times, check: () throws -> Void) throws -> ParsedPage {
        let (periods, names, dateRuns) = try PDF239SpecialScheduleParser.examStructure(page,schoolYear:schoolYear,pageNumber:pageNumber)
        guard names.count == periods.count / 6 else { throw PDFParseError(code:.ambiguous,page:pageNumber,stage:.classLabel,branch:.b237) }
        guard !dateRuns.isEmpty && Set(dateRuns.map { $0.1 }).count == dateRuns.count else { throw PDFParseError(code:.unsupported,page:pageNumber,stage:.calendarDates,branch:.b238) }
        let grid = PDFGrid(page: page)
        let referenceBoxes = try grid.lessonBoxes(rows:dateRuns.map { try grid.box($0.0.cx,$0.0.cy,check:check) },columns:periods.map(\.cx),check:check)
        var result: [SpecialScheduleLesson] = []
        for (dayRun, day) in dateRuns {
            try check()
            let row = try grid.box(dayRun.cx, dayRun.cy,check:check)
            for (column, name) in names.enumerated() {
                let periodXs = (0..<6).map { periods[column * 6 + $0].cx }
                for period in 1...6 {
                    let x = periodXs[period - 1]
                    let cuts = Set(page.lines.filter { $0.horizontal && $0.x1 - 0.5 <= x && x <= $0.x2 + 0.5 &&
                        row.top + 1 < $0.y1 && $0.y1 < row.bottom - 1 }.map { ($0.y1 * 100).rounded() / 100 }).sorted()
                    let edges = [row.top] + cuts + [row.bottom]
                    var seen: Set<PDFBox> = []
                    for i in 0..<(edges.count - 1) where edges[i + 1] - edges[i] >= 2 {
                        let box = try grid.box(x, (edges[i] + edges[i + 1]) / 2,check:check)
                        guard box.top >= row.top-0.8, box.bottom <= row.bottom+0.8,
                              !periods.enumerated().contains(where:{ index,g in
                                  index/6 != column && box.left+0.5 < g.cx && g.cx < box.right-0.5
                              }) else { throw PDFParseError(code:.ambiguous,page:pageNumber,stage:.gridCell,branch:.b433) }
                        guard seen.insert(box).inserted else { continue }
                        try PDF239SpecialScheduleParser.requireUndividedPeriods(box,on:page,periods:periods,pageNumber:pageNumber)
                        result += try lessons(in: page, box: box, date: day, className: name,
                                              period: period, periodXs: periodXs,
                                              times: times, pageNumber: pageNumber,referenceBoxes:referenceBoxes,using:grid,check:check)
                    }
                }
            }
        }
        return ParsedPage(dates: dateRuns.map { $0.1.iso8601 }, classes: names, lessons: result)
    }

    static func parseReturnPage(_ page: PDFPageLayout, schoolYear: Int,
                                        times: Times, check: () throws -> Void) throws -> ParsedPage {
        let periods = try periodHeader(page, sequence: "12345678", repeats: 5)
        let headerY = periods[0].cy
        let step = periods[1].cx - periods[0].cx
        guard step > 5 else { throw PDFParseError(code: .unsupported, page: 1, stage: .periodHeading, branch:.b239) }
        let dates = runs(page.glyphs.filter { $0.cy < headerY && $0.cy > headerY - page.height / 20 })
            .compactMap { run -> (Run, SchoolDate)? in
                guard let day = date(run.text, schoolYear: schoolYear, slash: true) else { return nil }
                return (run, day)
            }.sorted { $0.0.cx < $1.0.cx }
        guard dates.count == 5, Set(dates.map { $0.1 }).count == 5,
              zip(dates,dates.dropFirst()).allSatisfy({ $0.0.1 < $0.1.1 }) else {
            throw PDFParseError(code: .unsupported, page: 1, stage: .calendarDates, branch:.b240)
        }
        let note = PDFSchoolParser.key(PDFGrid.rows(page.glyphs).map { $0.map(\.text).joined() }.joined())
            .replacingOccurrences(of: "～", with: "~")
            .replacingOccurrences(of: "〜", with: "~")
        guard let specialDay = dates.first?.1, let ordinaryStart = dates.dropFirst().first?.1,
              let ordinaryEnd = dates.last?.1,
              ordinaryStart.month == ordinaryEnd.month,
              note.contains("\(specialDay.month)月\(specialDay.day)日の時間割は以下のとおり"),
              note.contains("\(ordinaryStart.month)月\(ordinaryStart.day)日~\(ordinaryEnd.day)日は通常の授業日どおりの授業時間") else {
            throw PDFParseError(code: .unsupported, page: 1, stage: .periodHeading, branch:.b241)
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
            throw PDFParseError(code: .unsupported, page: 1, stage: .classLabel, branch:.b242)
        }
        let grid = PDFGrid(page: page)
        let referenceBoxes = try grid.lessonBoxes(rows:classRuns.map { try grid.box($0.cx,$0.cy,check:check) },columns:periods.map(\.cx),check:check)
        var seenClasses: Set<String> = []
        var result: [SpecialScheduleLesson] = []
        guard let gradeOwners = PDF239SpecialScheduleParser.returnGrades(grades, for: classRuns, in: page) else {
            if classRuns.contains(where: { row in !grades.contains { abs($0.cy - row.cy) < step * 2.5 } }) {
                throw PDFParseError(code: .ambiguous, page: 1, stage: .gradeLabel, branch:.b243)
            }
            throw PDFParseError(code: .ambiguous, page: 1, stage: .gradeLabel, branch:.b437)
        }
        for (classIndex, run) in classRuns.enumerated() {
            try check()
            let name = gradeOwners[classIndex].text + "_" + run.text
            guard seenClasses.insert(name).inserted else { throw PDFParseError(code: .ambiguous, page: 1, stage: .duplicateClass, branch:.b244) }
            let row = try grid.box(run.cx, run.cy,check:check)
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
                        let box = try grid.box(x, (edges[i] + edges[i + 1]) / 2,check:check)
                        guard seen.insert(box).inserted else { continue }
                        try PDF239SpecialScheduleParser.requireUndividedPeriods(box,on:page,periods:periods,pageNumber:1)
                        result += try lessons(in: page, box: box, date: day, className: name,
                                              period: period, periodXs: periodXs,
                                              times: dayTimes, pageNumber: 1,referenceBoxes:referenceBoxes,using:grid,check:check)
                    }
                }
            }
        }
        return ParsedPage(dates: dates.map { $0.1.iso8601 },
                          classes: seenClasses.sorted(), lessons: result)
    }
}
