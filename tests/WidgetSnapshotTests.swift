import XCTest
@testable import TakupokeParsing

/// #251: what the widgets show from the snapshot the app shares through the App Group.
final class WidgetSnapshotTests: XCTestCase {
    private func time(_ hour: Int, _ minute: Int, day: Int = 21) -> Date {
        WidgetSnapshot.japanCalendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    private func lesson(_ subject: String, _ start: (Int, Int), _ end: (Int, Int), day: Int = 21, period: Int = 1,
                        className: String = "架空1-1") -> WidgetSnapshot.Lesson {
        WidgetSnapshot.Lesson(className: className, start: time(start.0, start.1, day: day), end: time(end.0, end.1, day: day),
                              time: nil, startPeriod: period, endPeriod: period + 1, subject: subject,
                              room: "架空教室A", changed: false)
    }

    /// Monday 2026-12-21 through Sunday 2027-01-03 (14 days), with lessons only on the 21st unless given.
    private func snapshot(_ lessons: [WidgetSnapshot.Lesson] = [], on day: String = "2026-12-21",
                          from first: String = "2026-12-21", count: Int = 14) -> WidgetSnapshot {
        WidgetSnapshot(days: (0..<count).compactMap { offset in
            WidgetSnapshot.day(first, adding: offset).map { WidgetSnapshot.Day(day: $0, lessons: $0 == day ? lessons : []) }
        })
    }

    /// Every day shows all of `countdowns` in order, as Home would with "always" lookahead.
    private func setCountdowns(_ countdowns: [WidgetSnapshot.Countdown], in snapshot: inout WidgetSnapshot) {
        snapshot.countdowns = countdowns
        for index in snapshot.days.indices { snapshot.days[index].countdowns = Array(countdowns.indices) }
    }

    func testShowsTheCurrentOrNextLessonFollowedByTheRestAndThenTheEndOfTheDay() {
        let first = lesson("架空科目A", (8, 50), (10, 20)), second = lesson("架空科目B", (10, 30), (12, 0), period: 3)
        // Stored out of order; the widget orders by time.
        let snapshot = snapshot([second, first])
        XCTAssertEqual(snapshot.upcoming(at: time(7, 0)), .lessons([first, second], inProgress: false, showsClass: false))
        XCTAssertEqual(snapshot.upcoming(at: time(9, 0)), .lessons([first, second], inProgress: true, showsClass: false))
        XCTAssertEqual(snapshot.upcoming(at: time(10, 20)), .lessons([second], inProgress: false, showsClass: false))
        XCTAssertEqual(snapshot.upcoming(at: time(12, 0)), .finished)
        // The next days are covered: a day without lessons is not stale.
        XCTAssertEqual(snapshot.upcoming(at: time(9, 0, day: 22)), .noLessons(note: nil))
        var holiday = snapshot
        holiday.days[1].note = "架空行事"
        XCTAssertEqual(holiday.upcoming(at: time(9, 0, day: 22)), .noLessons(note: "架空行事"))
    }

    func testDaysOutsideTheSnapshotOrAnotherFormatAreStale() {
        let snapshot = snapshot([lesson("架空科目A", (8, 50), (10, 20))])
        XCTAssertEqual(snapshot.upcoming(at: time(23, 59, day: 20)), .stale)
        XCTAssertEqual(snapshot.upcoming(at: time(0, 0, day: 35)), .stale)
        XCTAssertNil(snapshot.today(at: time(0, 0, day: 35)))
        XCTAssertNil(snapshot.upcomingChanges(at: time(0, 0, day: 35)))
        var future = snapshot
        future.version = WidgetSnapshot.currentVersion + 1
        XCTAssertEqual(future.upcoming(at: time(9, 0)), .stale)
        // Midnight in Japan, not in the host's time zone, starts the next day.
        XCTAssertEqual(WidgetSnapshot.dayString(time(0, 0, day: 22)), "2026-12-22")
        XCTAssertEqual(WidgetSnapshot.dayString(time(23, 59)), "2026-12-21")
    }

    func testClassIsShownOnlyForSeveralClasses() {
        let own = lesson("架空科目A", (8, 50), (10, 20)), other = lesson("架空科目B", (9, 0), (10, 0), className: "架空1-2")
        let snapshot = snapshot([own, other])
        XCTAssertEqual(snapshot.upcoming(at: time(8, 0)), .lessons([own, other], inProgress: false, showsClass: true))
        XCTAssertTrue(snapshot.showsClass(on: snapshot.today(at: time(8, 0))!))
        XCTAssertEqual(snapshot.today(at: time(8, 0))?.lessons, [own, other])
    }

    func testWeekShowsMondayToFridayAndTheNextWeekOnWeekends() {
        // Tuesday 2026-12-22 is in the week of Monday the 21st; Saturday the 26th shows the week of the 28th.
        let snapshot = snapshot([lesson("架空科目A", (8, 50), (10, 20), day: 28)], on: "2026-12-28")
        XCTAssertEqual(snapshot.week(at: time(9, 0, day: 22))?.map(\.day),
                       ["2026-12-21", "2026-12-22", "2026-12-23", "2026-12-24", "2026-12-25"])
        XCTAssertEqual(snapshot.week(at: time(9, 0, day: 26))?.first?.day, "2026-12-28")
        XCTAssertEqual(snapshot.week(at: time(9, 0, day: 27))?.first?.lessons.count, 1)
        XCTAssertEqual(WidgetSnapshot.displayWeekStart(of: "2026-12-25"), "2026-12-21")
        XCTAssertEqual(WidgetSnapshot.displayWeekStart(of: "2026-12-27"), "2026-12-28")
        // A week the snapshot does not fully cover is not shown.
        XCTAssertNil(self.snapshot(count: 3).week(at: time(9, 0)))
    }

    func testWeekOfThePeriodsLastDayKeepsItsLaterWeekdaysOnlyForTheWeekWidget() {
        // The period ends on Wednesday the 23rd; Thursday and Friday are kept only for the week widget.
        var snapshot = snapshot(count: 5)
        snapshot.days[3].outsidePeriod = true
        snapshot.days[4].outsidePeriod = true
        XCTAssertEqual(snapshot.week(at: time(9, 0, day: 22))?.count, 5)
        XCTAssertEqual(snapshot.upcoming(at: time(9, 0, day: 23)), .noLessons(note: nil))
        XCTAssertEqual(snapshot.upcoming(at: time(9, 0, day: 24)), .stale)
        XCTAssertNil(snapshot.today(at: time(9, 0, day: 24)))
        XCTAssertNil(snapshot.upcomingEvents(at: time(9, 0, day: 24)))
    }

    func testChangesEventsAndCountdownsFromTheDayOfTheEntry() {
        var snapshot = snapshot()
        snapshot.changes = [.init(day: "2026-12-21", dateText: "12/21", classes: "架空1-1", period: "1限", summary: "架空科目A"),
                            .init(day: "2026-12-23", dateText: "12/23", classes: "架空1-1", period: "2限", summary: "架空科目B")]
        snapshot.events = [.init(start: "2026-12-20", end: "2026-12-22", dateText: "12/20〜12/22", title: "架空行事A"),
                           .init(start: "2026-12-24", end: "2026-12-24", dateText: "12/24", title: "架空行事B")]
        setCountdowns([.init(title: "架空試験", start: "2026-12-24", end: "2026-12-25")], in: &snapshot)
        XCTAssertEqual(snapshot.upcomingChanges(at: time(9, 0, day: 22))?.map(\.summary), ["架空科目B"])
        XCTAssertEqual(snapshot.upcomingEvents(at: time(9, 0, day: 22))?.map(\.title), ["架空行事A", "架空行事B"])
        XCTAssertEqual(snapshot.upcomingEvents(at: time(9, 0, day: 23))?.map(\.title), ["架空行事B"])
        XCTAssertEqual(snapshot.countdowns(at: time(23, 0))?.map { $0.phase }, [.before(days: 3)])
        XCTAssertEqual(snapshot.countdowns(at: time(0, 0, day: 24))?.map { $0.phase }, [.firstDay])
        XCTAssertEqual(snapshot.countdowns(at: time(0, 0, day: 25))?.map { $0.phase }, [.lastDay])
        setCountdowns([.init(title: "架空行事", start: "2026-12-23", end: "2026-12-23"),
                       .init(title: "架空期間", start: "2026-12-22", end: "2026-12-24")], in: &snapshot)
        XCTAssertEqual(snapshot.countdowns(at: time(9, 0, day: 23))?.map { $0.phase }, [.today, .inProgress])
        setCountdowns([.init(title: "架空試験", start: "2026-12-24", end: "2026-12-25")], in: &snapshot)
        XCTAssertEqual(snapshot.countdowns(at: time(0, 0, day: 26))?.count, 0)
        // Each day shows the countdowns Home picked for it, in Home's order.
        snapshot.countdowns.append(.init(title: "架空行事", start: "2026-12-28", end: "2026-12-28"))
        snapshot.days[1].countdowns = [1, 0]
        snapshot.days[2].countdowns = []
        XCTAssertEqual(snapshot.countdowns(at: time(9, 0, day: 22))?.map(\.countdown.title), ["架空行事", "架空試験"])
        XCTAssertEqual(snapshot.countdowns(at: time(9, 0, day: 23))?.count, 0)
    }

    func testRefreshesAtEveryLessonBoundaryAndAtEachMidnightUntilTheSnapshotEnds() {
        let snapshot = snapshot([lesson("架空科目A", (8, 50), (10, 20)), lesson("架空科目B", (10, 20), (12, 0))], count: 2)
        XCTAssertEqual(snapshot.refreshDates(after: time(9, 0)),
                       [time(10, 20), time(12, 0), time(0, 0, day: 22), time(0, 0, day: 23)])
        XCTAssertEqual(snapshot.refreshDates(after: time(13, 0)), [time(0, 0, day: 22), time(0, 0, day: 23)])
        XCTAssertEqual(snapshot.refreshDates(after: time(0, 0, day: 23)), [])
    }

    func testSnapshotInAnotherLanguageIsStale() {
        var snapshot = snapshot([lesson("架空科目A", (8, 50), (10, 20))])
        snapshot.language = WidgetSnapshot.displayLanguage
        XCTAssertNotEqual(snapshot.upcoming(at: time(8, 0)), .stale)
        snapshot.language = "xx"
        XCTAssertEqual(snapshot.upcoming(at: time(8, 0)), .stale)
        XCTAssertNil(snapshot.week(at: time(8, 0)))
        XCTAssertNil(snapshot.upcomingEvents(at: time(8, 0)))
    }

    func testRoundTripAndAltStoreGroupIdentifier() throws {
        var snapshot = snapshot([lesson("架空科目A", (8, 50), (10, 20))])
        setCountdowns([.init(title: "架空試験", start: "2026-12-24", end: "2026-12-25")], in: &snapshot)
        XCTAssertEqual(WidgetAppGroup.decode(try WidgetAppGroup.encode(snapshot)), snapshot)
        XCTAssertNil(WidgetAppGroup.decode(Data("{}".utf8)))
        // The #250 prototype's file (version 1) is not read; the widgets show that the app has to be opened.
        XCTAssertNil(WidgetAppGroup.decode(Data(#"{"version":1,"day":"2026-12-21","lessons":[]}"#.utf8)))
        XCTAssertEqual(WidgetAppGroup.identifier(info: nil), WidgetAppGroup.declared)
        XCTAssertEqual(WidgetAppGroup.identifier(info: ["ALTAppGroups": ["group.example.other", WidgetAppGroup.declared + ".TEAM0000"]]),
                       WidgetAppGroup.declared + ".TEAM0000")
        XCTAssertEqual(WidgetAppGroup.identifier(info: ["ALTAppGroups": ["group.example.other"]]), WidgetAppGroup.declared)
    }
}
