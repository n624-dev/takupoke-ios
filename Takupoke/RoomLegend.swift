import Foundation

/// The notes under a timetable PDF's table that explain its short room names, for example
/// 「* 架A:架空教室A(架空棟1階)/架空教室B(架空棟2階)」 and 「* 芸術/音楽:架空教室C,美術:架空教室D」.
struct RoomLegend: Codable, Equatable, Sendable {
    struct Room: Codable, Equatable, Sendable {
        /// As printed; nil when the notes give only the full name.
        let alias: String?
        let name: String
        /// 「架空棟1階」; nil when the notes do not name it.
        let place: String?

        var fullName: String { place.map { name + "（" + $0 + "）" } ?? name }
    }
    /// One option of the art elective and its room, in the printed order.
    struct Elective: Codable, Equatable, Sendable {
        let option: String
        let room: String
    }

    let rooms: [Room]
    let electives: [Elective]

    static let maximumItems = 200
    static let maximumLength = 80

    var isValid: Bool {
        func valid(_ text: String) -> Bool { !text.isEmpty && text.count <= Self.maximumLength }
        return !(rooms.isEmpty && electives.isEmpty) && rooms.count + electives.count <= Self.maximumItems &&
            rooms.allSatisfy { valid($0.name) && ($0.alias.map(valid) ?? true) && ($0.place.map(valid) ?? true) } &&
            electives.allSatisfy { valid($0.option) && valid($0.room) }
    }

    /// The notes never decide whether a timetable is accepted: anything unexpected is left out.
    static func read(_ pages: [PDFPageLayout], check: () throws -> Void = {}) throws -> RoomLegend? {
        var rooms: [Room] = [], electives: [Elective] = []
        for page in pages {
            try check()
            for line in lines(of: page) {
                let parsed = parse(line)
                for room in parsed.rooms where !rooms.contains(room) { rooms.append(room) }
                for elective in parsed.electives where !electives.contains(where: { $0.option == elective.option }) {
                    electives.append(elective)
                }
            }
        }
        let legend = RoomLegend(rooms: rooms, electives: electives)
        return legend.isValid ? legend : nil
    }

    /// The text of every row that begins with 「*」, without the mark.
    static func lines(of page: PDFPageLayout) -> [String] {
        let marks = page.glyphs.filter { ["*", "＊"].contains($0.text.trimmingCharacters(in: .whitespaces)) }
        guard !marks.isEmpty, marks.count <= 100 else { return [] }
        return marks.sorted { $0.cy < $1.cy }.compactMap { mark in
            let reach = max(mark.height * 0.4, 1)
            let row = page.glyphs.filter { abs($0.cy - mark.cy) <= reach }
            // A mark inside the table, after a class or another cell, is not a note.
            guard !row.contains(where: { $0.cx < mark.cx && !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }) else { return nil }
            let text = ordered(row).map(\.text).joined()
            return String(text.drop { $0.isWhitespace }.dropFirst())
        }
    }

    /// Small voicing marks overlap the letter before them, so the drawing order decides within a run of
    /// text. A clear step back to the left starts another run; the runs follow their position.
    private static func ordered(_ row: [PDFGlyph]) -> [PDFGlyph] {
        guard row.allSatisfy({ $0.sourceOrder != nil }), Set(row.compactMap(\.sourceOrder)).count == row.count else {
            return row.sorted { $0.cx < $1.cx }
        }
        var runs: [[PDFGlyph]] = []
        for glyph in row.sorted(by: { $0.sourceOrder! < $1.sourceOrder! }) {
            if let last = runs.last?.last, glyph.cx >= last.cx - max(last.height, glyph.height) * 0.6 {
                runs[runs.count - 1].append(glyph)
            } else { runs.append([glyph]) }
        }
        return runs.sorted { $0.map(\.cx).min()! < $1.map(\.cx).min()! }.flatMap { $0 }
    }

    static func parse(_ line: String) -> (rooms: [Room], electives: [Elective]) {
        let text = PDFSchoolParser.key(line)
        var rooms: [Room] = [], electives: [Elective] = []
        for item in text.split(separator: "/").map(String.init) {
            let pairs = item.split(separator: ",").map { $0.split(separator: ":", omittingEmptySubsequences: false).map(String.init) }
            if pairs.count > 1 {
                // 「音楽:架空教室C,美術:架空教室D」. A sentence with commas has no such pairs.
                if pairs.allSatisfy({ $0.count == 2 && !$0[0].isEmpty && !$0[1].isEmpty }) {
                    electives += pairs.map { Elective(option: $0[0], room: $0[1]) }
                }
                continue
            }
            if let colon = item.firstIndex(of: ":") {
                let alias = String(item[..<colon])
                let (name, place) = splitPlace(String(item[item.index(after: colon)...]))
                guard !alias.isEmpty, !(name.isEmpty && place == nil) else { continue }
                rooms.append(Room(alias: alias, name: name.isEmpty ? alias : name, place: place))
            } else {
                let (name, place) = splitPlace(item)
                guard !name.isEmpty, let place else { continue }
                rooms.append(Room(alias: nil, name: name, place: place))
            }
        }
        return (rooms, electives)
    }

    /// 「架空教室A(架空棟1階)」 → (架空教室A, 架空棟1階); only the last parenthesis is the place.
    private static func splitPlace(_ value: String) -> (name: String, place: String?) {
        guard value.hasSuffix(")"), let open = value.lastIndex(of: "(") else { return (value, nil) }
        let place = String(value[value.index(after: open)..<value.index(before: value.endIndex)])
        return place.isEmpty ? (value, nil) : (String(value[..<open]), place)
    }
}
