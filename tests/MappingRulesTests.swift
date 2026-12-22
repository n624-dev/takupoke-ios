import Foundation
import XCTest
@testable import TakupokeParsing

final class MappingRulesTests: XCTestCase {
    private func subjectRules(_ subjects: [[String: Any]], contexts: [[String: Any]] = []) throws -> MappingRules {
        try JSONDecoder().decode(MappingRules.self, from: JSONSerialization.data(withJSONObject: [
            "subjects": subjects, "teachers": [], "rooms": [], "teacherContexts": contexts]))
    }

    func testExactSubjectSpellingResolvesContextDespiteAnotherWidthEquivalentAlias() throws {
        let rules = try subjectRules([
            ["alias": "架空科目A", "fullName": "架空正式科目A", "classes": ["3_IT"]],
            ["alias": "架空科目Ａ", "fullName": "架空別科目A", "classes": ["3_IT"]],
            ["alias": "架空科目A", "fullName": "架空共通科目A"],
        ], contexts: [["alias": "架空姓", "fullName": "架空正式教員A", "subject": "架空正式科目A", "className": "3_IT", "schoolYear": 2032]])
        XCTAssertEqual(rules.canonicalSubject("架空科目A", className: "3_IT"), "架空正式科目A")
        XCTAssertEqual(rules.canonicalSubject("架空科目Ａ", className: "3_IT"), "架空別科目A")
        XCTAssertNil(rules.canonicalSubject("架空科目𝔸", className: "3_IT"))
        XCTAssertEqual(rules.canonicalSubject("架空科目A", className: "2_IT"), "架空共通科目A")
        let field = rules.separatingChangeField("架空科目A（架空姓）", className: "3_IT", schoolYear: 2032)
        XCTAssertEqual(field.subject, "架空科目A"); XCTAssertEqual(field.teacher, "架空姓")
        XCTAssertEqual(rules.separatingChangeField("架空科目A（架空姓）", className: "3_IT", schoolYear: 2033).teacher, "")
    }

    func testExplicitOrdinarySubjectIsNeverHiddenByAnOmittedInternationalPrefix() throws {
        for generalClasses in [[], ["2_IT"]] {
            var ordinary: [String: Any] = ["alias": "架空科目A", "fullName": "架空一般科目A"]
            if !generalClasses.isEmpty { ordinary["classes"] = generalClasses }
            let rules = try subjectRules([ordinary,
                ["alias": "留 架空科目A", "fullName": "架空留学生科目A", "classes": ["2_IT"], "internationalStudent": true]])
            XCTAssertEqual(rules.isInternationalStudentSubject("架空科目A", className: "2_IT"), generalClasses.isEmpty)
            XCTAssertTrue(rules.isInternationalStudentSubject("留 架空科目A", className: "2_IT"))
            XCTAssertFalse(rules.isInternationalStudentSubject("架空科目A", className: "3_IT"))
        }
    }

