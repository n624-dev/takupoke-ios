import XCTest
@testable import TakupokeParsing

/// Every subject, teacher and room here is fictional.
final class SchoolNamesTests: XCTestCase {
    private func subject(_ name: String, grade: Int = 2, teachers: [String] = []) -> SyllabusData.Subject {
        .init(subjectCode: "F" + String(name.unicodeScalars.reduce(0) { ($0 * 31 + Int($1.value)) % 100_000 }), linkParameter: "subject_code", name: name,
              category: "架空", requirement: "必修", grades: [grade], quarters: ["1Q"], linkYear: 2026, teachers: teachers)
    }

    /// A second-year class of 2026 entered in 2025 and uses department 35; the first year uses 49 to 51.
    private func syllabus(_ subjects: [SyllabusData.Subject], department: String = "35", year: Int = 2026) throws -> SyllabusData {
        try SyllabusData(schemaVersion: 2, schoolId: 1, departments: [
            .init(departmentId: department, openingYear: year, subjects: subjects)]).validated()
    }

    private func shown(_ names: SchoolNames, _ lesson: SchoolNames.Lesson, special: SpecialScheduleKind? = nil) -> [String] {
        let result = names.rules.applying(to: .init(subject: lesson.subject, teacher: lesson.teacher, room: lesson.room),
                                          className: lesson.className, special: special)
        return [result.detailSubject, result.detailTeacher, result.detailRoom]
    }

    func testAbbreviationsBecomeTheOnlyMatchingFullNames() throws {
        let lessons = [
            SchoolNames.Lesson(className: "2_CN", subject: "架電工", teacher: "模擬", room: "架A"),
            .init(className: "2_CN", subject: "架空回路1", teacher: "試", room: "架A・不B"),
        ]
        let names = try SchoolNames(.init(schoolYear: 2026, weekly: lessons,
            weeklyLegend: .init(rooms: [.init(alias: "架A", name: "架空教室A", place: "架空棟1階")], electives: []),
            syllabus: syllabus([
                subject("架空電子工学", teachers: ["模擬　一郎"]),
                subject("架空電子回路Ⅰ", teachers: ["試験　花子（ハナ）"]),
                subject("架空化学", teachers: ["模擬　二郎"]),
            ])))
        XCTAssertEqual(shown(names, lessons[0]), ["架空電子工学", "模擬　一郎", "架空教室A（架空棟1階）"])
        XCTAssertEqual(shown(names, lessons[1]), ["架空電子回路Ⅰ", "試験　花子（ハナ）", "架空教室A（架空棟1階）・不B"])
    }

    func testAmbiguousAndUnknownNamesKeepTheFileSpelling() throws {
        let lessons = [
            SchoolNames.Lesson(className: "2_CN", subject: "架空実験", teacher: "模擬", room: "架9"),
            .init(className: "2_CN", subject: "未登録科目", teacher: "不明", room: "不明室"),
            .init(className: "2_ES", subject: "架電工", teacher: "", room: ""),
        ]
        let source = try syllabus([
            subject("架空化学実験", teachers: ["模擬　一郎"]), subject("架空物理実験", teachers: ["模擬　二郎"]),
            subject("架空電子工学", grade: 3), subject("架電気工学", grade: 3),
        ])
        let names = try SchoolNames(.init(schoolYear: 2026, weekly: lessons, syllabus: source))
        for lesson in lessons { XCTAssertEqual(shown(names, lesson), [lesson.subject, lesson.teacher, lesson.room]) }
        // The list of another school year is not used.
        let old = try SchoolNames(.init(schoolYear: 2026, weekly: [.init(className: "2_CN", subject: "架電工")],
            syllabus: syllabus([subject("架空電子工学")], year: 2025)))
        XCTAssertEqual(shown(old, .init(className: "2_CN", subject: "架電工"))[0], "架電工")
        XCTAssertEqual(try SchoolNames(.init(schoolYear: 2026, weekly: lessons)).rules.applying(
            to: .init(subject: "架空実験"), className: "2_CN").detailSubject, "架空実験")
    }

