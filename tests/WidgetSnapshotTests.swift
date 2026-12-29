import XCTest
@testable import TakupokeParsing

/// #251: what the widgets show from the snapshot the app shares through the App Group.
final class WidgetSnapshotTests: XCTestCase {
    func testPublicationReusesOnlySuccessfulRevisionsWithAnExistingFile() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("fictional.json")
        let store = WidgetSnapshotPublication<Int>()
        var builds = 0
        func publish(_ revision: Int) -> Bool {
            let token = store.invalidate()
            guard let data = store.prepare(revision, at: url, generation: token, build: {
                builds += 1
                return snapshot()
            }) else { return false }
            return store.publish(data, revision: revision, at: url, generation: token)
        }

        XCTAssertFalse(publish(1)) // No parent directory yet.
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        XCTAssertTrue(publish(1))
        XCTAssertFalse(publish(1))
        XCTAssertEqual(builds, 2)
        XCTAssertFalse(publish(2)) // Identical bytes still acknowledge the new revision.
        XCTAssertFalse(publish(2))
        XCTAssertEqual(builds, 3)
        try FileManager.default.removeItem(at: url)
        XCTAssertTrue(publish(2))
        XCTAssertTrue(store.remove(at: url).success)
        XCTAssertTrue(publish(2))
        XCTAssertEqual(builds, 5)
    }

    func testLateWidgetBuildCannotOverwriteNewerFileOrUndoRemoval() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let store = WidgetSnapshotPublication<Int>()
        let older = store.invalidate()
        let stale = try XCTUnwrap(store.prepare(1, at: url, generation: older) { snapshot() })
        let newer = store.invalidate()
        let current = try XCTUnwrap(store.prepare(2, at: url, generation: newer) { snapshot(count: 3) })
        XCTAssertTrue(store.publish(current, revision: 2, at: url, generation: newer))
        XCTAssertFalse(store.publish(stale, revision: 1, at: url, generation: older))
        XCTAssertEqual(try Data(contentsOf: url), current)

        let interrupted = store.invalidate()
        store.invalidate()
        XCTAssertFalse(store.publish(stale, revision: 1, at: url, generation: interrupted))
        XCTAssertEqual(try Data(contentsOf: url), current)
        let removing = store.invalidate()
        XCTAssertTrue(store.remove(at: url).success)
        XCTAssertFalse(store.publish(stale, revision: 1, at: url, generation: removing))
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
        let missing = store.invalidate()
        XCTAssertTrue(store.remove(at: url).success)
        XCTAssertFalse(store.publish(stale, revision: 1, at: url, generation: missing))
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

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

    func testEventsAndCountdownsGoOnAfterTheDaysUntilThePeriodEnds() throws {
        // The days end on 2027-01-03.
        var snapshot = snapshot([lesson("架空科目A", (8, 50), (10, 20))])
        snapshot.events = [.init(start: "2027-01-05", end: "2027-01-06", dateText: "1/5〜1/6", title: "架空行事A")]
        setCountdowns([.init(title: "架空試験", start: "2027-01-08", end: "2027-01-08"),
                       .init(title: "架空行事", start: "2027-01-12", end: "2027-01-13")], in: &snapshot)
        let later = time(9, 0, day: 35) // 2027-01-04
        XCTAssertNil(snapshot.upcomingEvents(at: later))
        XCTAssertNil(snapshot.countdowns(at: later))
        snapshot.lastDay = "2027-01-12"
        snapshot.laterCountdowns = [.init(day: "2027-01-04", countdowns: [0, 1]), .init(day: "2027-01-09", countdowns: [1])]
        snapshot = try XCTUnwrap(WidgetAppGroup.decode(WidgetAppGroup.encode(snapshot)))
        XCTAssertEqual(snapshot.upcomingEvents(at: later)?.map(\.title), ["架空行事A"])
        XCTAssertNil(snapshot.upcomingEvents(at: time(9, 0, day: 38)), "The saved list has ended, which does not mean that there is no event")
        XCTAssertEqual(snapshot.countdowns(at: later)?.map(\.phase), [.before(days: 4), .before(days: 8)])
        XCTAssertEqual(snapshot.countdowns(at: time(9, 0, day: 39))?.map(\.countdown.title), ["架空試験", "架空行事"])
        XCTAssertEqual(snapshot.countdowns(at: time(9, 0, day: 40))?.map(\.countdown.title), ["架空行事"])
        XCTAssertEqual(snapshot.countdowns(at: time(9, 0, day: 43))?.map(\.phase), [.firstDay])
        // Lessons and changes ask for the app, and after the period nothing is shown.
        XCTAssertEqual(snapshot.upcoming(at: later), .stale)
        XCTAssertNil(snapshot.today(at: later))
        XCTAssertNil(snapshot.upcomingChanges(at: later))
        XCTAssertNil(snapshot.countdowns(at: time(0, 0, day: 44)))
        XCTAssertNil(snapshot.upcomingEvents(at: time(0, 0, day: 44)))
        XCTAssertEqual(snapshot.timelineDates(after: later, lessons: false), [time(0, 0, day: 36), time(0, 0, day: 37)])
        XCTAssertEqual(snapshot.timelineDates(after: time(0, 0, day: 44), lessons: false), [])
        snapshot.laterCountdowns = nil
        XCTAssertEqual(snapshot.countdowns(at: later)?.count, 0)
        snapshot.language = "xx"
        XCTAssertNil(snapshot.countdowns(at: later))
    }

    func testTimelineEndsWithTheNextDaySoThatWidgetKitDrawsFewEntriesAtOnce() {
        let snapshot = snapshot([lesson("架空科目A", (8, 50), (10, 20)), lesson("架空科目B", (10, 20), (12, 0))], count: 14)
        XCTAssertEqual(snapshot.timelineDates(after: time(9, 0), lessons: true),
                       [time(10, 20), time(12, 0), time(0, 0, day: 22), time(0, 0, day: 23)])
        XCTAssertEqual(snapshot.timelineDates(after: time(9, 0), lessons: false), [time(0, 0, day: 22), time(0, 0, day: 23)])
        XCTAssertEqual(snapshot.timelineDates(after: time(0, 0, day: 22), lessons: true), [time(0, 0, day: 23), time(0, 0, day: 24)])
        XCTAssertEqual(WidgetSnapshot.reloadDate(after: time(9, 0)), time(0, 0, day: 22))
        XCTAssertEqual(WidgetSnapshot.reloadDate(after: time(0, 0, day: 22)), time(0, 0, day: 23))
        // Two full weeks of four lessons: every lesson widget draws at most two days of them.
        var full = snapshot
        full.days = (21...31).map { day in
            WidgetSnapshot.Day(day: "2026-12-\(day)", lessons: [(8, 10), (11, 12), (13, 14), (15, 16)].map { hours in
                var value = lesson("架空科目A", (hours.0, 0), (hours.1, 0))
                value.start = time(hours.0, 0, day: day)
                value.end = time(hours.1, 0, day: day)
                return value
            })
        }
        XCTAssertEqual(full.timelineDates(after: time(0, 0), lessons: true).count, 18)
        // After the last day the snapshot has nothing to show; the app has to be opened.
        XCTAssertEqual(full.timelineDates(after: time(0, 0, day: 31).addingTimeInterval(86_400), lessons: true), [])
    }

    func testARowTriesTheShortSubjectBeforeItCutsAnything() {
        var value = lesson("架空の長い名前の科目", (8, 50), (10, 20))
        value.room = "架空セミナー室"
        value.otherSubjects = ["架空テスト", "架空ﾃｽﾄ"]
        value.otherRooms = ["架空ｾﾐﾅｰ室"]
        func row(_ width: Int) -> String? {
            // Half-width katakana count half.
            func length(_ text: String) -> Int { text.unicodeScalars.reduce(0) { $0 + ((0xFF61...0xFF9F).contains($1.value) ? 1 : 2) } }
            return value.spellings { length($0) + length($1) <= width }.map { "\($0.subject)/\($0.room)" }
        }
        XCTAssertEqual([34, 33, 29, 23, 18, 1].map(row), ["架空の長い名前の科目/架空セミナー室", "架空の長い名前の科目/架空ｾﾐﾅｰ室", "架空テスト/架空セミナー室",
                                                       "架空テスト/架空ｾﾐﾅｰ室", "架空ﾃｽﾄ/架空ｾﾐﾅｰ室", nil])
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

    func testWeekCardsCoverTheirPeriodsAndShareLanesOnlyWhileTheyOverlap() {
        func at(_ subject: String, _ periods: ClosedRange<Int>, className: String = "架空1-1") -> WidgetSnapshot.Lesson {
            var value = lesson(subject, (8, 50), (10, 20), period: periods.lowerBound, className: className)
            value.endPeriod = periods.upperBound
            return value
        }
        func cards(_ lessons: [WidgetSnapshot.Lesson]) -> [String] {
            WidgetSnapshot.weekCards(.init(day: "2026-12-21", lessons: lessons)).map {
                "\($0.lesson.subject):\($0.lesson.startPeriod)-\($0.lesson.endPeriod) \($0.lane)/\($0.laneCount) +\($0.hidden)"
            }
        }
        XCTAssertEqual(cards([at("B", 3...4), at("A", 1...2), at("C", 7...7), at("D", 8...8)]),
                       ["A:1-2 0/1 +0", "B:3-4 0/1 +0", "C:7-7 0/1 +0", "D:8-8 0/1 +0"])
        // The same lesson of two classes is one card; different ones stand side by side.
        XCTAssertEqual(cards([at("A", 1...2), at("A", 1...2, className: "架空1-2")]), ["A:1-2 0/1 +0"])
        XCTAssertEqual(cards([at("A", 1...4), at("B", 1...2), at("C", 3...4), at("D", 5...6)]),
                       ["A:1-4 0/2 +0", "B:1-2 1/2 +0", "C:3-4 1/2 +0", "D:5-6 0/1 +0"])
        XCTAssertEqual(cards([at("A", 1...2), at("B", 1...2), at("C", 1...2)]), ["A:1-2 0/2 +0", "B:1-2 1/2 +1"])
        XCTAssertEqual(cards([at("A", 1...4), at("B", 1...2), at("C", 1...2), at("D", 3...4)]),
                       ["A:1-4 0/2 +0", "B:1-2 1/2 +1", "D:3-4 1/2 +0"], "C is hidden beside B, not beside D")
        XCTAssertEqual(cards([]), [])
        let late = WidgetSnapshot.Day(day: "2026-12-21", lessons: [at("E", 9...10)])
        XCTAssertEqual(WidgetSnapshot.weekPeriodCount([late]), 10)
        XCTAssertEqual(WidgetSnapshot.weekPeriodCount([.init(day: "2026-12-21", lessons: [])]), 8)
    }

    func testAnOlderAppsSnapshotWithoutShortNamesStillReads() throws {
        var value = snapshot([lesson("架空科目A", (8, 50), (10, 20))])
        value.days[0].shortDateText = "12/21（月）"
        value.days[0].lessons[0].cell = .init(subject: "架空A", teacher: "架空教員", room: "架空室")
        let data = try WidgetAppGroup.encode(value)
        XCTAssertEqual(WidgetAppGroup.decode(data), value)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var days = try XCTUnwrap(json["days"] as? [[String: Any]])
        days[0]["shortDateText"] = nil
        var lessons = try XCTUnwrap(days[0]["lessons"] as? [[String: Any]])
        lessons[0]["cell"] = nil
        days[0]["lessons"] = lessons
        json["days"] = days
        let old = try XCTUnwrap(WidgetAppGroup.decode(JSONSerialization.data(withJSONObject: json)))
        XCTAssertNil(old.days[0].shortDateText)
        XCTAssertNil(old.days[0].lessons[0].cell)
        XCTAssertEqual(old.days[0].lessons[0].subject, "架空科目A")
    }

    func testShortNamesKeepTheirOtherSpellings() throws {
        var value = snapshot([lesson("架空科目A", (8, 50), (10, 20))])
        value.days[0].lessons[0].cell = .init(subject: "架空テスト科A", teacher: "架空教員", room: "架空セミナー室",
                                              otherSubjects: ["架空ﾃｽﾄ科A"], otherRooms: ["架空ｾﾐﾅｰ室"])
        let read = try XCTUnwrap(WidgetAppGroup.decode(try WidgetAppGroup.encode(value))?.days[0].lessons[0].cell)
        XCTAssertEqual(read.subjects, ["架空テスト科A", "架空ﾃｽﾄ科A"])
        XCTAssertEqual(read.rooms, ["架空セミナー室", "架空ｾﾐﾅｰ室"])
        XCTAssertEqual(WidgetSnapshot.Cell(subject: "架空A", teacher: "", room: "").subjects, ["架空A"], "An older app's snapshot")
    }

    func testComingEventsLeaveOutTheYearOnlyWhenItIsClear() {
        let today = SchoolDate(year: 2026, month: 12, day: 22)!, ja = Locale(identifier: "ja_JP"), en = Locale(identifier: "en_US")
        func text(_ start: String, _ end: String, _ locale: Locale) -> String {
            JapaneseDateDisplay.nearPeriod(iso8601: start, end, today: today, in: locale)
        }
        XCTAssertEqual(text("2026-12-25", "2026-12-25", ja), "12月25日")
        XCTAssertEqual(text("2026-12-26", "2027-01-04", ja), "12月26日〜1月4日")
        XCTAssertEqual(text("2027-02-01", "2027-02-04", ja), "2月1日〜4日")
        XCTAssertEqual(text("2026-12-26", "2027-01-04", en), "Dec 26 – Jan 4")
        XCTAssertEqual(text("2027-12-25", "2027-12-25", ja), "2027年12月25日")
        XCTAssertEqual(JapaneseDateDisplay.numericWithWeekday(today, in: ja), "12/22（火）")
        XCTAssertEqual(JapaneseDateDisplay.numericWithWeekday(today, in: en), "Tue 12/22")
    }

    // MARK: Personal events (#264)

    private func event(_ title: String, _ start: Int? = nil, _ end: Int? = nil) -> WidgetSnapshot.Personal {
        WidgetSnapshot.Personal(title: title, timeText: "架空の時刻", minutes: start.map { .init($0..<(end ?? $0)) },
                                color: PersonalEventColor(red: 0.5, green: 0.25, blue: 0.75))
    }

    private static let periods: [WidgetSnapshot.Minutes?] = [530, 575, 630, 675, 770, 815, 870, 915].map { .init($0..<($0 + 45)) }

    /// A day with lessons in periods 1–2 and 3–4, whose cards show the time of their rows.
    private func eventDay(_ events: [WidgetSnapshot.Personal], day: String = "2026-12-21") -> WidgetSnapshot.Day {
        var first = lesson("架空科目A", (8, 50), (10, 20)), second = lesson("架空科目B", (10, 30), (12, 0), period: 3)
        first.minutes = .init(530..<620)
        second.minutes = .init(630..<720)
        return WidgetSnapshot.Day(day: day, lessons: [first, second], personal: events, periods: Self.periods)
    }

    private func titles(_ rows: [WidgetSnapshot.TodayRow]) -> [String] {
        rows.map { row in
            switch row.content {
            case .lesson(let lesson): lesson.subject
            case .personal(let event): event.title
            }
        }
    }

    func testTodayRowsMixLessonsAndTimedEventsInTheOrderOfTheirTimes() {
        let day = eventDay([event("終日の予定"), event("早朝", 420, 480), event("授業と同時", 530, 620), event("夕方", 1020, 1080)])
        let rows = WidgetSnapshot.todayRows(day, at: time(10, 20))
        XCTAssertEqual(titles(rows), ["早朝", "架空科目A", "授業と同時", "架空科目B", "夕方"])
        XCTAssertEqual(rows.map(\.ended), [true, true, true, false, false])
        XCTAssertEqual(day.allDayEvents.map(\.title), ["終日の予定"])
        // A day without lessons, such as a Saturday, still has its events.
        let weekend = WidgetSnapshot.Day(day: "2026-12-26", lessons: [], personal: [event("外出", 600, 660)])
        XCTAssertEqual(titles(WidgetSnapshot.todayRows(weekend, at: time(9, 0, day: 26))), ["外出"])
        XCTAssertTrue(WidgetSnapshot.todayRows(.init(day: "2026-12-26", lessons: []), at: time(9, 0, day: 26)).isEmpty)
    }

    func testRowsThatDoNotFitFollowTheChosenPriority() {
        let day = eventDay([event("早朝", 420, 480), event("昼", 725, 760), event("夕方", 1020, 1080), event("夜", 1140, 1200)])
        func shown(_ count: Int, _ priority: PersonalEventWidgetPriority, _ hour: Int, _ minute: Int = 0) -> [String] {
            let rows = WidgetSnapshot.todayRows(day, at: time(hour, minute))
            return titles(WidgetSnapshot.shownRows(rows, count: count, priority: priority).map { rows[$0] })
        }
        // 早朝, 架空科目A, 架空科目B, 昼, 夕方, 夜.
        XCTAssertEqual(shown(4, .earliest, 12, 30), ["早朝", "架空科目A", "架空科目B", "昼"])
        XCTAssertEqual(shown(4, .upcoming, 12, 30), ["架空科目B", "昼", "夕方", "夜"], "What ended last fills the free row")
        XCTAssertEqual(shown(3, .upcoming, 6), ["早朝", "架空科目A", "架空科目B"])
        XCTAssertEqual(shown(2, .upcoming, 22), ["夕方", "夜"])
        XCTAssertEqual(shown(4, .lessons, 12, 30), ["架空科目A", "架空科目B", "昼", "夕方"])
        XCTAssertEqual(shown(4, .lessons, 18, 30), ["架空科目A", "架空科目B", "夕方", "夜"])
        XCTAssertEqual(shown(1, .lessons, 18, 30), ["架空科目A"])
        for priority in PersonalEventWidgetPriority.allCases {
            XCTAssertEqual(shown(6, priority, 12).count, 6)
            for count in 1...5 { XCTAssertEqual(shown(count, priority, 12, 30).count, count) }
        }
    }

    func testTimelineAlsoChangesWhenTodaysEventsEndButNotTooOften() {
        var value = snapshot([lesson("架空科目A", (8, 50), (10, 20))])
        value.days[0].personal = [event("終日"), event("過ぎた", 420, 480), event("授業と同じ終わり", 540, 620), event("夕方", 1020, 1080)]
        value.days[1].personal = [event("翌日", 1020, 1080)]
        XCTAssertEqual(value.timelineDates(after: time(9, 0), lessons: true, events: true),
                       [time(10, 20), time(18, 0), time(0, 0, day: 22), time(0, 0, day: 23)])
        XCTAssertEqual(value.timelineDates(after: time(9, 0), lessons: true), [time(10, 20), time(0, 0, day: 22), time(0, 0, day: 23)])
        value.days[0].personal = (0..<40).map { event("予定\($0)", 600 + $0, 601 + $0) }
        let dates = value.timelineDates(after: time(9, 0), lessons: false, events: true)
        XCTAssertEqual(dates.count, WidgetSnapshot.maximumEventEnds + 2)
        XCTAssertTrue(dates.contains(time(10, 40)), "The last end stays")
    }

    func testWeekLayoutIsTheAppsGridMadeSmallerToFit() {
        let height: CGFloat = 238
        func week(_ events: [WidgetSnapshot.Personal]) -> [WidgetSnapshot.Day] {
            [eventDay(events), eventDay([], day: "2026-12-22")]
        }
        func layout(_ events: [WidgetSnapshot.Personal], _ style: PersonalEventExactStyle = .frame) -> WidgetSnapshot.WeekLayout {
            WidgetSnapshot.weekLayout(week(events), height: height, spacing: 2, style: style)
        }
        // Without timed events the eight rows fill the height as before.
        let plain = layout([event("終日")])
        XCTAssertEqual(plain.row, 28, accuracy: 0.01)
        XCTAssertEqual(plain.origins, (0..<8).map { CGFloat($0) * 30 })
        XCTAssertEqual(plain.height, height, accuracy: 0.01)
        XCTAssertEqual(plain.boxes, [[], []])
        // An event inside a lesson needs no more room.
        let inside = layout([event("面談", 640, 660)])
        XCTAssertEqual(inside.row, 28, accuracy: 0.01)
        XCTAssertGreaterThan(inside.boxes[0][0].y, inside.origins[2])
        XCTAssertLessThan(inside.boxes[0][0].bottom, inside.origins[2] + inside.row)
        // Early and evening events open time at their places, and everything still fits.
        let long = layout([event("早朝", 420, 480), event("昼", 725, 765), event("夕方", 1020, 1080), event("夜", 1200, 1290)])
        XCTAssertLessThan(long.row, 28)
        XCTAssertGreaterThan(long.row, 15)
        XCTAssertLessThanOrEqual(long.height, height)
        XCTAssertGreaterThan(long.height, height - 1, "The whole height is used")
        let boxes = long.boxes[0]
        XCTAssertLessThanOrEqual(boxes[0].bottom, long.origins[0])
        XCTAssertGreaterThanOrEqual(boxes[1].y, long.origins[3] + long.row)
        XCTAssertLessThanOrEqual(boxes[1].bottom, long.origins[4])
        XCTAssertGreaterThanOrEqual(boxes[2].y, long.origins[7] + long.row)
        XCTAssertGreaterThanOrEqual(boxes[3].y, boxes[2].bottom)
        // Exactly a lesson: a frame as high as its card, or a box in the other style.
        let exact = layout([event("ぴったり", 630, 720)]), card = exact.card(3, 4)
        XCTAssertEqual(exact.boxes[0][0].style, .frame(index: 0, count: 1))
        XCTAssertEqual(exact.boxes[0][0].y, card.y, accuracy: 0.01)
        XCTAssertEqual(exact.boxes[0][0].height, card.height, accuracy: 0.01)
        XCTAssertEqual(layout([event("ぴったり", 630, 720)], .filled).boxes[0][0].style, .filled(lane: 0, lanes: 1))
    }

    func testALessonOfTwoClassesIsFramedOnlyWhenBothHaveItsTime() {
        func boxes(_ otherMinutes: Range<Int>) -> [PersonalEventGrid.Box] {
            var day = eventDay([event("ぴったり", 630, 720)])
            var other = day.lessons[1]
            other.className = "架空1-2"
            other.minutes = .init(otherMinutes)
            day.lessons.append(other)
            return WidgetSnapshot.weekLayout([day], height: 238, spacing: 2, style: .frame).boxes[0]
        }
        XCTAssertEqual(boxes(630..<720).map(\.style), [.frame(index: 0, count: 1)])
        XCTAssertEqual(boxes(630..<700).map(\.style), [.filled(lane: 0, lanes: 1)])
    }

    func testAWeekWithoutLessonsAndManyEventsStillFits() {
        let holiday = WidgetSnapshot.Day(day: "2026-12-21", lessons: [], note: "架空の休み",
                                         personal: (0..<12).map { event("予定\($0)", $0 * 120, $0 * 120 + 90) }, periods: Self.periods)
        let layout = WidgetSnapshot.weekLayout([holiday], height: 238, spacing: 2, style: .frame)
        XCTAssertEqual(layout.boxes[0].count, 12)
        XCTAssertLessThanOrEqual(layout.height, 238)
        XCTAssertGreaterThan(layout.row, 1)
    }

    func testThePlaceInAnEarlierFileIsNotWrittenAgain() throws {
        var value = snapshot()
        value.days[0].personal = [event("架空の面談", 600, 660)]
        let title = "\"title\":\"架空の面談\""
        let earlier = String(decoding: try WidgetAppGroup.encode(value), as: UTF8.self).replacingOccurrences(of: title, with: "\"place\":\"架空ホール\"," + title)
        XCTAssertTrue(earlier.contains("架空ホール"))
        let read = try XCTUnwrap(WidgetAppGroup.decode(Data(earlier.utf8)))
        XCTAssertEqual(read, value)
        XCTAssertFalse(String(decoding: try WidgetAppGroup.encode(read), as: UTF8.self).contains("架空ホール"))
    }

    func testPersonalEventsLeaveTheFileAtOnceAndAnEarlierBuildCannotBringThemBack() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        var value = snapshot()
        value.days[0] = eventDay([event("架空の面談", 600, 660), event("架空の旅行")])
        value.personalStyle = .filled
        value.personalPriority = .lessons
        XCTAssertEqual(WidgetAppGroup.decode(try WidgetAppGroup.encode(value)), value)
        let store = WidgetSnapshotPublication<Int>()
        let token = store.invalidate()
        let data = try XCTUnwrap(store.prepare(1, at: url, generation: token) { value })
        XCTAssertTrue(store.publish(data, revision: 1, at: url, generation: token))
        let late = store.invalidate()
        func strip() -> Bool {
            store.rewrite(store.beginRewrite(), at: url) { WidgetAppGroup.decode($0)?.withoutPersonalEvents().flatMap { try? WidgetAppGroup.encode($0) } }
        }
        XCTAssertTrue(strip())
        XCTAssertFalse(store.publish(data, revision: 1, at: url, generation: late))
        let text = String(decoding: try Data(contentsOf: url), as: UTF8.self)
        for word in ["架空の面談", "架空の旅行", "personal", "minutes", "periods"] { XCTAssertFalse(text.contains(word), word) }
        XCTAssertEqual(WidgetAppGroup.decode(Data(text.utf8))?.days[0].lessons.map(\.subject), ["架空科目A", "架空科目B"])
        XCTAssertFalse(strip(), "Nothing is left to take out")
        // The same revision is written again after they are shown again.
        let again = store.invalidate()
        XCTAssertNotNil(store.prepare(1, at: url, generation: again) { value })
        XCTAssertNil(snapshot().withoutPersonalEvents())
    }

    /// The file is changed in the background: a newer file is left alone, and a removal without a class gives way to a choice.
    func testLateRemovalsDoNotTouchANewerFile() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let store = WidgetSnapshotPublication<Int>()
        func publish(_ revision: Int) throws {
            let token = store.invalidate()
            XCTAssertTrue(store.publish(try WidgetAppGroup.encode(snapshot(count: revision)), revision: revision, at: url, generation: token))
        }
        try publish(1)
        let removal = store.beginRewrite()
        try publish(2)
        XCTAssertFalse(store.rewrite(removal, at: url) { _ in XCTFail("The file is newer"); return nil })
        XCTAssertEqual(WidgetAppGroup.decode(try Data(contentsOf: url))?.days.count, 2)
        // A build that only starts does not keep the removal from being done.
        let next = store.beginRewrite()
        store.invalidate()
        XCTAssertTrue(store.rewrite(next, at: url) { $0 + Data(" ".utf8) })
        XCTAssertFalse(store.rewrite(next, at: url) { $0 })
        let withoutClass = store.invalidate()
        try publish(3)
        XCTAssertFalse(store.remove(at: url, generation: withoutClass).changed)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
        XCTAssertTrue(store.remove(at: url, generation: store.invalidate()).changed)
    }

    /// A lesson over lunch is not going on during lunch; another class's lesson can be.
    func testABreakInsideALessonIsNotTheLesson() {
        var long = lesson("架空科目A", (10, 30), (14, 30), period: 3)
        long.parts = [.init(start: time(10, 30), end: time(12, 0)), .init(start: time(13, 0), end: time(14, 30))]
        let other = lesson("架空科目B", (12, 10), (12, 50), className: "架空2-1")
        let alone = snapshot([long]), both = snapshot([long, other])
        XCTAssertEqual(alone.upcoming(at: time(11, 0)), .lessons([long], inProgress: true, showsClass: false))
        XCTAssertEqual(alone.upcoming(at: time(12, 0)), .lessons([long], inProgress: false, showsClass: false))
        XCTAssertEqual(alone.upcoming(at: time(13, 0)), .lessons([long], inProgress: true, showsClass: false))
        XCTAssertEqual(alone.upcoming(at: time(14, 30)), .finished)
        XCTAssertEqual(both.upcoming(at: time(12, 20)), .lessons([other, long], inProgress: true, showsClass: true))
        XCTAssertEqual(Array(alone.timelineDates(after: time(9, 0), lessons: true).prefix(4)), [time(10, 30), time(12, 0), time(13, 0), time(14, 30)])
    }

    /// Nothing of a period is shown after its last day, also not the last week in the week widget.
    func testTheLastWeekEndsWithItsPeriod() {
        var snapshot = snapshot([lesson("架空科目A", (8, 50), (10, 20))], count: 5)
        snapshot.days[3].outsidePeriod = true
        snapshot.days[4].outsidePeriod = true
        XCTAssertNotNil(snapshot.week(at: time(9, 0, day: 23)))
        XCTAssertNil(snapshot.week(at: time(0, 0, day: 24)))
        XCTAssertNil(snapshot.week(at: time(9, 0, day: 26)))
    }

    /// Empty lists and days are only certain when the app had the documents, and only from the day they were written.
    func testMissingDocumentsAndEarlierDaysAreNotEmptyLists() {
        var snapshot = snapshot()
        snapshot.writtenOn = "2026-12-22"
        XCTAssertNil(snapshot.upcomingChanges(at: time(9, 0)))
        XCTAssertNil(snapshot.upcomingEvents(at: time(9, 0)))
        XCTAssertEqual(snapshot.upcomingChanges(at: time(9, 0, day: 22)), [])
        XCTAssertEqual(snapshot.upcomingEvents(at: time(9, 0, day: 23)), [])
        snapshot.days[1].unconfirmed = true
        snapshot.days[1].note = "架空の月曜授業日"
        XCTAssertEqual(snapshot.upcoming(at: time(9, 0)), .noLessons(note: nil))
        XCTAssertEqual(snapshot.upcoming(at: time(9, 0, day: 22)), .unconfirmed(note: "架空の月曜授業日"))
    }
}