    func testLargeMappingKeepsOnlyRawRulesInStorageAndRebuildsForReplacedData() throws {
        let fictional = (0..<9_990).map { ordinal in
            ["alias": "架空略号\(ordinal)", "fullName": "架空正式名称\(ordinal)"]
        }
        let original = try subjectRules(fictional + [["alias": "架空対象Ａ", "fullName": "架空正式対象A"]])
        let stored = try JSONEncoder().encode(original)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: stored) as? [String: Any])
        XCTAssertEqual(Set(object.keys), ["subjects", "teachers", "rooms", "teacherContexts"])
        let reopened = try JSONDecoder().decode(MappingRules.self, from: stored)
        XCTAssertEqual(reopened, original)
        XCTAssertEqual(reopened.canonicalSubject("架空対象A", className: "3_IT"), "架空正式対象A")
        XCTAssertEqual(reopened.canonicalSubject("架空略号9989", className: "3_IT"), "架空正式名称9989")
        let replacement = try subjectRules([["alias": "架空対象Ａ", "fullName": "架空新正式対象B"]])
        XCTAssertEqual(replacement.canonicalSubject("架空対象A", className: "3_IT"), "架空新正式対象B")
        XCTAssertNil(replacement.canonicalSubject("架空略号9989", className: "3_IT"))
    }

    func testConditionalTeacherUsesExactThenUniqueWidthMatchWithinItsContext() throws {
        let subject: [String: Any] = ["alias": "留 架空正式科目A", "fullName": "架空正式科目A", "classes": ["2_IT"], "internationalStudent": true]
        let context: [String: Any] = ["alias": "架空姓Ａ", "fullName": "架空正式教員A", "subject": "架空正式科目A", "className": "2_IT", "schoolYear": 2032]
        let rules = try subjectRules([subject], contexts: [context])
        let field = rules.separatingChangeField("架空正式科目A(架空姓A)", className: "2_IT", schoolYear: 2032)
        XCTAssertEqual(field.subject, "架空正式科目A"); XCTAssertEqual(field.teacher, "架空姓A")
        XCTAssertTrue(rules.isInternationalStudentChangeField("架空正式科目A(架空姓A)", className: "2_IT", schoolYear: 2032))
        XCTAssertFalse(rules.isInternationalStudentChangeField("架空正式科目A(架空姓A)", className: "2_IT", schoolYear: 2033))
        var other = context; other["alias"] = "架空姓A"; other["fullName"] = "架空別教員B"
        let ambiguous = try subjectRules([subject], contexts: [context, other])
        let change = ScheduleChange(change_date: "2032-04-05", class_name: "2_IT", period: "1", before_subject: "", after_subject: "架空正式科目A(架空姓A)", teacher: "", room: "", note: "", raw_text: "架空原文", canonical_text: "架空正規化")
        XCTAssertEqual(ambiguous.presenting(change).after.detailTeacher, "架空別教員B")
        XCTAssertEqual(ambiguous.separatingChangeField("架空正式科目A(架空姓𝔸)", className: "2_IT", schoolYear: 2032).teacher, "")
    }

    func testOmittedInternationalShortSubjectStillResolvesItsConditionalTeacher() throws {
        let rules = try subjectRules([
            ["alias": "留 架空略科A", "fullName": "架空正式科目A", "classes": ["2_IT"], "internationalStudent": true]
        ], contexts: [["alias": "架空姓", "fullName": "架空正式教員A", "subject": "架空正式科目A", "className": "2_IT", "schoolYear": 2032]])
        XCTAssertEqual(rules.canonicalSubject("架空略科A", className: "2_IT"), "架空正式科目A")
        XCTAssertEqual(rules.separatingChangeField("架空略科A（架空姓）", className: "2_IT", schoolYear: 2032).teacher, "架空姓")
        XCTAssertTrue(rules.isInternationalStudentChangeField("架空略科A（架空姓）", className: "2_IT", schoolYear: 2032))
        XCTAssertFalse(rules.isInternationalStudentChangeField("架空略科A（架空姓）", className: "3_IT", schoolYear: 2032))
    }

    func testContextualInternationalChangesUseTheirOwnClassAndSchoolYearBeforeReplacement() throws {
        let payload: [String: Any] = [
            "subjects": [["alias": "留 架空正式科目A", "fullName": "架空正式科目A", "classes": ["2_IT", "3_IT"], "internationalStudent": true]],
            "teachers": [], "rooms": [],
            "teacherContexts": [["alias": "架空教員A", "fullName": "架空正式教員A", "subject": "架空正式科目A", "className": "2_IT", "schoolYear": 2032]],
        ]
        let rules = try JSONDecoder().decode(MappingRules.self, from: JSONSerialization.data(withJSONObject: payload))
        let match: (String, String, Int?) -> Bool = { rules.isInternationalStudentChangeField($0, className: $1, schoolYear: $2) }
        for (date, cls, subject, hidden) in [
            ("2032-04-05", "2_IT", "架空正式科目A（架空教員A）", true),
            ("2033-03-07", "2_IT", "架空正式科目A（架空教員A）", true),
            ("2033-04-04", "2_IT", "架空正式科目A（架空教員A）", false),
            ("2032-04-05", "3_IT", "架空正式科目A（架空教員A）", false),
            ("2032-04-05", "2_IT", "架空正式科目A（架空未確認教員B）", false),
            ("2032-04-05", "2_IT", "架空正式科目A", true),
        ] {
            let day = try XCTUnwrap(SchoolDate(iso8601: date))
            let row = ScheduleChange(change_date: date, class_name: cls, period: "1", before_subject: "",
                after_subject: subject, teacher: "", room: "", note: "補講", raw_text: "架空元行A", canonical_text: "架空正規化A")
            let normal = PDFAnalysis(kind: .timetable, sourceDigest: "fictional", sourceName: "fictional.pdf", parsedAt: Date(),
                schoolYear: day.schoolYear, term: day.month < 4 ? "後期" : "前期", lessons: [
                    PDFLesson(className: cls, weekday: day.schoolWeekday, period: 1, names: TimetableLessonNames(subject: "架空一般科目A"), sourceText: "", page: 1)
                ], events: [], notices: [])
            let analysis = ChangeAnalysis(sourceDigest: "fictional", sourceName: "fictional.xlsx", defaultYear: 2032, parsedAt: Date(), records: [row])
            let schedule = TimetableDaySchedule(timetable: normal, changes: analysis, events: nil, specials: [], includesChanges: true)
            let block = try XCTUnwrap(schedule.blocks(on: day, className: cls, international: false, matchedByRule: match).first)
            if hidden {
                guard case .normal(let lesson) = block.content else { return XCTFail("Hidden change must retain the ordinary lesson") }
                XCTAssertEqual(lesson.names.subject, "架空一般科目A")
            } else {
                guard case .change(let visible) = block.content else { return XCTFail("Unconfirmed context must not hide a change") }
                XCTAssertEqual(visible, row)
            }
            XCTAssertEqual(TimetableSchedule.shouldDisplay(row, isInternationalStudent: false, matchedByRule: match), !hidden)
            let included = try XCTUnwrap(schedule.blocks(on: day, className: cls, international: true, matchedByRule: match).first)
            guard case .change(let visible) = included.content else { return XCTFail("Explicit international display must include the row") }
            XCTAssertEqual(visible, row)
            XCTAssertEqual(analysis.records, [row])
        }
        XCTAssertEqual(rules.separatingChangeField("架空正式科目A（架空教員A）").subject, "架空正式科目A（架空教員A）")
        XCTAssertTrue(rules.isInternationalStudentChangeField("架空正式科目A（架空教員A）", className: "2_IT", schoolYear: 2032))
        var standardPayload = payload
        standardPayload["teachers"] = [["alias": "架空教員A", "fullName": "架空正式教員A"]]
        standardPayload["teacherContexts"] = []
        let standard = try JSONDecoder().decode(MappingRules.self, from: JSONSerialization.data(withJSONObject: standardPayload))
        XCTAssertTrue(standard.isInternationalStudentChangeField("架空正式科目A（架空教員A）", className: "2_IT", schoolYear: 2033))
        // #258: a room change written 「科目：教室」 still hides an international-student lesson.
        XCTAssertTrue(rules.isInternationalStudentChangeField("架空正式科目A：架空教室B", className: "2_IT", schoolYear: 2032))
    }

    private func rules(teachers: [[String: Any]]? = nil, rooms: [[String: Any]]? = nil,
                       contexts: [[String: Any]] = []) throws -> MappingRules {
        let bytes = try JSONSerialization.data(withJSONObject: [
            "subjects": [["alias": "架空略科A", "fullName": "架空正式科目A"]],
            "teachers": teachers ?? [
                ["alias": "架空教員A", "fullName": "架空正式教員A"],
                ["alias": "架空教員B", "fullName": "架空正式教員B"],
            ],
            "rooms": rooms ?? [
                ["alias": "架空室A", "fullName": "架空正式教室A"],
                ["alias": "架空室B", "fullName": "架空正式教室B"],
                ["alias": "雨天時(架空室B)", "fullName": "雨天時：架空正式教室B"],
            ],
            "teacherContexts": contexts,
        ])
        return try JSONDecoder().decode(MappingRules.self, from: bytes)
    }

    private func change(_ subject: String, teacher: String = "", room: String = "",
                        className: String = "4_XY", date: String = "2032-10-01") -> ScheduleChange {
        ScheduleChange(change_date: date, class_name: className, period: "1", before_subject: "",
                       after_subject: subject, teacher: teacher, room: room, note: "変更",
                       raw_text: "", canonical_text: "")
    }

    func testNameMatchingAcceptsWidthVariantsAndKeepsSourceSpelling() throws {
        let bytes = try JSONSerialization.data(withJSONObject: [
            "subjects": [["alias": "架空ｺｰｽA", "fullName": "架空正式科目A", "classes": ["4_XY"]]],
            "teachers": [["alias": "架空教員A", "fullName": "架空正式教員A"]],
            "rooms": [["alias": "雨天時(架空室A)", "fullName": "雨天時：架空正式教室A"]],
        ])
        let rules = try JSONDecoder().decode(MappingRules.self, from: bytes)
        let source = TimetableLessonNames(subject: "架空コースＡ", teacher: "架空教員Ａ", room: "雨天時（架空室Ａ）")
        let presented = rules.applying(to: source, className: "4_XY")
        XCTAssertEqual(presented.detailSubject, "架空正式科目A")
        XCTAssertEqual(presented.detailTeacher, "架空正式教員A")
        XCTAssertEqual(presented.detailRoom, "雨天時：架空正式教室A")
        XCTAssertEqual(presented.subject, source.subject)
        XCTAssertEqual(presented.teacher, source.teacher)
        XCTAssertEqual(presented.room, source.room)
        XCTAssertEqual(rules.applying(to: source, className: "3_XY").detailSubject, source.subject)
    }

    func testWidthEquivalentAliasesDoNotResolveAnAmbiguousName() throws {
        let bytes = try JSONSerialization.data(withJSONObject: [
            "subjects": [], "teachers": [],
            "rooms": [
                ["alias": "架空室A", "fullName": "架空正式教室A"],
                ["alias": "架空室Ａ", "fullName": "架空別教室A"],
            ],
        ])
        let rules = try JSONDecoder().decode(MappingRules.self, from: bytes)
        XCTAssertEqual(rules.applying(to: TimetableLessonNames(subject: "", room: "架空室A"),
                                     className: "4_XY").detailRoom, "架空正式教室A")
        let unconfirmed = TimetableLessonNames(subject: "", room: " 架空室Ａ ")
        XCTAssertNil(rules.applying(to: unconfirmed, className: "4_XY").roomFullName)
    }

    func testClassSpecificWidthEquivalentSubjectPrecedesGenericExactAlias() throws {
        let bytes = try JSONSerialization.data(withJSONObject: [
            "subjects": [
                ["alias": "架空科目A", "fullName": "架空共通科目A"],
                ["alias": "架空科目Ａ", "fullName": "架空専用科目A", "classes": ["4_XY"]],
            ], "teachers": [], "rooms": [],
        ])
        let rules = try JSONDecoder().decode(MappingRules.self, from: bytes)
        let source = TimetableLessonNames(subject: "架空科目A")
        XCTAssertEqual(rules.applying(to: source, className: "4_XY").detailSubject, "架空専用科目A")
        XCTAssertEqual(rules.applying(to: source, className: "3_XY").detailSubject, "架空共通科目A")
    }


    func testCommaSeparatedTeachersAndRoomsMapMembersAndRetainSeparators() throws {
        let rules = try rules()
        for separator in [",", "，", "、"] {
            let source = TimetableLessonNames(subject: "架空略科A",
                teacher: "架空教員A" + separator + " 架空教員B",
                room: "架空室A" + separator + "雨天時（架空室B）")
            let names = rules.applying(to: source, className: "4_XY")
            XCTAssertEqual(names.detailTeacher, "架空正式教員A" + separator + " 架空正式教員B")
            XCTAssertEqual(names.detailRoom, "架空正式教室A" + separator + "雨天時：架空正式教室B")
            XCTAssertEqual(names.teacher, source.teacher)
            XCTAssertEqual(names.room, source.room)
            XCTAssertEqual(names.cellTeacher, source.cellTeacher)
            XCTAssertEqual(names.cellRoom, source.cellRoom)
        }
    }

    func testPartialMetadataKeepsUnknownNamesOrderWhitespaceAndEmptyMembers() throws {
        let rules = try rules()
        let source = TimetableLessonNames(subject: "架空略科A",
            teacher: "架空未登録A, 架空教員B , ,架空教員A",
            room: "架空室A,雨天時（架空未登録室）")
        let names = rules.applying(to: source, className: "4_XY")
        XCTAssertEqual(names.detailTeacher, "架空未登録A, 架空正式教員B , ,架空正式教員A")
        XCTAssertEqual(names.detailRoom, "架空正式教室A,雨天時（架空未登録室）")
        let unknown = TimetableLessonNames(subject: "", teacher: "架空未登録A,架空未登録B",
            teacherFullName: "保存済みの架空正式教員名")
        XCTAssertEqual(rules.applying(to: unknown, className: "4_XY").detailTeacher,
                       "保存済みの架空正式教員名")
    }

    func testWholeFieldAliasPrecedesMemberMappingAndSubjectIsNotSplit() throws {
        let rules = try rules(teachers: [
            ["alias": "架空教員A,架空教員B", "fullName": "架空合同担当A"],
            ["alias": "架空教員A", "fullName": "架空正式教員A"],
            ["alias": "架空教員B", "fullName": "架空正式教員B"],
        ])
        let source = TimetableLessonNames(subject: "架空略科A,架空科目B", teacher: "架空教員A,架空教員B")
        let names = rules.applying(to: source, className: "4_XY")
        XCTAssertEqual(names.detailTeacher, "架空合同担当A")
        XCTAssertEqual(names.detailSubject, source.subject)
        XCTAssertNil(names.subjectFullName)
    }

    func testChangeSuffixRequiresAllMembersToHaveOneConfirmedRole() throws {
        let rules = try rules()
        let source = "架空科目X（分野A）（架空教員A,架空教員B）（架空室A，架空室B）"
        let presented = rules.presenting(change(source)).after
        XCTAssertEqual(presented.subject, "架空科目X（分野A）")
        XCTAssertEqual(presented.detailTeacher, "架空正式教員A,架空正式教員B")
        XCTAssertEqual(presented.detailRoom, "架空正式教室A，架空正式教室B")
        for suffix in ["架空教員A,架空未登録A", "架空教員A,架空室A", "架空教員A,", "分野A,分野B"] {
            let unknown = "架空科目X（" + suffix + "）"
            XCTAssertEqual(rules.presenting(change(unknown)).after.subject, unknown)
            XCTAssertTrue(rules.presenting(change(unknown)).after.teacher.isEmpty)
        }
        let overlapping = try self.rules(rooms: [["alias": "架空教員A", "fullName": "架空教室A"]])
        XCTAssertEqual(overlapping.presenting(change("架空科目X(架空教員A)")).after.subject,
                       "架空科目X(架空教員A)")
    }

    func testContextualTeacherWithinListRequiresMatchingYearClassAndSubject() throws {
        let rules = try rules(contexts: [[
            "alias": "架空姓", "fullName": "架空正式教員C", "subject": "架空正式科目A",
            "className": "4_XY", "schoolYear": 2032,
        ]])
        let source = "架空略科A（架空教員A,架空姓）"
        let presented = rules.presenting(change(source)).after
        XCTAssertEqual(presented.subject, "架空略科A")
        XCTAssertEqual(presented.detailTeacher, "架空正式教員A,架空正式教員C")
        for unrelated in [change(source, className: "3_XY"), change(source, date: "2033-10-01"),
                          change("架空科目B（架空教員A,架空姓）")] {
            XCTAssertEqual(rules.presenting(unrelated).after.subject, unrelated.after_subject)
        }
        let explicit = rules.presenting(change("架空略科A", teacher: "架空教員A,架空姓",
                                               className: "3_XY")).after
        XCTAssertEqual(explicit.detailTeacher, "架空正式教員A,架空姓")
    }

    func testParentheticalCommaIsNotSplitAndBothChangeSidesAreMapped() throws {
        let rules = try rules()
        let nested = TimetableLessonNames(subject: "", room: "架空室A（架空室B,注記）")
        XCTAssertEqual(rules.applying(to: nested, className: "4_XY").detailRoom, nested.room)
        var source = change("架空略科A(架空教員B,架空教員A)")
        source.before_subject = "架空科目X（分野A）(架空教員A,架空教員B)"
        let presented = rules.presenting(source)
        XCTAssertEqual(presented.before.subject, "架空科目X（分野A）")
        XCTAssertEqual(presented.before.detailTeacher, "架空正式教員A,架空正式教員B")
        XCTAssertEqual(presented.after.detailTeacher, "架空正式教員B,架空正式教員A")
        XCTAssertEqual(source.after_subject, "架空略科A(架空教員B,架空教員A)")
    }
    func testContextualTeacherAndConfirmedRoomSeparateInEitherSuffixOrder() throws {
        let context: [String: Any] = ["alias": "架空姓", "fullName": "架空正式教員C", "subject": "架空正式科目A", "className": "3_IT", "schoolYear": 2032]
        let mapping = try rules(teachers: [], contexts: [context])
        for (open, close) in [("(", ")"), ("（", "）")] {
            for suffixes in [["架空姓", "架空室A"], ["架空室A", "架空姓"]] {
                let source = "架空略科A" + suffixes.map { open + $0 + close }.joined()
                let names = mapping.separatingChangeField(source, className: "3_IT", schoolYear: 2032)
                XCTAssertEqual(names.subject, "架空略科A"); XCTAssertEqual(names.teacher, "架空姓"); XCTAssertEqual(names.room, "架空室A")
                let shown = mapping.presenting(change(source, className: "3_IT", date: "2032-10-01")).after
                XCTAssertEqual(shown.detailSubject, "架空正式科目A"); XCTAssertEqual(shown.detailTeacher, "架空正式教員C"); XCTAssertEqual(shown.detailRoom, "架空正式教室A")
                XCTAssertTrue(mapping.separatingChangeField(source, className: "3_IT", schoolYear: 2033).teacher.isEmpty)
                XCTAssertTrue(mapping.separatingChangeField(source, className: "2_IT", schoolYear: 2032).teacher.isEmpty)
            }
        }
        let unknown = "架空略科A(架空未登録室)(架空姓)"
        XCTAssertEqual(mapping.separatingChangeField(unknown, className: "3_IT", schoolYear: 2032).subject, unknown)
        var second = context; second["fullName"] = "架空別教員D"
        let ambiguous = try rules(teachers: [], contexts: [context, second])
        XCTAssertEqual(ambiguous.separatingChangeField("架空略科A(架空室A)(架空姓)", className: "3_IT", schoolYear: 2032).teacher, "")
    }

}

