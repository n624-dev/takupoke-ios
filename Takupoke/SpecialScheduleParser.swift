import Foundation

enum SpecialScheduleParser {
    typealias Run = PDF239SpecialScheduleParser.Run

    struct ParsedPage {
        let dates: [String]
        let classes: [String]
        let lessons: [SpecialScheduleLesson]
    }

    struct Times: Equatable {
        let single: [Int: String]
        let consecutive: [String: String]
    }

    static func parse(_ pages: [PDFPageLayout], kind: SpecialScheduleKind, digest: String,
                      name: String, check: () throws -> Void = {}) throws -> SpecialScheduleAnalysis {
        var analysis = try PDF239SpecialScheduleParser.parse(pages,kind:kind,digest:digest,name:name,check:check)
        analysis.lessons = analysis.lessons.map(PDFClassAssignment.assign)
        analysis.legend = try RoomLegend.read(pages, unmarked: kind == .exam, check: check)
        if kind == .exam {
            let notes = try pages.map { page in try check(); return ExamRoomNotes(page) }
            for index in analysis.lessons.indices {
                let lesson = analysis.lessons[index]
                guard lesson.cellRoom.isEmpty, pages.indices.contains(lesson.page - 1) else { continue }
                analysis.lessons[index].noteRoom = notes[lesson.page - 1].room(date: lesson.date, subject: lesson.subject)
            }
        }
        return analysis
    }

    static func parseCertified(_ pages: [PDFPageLayout], kind: SpecialScheduleKind, digest: String,
                      name: String, check: () throws -> Void = {}) throws -> SpecialScheduleAnalysis {
        guard !pages.isEmpty, pages.count <= 12, kind == .exam || pages.count == 1 else {
            throw PDFParseError(code: .unsupported, stage: .documentHeading, branch:.b250)
        }
        var year: Int?
        var lessons: [SpecialScheduleLesson] = []
        var expectedDates: [String]?
        var scopes: [SpecialScheduleScope] = []
        var dedicatedTimeDate: String?
        var coveredClasses: Set<String> = []
        var periodTimes: Times?
        for (index, drawn) in pages.enumerated() {
            var page = drawn
            try check()
            guard page.width > 0, page.height > 0, page.width <= 5000, page.height <= 5000,
                  page.glyphs.count <= 100000, page.lines.count <= 100000,
                  page.glyphs.allSatisfy({ [$0.x, $0.y, $0.width, $0.height].allSatisfy(\.isFinite) &&
                      $0.text.utf8.count <= 64 }) else {
                throw PDFParseError(code: .limit, page: index + 1, branch:.b251)
            }
            do { try page.requireVisibleBounds(check:check) }
            catch var error as PDFParseError { error.page = index+1; throw error }
            page = try page.joiningInterruptedRules(check: check)
            let rawHeader = PDFGrid.rows(page.glyphs.filter { $0.cy < page.height / 4 })
                .map { $0.map(\.text).joined() }.joined()
            let header = PDFSchoolParser.key(rawHeader)
            guard header.contains("試験"),
                  header.contains("返却") == (kind == .examReturn) else {
                throw PDFParseError(code: .unsupported, page: index + 1, stage: .documentHeading, branch:.b252)
            }
            let pageYear: Int
            do { pageYear = try PDFSchoolParser.uniqueTitleYear(rawHeader,check:check) }
            catch var error as PDFParseError { error.page = index+1; throw error }
            guard year == nil || year == pageYear else {
                throw PDFParseError(code: .ambiguous, page: index + 1, stage: .yearHeading, branch:.b253)
            }
            year = pageYear
            if kind == .exam { try PDF239SpecialScheduleParser.validateDeclaredExamPages(page,count:pages.count,pageNumber:index+1) }
            let pageTimes = try readPeriodTimes(page, count: kind == .exam ? 6 : 8,
                                                pageNumber: index + 1)
            guard periodTimes == nil || periodTimes == pageTimes else {
                throw PDFParseError(code: .ambiguous, page: index + 1, stage: .periodHeading, branch:.b254)
            }
            periodTimes = pageTimes
            let parsed = try kind == .exam
                ? parseExamPage(page, schoolYear: pageYear, pageNumber: index + 1,
                                times: pageTimes, check: check)
                : parseReturnPage(page, schoolYear: pageYear, times: pageTimes, check: check)
            if kind == .examReturn { dedicatedTimeDate = parsed.dates.first }
            let dates = parsed.dates.sorted()
            guard kind == .exam || expectedDates == nil || expectedDates == dates else {
                throw PDFParseError(code: .ambiguous, page: index + 1, stage: .calendarDates, branch:.b255)
            }
            expectedDates = Array(Set((expectedDates ?? []) + dates)).sorted()
            scopes.append(SpecialScheduleScope(page:index + 1,classes:parsed.classes,dates:dates))
            guard kind == .exam || coveredClasses.isDisjoint(with: parsed.classes) else {
                throw PDFParseError(code: .ambiguous, page: index + 1, stage: .duplicateClass, branch:.b256)
            }
            coveredClasses.formUnion(parsed.classes)
            lessons += parsed.lessons
            guard lessons.count <= PDFSchoolParser.maximumRecords else { throw PDFParseError(code: .limit, branch:.b257) }
        }
        guard let year, let dates = expectedDates, let periodTimes,
              (kind == .exam ? coveredClasses.isSubset(of:Set(RecoveryValidator.specialClasses)) : coveredClasses == Set(RecoveryValidator.specialClasses)), !lessons.isEmpty else { throw PDFParseError(code: .unsupported, branch:.b258) }
        let analysis = SpecialScheduleAnalysis(kind: kind, sourceDigest: digest, sourceName: name,
                                       parsedAt: Date(), schoolYear: year, coveredDates: dates,
                                       coveredClasses: coveredClasses.sorted(), periodTimes: periodTimes.single,
                                       lessons: lessons.map(PDFClassAssignment.assign).sorted { ($0.date, $0.className, $0.period, $0.page) <
                                           ($1.date, $1.className, $1.period, $1.page) }, dedicatedTimeDate: dedicatedTimeDate,
                                       scopes: scopes, consecutiveTimes: periodTimes.consecutive)
        guard analysis.validScopes else { throw PDFParseError(code:.ambiguous,stage:.duplicateClass,branch:.b428) }
        return analysis
    }

