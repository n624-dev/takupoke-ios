import XCTest
@testable import TakupokeParsing

/// #250 prototype: what the widget shows from the snapshot the app shares through the App Group.
final class WidgetSnapshotTests: XCTestCase {
    private func time(_ hour: Int, _ minute: Int, day: Int = 21) -> Date {
        WidgetSnapshot.japanCalendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    private func lesson(_ subject: String, _ start: (Int, Int), _ end: (Int, Int), className: String = "架空1-1") -> WidgetSnapshot.Lesson {
        WidgetSnapshot.Lesson(className: className, start: time(start.0, start.1), end: time(end.0, end.1),
                              time: nil, subject: subject, room: "架空教室A", changed: false)
    }

    func testShowsTheNextOrCurrentLessonAndThenTheEndOfTheDay() {
        let first = lesson("架空科目A", (8, 50), (10, 20)), second = lesson("架空科目B", (10, 30), (12, 0))
        // Stored out of order; the widget orders by time.
        let snapshot = WidgetSnapshot(day: "2026-12-21", lessons: [second, first])
        XCTAssertEqual(snapshot.display(at: time(7, 0)), .lesson(first, inProgress: false, showsClass: false))
        XCTAssertEqual(snapshot.display(at: time(9, 0)), .lesson(first, inProgress: true, showsClass: false))
        XCTAssertEqual(snapshot.display(at: time(10, 20)), .lesson(second, inProgress: false, showsClass: false))
        XCTAssertEqual(snapshot.display(at: time(12, 0)), .finished)
        XCTAssertEqual(WidgetSnapshot(day: "2026-12-21", lessons: []).display(at: time(9, 0)), .noLessons)
    }

    func testAnotherDayOrFormatIsStale() {
        let snapshot = WidgetSnapshot(day: "2026-12-21", lessons: [lesson("架空科目A", (8, 50), (10, 20))])
        XCTAssertEqual(snapshot.display(at: time(9, 0, day: 22)), .stale)
        XCTAssertEqual(snapshot.display(at: time(23, 59, day: 20)), .stale)
        var future = snapshot
        future.version = WidgetSnapshot.currentVersion + 1
        XCTAssertEqual(future.display(at: time(9, 0)), .stale)
        // Midnight in Japan, not in the host's time zone, starts the next day.
        XCTAssertEqual(WidgetSnapshot.dayString(time(0, 0, day: 22)), "2026-12-22")
        XCTAssertEqual(WidgetSnapshot.dayString(time(23, 59)), "2026-12-21")
    }

    func testClassIsShownOnlyForSeveralClasses() {
        let own = lesson("架空科目A", (8, 50), (10, 20)), other = lesson("架空科目B", (9, 0), (10, 0), className: "架空1-2")
        let snapshot = WidgetSnapshot(day: "2026-12-21", lessons: [own, other])
        XCTAssertEqual(snapshot.display(at: time(8, 0)), .lesson(own, inProgress: false, showsClass: true))
    }

    func testRefreshesAtEveryLessonBoundaryAndAtMidnight() {
        let snapshot = WidgetSnapshot(day: "2026-12-21", lessons: [lesson("架空科目A", (8, 50), (10, 20)),
                                                                     lesson("架空科目B", (10, 20), (12, 0))])
        XCTAssertEqual(snapshot.refreshDates(after: time(9, 0)), [time(10, 20), time(12, 0), time(0, 0, day: 22)])
        XCTAssertEqual(snapshot.refreshDates(after: time(13, 0)), [time(0, 0, day: 22)])
    }

    func testRoundTripAndAltStoreGroupIdentifier() throws {
        let snapshot = WidgetSnapshot(day: "2026-12-21", lessons: [lesson("架空科目A", (8, 50), (10, 20))])
        XCTAssertEqual(WidgetAppGroup.decode(try WidgetAppGroup.encode(snapshot)), snapshot)
        XCTAssertNil(WidgetAppGroup.decode(Data("{}".utf8)))
        XCTAssertEqual(WidgetAppGroup.identifier(info: nil), WidgetAppGroup.declared)
        XCTAssertEqual(WidgetAppGroup.identifier(info: ["ALTAppGroups": ["group.example.other", WidgetAppGroup.declared + ".TEAM0000"]]),
                       WidgetAppGroup.declared + ".TEAM0000")
        XCTAssertEqual(WidgetAppGroup.identifier(info: ["ALTAppGroups": ["group.example.other"]]), WidgetAppGroup.declared)
    }
}
