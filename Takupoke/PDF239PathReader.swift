// Strict parsing contract from 239.1 (bfc599fd5a552ced0c140497c703199547c30fd4).
// Only type names and fixed failure IDs are adapted; no recovery proof is implied.
import Foundation

/// The visible area as far as rectangles describe it. Every clipping path counts with its bounding box,
/// so the area can only be too large: a rule that is painted is never dropped.
struct PDFRuleClip: Equatable {
    var left = -Double.infinity, top = -Double.infinity, right = Double.infinity, bottom = Double.infinity
    /// A rule on the edge of the area is still partly visible.
    static let edge = 1.5

    mutating func intersect(left: Double, top: Double, right: Double, bottom: Double) {
        self.left = max(self.left, left); self.top = max(self.top, top)
        self.right = min(self.right, right); self.bottom = min(self.bottom, bottom)
    }

    /// `reach` is how far the painted line extends from its center, infinite when unknown.
    /// It decides whether a line beside the area is still seen; along its length a line ends at the area.
    func visible(_ rule: PDFRule, reach: Double = 0) -> PDFRule? {
        guard left < right, top < bottom else { return nil }
        let edge = max(Self.edge, reach)
        if rule.x1 < rule.x2 {
            let x1 = max(rule.x1, left), x2 = min(rule.x2, right)
            guard x1 < x2, top - edge <= rule.y1, rule.y1 <= bottom + edge else { return nil }
            return PDFRule(x1: x1, y1: rule.y1, x2: x2, y2: rule.y2)
        }
        let y1 = max(rule.y1, top), y2 = min(rule.y2, bottom)
        guard y1 < y2, left - edge <= rule.x1, rule.x1 <= right + edge else { return nil }
        return PDFRule(x1: rule.x1, y1: y1, x2: rule.x2, y2: y2)
    }
}

/// A divider that is drawn as a row of small filled squares instead of a dashed line.
enum PDFDottedRules {
    struct Dot {
        var left, top, right, bottom: Double
        var size: Double { right - left }
        /// A square whose sides are as thin as a rule.
        var isSquare: Bool {
            let width = right - left, height = bottom - top
            return width > 0.1 && width <= 2.1 && height > 0.1 && height <= 2.1 && abs(width - height) < 0.3
        }
    }
    static let minimumDots = 8
    typealias Row = (rule: PDFRule, reach: Double)

    /// The rows of squares among the shapes of one fill, each with the painted half width.
    /// `work` stops the search when it is false.
    static func rules(in shapes: [Dot], work: () -> Bool = { true }) -> [Row] {
        let dots = shapes.filter(\.isSquare)
        guard dots.count >= minimumDots,
              let across = rows(dots, line: \.top, position: \.left, work: work),
              let down = rows(dots, line: \.left, position: \.top, work: work) else { return [] }
        var result: [Row] = []
        for row in across {
            let first = dots[row[0]], last = dots[row[row.count - 1]], y = (first.top + first.bottom) / 2
            result.append((PDFRule(x1: first.left, y1: y, x2: last.right, y2: y), first.size / 2))
        }
        for column in down {
            let first = dots[column[0]], last = dots[column[column.count - 1]], x = (first.left + first.right) / 2
            result.append((PDFRule(x1: x, y1: first.top, x2: x, y2: last.bottom), first.size / 2))
        }
        return result
    }

