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
}