extension MappingRulesTests {
    func testChangeComparisonReportsOnlyConfirmedDifferencesAndKeepsCandidatesByPeriod() {
        let change = ScheduleChange(change_date: "2032-04-05", class_name: "2_IT", period: "1,3", before_subject: "",
            after_subject: "架空科目A", teacher: "架空教員A", room: "架空教室B", note: "", raw_text: "", canonical_text: "")
        let base = ChangeBaseCandidate(names: .init(subject: "架空略称", teacher: "架空教員A", room: "架空教室A",
                                                   subjectFullName: "架空科目A"), source: .examReturn)
        let evidence = ChangeComparison(change: change, names: .source(change), candidates: [1: [base], 3: [base]])
        // #258: the kind comes from 「変更内容」, never from the compared fields.
        XCTAssertEqual(evidence.heading, "変更")
        XCTAssertEqual(evidence.summary, "変更　架空科目A")
        XCTAssertEqual(evidence.groups.map(\.periods), [[1, 3]])
        XCTAssertEqual(evidence.groups[0].pairs.filter(\.changed).map(\.source), [.examReturn])
        var other = change
        other.after_subject = "架空科目C"
        other.teacher = "架空教員B"
        XCTAssertEqual(ChangeComparison(change: other, names: .source(other), candidates: [1: [base], 3: [base]]).heading, "変更")
        other.after_subject = ""; other.teacher = ""; other.room = ""
        let unknown = ChangeComparison(change: other, names: .source(other), candidates: [1: [base, base]])
        XCTAssertEqual(unknown.heading, "変更")
        XCTAssertEqual(unknown.groups[0].unresolved.count, 2)
        XCTAssertTrue(unknown.groups[0].pairs.allSatisfy { $0.after.isEmpty && !$0.changed })
        other.change_kind = "休講"
        XCTAssertEqual(ChangeComparison(change: other, names: .source(other), candidates: [1: [base]]).summary, "休講　架空科目A")
        other.change_kind = "補講"; other.after_subject = "架空補講A"
        XCTAssertEqual(ChangeComparison(change: other, names: .source(other), candidates: [:]).summary, "補講　架空補講A")
    }

