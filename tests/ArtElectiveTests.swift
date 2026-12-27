import XCTest
@testable import TakupokeParsing

final class ArtElectiveTests: XCTestCase {
    func testOptionsAreReadOnlyFromTheElectiveItself() {
        XCTAssertEqual(ArtElective.options(in: "芸術"), [])
        XCTAssertEqual(ArtElective.options(in: "芸術（美術・書道）"), [.art, .calligraphy])
        XCTAssertEqual(ArtElective.options(in: "芸術(音楽)"), [.music])
        XCTAssertEqual(ArtElective.options(in: "芸術（架空教員）"), [])
        XCTAssertNil(ArtElective.options(in: "芸術概論"))
        XCTAssertNil(ArtElective.options(in: "架空科目"))
        XCTAssertNil(ArtElective.options(in: ""))
        XCTAssertTrue(ArtElective.applies(to: "1_CN"))
        XCTAssertFalse(ArtElective.applies(to: "AI_1"))
        XCTAssertFalse(ArtElective.applies(to: "2_CN"))
    }

    func testChoiceHidesOnlyOtherElectivesOfTheOwnClass() {
        let chosen = LessonVisibility(international: false, art: .art, ownClasses: ["1_CN", "2_CN"])
        func lesson(_ subject: String, _ className: String = "1_CN") -> PDFLesson {
            PDFLesson(className: className, weekday: 1, period: 1, names: .init(subject: subject), sourceText: "", page: 1)
        }
        func change(_ before: String, _ after: String) -> ScheduleChange {
            ScheduleChange(change_date: "2032-04-05", class_name: "1_CN", period: "1", before_subject: before, after_subject: after,
                           teacher: "", room: "", note: "", raw_text: "", canonical_text: "")
        }
        func special(_ subject: String) -> TimetableSchedule.SpecialItem {
            .init(kind: .exam, lesson: .init(date: "2032-04-05", className: "1_CN", period: 1, spanStart: 1, spanEnd: 1,
                                             timeRange: nil, lines: [subject], page: 1), timeRange: nil)
        }
        for subject in ["芸術（美術）", "芸術（美術・書道）", "芸術", "架空科目"] {
            XCTAssertTrue(TimetableSchedule.shouldDisplay(lesson(subject), visibility: chosen), subject)
            XCTAssertTrue(TimetableSchedule.shouldDisplay(special(subject), visibility: chosen), subject)
        }
        XCTAssertFalse(TimetableSchedule.shouldDisplay(lesson("芸術（書道）"), visibility: chosen))
        XCTAssertFalse(TimetableSchedule.shouldDisplay(special("芸術（音楽・書道）"), visibility: chosen))
        XCTAssertFalse(TimetableSchedule.shouldDisplay(change("芸術（音楽）", ""), visibility: chosen))
        XCTAssertTrue(TimetableSchedule.shouldDisplay(change("芸術（音楽）", "架空科目"), visibility: chosen))
        XCTAssertTrue(TimetableSchedule.shouldDisplay(change("", ""), visibility: chosen))
        XCTAssertTrue(TimetableSchedule.shouldDisplay(lesson("芸術（書道）", "1_ES"), visibility: chosen))
        for visibility in [LessonVisibility(international: false), .init(international: false, art: .art, ownClasses: ["2_CN"])] {
            XCTAssertTrue(TimetableSchedule.shouldDisplay(lesson("芸術（書道）"), visibility: visibility))
            XCTAssertNil(visibility.artRevision)
            XCTAssertEqual(visibility, false)
        }
    }

    func testSavedChoiceAppliesOnlyWhileTheClassIsInTheFirstYear() throws {
        let suite = "art-elective-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertEqual(LessonVisibility(defaults: defaults), false)
        defaults.set("書道", forKey: ArtElective.storageKey)
        defaults.set("1_IT|3_IT", forKey: "timetableSelectedClasses")
        XCTAssertEqual(LessonVisibility(defaults: defaults).art(for: "1_IT"), .calligraphy)
        XCTAssertNil(LessonVisibility(defaults: defaults).art(for: "3_IT"))
        defaults.set("2_IT", forKey: "timetableSelectedClasses")
        XCTAssertEqual(LessonVisibility(defaults: defaults), false)
        defaults.set("1_IT", forKey: "timetableSelectedClasses")
        defaults.set("架空", forKey: ArtElective.storageKey)
        XCTAssertNil(LessonVisibility(defaults: defaults).artRevision)
    }

