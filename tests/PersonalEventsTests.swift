import XCTest
@testable import TakupokeParsing

/// #254: the part of a calendar event on a day, and where it is drawn over the lessons. All data is fictional.
final class PersonalEventsTests: XCTestCase {
    private let day = SchoolDate(year: 2026, month: 12, day: 21)!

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

    func testTouchingEndsAndBreaksDoNotOverlapALesson() {
        func overlapped(_ event: PersonalEvent) -> [Bool] {
            let item = PersonalEventDay.items([event], on: day)[0]
            return [[530..<620], [630..<720], [770..<820, 830..<860]].map { PersonalEventDay.overlaps(item, $0) }
        }
        XCTAssertEqual(overlapped(timed("両方", (21, 10, 0), (21, 10, 45))), [true, true, false])
        XCTAssertEqual(overlapped(timed("休み時間", (21, 10, 20), (21, 10, 30))), [false, false, false])
        XCTAssertEqual(overlapped(timed("連続授業の休憩", (21, 13, 40), (21, 13, 50))), [false, false, false])
        XCTAssertEqual(overlapped(timed("時刻だけ", (21, 9, 0), (21, 9, 0))), [true, false, false])
        XCTAssertEqual(overlapped(timed("終了時刻ちょうど", (21, 10, 20), (21, 10, 20))), [false, false, false])
        XCTAssertEqual(overlapped(allDay("終日", 21, 21)), [false, false, false])
    }

    func testAllDayEventsCoverBothEndsAndComeFirst() {
        let events = [timed("朝", (21, 7, 0), (21, 8, 0)), allDay("期間", 20, 21), allDay("翌日", 22, 22), allDay("前日", 19, 20)]
        XCTAssertEqual(PersonalEventDay.items(events, on: day).map(\.event.title), ["期間", "朝"])
    }

    func testTimedEventsAcrossMidnightAreCutToTheDay() {
        let items = PersonalEventDay.items([timed("前夜から", (20, 23, 0), (21, 1, 0)), timed("翌朝まで", (21, 23, 30), (22, 2, 0)),
                                            timed("丸一日", (20, 12, 0), (22, 12, 0)), timed("零時まで", (20, 22, 0), (21, 0, 0))], on: day)
        XCTAssertEqual(items.map(\.event.title), ["前夜から", "丸一日", "翌朝まで"])
        XCTAssertEqual(items.map(\.minutes), [0..<60, 0..<1440, 1410..<1440])
    }

    func testEventsWithoutALengthPartialMinutesAndReversedTimes() {
        XCTAssertEqual(PersonalEventDay.items([timed("30秒だけ", (21, 10, 30), (21, 10, 30), seconds: 30)], on: day).map(\.minutes), [630..<631])
        XCTAssertEqual(PersonalEventDay.items([timed("零時", (21, 0, 0), (21, 0, 0))], on: day).map(\.minutes), [0..<0])
        XCTAssertTrue(PersonalEventDay.items([timed("翌日の零時", (22, 0, 0), (22, 0, 0))], on: day).isEmpty)
        XCTAssertTrue(PersonalEventDay.items([timed("逆順", (21, 12, 0), (21, 11, 0))], on: day).isEmpty)
    }

    // MARK: Boxes over the lessons

    private static let ordinary: [Range<Int>?] = [530, 575, 630, 675, 770, 815, 870, 915].map { $0..<($0 + 45) }

    private func item(_ start: Int, _ end: Int, _ title: String = "予定") -> PersonalEventDay.Item {
        PersonalEventDay.Item(event: timed(title, (21, 0, 0), (21, 0, 0)), minutes: start..<end)
    }

    /// Lessons that show the time of their rows.
    private func lessons(_ rows: [ClosedRange<Int>], _ periods: [Range<Int>?] = ordinary) -> [PersonalEventGrid.Lesson] {
        rows.map { .init(rows: $0, minutes: periods[$0.lowerBound]!.lowerBound..<periods[$0.upperBound]!.upperBound) }
    }

