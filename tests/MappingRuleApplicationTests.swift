import XCTest
import Foundation
@testable import TakupokeParsing

final class MappingRuleApplicationTests: XCTestCase {
    private func rules(subjects: [[String: Any]]? = nil, teacherContexts: [[String: Any]] = []) throws -> MappingRules {
        try JSONDecoder().decode(MappingRules.self, from: JSONSerialization.data(withJSONObject: [
            "subjects": subjects ?? [
                ["alias": "架空略科A", "fullName": "架空正式科目A"],
                ["alias": "架空略科A", "fullName": "架空専用科目A", "classes": ["4_XY"]],
            ],
            "teachers": [["alias": "架空教員A", "fullName": "架空正式教員A"]],
            "rooms": [
                ["alias": "架空室A", "fullName": "架空正式教室A"],
                ["alias": "留 架空室B", "fullName": "架空正式教室B", "internationalStudent": true],
            ],
            "teacherContexts": teacherContexts,
        ]))
    }

    func testRulesApplyExactlyWithoutChangingSourceNames() throws {
        let rules = try self.rules()
        let source = TimetableLessonNames(subject: "架空略科A", teacher: "架空教員A", room: "架空室A")
        let generic = rules.applying(to: source, className: "3_XY")
        let specific = rules.applying(to: source, className: "4_XY")
        XCTAssertEqual(generic.cellSubject, "架空略科A")
        XCTAssertEqual(generic.detailSubject, "架空正式科目A")
        XCTAssertEqual(specific.detailSubject, "架空専用科目A")
        XCTAssertEqual(specific.detailTeacher, "架空正式教員A")
        XCTAssertEqual(specific.detailRoom, "架空正式教室A")
        let international = TimetableLessonNames(subject: "", room: "留 架空室B")
        XCTAssertEqual(rules.applying(to: international, className: "4_XY").detailRoom, "架空正式教室B")
        XCTAssertEqual(source.detailSubject, "架空略科A")
    }

    func testInternationalStudentMarkerAlsoMatchesUnmarkedSubjectInMappedClass() throws {
        let subjects: [[String: Any]] = [
            ["alias": "留 架空科目A", "fullName": "架空正式科目A", "classes": ["4_XY"],
             "internationalStudent": true],
            ["alias": "架空科目B", "fullName": "架空正式科目B"],
        ]
        let rules = try self.rules(subjects: subjects)
        XCTAssertTrue(rules.isInternationalStudentSubject("留 架空科目A", className: "4_XY"))
        XCTAssertTrue(rules.isInternationalStudentSubject("架空科目A", className: "4_XY"))
        XCTAssertFalse(rules.isInternationalStudentSubject("架空科目A", className: "3_XY"))
        XCTAssertFalse(rules.isInternationalStudentSubject("架空科目B", className: "4_XY"))
        XCTAssertFalse(rules.isInternationalStudentSubject("架空科目C", className: "4_XY"))
        let lesson = PDFLesson(className: "4_XY", weekday: 1, period: 1,
                               names: TimetableLessonNames(subject: "架空科目A"), sourceText: "", page: 1)
        XCTAssertFalse(TimetableSchedule.shouldDisplay(lesson, visibility: false,
            matchedByRule: { subject, className, _ in rules.isInternationalStudentSubject(subject, className: className) }))
        XCTAssertTrue(TimetableSchedule.shouldDisplay(lesson, visibility: true,
            matchedByRule: { subject, className, _ in rules.isInternationalStudentSubject(subject, className: className) }))
    }

    func testChangeFieldSeparatesOnlyMappedTrailingTeacherAndRoom() throws {
        let rules = try self.rules()
        let extracted = rules.separatingChangeField("架空科目X（分野A）（架空教員A）（架空室A）")
        XCTAssertEqual(extracted.subject, "架空科目X（分野A）")
        XCTAssertEqual(extracted.teacher, "架空教員A")
        XCTAssertEqual(extracted.room, "架空室A")
        let reversed = rules.separatingChangeField("架空略科A(架空室A)(架空教員A)")
        XCTAssertEqual(reversed.subject, "架空略科A")
        XCTAssertEqual(reversed.teacher, "架空教員A")
        XCTAssertEqual(reversed.room, "架空室A")
        let unknown = rules.separatingChangeField("架空科目X（分野A）（架空未登録A）")
        XCTAssertEqual(unknown.subject, "架空科目X（分野A）（架空未登録A）")
        XCTAssertEqual(unknown.teacher, "")
        XCTAssertEqual(unknown.room, "")
    }

    func testChangePresentationSeparatesBothSidesAndKeepsSourceFields() throws {
        let rules = try self.rules()
        let change = ScheduleChange(change_date: "2032-10-01", class_name: "3_XY", period: "1",
            before_subject: "架空科目X（分野A）（架空教員A）",
            after_subject: "架空略科A（架空教員A）（架空室A）", teacher: "", room: "",
            note: "", raw_text: "", canonical_text: "")
        let names = rules.presenting(change)
        XCTAssertEqual(names.before.subject, "架空科目X（分野A）")
        XCTAssertEqual(names.before.detailTeacher, "架空正式教員A")
        XCTAssertEqual(names.after.cellSubject, "架空略科A")
        XCTAssertEqual(names.after.detailSubject, "架空正式科目A")
        XCTAssertEqual(names.after.detailTeacher, "架空正式教員A")
        XCTAssertEqual(names.after.detailRoom, "架空正式教室A")
        XCTAssertEqual(change.after_subject, "架空略科A（架空教員A）（架空室A）")
    }