    /// #258: kinds come only from 「変更内容」; 「-」 has no kind name.
    func testKindsComeFromTheWorkbookColumnOnly() {
        func row(_ kind: String?, note: String = "") -> ScheduleChange {
            ScheduleChange(change_date: "2032-04-05", class_name: "2_IT", period: "1", before_subject: "",
                after_subject: "架空科目A", teacher: "", room: "", note: note, raw_text: "", canonical_text: "", change_kind: kind)
        }
        let expected: [(String?, ScheduleChange.Kind, String)] = [
            ("休講", .cancellation, "休講"), ("補講", .makeup, "補講"), ("変更", .change, "変更"),
            ("教室変更", .roomChange, "教室変更"), ("-", .unclassified, ""), ("－", .unclassified, ""), (nil, .change, "変更"),
        ]
        for (kind, value, label) in expected {
            XCTAssertEqual(row(kind).kind, value, kind ?? "nil")
            XCTAssertEqual(TimetableDisplayText.changeKind(row(kind)), label)
        }
        XCTAssertEqual(row(nil, note: "教室変更").kind, .roomChange, "Saved results without the column use the note")
        let unclassified = row("-")
        let comparison = ChangeComparison(change: unclassified, names: .source(unclassified), candidates: [:])
        XCTAssertEqual(comparison.summary, "架空科目A")
        XCTAssertEqual(comparison.heading, "授業・行事")
        // A note that only repeats the kind is not shown again; other notes stay.
        XCTAssertEqual(row("教室変更", note: "教室変更").displayedNote, "")
        XCTAssertEqual(row("-", note: "-").displayedNote, "")
        XCTAssertEqual(row("変更", note: "架空の備考").displayedNote, "架空の備考")
    }