    private func grid(_ days: [[PersonalEventDay.Item]], lessons: [ClosedRange<Int>] = [0...1, 2...3, 4...5, 6...7],
                      periods: [[Range<Int>?]]? = nil) -> PersonalEventGrid {
        PersonalEventGrid(days: days.indices.map { .init(items: days[$0], periods: periods?[$0] ?? Self.ordinary, lessons: self.lessons(lessons)) },
                          rowHeights: Array(repeating: 72, count: 8), spacing: 2, scale: 1)
    }

    private let ordinaryOrigins = (0..<8).map { CGFloat($0 * 74) }

    private func assertBox(_ box: PersonalEventGrid.Box, _ y: CGFloat, _ height: CGFloat, _ style: PersonalEventGrid.Style = .filled(lane: 0, lanes: 1),
                           file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(box.y, y, accuracy: 0.01, file: file, line: line)
        XCTAssertEqual(box.height, height, accuracy: 0.01, file: file, line: line)
        XCTAssertEqual(box.style, style, file: file, line: line)
    }

    func testBoxesInLessonTimeKeepTheRowsAndTheirExactTime() {
        let value = grid([[item(645, 690)], [item(580, 670)], []])  // 10:45–11:30 and 9:40–11:10
        XCTAssertEqual(value.rowOrigins, ordinaryOrigins)
        XCTAssertEqual(value.height, 590)
        assertBox(value.days[0][0], 148 + 24, 74)
        assertBox(value.days[1][0], 74 + 8, 148 + 64 - 82)
        XCTAssertTrue(value.days[2].isEmpty)
        XCTAssertEqual(grid([[], []]).rowOrigins, ordinaryOrigins)
    }

    func testOnlyAnEventFromExactlyALessonsStartToALessonsEndIsAFrame() {
        assertBox(grid([[item(630, 720)]]).days[0][0], 148, 146, .frame(index: 0, count: 1))
        // Several lessons from the first start to the last end, also across the lunch break, which stays closed.
        assertBox(grid([[item(530, 720)]]).days[0][0], 0, 294, .frame(index: 0, count: 1))
        let long = grid([[item(630, 860)]])
        XCTAssertEqual(long.rowOrigins, ordinaryOrigins)
        assertBox(long.days[0][0], 148, 294, .frame(index: 0, count: 1))
        // Lessons of different lengths, and a free period between two lessons.
        assertBox(grid([[item(770, 960)]], lessons: [4...5, 6...6, 7...7]).days[0][0], 296, 294, .frame(index: 0, count: 1))
        assertBox(grid([[item(770, 960)]], lessons: [4...5, 7...7]).days[0][0], 296, 294, .frame(index: 0, count: 1))
        // A parallel lesson inside the event, and one that goes on after it.
        assertBox(grid([[item(530, 720)]], lessons: [0...1, 2...3, 0...3]).days[0][0], 0, 294, .frame(index: 0, count: 1))
        XCTAssertEqual(grid([[item(530, 675)]], lessons: [0...1, 0...3, 2...2]).days[0][0].style, .filled(lane: 0, lanes: 1))
        // A minute more or less on either side, or only one of the ends at a lesson's.
        for other in [item(629, 720), item(630, 721), item(529, 720), item(530, 721), item(531, 720), item(530, 719), item(530, 675), item(575, 720)] {
            XCTAssertEqual(grid([[other]]).days[0][0].style, .filled(lane: 0, lanes: 1))
        }
        // From one lesson's end to another's start: the time between them.
        XCTAssertEqual(grid([[item(720, 770)]]).days[0][0].style, .filled(lane: 0, lanes: 1))
        // One lesson and two lessons from the same start lie beside each other.
        XCTAssertEqual(grid([[item(530, 620), item(530, 720)]]).days[0].map(\.style), [.filled(lane: 0, lanes: 2), .filled(lane: 1, lanes: 2)])
        XCTAssertEqual(grid([[item(630, 720), item(630, 720)]]).days[0].map(\.style), [.frame(index: 0, count: 2), .frame(index: 1, count: 2)])
        // One minute short of the lesson, a day without that lesson, or another event beside it: an ordinary box.
        XCTAssertEqual(grid([[item(631, 720)]]).days[0][0].style, .filled(lane: 0, lanes: 1))
        XCTAssertEqual(grid([[item(630, 720)]], lessons: []).days[0][0].style, .filled(lane: 0, lanes: 1))
        XCTAssertEqual(grid([[item(630, 720), item(645, 660)]]).days[0].map(\.style), [.filled(lane: 0, lanes: 2), .filled(lane: 1, lanes: 2)])
    }