    func testATeacherIsNamedOnlyFromTheSubjectsOwnTeachers() throws {
        let other = SchoolNames.Lesson(className: "2_CN", subject: "架空化学", teacher: "模擬")
        let several = SchoolNames.Lesson(className: "2_CN", subject: "架空物理", teacher: "試験・模擬")
        let commas = SchoolNames.Lesson(className: "2_CN", subject: "架空物理", teacher: "試験、見本")
        let field = "架空化学（模擬）"
        let names = try SchoolNames(.init(schoolYear: 2026, weekly: [other, several, commas],
            changes: [.init(className: "2_CN", text: field, isRoomChange: false)],
            syllabus: syllabus([subject("架空化学", teachers: ["見本　三郎"]), subject("架空物理", teachers: ["試験　花子", "見本　三郎"]),
                                subject("架空電子工学", teachers: ["模擬　一郎"])])))
        // 模擬 is the only one of that surname in the school, but teaches another subject.
        XCTAssertEqual(shown(names, other)[1], "模擬")
        XCTAssertEqual(shown(names, several)[1], "試験　花子・模擬")
        XCTAssertEqual(shown(names, commas)[1], "試験　花子・見本　三郎")
        // It still separates the field of a change row.
        let source = names.rules.separatingChangeField(field, className: "2_CN", schoolYear: 2026)
        XCTAssertEqual([source.subject, source.teacher], ["架空化学", "模擬"])
        XCTAssertEqual(shown(names, .init(className: "2_CN", subject: source.subject, teacher: source.teacher))[1], "模擬")
        // A subject only a correction names has its teachers as well.
        XCTAssertEqual(shown(names, .init(className: "2_CN", subject: "架空電子工学", teacher: "模擬"))[1], "模擬　一郎")
    }

    func testOnlyTheGeneralSeminarNameMeansTheClasssOwnSeminar() throws {
        let general = SchoolNames.Lesson(className: "4_CN", subject: "工学セミナー"), special = SchoolNames.Lesson(className: "4_CN", subject: "特別セミナー")
        let names = try SchoolNames(.init(schoolYear: 2026, weekly: [general, special],
            syllabus: syllabus([subject("架空通信セミナー", grade: 4), subject("架空化学", grade: 4)])))
        XCTAssertEqual(shown(names, general)[0], "架空通信セミナー")
        XCTAssertEqual(shown(names, special)[0], "特別セミナー")
    }

    func testThreeRoomsAreTheElectivesOnlyWhereTheyNameThem() throws {
        let legend = RoomLegend(rooms: [.init(alias: "架A", name: "架空教室A", place: nil), .init(alias: "架B", name: "架空教室B", place: nil),
                                        .init(alias: "架C", name: "架空教室C", place: nil), .init(alias: "重", name: "架空重複室D", place: nil),
                                        .init(alias: "重", name: "架空重複室E", place: nil)],
            electives: [.init(option: "音楽", room: "架空音楽室"), .init(option: "美術", room: "架空美術室"), .init(option: "書道", room: "架空書道室")])
        let rooms = ["架A・架B・架C", "音・美・書", "架A・美・架C", "重"]
        let lessons = rooms.map { SchoolNames.Lesson(className: "2_CN", subject: "架空化学", room: $0) }
        let names = try SchoolNames(.init(schoolYear: 2026, weekly: lessons, weeklyLegend: legend))
        XCTAssertEqual(lessons.map { shown(names, $0)[2] },
                       ["架空教室A・架空教室B・架空教室C", "架空音楽室・架空美術室・架空書道室", "架空教室A・架空美術室・架空教室C", "重"])
    }

    func testReturnTimetableUsesItsOwnNotesWhenTheyDiffer() throws {
        let lesson = SchoolNames.Lesson(className: "2_CN", subject: "架空化学", room: "架A")
        let names = try SchoolNames(.init(schoolYear: 2026, weekly: [lesson],
            weeklyLegend: .init(rooms: [.init(alias: "架A", name: "架空教室A", place: nil)], electives: []),
            returned: [lesson, .init(className: "2_CN", subject: "架空化学", room: "返B")],
            returnLegend: .init(rooms: [.init(alias: "架A", name: "架空別室", place: "別棟2階"),
                                        .init(alias: "返B", name: "架空返却室", place: nil)], electives: [])))
        XCTAssertEqual(shown(names, lesson)[2], "架空教室A")
        XCTAssertEqual(shown(names, lesson, special: .exam)[2], "架空教室A")
        XCTAssertEqual(shown(names, lesson, special: .examReturn)[2], "架空別室（別棟2階）")
        XCTAssertEqual(shown(names, .init(className: "2_CN", subject: "架空化学", room: "返B"), special: .examReturn)[2], "架空返却室")
    }