    func testChoiceAppliesToTheDayAndTheClassExams() throws {
        let day = try XCTUnwrap(SchoolDate(iso8601: "2032-04-05"))
        let chosen = LessonVisibility(international: false, art: .art, ownClasses: ["1_CN"])
        func exam(_ period: Int, _ subject: String) -> SpecialScheduleLesson {
            .init(date: day.iso8601, className: "1_CN", period: period, spanStart: period, spanEnd: period,
                  timeRange: nil, lines: [subject, "架空教員", "架空教室"], page: 1)
        }
        let timetable = PDFAnalysis(kind: .timetable, sourceDigest: "fictional", sourceName: "fictional.pdf",
            parsedAt: Date(timeIntervalSince1970: 0), schoolYear: 2032, term: "前期",
            lessons: [PDFLesson(className: "1_CN", weekday: 1, period: 1, names: .init(subject: "芸術"), sourceText: "", page: 1)],
            events: [], notices: [])
        let changes = ChangeAnalysis(sourceDigest: "fictional", sourceName: "fictional.xlsx", defaultYear: 2032,
            parsedAt: Date(timeIntervalSince1970: 0), records: [change(period: "1", subject: "芸術（音楽）")])
        let lessons = TimetableDaySchedule(timetable: timetable, changes: changes, events: nil, specials: [], includesChanges: true)
        func showsChange(_ visibility: LessonVisibility) -> Bool {
            lessons.blocks(on: day, className: "1_CN", visibility: visibility).contains {
                if case .change = $0.content { return true }
                return false
            }
        }
        XCTAssertTrue(showsChange(false))
        XCTAssertFalse(showsChange(chosen))
        XCTAssertEqual(lessons.blocks(on: day, className: "1_CN", visibility: chosen).count, 1, "The lesson itself stays")

        let exams = SpecialScheduleAnalysis(kind: .exam, sourceDigest: "fictional", sourceName: "fictional.pdf",
            parsedAt: Date(timeIntervalSince1970: 0), schoolYear: 2032, coveredDates: [day.iso8601], coveredClasses: ["1_CN"],
            periodTimes: [:], lessons: [exam(1, "芸術（音楽）"), exam(2, "芸術（美術）"), exam(3, "架空科目")])
        let examDay = TimetableDaySchedule(timetable: nil, changes: nil, events: nil, specials: [exams], includesChanges: true)
        XCTAssertEqual(examDay.examSubjects(on: day, classes: ["1_CN"], visibility: false), ["芸術（音楽）", "芸術（美術）", "架空科目"])
        XCTAssertEqual(examDay.examSubjects(on: day, classes: ["1_CN"], visibility: chosen), ["芸術（美術）", "架空科目"])
    }

    func testChoiceAppliesToChangeNotices() throws {
        typealias Snapshot = ScheduleNotificationSnapshot
        let today = try XCTUnwrap(SchoolDate(iso8601: "2032-04-05"))
        let chosen = LessonVisibility(international: false, art: .art, ownClasses: ["1_CN"])
        func reconcile(_ previous: Snapshot, _ rows: [ScheduleChange], art: LessonVisibility) throws -> Snapshot {
            let values = Dictionary(uniqueKeysWithValues: rows.map { (Snapshot.Change.from($0), $0) })
            return try previous.reconciling(changes: Set(values.keys), specials: [:],
                availability: .init(changes: .available, specials: [:]), today: today, classes: ["1_CN"],
                changesEnabled: true, specialsEnabled: false,
                scope: .init(visibility: .init(rows: values, mapping: nil, art: art), international: false))
        }
        let known = change(period: "3", subject: "架空科目")
        let rows = [known, change(period: "1", subject: "芸術（音楽）"), change(period: "2", subject: "芸術（美術）")]
        let everyOption = try reconcile(reconcile(.init(), [known], art: false), rows, art: false)
        XCTAssertEqual(everyOption.pending["changes"]?.changeTargets?.map(\.period), ["1", "2"])
        let own = try reconcile(reconcile(.init(), [known], art: chosen), rows, art: chosen)
        XCTAssertEqual(own.pending["changes"]?.changeTargets?.map(\.period), ["2"])

        // Choosing or clearing the elective is no change of the timetable.
        let baseline = try reconcile(.init(), rows, art: false)
        let narrowed = try reconcile(baseline, rows, art: chosen)
        XCTAssertNil(narrowed.pending["changes"])
        XCTAssertNil(try reconcile(narrowed, rows, art: false).pending["changes"])
    }

    private func change(period: String, subject: String) -> ScheduleChange {
        ScheduleChange(change_date: "2032-04-05", class_name: "1_CN", period: period, before_subject: subject, after_subject: subject,
                       teacher: "", room: "架空教室", note: "", raw_text: "", canonical_text: "")
    }
}