    func testAFrameFollowsTheTimeThatTheCardShows() {
        // An exam from 8:50 to 10:10 over two rows that end at 10:20, and a card without a confirmed time.
        let exam: [PersonalEventGrid.Lesson] = [.init(rows: 0...1, minutes: 530..<610), .init(rows: 2...3, minutes: nil)]
        func day(_ item: PersonalEventDay.Item) -> [PersonalEventGrid.Day] { [.init(items: [item], periods: Self.ordinary, lessons: exam)] }
        let heights = [CGFloat](repeating: 72, count: 8)
        func shown(_ item: PersonalEventDay.Item) -> PersonalEventGrid.Box { PersonalEventGrid(days: day(item), rowHeights: heights, spacing: 2, scale: 1).days[0][0] }
        func outlines(_ item: PersonalEventDay.Item) -> [PersonalEventGrid.Box] { PersonalEventGrid.outlines(days: day(item), rowHeights: heights, spacing: 2, scale: 1)[0] }
        assertBox(shown(item(530, 610)), 0, 146, .frame(index: 0, count: 1))
        assertBox(outlines(item(530, 610))[0], 0, 146, .outline(index: 0))
        // An event over both ends at a time that the second card does not confirm.
        for other in [item(530, 620), item(630, 720), item(530, 720)] {
            XCTAssertEqual(shown(other).style, .filled(lane: 0, lanes: 1))
            XCTAssertTrue(outlines(other).isEmpty)
        }
    }

    func testOutlinesStayOnTheLessonsWhileTheLayerIsOff() {
        func outlines(_ items: [PersonalEventDay.Item], lessons: [ClosedRange<Int>] = [0...1, 2...3, 4...5, 6...7]) -> [PersonalEventGrid.Box] {
            PersonalEventGrid.outlines(days: [.init(items: items, periods: Self.ordinary, lessons: self.lessons(lessons)), .init(items: [], periods: Self.ordinary, lessons: self.lessons(lessons))],
                                       rowHeights: Array(repeating: 72, count: 8), spacing: 2, scale: 1)[0]
        }
        assertBox(outlines([item(630, 720)])[0], 148, 146, .outline(index: 0))
        // Several lessons have one outline around them all.
        assertBox(outlines([item(530, 720)])[0], 0, 294, .outline(index: 0))
        assertBox(outlines([item(770, 960)], lessons: [4...5, 6...6, 7...7])[0], 296, 294, .outline(index: 0))
        // The whole day, a minute more, or two lessons and a minute.
        for longer in [item(480, 1200), item(630, 721), item(530, 721)] { XCTAssertTrue(outlines([longer]).isEmpty) }
        // Every event at one time has its own, in the order of the frames.
        let same = [item(630, 720, "予定A"), item(630, 720, "予定B"), item(630, 720, "予定C")]
        for (index, box) in outlines(same).enumerated() { assertBox(box, 148, 146, .outline(index: index)) }
        XCTAssertEqual(outlines(same).map(\.item.event.title), ["予定A", "予定B", "予定C"])
        XCTAssertEqual(outlines([item(530, 620), item(630, 720)]).map(\.y), [0, 148])
        // A part of a lesson, an evening, an event beside another one, and a day without lessons have none.
        XCTAssertTrue(outlines([item(631, 720), item(1200, 1260)]).isEmpty)
        XCTAssertTrue(outlines([item(630, 720), item(645, 660)]).isEmpty)
        XCTAssertTrue(outlines([item(630, 720)], lessons: []).isEmpty)
        XCTAssertEqual(PersonalEventGrid.outlines(days: [.init(items: [item(630, 720)], periods: [], lessons: [])], rowHeights: [], spacing: 2, scale: 1), [[]])
    }