    static func runs(_ glyphs: [PDFGlyph]) -> [Run] {
        PDFGrid.rows(glyphs).flatMap { row -> [Run] in
            var chunks: [[PDFGlyph]] = []
            for glyph in row {
                if let last = chunks.last?.last,
                   glyph.x - (last.x + last.width) > max(2, min(last.height, glyph.height) * 0.55) {
                    chunks.append([])
                } else if chunks.isEmpty { chunks.append([]) }
                chunks[chunks.count - 1].append(glyph)
            }
            return chunks.compactMap { chunk in
                let text = PDFSchoolParser.key(chunk.map(\.text).joined())
                guard !text.isEmpty else { return nil }
                return Run(text: text, box: PDFBox(left: chunk.map(\.x).min()!, top: chunk.map(\.y).min()!,
                                                  right: chunk.map { $0.x + $0.width }.max()!,
                                                  bottom: chunk.map { $0.y + $0.height }.max()!))
            }
        }
    }

    static func periodHeader(_ page: PDFPageLayout, sequence: String, repeats: Int) throws -> [PDFGlyph] {
        let rows = PDFGrid.rows(page.glyphs.filter { $0.cy < page.height / 4 })
        let matching = rows.filter { PDFSchoolParser.key($0.map(\.text).joined()) == String(repeating: sequence, count: repeats) }
        guard matching.count == 1, matching[0].count == sequence.count * repeats else {
            throw PDFParseError(code: .unsupported, stage: .periodHeading, branch:.b259)
        }
        return matching[0]
    }

    static func date(_ text: String, schoolYear: Int, slash: Bool) -> SchoolDate? {
        let pattern = slash ? "^([0-9]{1,2})/([0-9]{1,2})$" : "^([0-9]{1,2})月([0-9]{1,2})日"
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let monthRange = Range(match.range(at: 1), in: text),
              let dayRange = Range(match.range(at: 2), in: text),
              let month = Int(text[monthRange]), let day = Int(text[dayRange]) else { return nil }
        return SchoolDate(year: month >= 4 ? schoolYear : schoolYear + 1, month: month, day: day)
    }

    static func lessons(in page: PDFPageLayout, box: PDFBox, date: SchoolDate,
                                className: String, period: Int, periodXs: [Double],
                                times: Times, pageNumber: Int, referenceBoxes: [PDFBox], using suppliedGrid: PDFGrid? = nil, check: () throws -> Void = {}) throws -> [SpecialScheduleLesson] {
        let grid = suppliedGrid ?? PDFGrid(page: page)
        let rawLines = try grid.timetableText(box,check:check).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard rawLines.count <= 3, rawLines.reduce(0, { $0 + $1.utf8.count }) <= 4096 else {
            throw PDFParseError(code: .ambiguous, page: pageNumber, stage: .lessonLines, branch:.b260)
        }
        guard !rawLines.isEmpty else { return [] }
        guard !rawLines.contains(where:RecoveryRole.hasLabelPrefix) else { throw PDFParseError(code: .unsupported, page: pageNumber, stage: .lessonLines, branch:.b261) }
        let lines = try grid.lessonFields(box, lines: rawLines,referenceBoxes:referenceBoxes,check:check)
        let covered = periodXs.enumerated().filter { box.left + 0.5 < $0.element &&
            $0.element < box.right - 0.5 }.map { $0.offset + 1 }
        guard let first = covered.first, let last = covered.last, covered.contains(period) else {
            throw PDFParseError(code: .ambiguous, page: pageNumber, stage: .gridCell, branch:.b262)
        }
        let time: String?
        if first == last {
            time = times.single[period]
        } else if let explicit = times.consecutive["\(first)-\(last)"] {
            time = explicit
        } else if let start = times.single[first]?.components(separatedBy: "〜").first,
                  let end = times.single[last]?.components(separatedBy: "〜").last {
            time = "\(start)〜\(end)"
        } else {
            time = nil
        }
        return [SpecialScheduleLesson(date: date.iso8601, className: className,
                                      period: period, spanStart: first, spanEnd: last, timeRange: time,
                                      lines: lines, page: pageNumber)]
    }

}
