import XCTest
@testable import TakupokeParsing

/// #254: which lesson or strip a calendar event appears in. All data is fictional.
final class PersonalEventsTests: XCTestCase {
    private let day = SchoolDate(year: 2026, month: 12, day: 21)!
    private let lessons = [[530..<620], [630..<720], [770..<820, 830..<860]]

    private func timed(_ title: String, _ start: (Int, Int, Int), _ end: (Int, Int, Int), seconds: TimeInterval = 0) -> PersonalEvent {
        func date(_ value: (Int, Int, Int)) -> Date {
            SchoolDate(year: 2026, month: 12, day: value.0)!.dateInJapan(hour: value.1, minute: value.2)!
        }
        return PersonalEvent(id: title, title: title, calendarTitle: "架空カレンダー", location: nil,
                             span: .timed(start: date(start), end: date(end).addingTimeInterval(seconds)))
    }

    private func allDay(_ title: String, _ first: Int, _ last: Int) -> PersonalEvent {
        PersonalEvent(id: title, title: title, calendarTitle: "架空カレンダー", location: nil,
                      span: .allDay(first: SchoolDate(year: 2026, month: 12, day: first)!, last: SchoolDate(year: 2026, month: 12, day: last)!))
    }

    private func placed(_ events: [PersonalEvent]) -> (lessons: [[String]], strip: [String]) {
        let value = PersonalEventDay(items: PersonalEventDay.items(events, on: day), lessons: lessons)
        return (value.onLessons.map { $0.map(\.event.title) }, value.strip.map(\.event.title))
    }

    func testTimedEventsAppearOnEveryLessonTheyOverlap() {
        let value = placed([timed("両方", (21, 10, 0), (21, 10, 45)), timed("放課後", (21, 17, 0), (21, 18, 0))])
        XCTAssertEqual(value.lessons, [["両方"], ["両方"], []])
        XCTAssertEqual(value.strip, ["放課後"])
    }

    func testTouchingEndsAndBreaksDoNotOverlapALesson() {
        let value = placed([timed("休み時間", (21, 10, 20), (21, 10, 30)), timed("昼休み", (21, 12, 0), (21, 12, 50)),
                            timed("連続授業の休憩", (21, 13, 40), (21, 13, 50))])
        XCTAssertEqual(value.lessons, [[], [], []])
        XCTAssertEqual(value.strip, ["休み時間", "昼休み", "連続授業の休憩"])
    }

    func testAllDayEventsCoverBothEndsAndComeFirst() {
        let events = [timed("朝", (21, 7, 0), (21, 8, 0)), allDay("期間", 20, 21), allDay("翌日", 22, 22), allDay("前日", 19, 20)]
        XCTAssertEqual(placed(events).strip, ["期間", "朝"])
    }

    func testTimedEventsAcrossMidnightAreCutToTheDay() {
        let items = PersonalEventDay.items([timed("前夜から", (20, 23, 0), (21, 1, 0)), timed("翌朝まで", (21, 23, 30), (22, 2, 0)),
                                            timed("丸一日", (20, 12, 0), (22, 12, 0)), timed("零時まで", (20, 22, 0), (21, 0, 0))], on: day)
        XCTAssertEqual(items.map(\.event.title), ["前夜から", "丸一日", "翌朝まで"])
        XCTAssertEqual(items.map(\.minutes), [0..<60, 0..<1440, 1410..<1440])
        // A timed event stays on the lessons even when it covers the whole day.
        XCTAssertEqual(placed([timed("丸一日", (20, 12, 0), (22, 12, 0))]).lessons, [["丸一日"], ["丸一日"], ["丸一日"]])
    }

    func testEventsWithoutALengthAndPartialMinutesStayVisible() {
        let value = placed([timed("時刻だけ", (21, 9, 0), (21, 9, 0)), timed("終了時刻ちょうど", (21, 10, 20), (21, 10, 20)),
                            timed("30秒だけ", (21, 10, 30), (21, 10, 30), seconds: 30)])
        XCTAssertEqual(value.lessons, [["時刻だけ"], ["30秒だけ"], []])
        XCTAssertEqual(value.strip, ["終了時刻ちょうど"])
        XCTAssertEqual(PersonalEventDay.items([timed("零時", (21, 0, 0), (21, 0, 0))], on: day).map(\.minutes), [0..<0])
        XCTAssertTrue(PersonalEventDay.items([timed("翌日の零時", (22, 0, 0), (22, 0, 0))], on: day).isEmpty)
    }

    func testReversedTimesAreIgnoredAndADayWithoutLessonsUsesTheStrip() {
        XCTAssertTrue(PersonalEventDay.items([timed("逆順", (21, 12, 0), (21, 11, 0))], on: day).isEmpty)
        let value = PersonalEventDay(items: PersonalEventDay.items([timed("授業時間", (21, 9, 0), (21, 10, 0))], on: day), lessons: [])
        XCTAssertEqual(value.strip.map(\.event.title), ["授業時間"])
        XCTAssertTrue(value.onLessons.isEmpty)
    }

    func testCalendarChoicesRoundTripAndStartEmpty() {
        XCTAssertEqual(PersonalEventSettings.calendars(""), [])
        XCTAssertEqual(PersonalEventSettings.calendars("broken"), [])
        let chosen: Set = ["calendar,1", "カレンダー\"2"]
        XCTAssertEqual(PersonalEventSettings.calendars(PersonalEventSettings.encode(chosen)), chosen)
    }
}