    func testFilledStyleDrawsExactEventsAsBoxesWithoutAnyOutline() {
        let days = [PersonalEventGrid.Day(items: [item(630, 720, "予定A"), item(630, 720, "予定B"), item(770, 960)],
                                          periods: Self.ordinary, lessons: lessons([0...1, 2...3, 4...5, 6...7]))]
        let heights = Array(repeating: CGFloat(72), count: 8)
        let filled = PersonalEventGrid(days: days, rowHeights: heights, spacing: 2, scale: 1, style: .filled).days[0]
        assertBox(filled[0], 148, 146, .filled(lane: 0, lanes: 2))
        assertBox(filled[1], 148, 146, .filled(lane: 1, lanes: 2))
        // Also over several lessons.
        assertBox(filled[2], 296, 294)
        XCTAssertEqual(PersonalEventGrid.outlines(days: days, rowHeights: heights, spacing: 2, scale: 1, style: .filled), [[]])
        XCTAssertEqual(PersonalEventGrid.outlines(days: days, rowHeights: heights, spacing: 2, scale: 1)[0].count, 3)
    }

    func testWidgetsNeedTheLinkTheirSwitchAndACalendar() throws {
        let name = "PersonalEventsTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        XCTAssertFalse(PersonalEventSettings.usesWidgets(defaults))
        defaults.set(true, forKey: PersonalEventSettings.enabledKey)
        defaults.set(PersonalEventSettings.encode(["架空カレンダー"]), forKey: PersonalEventSettings.calendarsKey)
        XCTAssertFalse(PersonalEventSettings.usesWidgets(defaults), "The switch starts off")
        defaults.set(true, forKey: PersonalEventSettings.showsInWidgetsKey)
        XCTAssertTrue(PersonalEventSettings.usesWidgets(defaults))
        defaults.set(PersonalEventSettings.encode([]), forKey: PersonalEventSettings.calendarsKey)
        XCTAssertFalse(PersonalEventSettings.usesWidgets(defaults))
        defaults.set(PersonalEventSettings.encode(["架空カレンダー"]), forKey: PersonalEventSettings.calendarsKey)
        defaults.set(false, forKey: PersonalEventSettings.enabledKey)
        XCTAssertFalse(PersonalEventSettings.usesWidgets(defaults))
        // A calendar registered in the app needs no link (#265).
        defaults.set(true, forKey: PersonalEventSettings.showsRegisteredKey)
        XCTAssertTrue(PersonalEventSettings.usesWidgets(defaults))
        defaults.set(false, forKey: PersonalEventSettings.showsInWidgetsKey)
        XCTAssertFalse(PersonalEventSettings.usesWidgets(defaults))
    }

    func testOverlappingEventsShareTheWidthOnlyWhileTheyTouch() {
        let value = grid([[item(645, 690), item(660, 720), item(780, 820), item(820, 860)]]).days[0]
        XCTAssertEqual(value.map(\.style), [.filled(lane: 0, lanes: 2), .filled(lane: 1, lanes: 2), .filled(lane: 0, lanes: 1), .filled(lane: 0, lanes: 1)])
        let three = grid([[item(540, 600), item(540, 620), item(550, 620)]]).days[0]
        XCTAssertEqual(three.map(\.style), (0..<3).map { .filled(lane: $0, lanes: 3) })
    }

