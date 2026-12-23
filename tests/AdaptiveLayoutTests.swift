import XCTest
@testable import TakupokeParsing

final class AdaptiveLayoutTests: XCTestCase {
    func testTimetablePaneFollowsTheHorizontalSizeClassOnly() {
        XCTAssertTrue(AdaptiveLayout.usesTimetablePane(horizontal: .regular))
        XCTAssertFalse(AdaptiveLayout.usesTimetablePane(horizontal: .compact))
        XCTAssertFalse(AdaptiveLayout.usesTimetablePane(horizontal: nil))
    }

    func testFlatRegularWindowsPlaceThePaneOnTheTrailingSide() {
        // iPad landscape (1180 pt), iPad portrait (820 pt), iPhone Duo inner display (about 700 pt).
        XCTAssertEqual(TimetablePaneArrangement.resolve(usesPane: true, size: CGSize(width: 1180, height: 820), division: nil),
                       .sideBySide(paneWidth: 420))
        XCTAssertEqual(TimetablePaneArrangement.resolve(usesPane: true, size: CGSize(width: 820, height: 1180), division: nil),
                       .sideBySide(paneWidth: 320))
        XCTAssertEqual(TimetablePaneArrangement.resolve(usesPane: true, size: CGSize(width: 700, height: 980), division: nil),
                       .sideBySide(paneWidth: 320))
        let frames = TimetablePaneArrangement.sideBySide(paneWidth: 420).frames(in: CGSize(width: 1180, height: 820))
        XCTAssertEqual(frames.main, CGRect(x: 0, y: 0, width: 760, height: 820))
        XCTAssertEqual(frames.pane, CGRect(x: 760, y: 0, width: 420, height: 820))
    }

    func testCompactOrTooNarrowWindowsKeepTheTimetableAlone() {
        XCTAssertEqual(TimetablePaneArrangement.resolve(usesPane: false, size: CGSize(width: 1180, height: 820), division: nil), .single)
        XCTAssertEqual(TimetablePaneArrangement.resolve(usesPane: true, size: CGSize(width: 600, height: 800), division: nil), .single)
        XCTAssertEqual(TimetablePaneArrangement.resolve(usesPane: true, size: .zero, division: nil), .single)
        XCTAssertNil(TimetablePaneArrangement.single.frames(in: CGSize(width: 390, height: 844)).pane)
        XCTAssertFalse(TimetablePaneArrangement.single.showsPane)
    }

    func testABookFoldSplitsTheTimetableAndPaneAtTheFold() {
        let size = CGSize(width: 980, height: 700)
        let fold = CGRect(x: 478, y: 0, width: 24, height: 700)
        let arrangement = TimetablePaneArrangement.resolve(usesPane: true, size: size, division: fold)
        XCTAssertEqual(arrangement, .book(mainWidth: 478, gap: 24))
        let frames = arrangement.frames(in: size)
        XCTAssertEqual(frames.main.maxX, fold.minX)
        XCTAssertEqual(frames.pane?.minX, fold.maxX)
        XCTAssertEqual(frames.pane?.maxX, size.width)
        XCTAssertFalse(arrangement.controlsInPane)
        XCTAssertTrue(arrangement.paneTakesTrailingEdge)
    }

    func testATabletopFoldPutsTheTimetableAboveAndTheControlsBelow() {
        let size = CGSize(width: 700, height: 980)
        let fold = CGRect(x: 0, y: 478, width: 700, height: 24)
        let arrangement = TimetablePaneArrangement.resolve(usesPane: true, size: size, division: fold)
        XCTAssertEqual(arrangement, .tabletop(mainHeight: 478, gap: 24))
        XCTAssertTrue(arrangement.controlsInPane)
        XCTAssertFalse(arrangement.paneTakesTrailingEdge)
        let frames = arrangement.frames(in: size)
        XCTAssertEqual(frames.main.maxY, fold.minY)
        XCTAssertEqual(frames.pane?.minY, fold.maxY)
        XCTAssertEqual(frames.pane?.maxY, size.height)
    }

    func testAFoldOutsideTheContainerFallsBackToTheFlatArrangement() {
        let size = CGSize(width: 980, height: 700)
        XCTAssertEqual(TimetablePaneArrangement.resolve(usesPane: true, size: size, division: CGRect(x: -30, y: 0, width: 24, height: 700)),
                       .sideBySide(paneWidth: 353))
        XCTAssertEqual(TimetablePaneArrangement.resolve(usesPane: false, size: size, division: CGRect(x: 478, y: 0, width: 24, height: 700)),
                       .single)
    }

    func testOnlyAFoldRunningDownTheViewCountsAsVertical() {
        XCTAssertEqual(AdaptiveLayout.verticalFold(CGRect(x: 478, y: 0, width: 24, height: 700), width: 980),
                       CGRect(x: 478, y: 0, width: 24, height: 700))
        XCTAssertNil(AdaptiveLayout.verticalFold(CGRect(x: 0, y: 478, width: 700, height: 24), width: 700))
        XCTAssertNil(AdaptiveLayout.verticalFold(CGRect(x: 990, y: 0, width: 24, height: 700), width: 980))
        XCTAssertNil(AdaptiveLayout.verticalFold(nil, width: 980))
    }

    func testLinkRowsUseColumnsOnlyInRegularWidthAndSplitEvenlyAtAFold() {
        XCTAssertEqual(AdaptiveLayout.linkColumns(horizontal: .compact, width: 1180, verticalFold: false), 1)
        XCTAssertEqual(AdaptiveLayout.linkColumns(horizontal: nil, width: 1180, verticalFold: false), 1)
        XCTAssertEqual(AdaptiveLayout.linkColumns(horizontal: .regular, width: 700, verticalFold: false), 2)
        XCTAssertEqual(AdaptiveLayout.linkColumns(horizontal: .regular, width: 1000, verticalFold: false), 3)
        XCTAssertEqual(AdaptiveLayout.linkColumns(horizontal: .regular, width: 1366, verticalFold: false), 4)
        XCTAssertEqual(AdaptiveLayout.linkColumns(horizontal: .regular, width: 2000, verticalFold: false), 4)
        XCTAssertEqual(AdaptiveLayout.linkColumns(horizontal: .regular, width: 1000, verticalFold: true), 2)
        XCTAssertEqual(AdaptiveLayout.linkColumns(horizontal: .regular, width: 280, verticalFold: true), 2)
        XCTAssertEqual(AdaptiveLayout.linkColumns(horizontal: .regular, width: 0, verticalFold: false), 1)
    }
}
