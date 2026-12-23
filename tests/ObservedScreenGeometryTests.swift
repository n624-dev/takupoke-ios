import Foundation
import XCTest

final class ObservedScreenGeometryTests: XCTestCase {
    func testMinimumCardHeightAcceptsOnlyOneRepresentableStepBelowTheThreshold() {
        let minimum: CGFloat = 146
        let measured: CGFloat = 145.99999999999997
        XCTAssertEqual(measured, minimum.nextDown)
        XCTAssertTrue(ObservedScreenGeometry.meetsMinimum(measured, minimum: minimum))
        XCTAssertTrue(ObservedScreenGeometry.meetsMinimum(minimum, minimum: minimum))
        XCTAssertTrue(ObservedScreenGeometry.meetsMinimum(146.25, minimum: minimum))
        for lower: CGFloat in [measured.nextDown, 145.999, 146 - 1.0 / 3, .infinity, .nan] {
            XCTAssertFalse(ObservedScreenGeometry.meetsMinimum(lower, minimum: minimum))
        }
    }

    func testIPadCompatibilityUsesTheWindowInTheSameCoordinatesAsItsBarsAndWarning() {
        let app = CGRect(x: 0, y: 0, width: 410, height: 1180)
        let window = CGRect(x: 205, y: 0, width: 410, height: 1180)
        let navigation = CGRect(x: 205, y: 32, width: 410, height: 105.5)
        let tab = CGRect(x: 205, y: 1097, width: 410, height: 83)
        let warning = CGRect(x: 225, y: 230.5, width: 370, height: 70.5)
        let previous = ObservedScreenGeometry.bodyViewport(app: app, navigation: navigation, tab: tab,
                                                            keyboards: [], footers: [])
        XCTAssertFalse(ObservedScreenGeometry.contains(warning, in: previous, scale: 2))
        for bar in [navigation, tab] {
            XCTAssertFalse(ObservedScreenGeometry.contains(bar, in: app, scale: 2))
            XCTAssertEqual(ObservedScreenGeometry.windowFrame(containing: bar, app: app,
                                                               windows: [app, window], scale: 2), window)
            XCTAssertTrue(ObservedScreenGeometry.windowFrame(containing: bar, app: app,
                                                             windows: [app], scale: 2).isNull)
            // The same window reported twice is one region (iPadOS 27.2); different windows
            // that both contain the bar remain ambiguous.
            XCTAssertEqual(ObservedScreenGeometry.windowFrame(containing: bar, app: app,
                                                              windows: [window, window], scale: 2), window)
            let screen = CGRect(x: 0, y: 0, width: 820, height: 1180)
            XCTAssertTrue(ObservedScreenGeometry.windowFrame(containing: bar, app: app,
                                                             windows: [window, screen], scale: 2).isNull)
            XCTAssertTrue(ObservedScreenGeometry.windowFrame(containing: bar, app: app,
                                                             windows: [window, CGRect(x: 205, y: 0, width: 410, height: 1200)],
                                                             scale: 2).isNull)
        }
        let observed = ObservedScreenGeometry.windowFrame(containing: navigation, app: app,
                                                           windows: [window], scale: 2)
        let viewport = ObservedScreenGeometry.bodyViewport(app: observed, navigation: navigation, tab: tab,
                                                            keyboards: [], footers: [])
        XCTAssertEqual(viewport, CGRect(x: 205, y: 137.5, width: 410, height: 959.5))
        XCTAssertTrue(ObservedScreenGeometry.contains(warning, in: viewport, scale: 2))
        XCTAssertFalse(ObservedScreenGeometry.contains(warning.offsetBy(dx: -21, dy: 0), in: viewport, scale: 2))
        XCTAssertEqual(ObservedScreenGeometry.windowFrame(containing: navigation.offsetBy(dx: -205, dy: 0),
                                                           app: app, windows: [], scale: 2), app)
    }