    func testTimeOutsideTheLessonsOpensOnlyForItsEventsAndFoldsTheRest() {
        let morning = grid([[item(450, 500)], []])  // 7:30–8:20
        assertBox(morning.days[0][0], 0, 50.0 / 60 * 28)
        XCTAssertEqual(morning.rowOrigins[0], 50.0 / 60 * 28 + 4 + 2, accuracy: 0.01)
        for (row, y) in morning.rowOrigins.enumerated() { XCTAssertEqual(y - morning.rowOrigins[0], ordinaryOrigins[row], accuracy: 0.01) }

        let lunch = grid([[], [item(725, 765)]])  // 12:05–12:45
        XCTAssertEqual(Array(lunch.rowOrigins.prefix(4)), Array(ordinaryOrigins.prefix(4)))
        let start: CGFloat = 296 + 5 * 28 / 60
        assertBox(lunch.days[1][0], start, 40.0 / 60 * 28)
        XCTAssertEqual(lunch.rowOrigins[4], start + 40.0 / 60 * 28 + 5 * 28 / 60 + 2, accuracy: 0.01)

        let evening = grid([[item(990, 1080)], [item(1170, 1260)]])  // 16:30–18:00 and 19:30–21:00
        assertBox(evening.days[0][0], 592 + 4, 42)
        assertBox(evening.days[1][0], 592 + 4 + 42 + 6, 42)
        XCTAssertEqual(evening.rowOrigins, ordinaryOrigins)
        XCTAssertEqual(evening.height, evening.days[1][0].bottom, accuracy: 0.01)
    }

    func testAnEventThatTakesTheWholeLunchBreakStaysOutOfTheLessons() {
        let lunch = Self.ordinary[3]!.upperBound..<Self.ordinary[4]!.lowerBound
        let value = grid([[item(lunch.lowerBound, lunch.upperBound)]])
        let box = value.days[0][0]
        XCTAssertGreaterThanOrEqual(box.y, value.rowOrigins[3] + 72)
        XCTAssertGreaterThanOrEqual(box.height, 23)
        XCTAssertLessThanOrEqual(box.bottom, value.rowOrigins[4])
        XCTAssertEqual(box.style, .filled(lane: 0, lanes: 1))
    }

    func testShortEventsKeepTheirTimeDownToASmallMinimum() {
        // 17:00–17:10 on one day; an hour from 17:00 on another keeps its own height.
        let value = grid([[item(1020, 1030)], [item(1020, 1080)]])
        assertBox(value.days[0][0], 596, 6)
        assertBox(value.days[1][0], 596, 28)
        XCTAssertEqual(grid([[item(660, 675)]]).days[0][0].height, 15.0 / 45 * 72, accuracy: 0.01)
        XCTAssertEqual(grid([[item(660, 665)]]).days[0][0].height, 5.0 / 45 * 72, accuracy: 0.01)
        XCTAssertEqual(grid([[item(660, 660)]]).days[0][0].height, 6, accuracy: 0.01)
        // The height added to a short event ends where the next one starts.
        let close = grid([[item(1020, 1030), item(1031, 1100)]]).days[0]
        XCTAssertEqual(close.map(\.style), [.filled(lane: 0, lanes: 1), .filled(lane: 0, lanes: 1)])
        XCTAssertLessThanOrEqual(close[0].bottom, close[1].y + 0.01)
        XCTAssertEqual(close[0].height, 6, accuracy: 0.01)
        // A ten-minute break is drawn 2 points high; its event stays above the one that starts with the lesson.
        let breakTime = grid([[item(620, 630), item(630, 645)]]).days[0]
        XCTAssertEqual(breakTime.map(\.style), [.filled(lane: 0, lanes: 1), .filled(lane: 0, lanes: 1)])
        assertBox(breakTime[0], 142, 6)
        assertBox(breakTime[1], 148, 24)
    }

    func testEventsAfterTheLessonsShareTheWidthOnlyWhenTheirTimesOverlap() {
        // 16:00–16:30 and 19:00–21:30: the folded time between them keeps them apart.
        let apart = grid([[item(960, 990), item(1140, 1290)]]).days[0]
        assertBox(apart[0], 592, 14)
        assertBox(apart[1], 592 + 14 + 6, 70)
        XCTAssertEqual(grid([[item(960, 990), item(985, 1050)]]).days[0].map(\.style), [.filled(lane: 0, lanes: 2), .filled(lane: 1, lanes: 2)])
    }

