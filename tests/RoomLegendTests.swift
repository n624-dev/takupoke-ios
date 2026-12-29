import XCTest
@testable import TakupokeParsing

final class RoomLegendTests: XCTestCase {
    private func glyphs(_ text: String, x: Double, y: Double, order: Int = 0) -> [PDFGlyph] {
        text.enumerated().map { index, character in
            PDFGlyph(text: String(character), x: x + Double(index) * 8, y: y, width: 8, height: 8, sourceOrder: order + index)
        }
    }

    private func page(_ glyphs: [PDFGlyph]) -> PDFPageLayout {
        PDFPageLayout(width: 800, height: 600, glyphs: glyphs, lines: [])
    }

    func testNotesUnderTheTableGiveRoomsAndElectives() throws {
        let legend = try XCTUnwrap(RoomLegend.read([page(
            glyphs("* 架A：架空教室A（架空棟1階）/架空広場（架空棟2階）", x: 40, y: 500) +
            glyphs("* 芸術/音楽：架空教室C，美術：架空教室D", x: 40, y: 520, order: 100) +
            glyphs("架空科目A 架B", x: 40, y: 200, order: 200))]))
        XCTAssertEqual(legend.rooms, [
            .init(alias: "架A", name: "架空教室A", place: "架空棟1階"),
            .init(alias: nil, name: "架空広場", place: "架空棟2階"),
        ])
        XCTAssertEqual(legend.rooms[0].fullName, "架空教室A（架空棟1階）")
        XCTAssertEqual(legend.electives, [.init(option: "音楽", room: "架空教室C"), .init(option: "美術", room: "架空教室D")])
    }

    func testAMarkInsideTheTableAndASentenceAreNotNotes() throws {
        XCTAssertNil(try RoomLegend.read([page(glyphs("4XY * 架A：架空教室A（架空棟1階）", x: 40, y: 200))]))
        XCTAssertNil(try RoomLegend.read([page(glyphs("* 架空の連絡，当日に確認すること", x: 40, y: 500))]))
        XCTAssertNil(try RoomLegend.read([page(glyphs("架A：架空教室A（架空棟1階）", x: 40, y: 500))]))
        XCTAssertNil(try RoomLegend.read([]))
    }

    /// Small voicing marks are drawn over the letter before them, and a run can be drawn before the one on its left.
    func testRowKeepsTheDrawingOrderWithinEachRun() {
        var row = glyphs("* 架A：", x: 40, y: 500, order: 50)
        row += [PDFGlyph(text: "カ", x: 90, y: 500, width: 8, height: 8, sourceOrder: 10),
                PDFGlyph(text: "゛", x: 89, y: 500, width: 8, height: 8, sourceOrder: 11),
                PDFGlyph(text: "ク", x: 98, y: 500, width: 8, height: 8, sourceOrder: 12)]
        XCTAssertEqual(RoomLegend.lines(of: page(row)), ["架A：カ゛ク"].map { " " + $0 })
    }

    func testLimitsRejectOversizedNotes() {
        let long = String(repeating: "架", count: RoomLegend.maximumLength + 1)
        XCTAssertFalse(RoomLegend(rooms: [.init(alias: nil, name: long, place: "架空棟")], electives: []).isValid)
        XCTAssertFalse(RoomLegend(rooms: [], electives: []).isValid)
        let many = (0...RoomLegend.maximumItems).map { RoomLegend.Room(alias: "架\($0)", name: "架空教室\($0)", place: nil) }
        XCTAssertFalse(RoomLegend(rooms: many, electives: []).isValid)
        XCTAssertTrue(RoomLegend(rooms: Array(many.dropLast()), electives: []).isValid)
    }

    /// The notes of an exam timetable are in a box and have no mark.
    func testExamNotesWithoutAMarkGiveRooms() throws {
        let notes = glyphs("青色の科目は以下の教室で試験を実施。", x: 40, y: 480) +
            glyphs("架A：架空教室A（架空棟1階）/(9)：架空教室B（架空棟2階）", x: 40, y: 500, order: 100) +
            glyphs("１時限目 ８：５０ ～ ９：３５", x: 40, y: 520, order: 200) +
            glyphs("架空の連絡：当日に確認すること（架空）", x: 40, y: 540, order: 300)
        let legend = try XCTUnwrap(RoomLegend.read([page(notes)], unmarked: true))
        XCTAssertEqual(legend.rooms, [.init(alias: "架A", name: "架空教室A", place: "架空棟1階"),
                                      .init(alias: "(9)", name: "架空教室B", place: "架空棟2階")])
        XCTAssertNil(try RoomLegend.read([page(notes)]))
    }

    func testExamRemarksNameTheRoomOfADepartmentsExam() {
        func rooms(_ text: String, _ subjects: [String], date: String = "2026-04-02") -> [String?] {
            let notes = ExamRoomNotes(page(glyphs(text, x: 40, y: 500)))
            return subjects.map { notes.room(date: date, subject: $0) }
        }
        let each = "1年全学科 ４月２日（木）の架空基礎の試験会場は、CNが１年１組、ESが１年２組、ITが１年３組です。"
        XCTAssertEqual(rooms(each, ["架空基礎CN", "架空基礎ES", "架空基礎（IT）", "架空基礎", "架空応用ES"]),
                       ["1年1組", "1年2組", "1年3組", nil, nil])
        XCTAssertEqual(rooms(each, ["架空基礎ES"], date: "2026-04-01"), [nil])
        XCTAssertEqual(rooms("1年架空学科 ４月２日（木）の架空演習ITの試験は、１年３組教室で架空学科のみ実施します。", ["架空演習IT", "架空演習ES"]), ["1年3組", nil])
        // Another wording, or two different rooms, tells nothing.
        for text in ["４月２日（木）の架空演習ITの試験は、１年３組教室で実施しません。",
                     "４月２日（木）の架空演習ITの試験は、１年３組教室または１年２組教室で実施します。",
                     "４月２日（木）の架空演習ITの試験は、１年３組教室で実施します。４月２日（木）の架空演習ITの試験は、１年２組教室で実施します。"] {
            XCTAssertEqual(rooms(text, ["架空演習IT"]), [nil], text)
        }
    }
}