    func testCoherentBodyViewportKeepsAllOccludersAndRejectsUnknownGeometry() {
        let app=CGRect(x:0,y:0,width:400,height:800)
        let nav=CGRect(x:0,y:40,width:400,height:60)
        let tab=CGRect(x:0,y:740,width:400,height:60)
        let keyboard=CGRect(x:0,y:600,width:400,height:200)
        let footer=CGRect(x:0,y:550,width:400,height:50)
        func project(_ tab:CGRect?,_ keyboards:[CGRect],_ footers:[CGRect], requiresKeyboard: Bool = false)->CGRect {
            ObservedScreenGeometry.bodyViewport(app:app,navigation:nav,tab:tab,keyboards:keyboards,footers:footers,
                                                requiresKeyboard:requiresKeyboard)
        }
        XCTAssertEqual(project(tab,[],[]),CGRect(x:0,y:100,width:400,height:640))
        XCTAssertEqual(project(nil,[],[]),CGRect(x:0,y:100,width:400,height:700))
        XCTAssertEqual(project(tab,[keyboard],[]),CGRect(x:0,y:100,width:400,height:500))
        XCTAssertEqual(project(tab,[keyboard],[],requiresKeyboard:true),project(tab,[keyboard],[]))
        XCTAssertEqual(project(tab,[keyboard],[footer]),CGRect(x:0,y:100,width:400,height:450))
        XCTAssertEqual(project(tab,[],[CGRect(x:0,y:780,width:400,height:20)]),project(tab,[],[]))
        for result in [project(tab,[keyboard,keyboard],[]),project(tab,[],[footer,footer]),
                       project(.zero,[],[]),project(tab,[.infinite],[]),project(tab,[.zero],[]),
                       project(tab,[.null],[]),project(tab,[],[.null]),
                       project(tab,[],[],requiresKeyboard:true),project(tab,[.null],[],requiresKeyboard:true),
                       ObservedScreenGeometry.bodyViewport(app:.null,navigation:nav,tab:tab,keyboards:[],footers:[]),
                       ObservedScreenGeometry.bodyViewport(app:app,navigation:.zero,tab:tab,keyboards:[],footers:[])] {
            XCTAssertFalse(ObservedScreenGeometry.usable(result))
        }
    }

    func testPresentedCountdownNoticeFitsItsSheetBelowThePresentingTabBar() {
        let window = CGRect(x: 0, y: 0, width: 393, height: 852)
        let navigation = CGRect(x: 0, y: 75, width: 393, height: 106)
        let presentingTab = CGRect(x: 0, y: 769, width: 393, height: 83)
        let notice = CGRect(x: 26, y: 768 + 1.0 / 3, width: 341, height: 33 + 2.0 / 3)
        let presentingBody = ObservedScreenGeometry.bodyViewport(app: window, navigation: navigation,
                                                                 tab: presentingTab, keyboards: [], footers: [])
        let sheetBody = ObservedScreenGeometry.bodyViewport(app: window, navigation: navigation,
                                                            tab: nil, keyboards: [], footers: [])
        XCTAssertFalse(ObservedScreenGeometry.contains(notice, in: presentingBody, scale: 3))
        XCTAssertTrue(ObservedScreenGeometry.contains(notice, in: sheetBody, scale: 3))
        XCTAssertFalse(ObservedScreenGeometry.contains(notice.offsetBy(dx: 0, dy: 51), in: sheetBody, scale: 3))
    }

    func testObservedEqualPhysicalEdgesSurviveFloatingPointArithmetic() {
        let observations: [(headerY: CGFloat, viewportY: CGFloat)] = [
            (113, CGFloat(113).nextUp),
            (165, CGFloat(165).nextUp.nextUp),
            (113, CGFloat(113).nextUp.nextUp.nextUp),
        ]
        for (headerY, viewportY) in observations {
            let frame = CGRect(x: 16, y: headerY, width: 361, height: 121.0 / 3)
            let viewport = CGRect(x: 0, y: viewportY, width: 393, height: 769 - viewportY)
            XCTAssertFalse(viewport.contains(frame), "Reproduce the native observation at y=\(headerY)")
            XCTAssertTrue(ObservedScreenGeometry.contains(frame, in: viewport, scale: 3), "y=\(headerY)")
        }
    }

