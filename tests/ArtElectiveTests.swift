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
}