    /// #258: the two forms of a room change found in the workbook, with fictional names.
    func testRoomChangesReadBothWrittenFormsAndKeepTheLesson() throws {
        let mapping = try rules()
        XCTAssertEqual(mapping.separatingRoomChange("架空科目A：架空教室B"),
                       TimetableLessonNames(subject: "架空科目A", room: "架空教室B"))
        XCTAssertEqual(mapping.separatingRoomChange("架空科目A:架空教室B"),
                       TimetableLessonNames(subject: "架空科目A", room: "架空教室B"))
        XCTAssertEqual(mapping.separatingRoomChange("架空科目A（架空教員C）（架空教室B）"),
                       TimetableLessonNames(subject: "架空科目A", teacher: "架空教員C", room: "架空教室B"))
        XCTAssertEqual(mapping.separatingRoomChange("架空科目A(架空教員C)（架空教室B）"),
                       TimetableLessonNames(subject: "架空科目A", teacher: "架空教員C", room: "架空教室B"))
        // One parenthesis: the name data decides, and an unknown name is the room.
        XCTAssertEqual(mapping.separatingRoomChange("架空科目A（架空教員A）"),
                       TimetableLessonNames(subject: "架空科目A", teacher: "架空教員A"))
        XCTAssertEqual(mapping.separatingRoomChange("架空科目A（架空室A）"),
                       TimetableLessonNames(subject: "架空科目A", room: "架空室A"))
        XCTAssertEqual(mapping.separatingRoomChange("架空科目A（架空未登録X）"),
                       TimetableLessonNames(subject: "架空科目A", room: "架空未登録X"))
        XCTAssertEqual(MappingRules.empty.separatingRoomChange("架空科目A（架空教員A）"),
                       TimetableLessonNames(subject: "架空科目A", room: "架空教員A"))
        XCTAssertEqual(mapping.separatingRoomChange("架空科目A"), TimetableLessonNames(subject: "架空科目A"))

        var change = change("架空科目A：架空室B")
        change.change_kind = "教室変更"
        let shown = mapping.presenting(change).after
        XCTAssertEqual(shown.subject, "架空科目A")
        XCTAssertEqual(shown.detailRoom, "架空正式教室B", "The room uses the name data")
        XCTAssertEqual(shown.teacher, "")
        // The subject and teacher stay those of the lesson; only the room changes.
        let base = ChangeBaseCandidate(names: .init(subject: "架空科目A", teacher: "架空教員A", room: "架空室A"), source: .regular)
        let comparison = ChangeComparison(change: change, names: mapping.presenting(change), candidates: [1: [base]])
        let pairs = try XCTUnwrap(comparison.groups.first?.pairs)
        XCTAssertEqual(pairs.first { $0.field == .teacher }?.after, "架空教員A")
        XCTAssertEqual(pairs.first { $0.field == .subject }?.after, "架空科目A")
        XCTAssertEqual(pairs.first { $0.field == .room }?.after, "架空正式教室B")
        XCTAssertEqual(comparison.heading, "教室変更")
        XCTAssertEqual(comparison.summaryParts, [.init(text: "教室変更"), .init(text: "架空科目A"),
                                                 .init(text: "教室：架空正式教室B", emphasized: true)])
        // Other kinds still read trailing parentheses only when the name data confirms them.
        change.change_kind = "変更"
        XCTAssertEqual(mapping.presenting(change).after.subject, "架空科目A：架空室B")
    }