    func testRowHeightComparisonAllowsOnlyOnePhysicalPixel() {
        let classRow = CGRect(x: 16, y: 205.33333333333331, width: 361, height: 52.333333333333314)
        let warningRow = CGRect(x: 16, y: 450.66666666666669, width: 361, height: 52.333333333333314)
        XCTAssertTrue(ObservedScreenGeometry.rowHeightsMatch(warningRow, reference: classRow, scale: 3))
        for onePixel in [-1.0 / 3, 1.0 / 3] {
            let nearby = CGRect(x: warningRow.minX, y: warningRow.minY, width: warningRow.width,
                                height: warningRow.height + onePixel)
            XCTAssertTrue(ObservedScreenGeometry.rowHeightsMatch(nearby, reference: classRow, scale: 3))
        }
        for height in [52.74, 53, 74] {
            let wider = CGRect(x: warningRow.minX, y: warningRow.minY, width: warningRow.width, height: height)
            XCTAssertFalse(ObservedScreenGeometry.rowHeightsMatch(wider, reference: classRow, scale: 3))
        }

        let smallClassRow = CGRect(x: 16, y: 180, width: 343, height: 52)
        let smallWarningRow = CGRect(x: 16, y: 412, width: 343, height: 52.5)
        XCTAssertTrue(ObservedScreenGeometry.rowHeightsMatch(smallWarningRow, reference: smallClassRow, scale: 2))
        XCTAssertFalse(ObservedScreenGeometry.rowHeightsMatch(smallWarningRow, reference: smallClassRow, scale: 3))
        XCTAssertFalse(ObservedScreenGeometry.rowHeightsMatch(.null, reference: smallClassRow, scale: 2))
        XCTAssertFalse(ObservedScreenGeometry.rowHeightsMatch(smallWarningRow, reference: .zero, scale: 2))
        XCTAssertFalse(ObservedScreenGeometry.rowHeightsMatch(smallWarningRow, reference: smallClassRow, scale: 0))
    }

    func testInitialWeekViewportRequiresRenderedCardContentWithItsActualOffset() {
        let measuredCard = CGRect(x: 106, y: 89, width: 58, height: 72)
        let content = CGRect(x: 109, y: 106, width: 52, height: 38)
        let nativeCard = CGRect(x: 131, y: 519, width: 58, height: 72)
        let viewport = CGRect(x: 0, y: 165, width: 375, height: 414)
        XCTAssertFalse(ObservedScreenGeometry.contains(nativeCard, in: viewport, scale: 2))
        XCTAssertTrue(ObservedScreenGeometry.containsCardContent(content, measuredCard: measuredCard,
            nativeCard: nativeCard, in: viewport, scale: 2))
        XCTAssertFalse(ObservedScreenGeometry.containsCardContent(content, measuredCard: measuredCard,
            nativeCard: nativeCard.offsetBy(dx: 0, dy: 6), in: viewport, scale: 2))
        XCTAssertFalse(ObservedScreenGeometry.containsCardContent(content.offsetBy(dx: -4, dy: 0),
            measuredCard: measuredCard, nativeCard: nativeCard, in: viewport, scale: 2))
        XCTAssertFalse(ObservedScreenGeometry.containsCardContent(content, measuredCard: measuredCard,
            nativeCard: nativeCard, in: .null, scale: 2))
    }

    func testPhysicalAndFractionalPixelClippingIsStillRejectedOnEveryEdge() {
        let viewport = CGRect(x: 0, y: 113, width: 393, height: 656)
        for scale: CGFloat in [1, 2, 3] {
            for delta: CGFloat in [1 / scale, 0.001 / scale] {
                for clipped in [
                    CGRect(x: -delta, y: 200, width: 30, height: 30),
                    CGRect(x: 30, y: 113 - delta, width: 30, height: 30),
                    CGRect(x: 393 - 30 + delta, y: 200, width: 30, height: 30),
                    CGRect(x: 30, y: 769 - 30 + delta, width: 30, height: 30),
                ] {
                    XCTAssertFalse(ObservedScreenGeometry.contains(clipped, in: viewport, scale: scale))
                }
            }
        }
        // Representable point steps are smaller just below a power of two.
        let boundary = CGFloat(128)
        let clipped = CGRect(x: 30, y: boundary.nextDown.nextDown.nextDown.nextDown, width: 30, height: 30)
        let visible = CGRect(x: 0, y: boundary, width: 393, height: 640)
        XCTAssertFalse(ObservedScreenGeometry.contains(clipped, in: visible, scale: 3))
    }