    /// The rows of squares that divide a cell: both ends reach a solid rule of the table. All rows and rules of the
    /// page must be known. A row under a text ends inside the cell, and rows beside each other are a shaded area.
    static func dividers(_ dotted: [Row], in table: [PDFRule], work: () -> Bool = { true }) -> [PDFRule] {
        guard !dotted.isEmpty,
              let across = single(dotted.filter { $0.rule.horizontal }, line: \.y1, start: \.x1, end: \.x2, work: work),
              let down = single(dotted.filter { $0.rule.vertical }, line: \.x1, start: \.y1, end: \.y2, work: work) else { return [] }
        let vertical = table.filter(\.vertical).sorted { $0.x1 < $1.x1 }
        let horizontal = table.filter(\.horizontal).sorted { $0.y1 < $1.y1 }
        func meets(_ rules: [PDFRule], at position: Double, along line: Double, place: KeyPath<PDFRule, Double>,
                   start: KeyPath<PDFRule, Double>, end: KeyPath<PDFRule, Double>) -> Bool {
            var low = 0, high = rules.count
            while low < high {
                let middle = (low + high) / 2
                if rules[middle][keyPath: place] < position - reachOfEnds { low = middle + 1 } else { high = middle }
            }
            while low < rules.count, rules[low][keyPath: place] <= position + reachOfEnds {
                guard work() else { return false }
                if rules[low][keyPath: start] <= line + reachOfEnds, rules[low][keyPath: end] >= line - reachOfEnds { return true }
                low += 1
            }
            return false
        }
        return (across + down).map(\.rule).filter { rule in
            rule.horizontal
                ? meets(vertical, at: rule.x1, along: rule.y1, place: \.x1, start: \.y1, end: \.y2)
                    && meets(vertical, at: rule.x2, along: rule.y1, place: \.x1, start: \.y1, end: \.y2)
                : meets(horizontal, at: rule.y1, along: rule.x1, place: \.y1, start: \.x1, end: \.x2)
                    && meets(horizontal, at: rule.y2, along: rule.x1, place: \.y1, start: \.x1, end: \.x2)
        }
    }
    /// How far from the table's rule a divider can end: less than one square, its gap and half the rule.
    static let reachOfEnds = 2.2

    /// The rows with no other row beside them. Two dividers of one cell have at least a line of text between them;
    /// dividers of neighboring cells can overlap a little at the rule between the cells.
    private static func single(_ rows: [Row], line: KeyPath<PDFRule, Double>, start: KeyPath<PDFRule, Double>,
                               end: KeyPath<PDFRule, Double>, work: () -> Bool) -> [Row]? {
        let sorted = rows.sorted { $0.rule[keyPath: line] < $1.rule[keyPath: line] }
        var beside = Set<Int>()
        for index in sorted.indices {
            let row = sorted[index]
            var next = index + 1
            while next < sorted.count {
                guard work() else { return nil }
                let other = sorted[next], distance = other.rule[keyPath: line] - row.rule[keyPath: line]
                guard distance <= max(row.reach * 6 + 0.2, 4) else { break }
                let shared = min(row.rule[keyPath: end], other.rule[keyPath: end]) - max(row.rule[keyPath: start], other.rule[keyPath: start])
                if distance >= 0.2, shared > reachOfEnds * 2 {
                    beside.insert(index); beside.insert(next)
                }
                next += 1
            }
        }
        return sorted.indices.filter { !beside.contains($0) }.map { sorted[$0] }
    }

    /// Runs of dots on one line whose gaps are at most twice the size of a dot, as indices.
    private static func rows(_ dots: [Dot], line: KeyPath<Dot, Double>, position: KeyPath<Dot, Double>,
                             work: () -> Bool) -> [[Int]]? {
        var lines: [[Int]] = []
        for index in dots.indices.sorted(by: { dots[$0][keyPath: line] < dots[$1][keyPath: line] }) {
            guard work() else { return nil }
            if let start = lines.last?.first, dots[index][keyPath: line] - dots[start][keyPath: line] < 0.2 {
                lines[lines.count - 1].append(index)
            } else { lines.append([index]) }
        }
        var rows: [[Int]] = []
        for indices in lines {
            var row: [Int] = []
            for index in indices.sorted(by: { dots[$0][keyPath: position] < dots[$1][keyPath: position] }) {
                guard work() else { return nil }
                if let last = row.last,
                   dots[index][keyPath: position] - dots[last][keyPath: position] - dots[index].size > dots[index].size * 2 + 0.05 {
                    rows.append(row)
                    row = []
                }
                row.append(index)
            }
            rows.append(row)
        }
        return rows.filter { $0.count >= minimumDots }
    }
}

#if canImport(PDFKit)
import PDFKit
import CoreGraphics

