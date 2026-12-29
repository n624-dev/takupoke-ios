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
    /// `unmarked`: the notes of an exam timetable are in a box and have no 「*」.
    static func read(_ pages: [PDFPageLayout], unmarked: Bool = false, check: () throws -> Void = {}) throws -> RoomLegend? {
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
            if unmarked { for room in unmarkedRooms(of: page) where !rooms.contains(room) { rooms.append(room) } }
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

    /// Without a mark, a row counts only when every part is written 「架A:架空教室A(架空棟1階)」.
    private static func unmarkedRooms(of page: PDFPageLayout) -> [Room] {
        for rows in [try? PDFGrid.contentRows(page.glyphs), PDFGrid.rows(page.glyphs).map(ordered)].compactMap({ $0 }) {
            let rooms = rows.flatMap { row -> [Room] in
                let text = row.map(\.text).joined()
                let found = parse(text).rooms
                guard found.count == PDFSchoolParser.key(text).split(separator: "/").count,
                      found.allSatisfy({ $0.alias != nil && $0.place?.contains(where: { "棟階".contains($0) }) == true }) else { return [] }
                return found
            }
            if !rooms.isEmpty { return rooms }
        }
        return []
    }

    /// Small voicing marks overlap the letter before them, so the drawing order decides within a run of
    /// text. A clear step back to the left starts another run; the runs follow their position.
    static func ordered(_ row: [PDFGlyph]) -> [PDFGlyph] {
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

/// The remarks under the first year's exam table that name the classroom of a department's exam, for example
/// 「4月1日(水)の架空演習ITの試験は、1年3組教室で架空学科のみ実施します。」 and
/// 「4月2日(木)の架空基礎の試験会場は、CNが1年1組、ESが1年2組、ITが1年3組です。」.
/// Anything written in another way is left out, so the room stays blank as in the table.
struct ExamRoomNotes: Equatable {
    struct Note: Hashable {
        let month: Int
        let day: Int
        /// The subject as compared, with the department when the remark names one for each room.
        let subject: String
        let room: String
    }

    let notes: Set<Note>

    init(_ page: PDFPageLayout) {
        // A row's punctuation can stand off its middle, so the lines of the PDF's text are read as well.
        let readings = [PDFGrid.rows(page.glyphs).map(RoomLegend.ordered), try? PDFGrid.contentRows(page.glyphs)].compactMap { $0 }
        notes = readings.reduce(into: []) { $0.formUnion(Self.parse($1.flatMap { $0 }.map(\.text).joined())) }
    }

    /// nil when the remarks do not name exactly one room for the exam.
    func room(date: String, subject: String) -> String? {
        guard let day = SchoolDate(iso8601: date) else { return nil }
        let subject = Self.subjectKey(subject)
        let rooms = Set(notes.filter { $0.month == day.month && $0.day == day.day && $0.subject == subject }.map(\.room))
        return rooms.count == 1 ? rooms.first : nil
    }

    static func parse(_ text: String) -> Set<Note> {
        var result: Set<Note> = []
        for match in matches("(?<![0-9])([0-9]{1,2})月([0-9]{1,2})日(?:\\([月火水木金土日]\\))?の([^。、,]{1,40}?)の試験(?:会場)?は[、,]?([^。]{1,200})。",
                             in: PDFSchoolParser.key(text)) {
            guard let month = Int(match[1]), let day = Int(match[2]) else { continue }
            let subject = subjectKey(match[3]), body = match[4]
            if let room = matches("^([1-5]年[1-9]組)(?:教室)?で(?:[^0-9、,。]{1,30}のみ)?(?:実施します|実施する|行います|行う)$", in: body).first?[1] {
                result.insert(Note(month: month, day: day, subject: subject, room: room))
                continue
            }
            let pair = "(CN|ES|IT)が([1-5]年[1-9]組)(?:教室)?"
            guard !matches("^" + pair + "(?:[、,]" + pair + ")*です$", in: body).isEmpty else { continue }
            for item in matches(pair, in: body) {
                result.insert(Note(month: month, day: day, subject: subject + item[1], room: item[2]))
            }
        }
        return result
    }

    /// 「架空基礎(IT)」 and 「架空基礎IT」 are the same exam.
    private static func subjectKey(_ value: String) -> String {
        PDFSchoolParser.key(value).filter { !"()・".contains($0) }
    }

    private static func matches(_ pattern: String, in text: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            (0..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
        }
    }
}