    func testAdjacentWarningRowsRejectVisibleOverlapButAcceptPointRounding() {
        let boundary = CGFloat(676.3333333333333)
        let warning = CGRect(x: 16, y: boundary, width: 361, height: 53)
        let action = CGRect(x: 16, y: 0, width: 361, height: boundary.nextUp)
        XCTAssertTrue(ObservedScreenGeometry.isAbove(action, warning, scale: 3))
        XCTAssertFalse(ObservedScreenGeometry.isAbove(action.offsetBy(dx: 0, dy: 1.0 / 3), warning, scale: 3))
        XCTAssertFalse(ObservedScreenGeometry.isAbove(action.offsetBy(dx: 0, dy: 0.001 / 3), warning, scale: 3))
    }

    func testEmptyNonFiniteAndInvalidScaleDoNotBecomeVisible() {
        let viewport = CGRect(x: 0, y: 0, width: 100, height: 100)
        for frame in [CGRect.null, CGRect.infinite, .zero, CGRect(x: CGFloat.nan, y: 0, width: 10, height: 10)] {
            XCTAssertFalse(ObservedScreenGeometry.contains(frame, in: viewport, scale: 3))
        }
        for scale: CGFloat in [0, -1, .nan, .infinity] {
            XCTAssertFalse(ObservedScreenGeometry.contains(viewport, in: viewport, scale: scale))
        }
    }

    func testObservedClippedRowsUseBoundedDragTowardBodyCenter() {
        let standard = CGRect(x: 0, y: 129, width: 393, height: 640)
        let settings = CGRect(x: 0, y: 135.5, width: 375, height: 448.5)
        let status = CGRect(x: 0, y: 113, width: 393, height: 656)
        let observations: [(viewport: CGRect, target: CGRect, scale: CGFloat)] = [
            (standard, CGRect(x: 16, y: 730.333, width: 361, height: 52.333), 3),
            (standard, CGRect(x: 16, y: 62.667, width: 361, height: 52.333), 3),
            (settings, CGRect(x: 16, y: 556, width: 343, height: 149.5), 2),
            (status, CGRect(x: 16, y: 807 + 1.0 / 3, width: 361, height: 112 + 2.0 / 3), 3),
        ]
        for (viewport, target, scale) in observations {
            XCTAssertFalse(ObservedScreenGeometry.contains(target, in: viewport, scale: scale))
            guard let drag = ObservedScreenGeometry.scrollDrag(for: target, in: viewport) else {
                return XCTFail("Observed clipped row must produce a scroll")
            }
            XCTAssertTrue(viewport.contains(drag.start))
            XCTAssertTrue(viewport.contains(drag.end))
            let offset = drag.end.y - drag.start.y
            XCTAssertLessThanOrEqual(abs(offset), viewport.height / 3 + 0.001)
            XCTAssertGreaterThan(offset * (viewport.midY - target.midY), 0)
            XCTAssertTrue(ObservedScreenGeometry.contains(target.offsetBy(dx: 0, dy: offset), in: viewport, scale: scale))
        }
    }

    func testUnusableOversizeOrAlreadyVisibleRowsNeverInventScrollGeometry() {
        let viewport = CGRect(x: 0, y: 100, width: 100, height: 200)
        for target in [CGRect.null, .infinite, .zero,
                       CGRect(x: 10, y: 120, width: 80, height: 30),
                       CGRect(x: 10, y: 80, width: 80, height: 250),
                       CGRect(x: -1, y: 80, width: 80, height: 30)] {
            XCTAssertNil(ObservedScreenGeometry.scrollDrag(for: target, in: viewport))
        }
        XCTAssertNil(ObservedScreenGeometry.scrollDrag(for: viewport, in: .null))
    }