    func testEventsAcrossTheEdgeOfTheLessonsAndMidnight() {
        let value = grid([[item(500, 570)], [item(930, 1050)], [item(1380, 1440)], [item(0, 60)]])
        // 8:20–9:30 ends inside the first period.
        XCTAssertEqual(value.days[0][0].bottom, value.rowOrigins[0] + 64, accuracy: 0.01)
        // 15:30–17:30 starts in the eighth period and goes on below it.
        XCTAssertEqual(value.days[1][0].y, value.rowOrigins[7] + 24, accuracy: 0.01)
        XCTAssertEqual(value.days[1][0].bottom, value.rowOrigins[7] + 72 + 2 + 42, accuracy: 0.01)
        XCTAssertEqual(value.days[2][0].bottom, value.height, accuracy: 0.01)
        assertBox(value.days[3][0], 0, 28)
        XCTAssertLessThan(value.days[3][0].bottom, value.days[0][0].y)
    }

    func testAWeekWithoutLessonsKeepsTheOrderOfTimeWithoutRows() {
        let value = PersonalEventGrid(days: [[item(600, 720), item(1170, 1260)], [item(840, 855)], [item(780, 1020), item(900, 1080)]]
            .map { .init(items: $0, periods: [], lessons: []) }, rowHeights: [], spacing: 2, scale: 1)
        XCTAssertTrue(value.rowOrigins.isEmpty)
        assertBox(value.days[0][0], 0, 56)
        assertBox(value.days[2][0], 62, 112, .filled(lane: 0, lanes: 2))
        assertBox(value.days[2][1], 62 + 56, 84, .filled(lane: 1, lanes: 2))
        assertBox(value.days[1][0], 62 + 28, 7)
        assertBox(value.days[0][1], 62 + 140 + 6, 42)
        XCTAssertEqual(value.height, 250, accuracy: 0.01)
        XCTAssertEqual(PersonalEventGrid(days: [], rowHeights: [], spacing: 2, scale: 1).height, 0)
    }

    func testADayWithItsOwnClockAndRowsWithoutATimeStayInOrder() {
        // Shortened lessons on the second day; its afternoon starts earlier, and a ninth row has no time.
        let short: [Range<Int>?] = [530, 565, 610, 645, 730, 765, 810, 845].map { $0..<($0 + 35) }
        let value = PersonalEventGrid(days: [
            .init(items: [item(630, 675), item(725, 760)], periods: Self.ordinary + [nil], lessons: lessons([2...2])),
            .init(items: [item(610, 645), item(685, 725), item(900, 960)], periods: short + [nil], lessons: lessons([2...2], short)),
        ], rowHeights: Array(repeating: 72, count: 9), spacing: 2, scale: 1)
        for day in value.days { assertBox(day[0], value.rowOrigins[2], 72, .frame(index: 0, count: 1)) }
        for day in value.days {
            XCTAssertGreaterThanOrEqual(day[1].y, value.rowOrigins[3] + 72)
            XCTAssertLessThanOrEqual(day[1].bottom, value.rowOrigins[4])
        }
        XCTAssertGreaterThanOrEqual(value.days[1][2].y, value.rowOrigins[8] + 72)
    }

    func testLargerTextScalesEveryPartOfAnOpening() {
        let large = PersonalEventGrid(days: [.init(items: [item(450, 500)], periods: Self.ordinary, lessons: [])],
                                      rowHeights: Array(repeating: 144, count: 8), spacing: 2, scale: 2)
        assertBox(large.days[0][0], 0, 50.0 / 60 * 56)
        XCTAssertEqual(large.rowOrigins[0], 50.0 / 60 * 56 + 8 + 2, accuracy: 0.01)
    }

    func testCalendarChoicesRoundTripAndStartEmpty() {
        XCTAssertEqual(PersonalEventSettings.calendars(""), [])
        XCTAssertEqual(PersonalEventSettings.calendars("broken"), [])
        let chosen: Set = ["calendar,1", "カレンダー\"2"]
        XCTAssertEqual(PersonalEventSettings.calendars(PersonalEventSettings.encode(chosen)), chosen)
    }
}
