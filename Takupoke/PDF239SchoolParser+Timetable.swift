// Strict parsing contract from 239.1 (bfc599fd5a552ced0c140497c703199547c30fd4).
// Record the physical slots already read. Unlike 239.1, a lesson cell divided above the class
// name no longer lowers the top of its class row (the lessons above the line were lost).
import Foundation

extension PDF239SchoolParser {
    static func timetable(_ page: PDFPageLayout, check: () throws -> Void)
        throws -> (lessons: [PDFLesson], provenSlots: [PDFTimetableSlot]?) {
        let grid = PDF239Grid(page: page)
        let headers = PDF239Grid.rows(page.glyphs.filter { $0.cy < page.height / 5 }).filter {
            key($0.map(\.text).joined()) == String(repeating: "12345678", count: 5)
        }
        guard headers.count == 1, headers[0].count == 40 else {
            throw PDFParseError(code: .unsupported, page: 1, stage: .periodHeading, branch:.b380)
        }
        let header = headers[0]
        let first = try grid.box(header[0].cx, header[0].cy)
        let rightEdge = header.last.flatMap { entry in try? grid.box(entry.cx, entry.cy).right }
        let classBox = try grid.box(first.left - 2, first.bottom + 20)
        guard let bodyBottom = page.lines.filter({ $0.vertical && abs($0.x1 - classBox.right) < 0.3 }).map(\.y2).max() else {
            throw PDFParseError(code: .unsupported, page: 1, stage: .gridColumn, branch:.b379)
        }
        let classRows = PDF239Grid.rows(page.glyphs.filter { classBox.left < $0.cx && $0.cx < classBox.right &&
            $0.cy > first.bottom && $0.cy < bodyBottom })
        var output: [PDFLesson] = []
        var provenSlots = [PDFTimetableSlot]()
        var fullScopeProven = true
        var classes: Set<String> = []
        for (classIndex, glyphs) in classRows.enumerated() {
            try check()
            let label = key(glyphs.map(\.text).joined())
            guard label.range(of: "^(?:[1-9]|[A-Z]{2,8})$", options: .regularExpression) != nil else {
                throw PDFParseError(code: .ambiguous, page: 1, stage: .classLabel, branch:.b378)
            }
            let y = glyphs.map(\.cy).reduce(0, +) / Double(glyphs.count)
            var row = try grid.box((classBox.left + classBox.right) / 2, y)
            let grade = try key(grid.text(grid.box(classBox.left - 2, y)).joined())
            guard grade == "AI" || grade.range(of: "^[1-9]$", options: .regularExpression) != nil else {
                throw PDFParseError(code: .ambiguous, page: 1, stage: .gradeLabel, branch:.b377)
            }
            let name = ChangeNormalizer.canonicalClassName(grade + "_" + label)
            guard classes.insert(name).inserted else { throw PDFParseError(code: .ambiguous, page: 1, stage: .duplicateClass, branch:.b376) }
            // Without the header band, which the first class cell can also span.
            let firstPeriodTop = try grid.box(header[0].cx, y).top
            let height = row.bottom - PDFTimetableRowTop.top(of: row, first: classIndex == 0, labelY: y, columns: header.map(\.cx),
                                                             firstPeriodTop: firstPeriodTop, headingBottom: first.bottom, lines: page.lines, glyphs: page.glyphs)
            let tops = PDFTimetableRowTop.boundary(near: row.top, labelY: y, height: height, columns: header.map(\.cx), lines: page.lines, betweenClasses: classIndex > 0)
            let bottoms = PDFTimetableRowTop.boundary(near: row.bottom, labelY: y, height: height, columns: header.map(\.cx), lines: page.lines,
                                                      betweenClasses: classIndex < classRows.count - 1)
            let classBottom = row.bottom
            // The row reaches as far as its furthest period; each period keeps its own edges below.
            row.top = tops.min() ?? row.top
            row.bottom = bottoms.max() ?? row.bottom
            row.top = PDFTimetableRowTop.top(of: row, first: classIndex == 0, labelY: y, columns: header.map(\.cx),
                                             firstPeriodTop: firstPeriodTop, headingBottom: first.bottom, lines: page.lines, glyphs: page.glyphs)
            var rowRegions = Set<PDFBox>()
            for (column, h) in header.enumerated() {
                try check()
                var area = row
                if classIndex > 0 { area.top = max(row.top, tops[column]) }
                area.bottom = bottoms[column]
                let cuts = Set(page.lines.filter { $0.horizontal && $0.x1 - 0.5 <= h.cx && h.cx <= $0.x2 + 0.5 &&
                    area.top + 1 < $0.y1 && $0.y1 < area.bottom - 1 }.map { ($0.y1 * 100).rounded() / 100 }).sorted()
                let edges = [area.top] + cuts + [area.bottom]
                var seen: Set<PDFBox> = []
                for i in 0..<(edges.count - 1) where edges[i + 1] - edges[i] >= 2 {
                    let box = try grid.box(h.cx, (edges[i] + edges[i + 1]) / 2)
                    // Above the first row is only the header band, even in a cell without its lower line.
                    var content = box
                    if classIndex == 0 { content.top = max(box.top, area.top) }
                    if classIndex == classRows.count - 1, let line = PDFTimetableRowTop.interruptedLine(near: classBottom, x: h.cx, lines: page.lines),
                       box.top < line - 2, classBottom + 1 < box.bottom { content.bottom = line }
                    guard seen.insert(box).inserted, !PDFTimetableRowTop.belongsToNeighbour(
                        content, of: area, above: classIndex > 0, below: classIndex < classRows.count - 1) else { continue }
                    var cell = PDFParseError.Cell(classRow: classIndex + 1, weekday: column / 8 + 1, period: column % 8 + 1)
                    let lines: [String]
                    do { lines = try grid.timetableText(content) }
                    catch var error as PDFParseError {
                        error.cell = cell
                        if error.stage == .fragmentOverlap || error.stage == .fragmentAlignment {
                            error.geometry = PDFCellGeometryDiagnostic(grid.glyphs(in: box), box: box)
                        }
                        throw error
                    }
                    if lines.isEmpty { continue }
                    cell.detectedLines = lines.count
                    guard lines.reduce(0, { $0 + $1.utf8.count }) <= 4096 else { throw PDFParseError(code: .limit, page: 1, branch:.b375) }
                    guard lines.count <= 3, !lines[0].isEmpty else { throw PDFParseError(code: .ambiguous, page: 1, stage: .lessonLines, cell: cell, branch:.b374) }
                    let fields = lines + Array(repeating: "", count: 3 - lines.count)
                    let parts = fields.map { $0.replacingOccurrences(of: "･", with: "・").components(separatedBy: "・") }
                    let parallel = lines.count == 3 && parts.allSatisfy { $0.count == 2 }
                    if parts[0].count > 1 && parts[1].count > 1 && !parallel {
                        throw PDFParseError(code: .ambiguous, page: 1, stage: .parallelLessons, cell: cell, branch:.b373)
                    }
                    if parallel && parts[0].contains(where: { $0.isEmpty }) { throw PDFParseError(code: .ambiguous, page: 1, stage: .emptySubject, cell: cell, branch:.b372) }
                    for variant in 0..<(parallel ? 2 : 1) {
                        let f = parallel ? parts.map { $0[variant] } : fields
                        output.append(PDFLesson(className: name, weekday: column / 8 + 1, period: column % 8 + 1,
                                                names: TimetableLessonNames(subject: f[0], teacher: f[1],
                                                                            room: PDF239TimetableRoomText.collapsingRepeatedVoicingMarks(f[2])),
                                                sourceText: lines.joined(separator: "\n"), page: 1))
                    }
                    if output.count > maximumRecords { throw PDFParseError(code: .limit, branch:.b371) }
                }
                if fullScopeProven { rowRegions.formUnion(seen) }
            }
            if fullScopeProven {
                if let rightEdge, provenSlots.count <= maximumRecords - header.count,
                   coversFullRow(row, from: classBox.right, to: rightEdge, regions: rowRegions) {
                    provenSlots.append(contentsOf: header.indices.map {
                        .init(className: name, weekday: $0 / 8 + 1, period: $0 % 8 + 1)
                    })
                } else { fullScopeProven = false }
            }
        }
        guard !classes.isEmpty, !output.isEmpty else { throw PDFParseError(code: .unsupported, page: 1, branch:.b370) }
        return (output, fullScopeProven ? provenSlots : nil)
    }