    func testHorizontalDragRevealsAllFourEnlargedWeekCardsWithinTheObservedGrid() throws {
        let viewport = CGRect(x: 16, y: 204 + 1.0 / 3, width: 361, height: 564 + 2.0 / 3)
        let cards = CGRect(x: 63, y: 279 + 2.0 / 3, width: 329 + 2.0 / 3, height: 382 + 1.0 / 3)
        XCTAssertFalse(ObservedScreenGeometry.contains(cards, in: viewport, scale: 3))
        let drag = try XCTUnwrap(ObservedScreenGeometry.horizontalScrollDrag(for: cards, in: viewport))
        XCTAssertTrue(viewport.contains(drag.start))
        XCTAssertTrue(viewport.contains(drag.end))
        XCTAssertEqual(drag.start.y, drag.end.y)
        let offset = drag.end.x - drag.start.x
        XCTAssertLessThan(offset, 0)
        XCTAssertTrue(ObservedScreenGeometry.contains(cards.offsetBy(dx: offset, dy: 0), in: viewport, scale: 3))
        XCTAssertNil(ObservedScreenGeometry.horizontalScrollDrag(for: cards.offsetBy(dx: offset, dy: 0), in: viewport))
        XCTAssertNil(ObservedScreenGeometry.horizontalScrollDrag(for: cards.insetBy(dx: -20, dy: 0), in: viewport))
    }

    func testClippedScrollLabelOffersOnlyPointsWithBothDragEndpointsVisible() throws {
        let viewport = CGRect(x: 0, y: 113, width: 393, height: 656)
        let label = CGRect(x: 16, y: 563, width: 361, height: 217)
        let offset: CGFloat = -218
        XCTAssertFalse(ObservedScreenGeometry.contains(label, in: viewport, scale: 3))
        let start = try XCTUnwrap(ObservedScreenGeometry.visibleScrollStart(for: label, in: viewport, offset: offset))
        XCTAssertTrue(label.intersection(viewport).contains(start))
        XCTAssertTrue(viewport.contains(CGPoint(x: start.x, y: start.y + offset)))
        XCTAssertNil(ObservedScreenGeometry.visibleScrollStart(for: label, in: viewport, offset: 300))
        XCTAssertNil(ObservedScreenGeometry.visibleScrollStart(for: .null, in: viewport, offset: offset))
    }

    func testEnlargedWeekHeaderCanBeReachedFromWarningTextAndThenItsOwnVisibleArea() throws {
        let viewport = CGRect(x: 0, y: 113, width: 393, height: 656)
        let initial = CGRect(x: 111, y: 770, width: 236.667, height: 406)
        let title = CGRect(x: 16, y: 70, width: 180, height: 30)
        let warning = CGRect(x: 36, y: 254, width: 315, height: 295)
        let first = try XCTUnwrap(ObservedScreenGeometry.scrollDrag(for: initial, in: viewport))
        let firstOffset = first.end.y - first.start.y
        XCTAssertNil(ObservedScreenGeometry.visibleScrollStart(for: title, in: viewport, offset: firstOffset))
        let firstStart = try XCTUnwrap(ObservedScreenGeometry.visibleScrollStart(for: warning, in: viewport, offset: firstOffset))
        XCTAssertTrue(warning.intersection(viewport).contains(firstStart))
        XCTAssertTrue(viewport.contains(CGPoint(x: firstStart.x, y: firstStart.y + firstOffset)))

        let partiallyVisible = initial.offsetBy(dx: 0, dy: firstOffset)
        XCTAssertFalse(ObservedScreenGeometry.contains(partiallyVisible, in: viewport, scale: 3))
        let second = try XCTUnwrap(ObservedScreenGeometry.scrollDrag(for: partiallyVisible, in: viewport))
        let secondOffset = second.end.y - second.start.y
        let secondStart = try XCTUnwrap(ObservedScreenGeometry.visibleScrollStart(for: partiallyVisible, in: viewport, offset: secondOffset))
        XCTAssertTrue(partiallyVisible.intersection(viewport).contains(secondStart))
        XCTAssertTrue(viewport.contains(CGPoint(x: secondStart.x, y: secondStart.y + secondOffset)))
        XCTAssertTrue(ObservedScreenGeometry.contains(partiallyVisible.offsetBy(dx: 0, dy: secondOffset), in: viewport, scale: 3))
    }