    func testCancellationAndMakeupInTheSamePlaceShareOneListRow() {
        func row(_ kind: String, _ subject: String, period: String = "5,6", className: String = "2_IT", date: String = "2032-04-05",
                 source: Int? = nil, note: String = "") -> ScheduleChange {
            var change = ScheduleChange(change_date: date, class_name: className, period: period,
                before_subject: kind == "休講" ? subject : "", after_subject: kind == "休講" ? "" : subject,
                teacher: "", room: "", note: note, raw_text: "", canonical_text: "", sourceRow: source)
            change.change_kind = kind
            return change
        }
        func rows(_ records: [ScheduleChange]) -> [ChangeListRow] {
            ChangeListRow.rows(records) { ChangeComparison(change: $0, names: .source($0), candidates: [:]) }
        }
        let cancelled = row("休講", "架空科目A", note: "架空備考A"), makeup = row("補講", "架空科目B", period: "5〜6", note: "架空備考B")
        for records in [[cancelled, makeup], [makeup, cancelled]] {
            let result = rows(records)
            XCTAssertEqual(result.count, 1)
            XCTAssertEqual(result[0].combinedParts.map(ChangeComparison.text), "休講・補講　架空科目A → 架空科目B")
            // The row opens the make-up lesson, and both source changes stay as they are.
            XCTAssertEqual(result[0].group, [makeup])
            XCTAssertEqual(result[0].cancelled, cancelled)
            XCTAssertEqual(result[0].notes, ["架空備考A", "架空備考B"])
        }
        // Anything but one cancellation and one make-up lesson in exactly the same place keeps its own rows.
        for records in [
            [cancelled, row("補講", "架空科目B", period: "5")],
            [cancelled, row("補講", "架空科目B", className: "2_EM")],
            [cancelled, row("補講", "架空科目B", date: "2032-04-06")],
            [cancelled, row("変更", "架空科目B")],
            [cancelled, makeup, row("補講", "架空科目C", period: "6")],
            [cancelled, makeup, row("休講", "架空科目C", period: "5")],
            [cancelled, row("補講", "架空科目A")], [row("休講", "架空科目ｶ"), row("補講", "架空科目カ")], [cancelled, row("補講", "")], [row("休講", ""), makeup],
            [row("休講", "架空科目A", period: "架空の時間"), row("補講", "架空科目B", period: "架空の時間")],
        ] {
            let result = rows(records)
            XCTAssertEqual(result.flatMap(\.group), records)
            XCTAssertTrue(result.allSatisfy { $0.combinedParts == nil && $0.cancelled == nil })
        }
        // A lesson that is known for only one of the periods is not shown as the lesson of both.
        let blank = row("休講", "")
        let base = ChangeBaseCandidate(names: .init(subject: "架空科目A"), source: .regular)
        func combined(_ candidates: [Int: [ChangeBaseCandidate]]) -> [String?] {
            ChangeListRow.rows([blank, makeup]) {
                ChangeComparison(change: $0, names: .source($0), candidates: $0.isCancellation ? candidates : [:])
            }.map { $0.combinedParts.map(ChangeComparison.text) }
        }
        XCTAssertEqual(combined([5: [base], 6: [base]]), ["休講・補講　架空科目A → 架空科目B"])
        XCTAssertEqual(combined([5: [base], 6: [base, base]]), [nil, nil])
        // One source row for two classes is combined only when each class has the same periods.
        func shared(_ kind: String, _ subject: String, source: Int, second: [Int]) -> [ScheduleChange] {
            ["2_IT", "2_EM"].map { className in
                var change = row(kind, subject, className: className, source: source)
                change.explicitTargets = ["2_IT", "2_EM"]
                change.retainedPeriods = className == "2_IT" ? [5] : second
                return change
            }
        }
        let first = shared("休講", "架空科目A", source: 1, second: [6])
        XCTAssertEqual(rows(first + shared("補講", "架空科目B", source: 2, second: [6])).map(\.group.count), [2])
        XCTAssertEqual(rows(first + shared("補講", "架空科目B", source: 2, second: [7])).map(\.group.count), [2, 2])
        // An unrelated change in between keeps its place.
        let other = row("変更", "架空科目D", period: "1")
        XCTAssertEqual(rows([cancelled, other, makeup]).map(\.group), [[makeup], [other]])
    }

    func testChangesOnADayAreOrderedByPeriodNumber() {
        func row(_ period: String) -> ScheduleChange {
            ScheduleChange(change_date: "2032-04-05", class_name: "2_IT", period: period, before_subject: "",
                after_subject: "架空科目A", teacher: "", room: "", note: "", raw_text: "", canonical_text: "")
        }
        let sorted = [row("10"), row("2"), row("9,10"), row("1〜2")].sorted { $0.firstPeriodNumber < $1.firstPeriodNumber }
        XCTAssertEqual(sorted.map(\.period), ["1〜2", "2", "9,10", "10"])
        XCTAssertEqual(row("").firstPeriodNumber, Int.max)
    }
}