    // Used only to record comparison evidence. A clipped strip or an
    // uninspected gap cannot certify an empty slot.
    static func coversFullRow(_ row: PDFBox, from left: Double, to right: Double, regions: Set<PDFBox>) -> Bool {
        let tolerance = 0.3
        guard left < right, row.top < row.bottom, !regions.isEmpty, regions.count <= 512,
              regions.allSatisfy({
                  $0.top < $0.bottom && $0.left < $0.right &&
                      $0.top >= row.top - tolerance && $0.bottom <= row.bottom + tolerance &&
                      $0.left >= left && $0.right <= right
              }) else { return false }
        let inside = regions.flatMap { [$0.top, $0.bottom] }.filter { row.top < $0 && $0 < row.bottom }
        let edges = Set([row.top, row.bottom] + inside).sorted()
        let ordered = regions.sorted { $0.left == $1.left ? $0.right < $1.right : $0.left < $1.left }
        for (top, bottom) in zip(edges, edges.dropFirst()) {
            let columns = ordered.filter { $0.top <= top && $0.bottom >= bottom }
            guard let first = columns.first, let last = columns.last,
                  first.left == left, last.right == right,
                  zip(columns, columns.dropFirst()).allSatisfy({ $0.0.right == $0.1.left }) else {
                return false
            }
        }
        return true
    }