    func testShortenedDragUsesTheVisibleSectionHeadingBeforeTheDayHeaderAppears() throws {
        let viewport = CGRect(x: 0, y: 113, width: 393, height: 656)
        let day = CGRect(x: 144, y: 786.333, width: 227.667, height: 214)
        let heading = CGRect(x: 32, y: 75, width: 248, height: 103)
        let full = try XCTUnwrap(ObservedScreenGeometry.scrollDrag(for: day, in: viewport))
        let offset = full.end.y - full.start.y
        XCTAssertNil(ObservedScreenGeometry.visibleScrollStart(for: heading, in: viewport, offset: offset))
        let short = try XCTUnwrap(ObservedScreenGeometry.shortenedUpwardScrollDrag(from: heading, in: viewport, offset: offset))
        XCTAssertTrue(heading.intersection(viewport).contains(short.start))
        XCTAssertTrue(viewport.contains(short.end))
        XCTAssertEqual(short.start.x, short.end.x)
        let distance = short.end.y - short.start.y
        XCTAssertGreaterThan(distance, offset)
        XCTAssertLessThan(distance, 0)
        XCTAssertTrue(ObservedScreenGeometry.usable(day.offsetBy(dx: 0, dy: distance).intersection(viewport)))
        // 51232952386: with 1.3 pt of the day header visible, the header itself cannot start the drag.
        let sliver = CGRect(x: 144, y: 767.667, width: 227.667, height: 166)
        let sliverDrag = try XCTUnwrap(ObservedScreenGeometry.scrollDrag(for: sliver, in: viewport))
        let sliverOffset = sliverDrag.end.y - sliverDrag.start.y
        XCTAssertNil(ObservedScreenGeometry.visibleScrollStart(for: sliver, in: viewport, offset: sliverOffset))
        XCTAssertNotNil(ObservedScreenGeometry.shortenedUpwardScrollDrag(from: heading, in: viewport, offset: sliverOffset))
        XCTAssertNil(ObservedScreenGeometry.shortenedUpwardScrollDrag(from: heading.offsetBy(dx: 0, dy: -42),
                                                                     in: viewport, offset: offset))
        XCTAssertNil(ObservedScreenGeometry.shortenedUpwardScrollDrag(from: heading, in: viewport, offset: 25))
        XCTAssertNil(ObservedScreenGeometry.shortenedUpwardScrollDrag(from: heading, in: viewport, offset: -50))
        XCTAssertNil(ObservedScreenGeometry.shortenedUpwardScrollDrag(from: heading, in: viewport, offset: .nan))
    }

    func testUnresolvedPresentFooterNeverMakesBodyVisible() {
        let viewport = CGRect(x: 0, y: 100, width: 100, height: 200)
        let body = CGRect(x: 10, y: 120, width: 80, height: 30)
        XCTAssertTrue(ObservedScreenGeometry.contains(body, in: viewport, scale: 3))
        for footer in [CGRect.null, CGRect.infinite, .zero,
            CGRect(x: CGFloat.nan, y: 200, width: 100, height: 30)]
        {
            let unresolved = ObservedScreenGeometry.excludingFooter(footer, from: viewport)
            XCTAssertTrue(unresolved.isNull)
            XCTAssertFalse(ObservedScreenGeometry.contains(body, in: unresolved, scale: 3))
        }
        XCTAssertTrue(ObservedScreenGeometry.excludingFooter(.null, from: .null).isNull)
    }

    func testAbsentResolvedAndCoveringFooterHaveDifferentVisibleBounds() {
        let viewport = CGRect(x: 0, y: 100, width: 100, height: 200)
        XCTAssertEqual(ObservedScreenGeometry.excludingFooter(nil, from: viewport), viewport)
        for offscreen in [
            CGRect(x: 0, y: 300, width: 100, height: 30),
            CGRect(x: 100, y: 200, width: 100, height: 30),
        ] {
            XCTAssertEqual(ObservedScreenGeometry.excludingFooter(offscreen, from: viewport), viewport)
        }
        let footer = CGRect(x: 0, y: 250, width: 100, height: 50)
        let visible = ObservedScreenGeometry.excludingFooter(footer, from: viewport)
        XCTAssertEqual(visible, CGRect(x: 0, y: 100, width: 100, height: 150))
        XCTAssertFalse(ObservedScreenGeometry.contains(footer, in: visible, scale: 3))
        let covering = CGRect(x: 0, y: 90, width: 100, height: 210)
        XCTAssertTrue(ObservedScreenGeometry.excludingFooter(covering, from: viewport).isNull)
    }
}