    func testChangeRowsAreSeparatedByTheKnownNames() throws {
        let fields = ["架空化学（模擬）（架A）", "架電工（試）", "架空行事"]
        let names = try SchoolNames(.init(schoolYear: 2026,
            weekly: [.init(className: "2_CN", subject: "架空化学", teacher: "模擬", room: "架A")],
            weeklyLegend: .init(rooms: [.init(alias: "架A", name: "架空教室A", place: nil)], electives: []),
            changes: fields.map { .init(className: "2_CN", text: $0, isRoomChange: false) },
            syllabus: syllabus([subject("架空化学", teachers: ["模擬　一郎"]), subject("架空電子工学", teachers: ["試験　花子"])])))
        func separated(_ text: String) -> [String] {
            let source = names.rules.separatingChangeField(text, className: "2_CN", schoolYear: 2026)
            return shown(names, .init(className: "2_CN", subject: source.subject, teacher: source.teacher, room: source.room))
        }
        XCTAssertEqual(separated(fields[0]), ["架空化学", "模擬　一郎", "架空教室A"])
        XCTAssertEqual(separated(fields[1]), ["架空電子工学", "試験　花子", ""])
        XCTAssertEqual(separated(fields[2]), ["架空行事", "", ""])
    }

    func testFirstYearSubjectsWithADepartmentSuffixAndTheElective() throws {
        let art = SchoolNames.Lesson(className: "1_ES", subject: "芸術", teacher: "甲山・乙川・丙野", room: "a・b・c")
        let legend = RoomLegend(rooms: [("a", "架空教室C"), ("b", "架空教室D"), ("c", "架空教室E")].map { .init(alias: $0.0, name: $0.1, place: nil) },
            electives: [.init(option: "音楽", room: "架空教室C"), .init(option: "美術", room: "架空教室D"), .init(option: "書道", room: "架空教室E")])
        let names = try SchoolNames(.init(schoolYear: 2026, weekly: [art, .init(className: "1_ES", subject: "架空基礎ES")], weeklyLegend: legend,
            syllabus: syllabus([subject("架空基礎", grade: 1), subject("芸術（音楽）", grade: 1, teachers: ["甲山　一子"]),
                                subject("芸術（美術）", grade: 1, teachers: ["乙川　二子"]), subject("芸術（書道）", grade: 1, teachers: ["丙野　三子"])],
                               department: "50")))
        XCTAssertEqual(shown(names, .init(className: "1_ES", subject: "架空基礎ES"))[0], "架空基礎")
        let lesson = PDFLesson(className: art.className, weekday: 1, period: 1,
            names: .init(subject: art.subject, teacher: art.teacher, room: art.room), sourceText: "", page: 1)
        let every = names.rules.applying(to: lesson, art: nil)
        XCTAssertEqual([every.detailSubject, every.detailTeacher, every.detailRoom],
                       ["芸術（音楽・美術・書道）", "甲山　一子・乙川　二子・丙野　三子", "架空教室C・架空教室D・架空教室E"])
        let chosen = names.rules.applying(to: lesson, art: .art)
        XCTAssertEqual([chosen.detailSubject, chosen.detailTeacher, chosen.detailRoom], ["芸術（美術）", "乙川　二子", "架空教室D"])
    }

    func testRevisionFollowsShownNamesAndNotTheOrderOfTheFile() throws {
        let lessons = [SchoolNames.Lesson(className: "2_CN", subject: "架空化学", teacher: "模擬"),
                       .init(className: "2_CN", subject: "留 架空日本語", teacher: "試験")]
        func names(_ lessons: [SchoolNames.Lesson], teacher: String) throws -> SchoolNames {
            try SchoolNames(.init(schoolYear: 2026, weekly: lessons, syllabus: syllabus([
                subject("架空化学", teachers: [teacher]), subject("架空日本語", teachers: ["試験　花子"])])))
        }
        let first = try names(lessons, teacher: "模擬　一郎")
        XCTAssertEqual(first, try names(lessons.reversed(), teacher: "模擬　一郎"))
        XCTAssertTrue(first.rules.isInternationalStudentSubject("架空日本語", className: "2_CN"))
        XCTAssertFalse(first.rules.isInternationalStudentSubject("架空化学", className: "2_CN"))
        let second = try names(lessons, teacher: "模擬　二郎")
        XCTAssertNotEqual(first.revision, second.revision)
        XCTAssertEqual(first.visibilityRevision, second.visibilityRevision)
        XCTAssertNotEqual(first.visibilityRevision, try names([lessons[0]], teacher: "模擬　一郎").visibilityRevision)
    }

    func testDepartmentsFollowTheYearTheClassEntered() {
        func ids(_ name: String, _ year: Int) -> Set<String> { SchoolNameMatching.departmentIDs(className: name, schoolYear: year) }
        XCTAssertEqual(ids("1_CN", 2026), ["49", "50", "51"])
        XCTAssertEqual(ids("2_ES", 2026), ["36"])
        XCTAssertEqual(ids("2_IT", 2027), ["51"])
        XCTAssertEqual(ids("AI_1", 2026), ["38"])
        XCTAssertEqual(ids("AI_2", 2024), ["27"])
        XCTAssertTrue(ids("4_XY", 2026).isEmpty)
        XCTAssertTrue(ids("架空", 2026).isEmpty)
    }
}