    static func rightTableEdge(on page: PDFPageLayout, row: PDFBox, after lastHeading: Double) -> Double? {
        page.lines.lazy.filter {
            $0.vertical && $0.x1 > lastHeading && $0.y1 <= row.top + 0.3 && $0.y2 >= row.bottom - 0.3
        }.map(\.x1).max()
    }
}

enum PDFTimetableRowTop {
    /// The class cell bounds its lessons. Only the first class cell can also span the supplementary
    /// period header, and only when it begins at the period heading. That header ends at the lowest line in the upper half
    /// between the top of the cell and the class name which the first period shares with half of the periods, or without
    /// one which three quarters of them share below the words of a heading, or else at the lowest line above the name which the first shares with half.
    /// Any other line divides the lessons of its periods.
    static func top(of row: PDFBox, first: Bool, labelY: Double, columns: [Double], firstPeriodTop: Double,
                    headingBottom: Double, lines: [PDFRule], glyphs: [PDFGlyph]) -> Double {
        // The two edges of one line can differ slightly between the class column and the lessons.
        let own = firstPeriodTop - row.top <= 1 ? max(row.top, firstPeriodTop) : row.top
        guard first, row.top <= headingBottom + 3 else { return own }
        let inner = lines.filter { $0.horizontal && $0.y1 > row.top + 1 && $0.y1 < labelY - 0.5 }
        guard inner.count <= 1000 else { return firstPeriodTop }
        let levels = columns.map { x in inner.filter { $0.x1 - 0.8 <= x && x <= $0.x2 + 0.8 }.map(\.y1) }
        // The parts of one line can differ slightly between the periods; the rows start at the highest part.
        let shared = Set(inner.map(\.y1)).sorted(by: >).map { y in
            levels.map { $0.filter { y - 3 <= $0 && $0 <= y }.max() }
        }
        func count(_ line: [Double?]) -> Int { line.compactMap { $0 }.count }
        let withFirst = shared.filter { $0.first.flatMap { $0 } != nil && count($0) * 2 >= columns.count }
        func upper(_ line: [Double?]) -> Bool { line.compactMap { $0 }.allSatisfy { $0 - row.top <= (labelY - row.top) * 0.5 + 0.1 } }
        // Without the first period only its text tells the header from the upper lessons of the others.
        let left = columns.count > 1 ? columns[0] - (columns[1] - columns[0]) / 2 : 0
        let upperText = glyphs.filter { $0.cx > left && row.top < $0.cy && $0.cy < labelY }
        func isHeading(_ line: [Double?]) -> Bool {
            guard let bottom = line.compactMap({ $0 }).min() else { return false }
            // The words above an earlier line belong to that one.
            let earlier = shared.filter { count($0) * 2 >= columns.count }.compactMap { $0.compactMap { $0 }.max() }.filter { $0 < bottom - 3 }.max() ?? row.top
            let text = PDF239SchoolParser.key(PDF239Grid.rows(upperText.filter { earlier < $0.cy && $0.cy < bottom }).joined().map(\.text).joined())
            return text.range(of: "時+限+|限+目+|校+時+|コ+マ+|^[0-9・･~〜,-]*$", options: .regularExpression) != nil
        }
        let header = withFirst.first(where: upper) ?? shared.first { count($0) * 4 >= columns.count * 3 && upper($0) && isHeading($0) } ?? withFirst.first
        return header?.compactMap { $0 }.min() ?? own
    }