struct PDF239DisplayTransform {
    let media: CGRect
    let rotation: Int
    var width: CGFloat { rotation == 90 || rotation == 270 ? media.height : media.width }
    var height: CGFloat { rotation == 90 || rotation == 270 ? media.width : media.height }
    func point(_ p: CGPoint) -> CGPoint {
        let x = p.x - media.minX, y = p.y - media.minY
        switch rotation {
        case 90: return CGPoint(x: y, y: x)
        case 180: return CGPoint(x: media.width - x, y: y)
        case 270: return CGPoint(x: media.height - y, y: media.width - x)
        default: return CGPoint(x: x, y: media.height - y)
        }
    }
    func rect(_ r: CGRect) -> CGRect {
        [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.minX, y: r.maxY),
         CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY)].map(point).reduce(CGRect.null) {
            $0.union(CGRect(origin: $1, size: .zero))
        }
    }
}

final class PDF239PathReader {
    let transform: PDF239DisplayTransform
    let check: () throws -> Void
    /// Also reads a divider that is drawn as a row of small filled squares.
    let dottedRules: Bool
    private var dottedLines: [PDFDottedRules.Row] = []
    var ctm = CGAffineTransform.identity
    private var stack: [(ctm: CGAffineTransform, clip: PDFRuleClip, lineWidth: Double)] = []
    /// Only decides whether a stroke reaches into the clipped area. Infinite when it cannot be read.
    private var lineWidth = 1.0
    private var clip = PDFRuleClip()
    private var clipPending = false
    private var curved = false
    var paths: [[CGPoint]] = []
    var lines: [PDFRule] = []
    var arrows: [PDFArrow] = []
    var failure: Error?
    var operations = 0
    private var paintWork = 0
    private static let maximumPaintWork = 1_000_000

    private struct PathBounds {
        var left: CGFloat
        var right: CGFloat
        var top: CGFloat
        var bottom: CGFloat
    }