    func testContextualTeacherSplitsOnlyMatchingYearClassAndSubject() throws {
        let context: [String: Any] = [
            "alias": "架空姓", "fullName": "架空正式教員B", "subject": "架空正式科目A",
            "className": "3_IT", "schoolYear": 2032,
        ]
        let rules = try self.rules(teacherContexts: [context])
        func change(_ date: String, _ className: String, _ subject: String) -> ScheduleChange {
            ScheduleChange(change_date: date, class_name: className, period: "1",
                           before_subject: "", after_subject: subject, teacher: "", room: "",
                           note: "変更", raw_text: "", canonical_text: "")
        }
        let source = "架空略科A（架空姓）"
        let matched = rules.presenting(change("2032-10-01", "3_IT", source)).after
        XCTAssertEqual(matched.cellSubject, "架空略科A")
        XCTAssertEqual(matched.cellTeacher, "架空姓")
        XCTAssertEqual(matched.detailTeacher, "架空正式教員B")
        for unrelated in [change("2033-10-01", "3_IT", source),
                          change("2032-10-01", "3_CN", source),
                          change("2032-10-01", "3_IT", "架空別科目（架空姓）")] {
            let names = rules.presenting(unrelated).after
            XCTAssertEqual(names.cellSubject, unrelated.after_subject)
            XCTAssertTrue(names.cellTeacher.isEmpty)
        }
    }

    func testChangeShortSubjectUsesOnlyOneAliasFromSameClass() throws {
        let rules = try self.rules()
        let change = ScheduleChange(change_date: "2032-10-01", class_name: "3_IT", period: "1",
                                    before_subject: "", after_subject: "架空正式科目A", teacher: "", room: "",
                                    note: "変更", raw_text: "", canonical_text: "")
        func lesson(_ className: String, _ subject: String) -> PDFLesson {
            PDFLesson(className: className, weekday: 1, period: 1,
                      names: TimetableLessonNames(subject: subject), sourceText: subject, page: 1)
        }
        XCTAssertEqual(rules.shortSubject(for: change, in: [
            lesson("3_IT", "架空略科A"), lesson("3_CN", "架空略科B")
        ]), "架空略科A")
        var withTeacher = change
        withTeacher.after_subject = "架空正式科目A（架空教員A）"
        XCTAssertEqual(rules.shortSubject(for: withTeacher, in: [
            lesson("3_IT", "架空略科A")
        ]), "架空略科A")
        XCTAssertNil(rules.shortSubject(for: change, in: [lesson("3_CN", "架空略科A")]))
        let ambiguous = try self.rules(subjects: [
            ["alias": "架空略科A", "fullName": "架空正式科目A"],
            ["alias": "架空略科B", "fullName": "架空正式科目A"],
        ])
        XCTAssertNil(ambiguous.shortSubject(for: change, in: [
            lesson("3_IT", "架空略科A"), lesson("3_IT", "架空略科B")
        ]))
    }
    func testScopedInternationalRuleSurvivesGenericExactAliasBeforeLessonReplacement() throws {
        let scoped: [String: Any] = ["alias": "留 架空科目A", "fullName": "架空科目A", "classes": ["3_IT"], "internationalStudent": true]
        let generic: [String: Any] = ["alias": "架空科目A", "fullName": "架空科目A"]
        let day = try XCTUnwrap(SchoolDate(iso8601: "2032-04-05"))
        for rows in [[generic], [scoped], [generic, scoped], [scoped, generic]] {
            let rules = try self.rules(subjects: rows)
            for cls in ["3_IT", "2_IT"] {
                let hidden = cls == "3_IT" && rows.contains { $0["internationalStudent"] as? Bool == true }
                XCTAssertEqual(rules.isInternationalStudentSubject("架空科目A", className: cls), hidden)
                for kind in ["休講", "補講", "変更"] {
                    let row = ScheduleChange(change_date: day.iso8601, class_name: cls, period: "1", before_subject: "", after_subject: "架空科目A", teacher: "", room: "", note: "架空備考A", raw_text: "", canonical_text: "", change_kind: kind)
                    let timetable = PDFAnalysis(kind: .timetable, sourceDigest: "fictional", sourceName: "fictional.pdf", parsedAt: Date(), schoolYear: 2032, term: "前期", lessons: [PDFLesson(className: cls, weekday: 1, period: 1, names: TimetableLessonNames(subject: "架空一般科目B"), sourceText: "", page: 1)], events: [], notices: [])
                    let schedule = TimetableDaySchedule(timetable: timetable, changes: ChangeAnalysis(sourceDigest: "fictional", sourceName: "fictional.xlsx", defaultYear: 2032, parsedAt: Date(), records: [row]), events: nil, specials: [], includesChanges: true)
                    for visibility: LessonVisibility in [false, true] {
                        let block = try XCTUnwrap(schedule.blocks(on: day, className: cls, visibility: visibility, matchedByRule: { rules.isInternationalStudentChangeField($0, className: $1, schoolYear: $2) }).first)
                        if hidden && !visibility.international {
                            guard case .normal(let normal) = block.content else { return XCTFail("Hidden change must preserve the ordinary lesson") }
                            XCTAssertEqual(normal.names.subject, "架空一般科目B")
                        } else {
                            guard case .change(let actual) = block.content else { return XCTFail("Expected explicit change") }
                            XCTAssertEqual(actual, row)
                        }
                    }
                }
            }
        }
    }
}