    /// A short gap in the lower line of the table does not open the last lesson to a note below it.
    /// The line of the lessons can lie a little off the one of the class.
    static func interruptedLine(near y: Double, x: Double, lines: [PDFRule]) -> Double? {
        let near = lines.filter { $0.horizontal && abs($0.y1 - y) <= 5 }
        let right = near.filter { $0.x2 > x && $0.x1 <= x + 3 }
        return near.filter { left in left.x1 < x && x - 3 <= left.x2 && right.contains { abs($0.y1 - left.y1) <= 1 } }
            .map(\.y1).min { (abs($0 - y), $0) < (abs($1 - y), $1) }
    }

    /// The class line can lie some points off the line which separates the lessons of two classes.
    /// A period with a line on the class line keeps it, and the others follow the line which most of them share.
    /// When most periods share no line, or a nearer line and a longer one contradict each other, the class line decides: a cell beside it belongs to the class it overlaps most.
    /// `height` is the height of the row; the class name is about at its middle.
    static func boundary(near y: Double, labelY: Double, height: Double = .infinity, columns: [Double], lines: [PDFRule],
                         betweenClasses: Bool = true) -> [Double] {
        let unchanged = Array(repeating: y, count: columns.count)
        // The lines on the other side can be as far away as the class name on this side.
        let inner = lines.filter { $0.horizontal && abs($0.y1 - y) < abs(labelY - y) - 0.5 }
        guard inner.count <= 1000 else { return unchanged }
        let all = columns.map { x in inner.filter { $0.x1 - 0.8 <= x && x <= $0.x2 + 0.8 }.map(\.y1) }
        let own = all.map { $0.contains { abs($0 - y) <= 1 } }, owners = own.filter { $0 }.count
        if owners == columns.count { return unchanged }
        let part = sharedPart(of: min(height, abs(labelY - y) * 2))
        // Below the last class no other class can own a lesson: every period ends at its own lowest line.
        if !betweenClasses && y > labelY {
            let lower = lines.filter { $0.horizontal && $0.y1 > y && $0.y1 - y <= max(abs(labelY - y) * 2, height.isFinite ? height : 0, 30) }.sorted { $0.x1 < $1.x1 }
            guard lower.count <= 1000 else { return unchanged }
            // The lines further down, with the parts which touch put together, and the borders which go on below the class line.
            var spans: [(y: Double, left: Double, right: Double)] = []
            for line in lower {
                if let i = spans.firstIndex(where: { abs($0.y - line.y1) <= 1 && line.x1 <= $0.right + 3 }) { spans[i].right = max(spans[i].right, line.x2) }
                else { spans.append((line.y1, line.x1, line.x2)) }
            }
            // A border of the table can end a little below the class line. That does not make a cell. A border can also be interrupted.
            let below = spans.isEmpty ? [] : lines.filter { $0.vertical && $0.y1 <= y + 5.5 && $0.y2 >= y + 0.5 }
            guard below.count <= 1000 else { return unchanged }
            let borders = Set(below.filter { line in
                line.y2 >= y + 2.5 ? line.y1 < y + 4 : below.contains { $0.y2 >= y + 2.5 && abs($0.x1 - line.x1) <= 1 && $0.y1 <= line.y2 + 3 }
            }.map(\.x1))
            return columns.indices.map { index in
                guard !own[index] else { return y }
                let x = columns[index]
                // The cell at the class line is read down to its own lower line. A line further down only belongs to it when
                // borders go on to both sides of it. Some periods can share the cell; a band over all of them is not a lesson.
                let goesOn = spans.contains { span in
                    guard span.left - 0.8 <= x && x <= span.right + 0.8 else { return false }
                    // The line can end at the inner side of thick borders.
                    let beside = borders.filter { span.left - 3 <= $0 && $0 <= span.right + 3 }
                    guard let left = beside.filter({ $0 < x }).max(), let right = beside.filter({ $0 > x }).min() else { return span.y - y <= 10 }
                    return columns.contains { $0 < left || right < $0 }
                }
                return goesOn ? y : all[index].filter { $0 <= y && y - $0 <= 10 }.max() ?? y
            }
        }
        // The periods without the class line look for their own. The parts of one line can differ slightly between them.
        let open = Set(zip(all, own).filter { !$0.1 }.flatMap(\.0))
        func shared(within reach: Double) -> [(parts: [Double?], count: Int, distance: Double, furthest: Double)] {
            let levels = zip(all, own).map { lines, own in own ? [] : lines.filter { abs($0 - y) <= reach } }
            return Set(levels.joined()).sorted().map { level in
                let parts = levels.map { $0.filter { level <= $0 && $0 <= level + 1 }.min() }, found = parts.compactMap { $0 }
                // The furthest part counts also when the line is looked for from a nearer one, or when it is out of reach.
                let furthest = open.filter { abs($0 - level) <= 1 }.map { abs($0 - y) }.max()
                return (parts, found.count, found.map { abs($0 - y) }.min() ?? .infinity, furthest ?? .infinity)
            }.filter { level in
                // Further off most of all periods must have the line: such a line of a few periods divides their lesson.
                // Where some periods have the class line, a line that far off always divides lessons, also in equal parts.
                level.count * 2 > columns.count - owners && (level.count + owners) * 2 > columns.count &&
                    (owners == 0 && level.count * 2 > columns.count || level.furthest < part)
            }
        }
        var candidates = shared(within: 10)
        if betweenClasses && candidates.isEmpty {
            // The nearest shared line ends the cells of these periods, however far it is.
            let far = shared(within: .infinity)
            let nearest = far.map(\.distance).min() ?? 0
            candidates = far.filter { $0.distance <= nearest + 1 }
        }
        guard let best = candidates.max(by: { ($0.count, -$0.distance) < ($1.count, -$1.distance) }),
              let level = best.parts.compactMap({ $0 }).min() else { return unchanged }
        // The line which most periods share must also be the nearest one; otherwise either could be the boundary.
        guard !candidates.contains(where: { other in
            other.distance <= best.distance + 0.01 && abs((other.parts.compactMap { $0 }.min() ?? level) - level) > 1
        }) else { return unchanged }
        return columns.indices.map { own[$0] ? y : best.parts[$0] ?? level }
    }