    init(transform: PDF239DisplayTransform, dottedRules: Bool = false, check: @escaping () throws -> Void) {
        self.transform = transform; self.dottedRules = dottedRules; self.check = check
    }
    static func state(_ info: UnsafeMutableRawPointer?) -> PDF239PathReader? {
        guard let info = info else { return nil }
        let s = Unmanaged<PDF239PathReader>.fromOpaque(info).takeUnretainedValue()
        guard s.failure == nil else { return nil }
        s.operations += 1
        if s.operations > 1000000 { s.failure = PDFParseError(code: .limit, branch:.b353); return nil }
        if s.operations % 128 == 0 { do { try s.check() } catch { s.failure = error } }
        return s.failure == nil ? s : nil
    }
    func numbers(_ scanner: CGPDFScannerRef, _ count: Int) -> [CGFloat]? {
        var result: [CGFloat] = []
        for _ in 0..<count {
            var n: CGPDFReal = 0
            guard CGPDFScannerPopNumber(scanner, &n), n.isFinite else { failure = PDFParseError(code: .unreadable, branch:.b352); return nil }
            result.insert(CGFloat(n), at: 0)
        }
        return result
    }
    func position(_ x: CGFloat, _ y: CGFloat) -> CGPoint { transform.point(CGPoint(x: x, y: y).applying(ctm)) }
    func close() {
        if let start = paths.last?.first { paths[paths.count - 1].append(start) }
    }
    func line(_ a: CGPoint, _ b: CGPoint, reach: Double = 0) {
        if abs(a.x - b.x) < 0.2, abs(a.y - b.y) > 0.1 {
            add(PDFRule(x1: Double((a.x + b.x) / 2), y1: Double(min(a.y, b.y)), x2: Double((a.x + b.x) / 2), y2: Double(max(a.y, b.y))), reach: reach)
        } else if abs(a.y - b.y) < 0.2, abs(a.x - b.x) > 0.1 {
            add(PDFRule(x1: Double(min(a.x, b.x)), y1: Double((a.y + b.y) / 2), x2: Double(max(a.x, b.x)), y2: Double((a.y + b.y) / 2)), reach: reach)
        }
        if lines.count > 100000 { failure = PDFParseError(code: .limit, branch:.b351) }
    }
    private func add(_ rule: PDFRule, reach: Double) {
        if let visible = clip.visible(rule, reach: reach) { lines.append(visible) }
    }
    /// Never less than the painted half width, whatever the direction of the stroke.
    private var strokeReach: Double {
        guard lineWidth.isFinite else { return .infinity }
        let reach = lineWidth / 2 * Double((ctm.a * ctm.a + ctm.b * ctm.b + ctm.c * ctm.c + ctm.d * ctm.d).squareRoot())
        return reach.isFinite ? reach : .infinity
    }
    private func applyGraphicsState(_ scanner: CGPDFScannerRef) {
        var name: UnsafePointer<CChar>?, dictionary: CGPDFDictionaryRef?
        guard CGPDFScannerPopName(scanner, &name), let name,
              let object = CGPDFContentStreamGetResource(CGPDFScannerGetContentStream(scanner), "ExtGState", String(cString: name)),
              CGPDFObjectGetValue(object, .dictionary, &dictionary), let dictionary else { lineWidth = .infinity; return }
        var width: CGPDFReal = 0, other: CGPDFObjectRef?
        if CGPDFDictionaryGetNumber(dictionary, "LW", &width) {
            lineWidth = width.isFinite ? abs(Double(width)) : .infinity
        } else if CGPDFDictionaryGetObject(dictionary, "LW", &other) { lineWidth = .infinity }
    }
    /// A clipping path takes effect after the operator that ends it.
    private func endPath() {
        if clipPending, !curved {
            let points = paths.joined()
            if let first = points.first {
                var box = (left: first.x, top: first.y, right: first.x, bottom: first.y)
                for point in points {
                    guard consumePaintWork() else { return }
                    box = (min(box.left, point.x), min(box.top, point.y), max(box.right, point.x), max(box.bottom, point.y))
                }
                clip.intersect(left: Double(box.left), top: Double(box.top), right: Double(box.right), bottom: Double(box.bottom))
            }
        }
        clipPending = false
        curved = false
        paths.removeAll(keepingCapacity: true)
    }
    // Operator limits do not cover work within one paint callback. Charge point
    // visits, path visits, stem comparisons and stroke segments across the page.
    private func consumePaintWork() -> Bool {
        guard failure == nil else { return false }
        paintWork += 1
        guard paintWork <= Self.maximumPaintWork else {
            failure = PDFParseError(code: .limit, branch:.b350)
            return false
        }
        if paintWork % 128 == 0 {
            do { try check() } catch { failure = error; return false }
        }
        return true
    }

    private func bounds(of path: [CGPoint]) -> PathBounds? {
        guard let first = path.first else { return nil }
        var result = PathBounds(left: first.x, right: first.x, top: first.y, bottom: first.y)
        for point in path {
            guard consumePaintWork() else { return nil }
            result.left = min(result.left, point.x); result.right = max(result.right, point.x)
            result.top = min(result.top, point.y); result.bottom = max(result.bottom, point.y)
        }
        return result
    }