    /// A line is not drawn 30% of a row off, but a divided cell can share only one of its parts.
    /// The parts of one line differ by up to a point.
    private static func sharedPart(of height: Double) -> Double { height * 0.3 - 1 }

    /// Single periods can still have a line some points off. The strip between them is a
    /// part of the neighbouring row's cell, not a lesson of this row.
    /// A cell which covers most of both rows is a lesson the classes share. So is one which takes a large part of this row.
    static func belongsToNeighbour(_ cell: PDFBox, of row: PDFBox, above: Bool, below: Bool) -> Bool {
        let shared = min(cell.bottom, row.bottom) - max(cell.top, row.top)
        // The line of this period can be the nearest part of a line which is a point further off elsewhere.
        return shared * 2 < min(cell.bottom - cell.top, row.bottom - row.top) && shared < sharedPart(of: row.bottom - row.top) - 1 &&
            ((above && cell.top < row.top - 1) || (below && cell.bottom > row.bottom + 1))
    }
}

enum PDF239TimetableRoomText {
    static func collapsingRepeatedVoicingMarks(_ room: String) -> String {
        var output = String()
        var afterHalfwidthKana = false
        var repeatedMark: UInt32?
        for scalar in room.unicodeScalars {
            let value = scalar.value
            if (0xFF66...0xFF9D).contains(value) {
                afterHalfwidthKana = true
                repeatedMark = nil
            } else if value == 0xFF9E || value == 0xFF9F {
                if afterHalfwidthKana {
                    afterHalfwidthKana = false
                    repeatedMark = value
                } else if repeatedMark == value {
                    continue
                } else {
                    repeatedMark = nil
                }
            } else {
                afterHalfwidthKana = false
                repeatedMark = nil
            }
            output.unicodeScalars.append(scalar)
        }
        return output
    }
}