    func paint(fill: Bool, stroke: Bool) {
        defer { endPath() }
        guard failure == nil else { return }
        do { try check() } catch { failure = error; return }
        var pathBounds: [PathBounds?] = []
        if fill {
            var stems: [PathBounds] = []
            pathBounds.reserveCapacity(paths.count)
            for path in paths {
                guard consumePaintWork() else { return }
                let box = bounds(of: path)
                guard failure == nil else { return }
                pathBounds.append(box)
                if path.count >= 4, let box, box.right - box.left < 2.1, box.bottom - box.top > 5 {
                    stems.append(box)
                }
            }
            // The supported calendar draws each arrow as a narrow stem and a filled triangle.
            for path in paths {
                guard consumePaintWork() else { return }
                var vertices = path
                if vertices.count == 4, vertices.first == vertices.last { vertices.removeLast() }
                guard vertices.count == 3 else { continue }
                let sorted = vertices.sorted { $0.y < $1.y }
                let a = sorted[0], b = sorted[1], tip = sorted[2]
                guard abs(a.y - b.y) < 1, (3...12).contains(abs(a.x - b.x)),
                      (3...12).contains(tip.y - max(a.y, b.y)),
                      abs(tip.x - (a.x + b.x) / 2) < 1 else { continue }
                var matchedStem: PathBounds?
                var ambiguous = false
                for stem in stems {
                    guard consumePaintWork() else { return }
                    guard abs((stem.left + stem.right) / 2 - tip.x) < 2,
                          abs(stem.bottom - max(a.y, b.y)) < 2 else { continue }
                    if matchedStem != nil { ambiguous = true; break }
                    matchedStem = stem
                }
                if let stem = matchedStem, !ambiguous {
                    arrows.append(PDFArrow(x: Double(tip.x), top: Double(stem.top), bottom: Double(tip.y)))
                }
            }
        }
        for (index, path) in paths.enumerated() {
            guard consumePaintWork() else { return }
            guard path.count >= 2 else { continue }
            if fill, let box = pathBounds[index] {
                let l = box.left, r = box.right, t = box.top, b = box.bottom
                // Thin painted rectangles form the grid; ignore broad fills and highlights.
                if r - l <= 2.1, b - t > 3 { line(CGPoint(x: (l + r) / 2, y: t), CGPoint(x: (l + r) / 2, y: b)) }
                else if b - t <= 2.1, r - l > 3 { line(CGPoint(x: l, y: (t + b) / 2), CGPoint(x: r, y: (t + b) / 2)) }
            }
            if stroke {
                let reach = strokeReach
                for i in 1..<path.count {
                    guard consumePaintWork() else { return }
                    line(path[i - 1], path[i], reach: reach)
                }
            }
        }
        if fill, dottedRules {
            let shapes = pathBounds.compactMap { box in
                box.map { PDFDottedRules.Dot(left: Double($0.left), top: Double($0.top), right: Double($0.right), bottom: Double($0.bottom)) }
            }
            for dotted in PDFDottedRules.rules(in: shapes, work: consumePaintWork) {
                if let visible = clip.visible(dotted.rule, reach: dotted.reach) { dottedLines.append((visible, dotted.reach)) }
            }
        }
    }
    func read(_ page: CGPDFPage) throws -> [PDFRule] {
        guard let table = CGPDFOperatorTableCreate() else { throw PDFParseError(code: .unreadable, branch:.b349) }
        defer { CGPDFOperatorTableRelease(table) }
        CGPDFOperatorTableSetCallback(table, "q") { _, p in
            guard let s = PDF239PathReader.state(p) else { return }
            if s.stack.count >= 64 { s.failure = PDFParseError(code: .limit, branch:.b348) } else { s.stack.append((s.ctm, s.clip, s.lineWidth)) }
        }
        CGPDFOperatorTableSetCallback(table, "Q") { _, p in
            guard let s = PDF239PathReader.state(p) else { return }
            if let value = s.stack.popLast() { s.ctm = value.ctm; s.clip = value.clip; s.lineWidth = value.lineWidth } else { s.failure = PDFParseError(code: .unreadable, branch:.b347) }
        }
        CGPDFOperatorTableSetCallback(table, "cm") { scanner, p in
            guard let s = PDF239PathReader.state(p), let n = s.numbers(scanner, 6) else { return }
            s.ctm = CGAffineTransform(a: n[0], b: n[1], c: n[2], d: n[3], tx: n[4], ty: n[5]).concatenating(s.ctm)
        }
        CGPDFOperatorTableSetCallback(table, "w") { scanner, p in
            guard let s = PDF239PathReader.state(p) else { return }
            var width: CGPDFReal = 0
            s.lineWidth = CGPDFScannerPopNumber(scanner, &width) && width.isFinite ? abs(Double(width)) : .infinity
        }
        CGPDFOperatorTableSetCallback(table, "gs") { scanner, p in PDF239PathReader.state(p)?.applyGraphicsState(scanner) }
        CGPDFOperatorTableSetCallback(table, "m") { scanner, p in
            guard let s = PDF239PathReader.state(p), let n = s.numbers(scanner, 2) else { return }
            s.paths.append([s.position(n[0], n[1])])
            if s.paths.count > 10000 { s.failure = PDFParseError(code: .limit, branch:.b346) }
        }
        CGPDFOperatorTableSetCallback(table, "l") { scanner, p in
            guard let s = PDF239PathReader.state(p), let n = s.numbers(scanner, 2), !s.paths.isEmpty else { return }
            s.paths[s.paths.count - 1].append(s.position(n[0], n[1]))
            if s.paths[s.paths.count - 1].count > 10000 { s.failure = PDFParseError(code: .limit, branch:.b345) }
        }
        CGPDFOperatorTableSetCallback(table, "re") { scanner, p in
            guard let s = PDF239PathReader.state(p), let n = s.numbers(scanner, 4) else { return }
            let x = n[0], y = n[1], w = n[2], h = n[3]
            s.paths.append([s.position(x, y), s.position(x + w, y), s.position(x + w, y + h), s.position(x, y + h), s.position(x, y)])
            if s.paths.count > 10000 { s.failure = PDFParseError(code: .limit, branch:.b344) }
        }
        CGPDFOperatorTableSetCallback(table, "h") { _, p in PDF239PathReader.state(p)?.close() }
        CGPDFOperatorTableSetCallback(table, "S") { _, p in PDF239PathReader.state(p)?.paint(fill: false, stroke: true) }
        CGPDFOperatorTableSetCallback(table, "s") { _, p in let s = PDF239PathReader.state(p); s?.close(); s?.paint(fill: false, stroke: true) }
        CGPDFOperatorTableSetCallback(table, "f") { _, p in PDF239PathReader.state(p)?.paint(fill: true, stroke: false) }
        CGPDFOperatorTableSetCallback(table, "F") { _, p in PDF239PathReader.state(p)?.paint(fill: true, stroke: false) }
        CGPDFOperatorTableSetCallback(table, "f*") { _, p in PDF239PathReader.state(p)?.paint(fill: true, stroke: false) }
        CGPDFOperatorTableSetCallback(table, "B") { _, p in PDF239PathReader.state(p)?.paint(fill: true, stroke: true) }
        CGPDFOperatorTableSetCallback(table, "B*") { _, p in PDF239PathReader.state(p)?.paint(fill: true, stroke: true) }
        CGPDFOperatorTableSetCallback(table, "b") { _, p in let s = PDF239PathReader.state(p); s?.close(); s?.paint(fill: true, stroke: true) }
        CGPDFOperatorTableSetCallback(table, "b*") { _, p in let s = PDF239PathReader.state(p); s?.close(); s?.paint(fill: true, stroke: true) }
        CGPDFOperatorTableSetCallback(table, "n") { _, p in PDF239PathReader.state(p)?.endPath() }
        for op in ["W", "W*"] {
            CGPDFOperatorTableSetCallback(table, op) { _, p in PDF239PathReader.state(p)?.clipPending = true }
        }
        // Curves cannot form supported table rules. Drop that subpath instead of joining across a curve.
        for op in ["c", "v", "y"] {
            CGPDFOperatorTableSetCallback(table, op) { _, p in
                guard let s = PDF239PathReader.state(p) else { return }
                s.curved = true
                guard !s.paths.isEmpty else { return }
                s.paths[s.paths.count - 1].removeAll()
            }
        }
        // Form XObjects may contain an otherwise unseen part of the table. Fail closed.
        CGPDFOperatorTableSetCallback(table, "Do") { _, p in
            PDF239PathReader.state(p)?.failure = PDFParseError(code: .unsupported, stage: .vectorObjects, branch:.b343)
        }
        let stream = CGPDFContentStreamCreateWithPage(page)
        defer { CGPDFContentStreamRelease(stream) }
        let scanner = CGPDFScannerCreate(stream, table, Unmanaged.passUnretained(self).toOpaque())
        defer { CGPDFScannerRelease(scanner) }
        let succeeded = CGPDFScannerScan(scanner)
        // Only now all rules are known which a dotted divider can end at.
        lines += PDFDottedRules.dividers(dottedLines, in: lines, work: consumePaintWork)
        if let failure = failure { throw failure }
        try check()
        guard succeeded else { throw PDFParseError(code: .unreadable, branch:.b342) }
        return lines
    }
}
#endif
