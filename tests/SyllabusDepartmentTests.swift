import Foundation
import XCTest
@testable import TakupokeParsing

/// The syllabus of one department as the app shows it. Every name here is fictional.
final class SyllabusDepartmentTests: XCTestCase {
    private typealias Data3 = SyllabusDepartmentData
    private static let empty = Data3.Table(columns: [], rows: [])

    private func subject(_ code: String, _ name: String, grades: [Int] = [3], category: String = "専門", teachers: [String] = [],
                         credits: Double? = 2, textbook: String = "", plan: [Data3.PlanRow] = [], goals: String = "",
                         method: String = "", notes: String = "", evaluation: Data3.Table = empty, rubric: Data3.Table = empty,
                         altered: [String]? = nil) -> Data3.Subject {
        .init(subjectCode: code, linkParameter: "subject_code", linkYear: 2032, name: name, category: category, requirement: "必修",
              grades: grades, teachers: teachers, creditType: "履修単位", credits: credits, term: "通年", weeklyHours: "2", classFormat: "講義",
              overview: "", method: method, notes: notes, textbook: textbook, goals: goals, plan: plan, evaluation: evaluation, rubric: rubric, alteredFields: altered)
    }
    private func data(_ subjects: [Data3.Subject], department: String = "37", year: Int = 2032, schema: Int = 3, school: Int = 39) -> Data3 {
        .init(schemaVersion: schema, schoolId: school, departmentId: department, openingYear: year, subjects: subjects)
    }
    private func library(_ subjects: [Data3.Subject], department: String = "37", year: Int = 2032) -> SyllabusLibrary {
        SyllabusLibrary(.init(revision: String(repeating: "S", count: 43), fetchedAt: Date(timeIntervalSince1970: 0),
                              data: data(subjects, department: department, year: year)))
    }
    private func scope(_ classes: String, setting: String = "", year: Int = 2026) -> SyllabusScope {
        SyllabusScope(setting: setting, selectedClasses: classes, schoolYear: year)
    }
    private func row(_ term: String, _ quarter: String, _ week: String, _ content: String = "") -> Data3.PlanRow {
        .init(term: term, quarter: quarter, week: week, content: content, goal: "")
    }

    // MARK: Department and grade

    func testEveryClassHasItsDepartmentAndGradeInEachSchoolYear() {
        let courses = ["CN", "ES", "IT"]
        for year in 2025...2031 {
            for grade in 1...5 {
                let entry = year - grade + 1
                let expected = entry >= 2026 ? ["49", "50", "51"] : ["35", "36", "37"]
                for (index, course) in courses.enumerated() {
                    let found = scope("\(grade)_\(course)", year: year)
                    XCTAssertEqual(found.departmentID, expected[index], "\(grade)_\(course) in \(year)")
                    XCTAssertEqual(found.grade, grade)
                    XCTAssertTrue(found.isComplete)
                    XCTAssertFalse(found.needsAdditionalClass)
                }
            }
        }
        // The class that entered in 2018.
        XCTAssertEqual(courses.map { scope("5_\($0)", year: 2022).departmentID }, ["17", "18", "19"])
        XCTAssertEqual(courses.map { scope("5_\($0)", year: 2023).departmentID }, ["35", "36", "37"])
        // Every class the app offers is known here, and every department found is one the settings offer.
        let offered = Set(SyllabusLinkPolicy.departments.map(\.id))
        for name in TimetableSchedule.selectableClasses {
            let found = scope(name)
            XCTAssertNotNil(found.grade, name)
            XCTAssertEqual(found.departmentID == nil, found.needsAdditionalClass, name)
            if let id = found.departmentID { XCTAssertTrue(offered.contains(id), name) }
        }
    }

    func testAdvancedCourseFollowsTheEntryYear() {
        XCTAssertEqual(scope("AI_1", year: 2023).departmentID, "27")
        XCTAssertEqual(scope("AI_1", year: 2024).departmentID, "38")
        XCTAssertEqual(scope("AI_2", year: 2024).departmentID, "27")
        XCTAssertEqual(scope("AI_2", year: 2025).departmentID, "38")
        XCTAssertEqual(scope("AI_2").grade, 2)
    }

    func testFirstYearNeedsTheAdditionalClassOrTheSetting() {
        let alone = scope("1_2")
        XCTAssertNil(alone.departmentID)
        XCTAssertEqual(alone.grade, 1)
        XCTAssertTrue(alone.needsAdditionalClass)
        XCTAssertFalse(alone.isComplete)
        XCTAssertEqual(["1_CN", "1_ES", "1_IT"].map { scope("1_2|\($0)").departmentID }, ["49", "50", "51"])
        XCTAssertEqual(scope("1_2|1_IT").grade, 1)
        XCTAssertTrue(scope("1_2|1_IT").isComplete)
        let chosen = scope("1_2", setting: "50")
        XCTAssertEqual(chosen.departmentID, "50")
        XCTAssertTrue(chosen.isComplete)
        XCTAssertFalse(chosen.needsAdditionalClass)
    }

    func testTheSettingAlwaysComesFirstAndNeverDecidesTheGrade() {
        let other = scope("3_IT", setting: "36")
        XCTAssertEqual(other.departmentID, "36")
        XCTAssertEqual(other.grade, 3)
        XCTAssertEqual(scope("1_2|1_IT", setting: "49").departmentID, "49")
        // The department alone does not tell the grade.
        let unselected = scope("", setting: "37")
        XCTAssertEqual(unselected.departmentID, "37")
        XCTAssertNil(unselected.grade)
        XCTAssertFalse(unselected.isComplete)
        XCTAssertFalse(unselected.needsAdditionalClass)
        // A stored value the settings do not offer is no choice.
        XCTAssertEqual(scope("3_IT", setting: "999").departmentID, "37")
    }

    func testWithoutAClassNothingIsGuessed() {
        for classes in ["", "unknown", "6_IT"] {
            let found = scope(classes)
            XCTAssertNil(found.departmentID, classes)
            XCTAssertNil(found.grade, classes)
            XCTAssertFalse(found.needsAdditionalClass, classes)
            // Only for asking whether anything is distributed.
            XCTAssertNotNil(found.sampleDepartmentID, classes)
        }
    }

    func testTheGradeShownIsTheClassUnlessTheUserSwitches() {
        let syllabus = library([subject("F2", "架空二年", grades: [2]), subject("F3", "架空三年", grades: [3]), subject("F45", "架空上級", grades: [4, 5])])
        XCTAssertEqual(syllabus.grades, [2, 3, 4, 5])
        XCTAssertEqual(syllabus.grade(chosen: nil, own: 3), 3)
        XCTAssertEqual(syllabus.grade(chosen: 2, own: 3), 2)
        // The chosen department has no subject of this grade: the user chooses, and nothing is substituted.
        XCTAssertNil(syllabus.grade(chosen: nil, own: 1))
        XCTAssertEqual(syllabus.grade(chosen: 5, own: 1), 5)
        XCTAssertNil(syllabus.grade(chosen: nil, own: nil))
        XCTAssertTrue(syllabus.offersGrades(own: 3))
        // A single grade is no exception: another one than the class's is shown only when it is chosen.
        let single = library([subject("F1", "架空一年", grades: [1])], department: "51")
        for own in [3, nil] {
            XCTAssertNil(single.grade(chosen: nil, own: own))
            XCTAssertEqual(single.grade(chosen: 1, own: own), 1)
            XCTAssertTrue(single.offersGrades(own: own))
        }
        XCTAssertEqual(single.grade(chosen: nil, own: 1), 1)
        XCTAssertFalse(single.offersGrades(own: 1), "The class's grade alone needs no switch")
        XCTAssertFalse(library([]).offersGrades(own: 1))
        XCTAssertEqual(syllabus.groups(grade: 5).flatMap(\.entries).map(\.subject.name), ["架空上級"])
    }

    func testTheAdvancedCourseCountsItsOwnYears() {
        XCTAssertEqual([1, 2].map { SyllabusLookup.gradeName($0, departmentID: "38") }, ["専1", "専2"])
        for department in ["35", "36", "37", "49", "50", "51"] {
            XCTAssertEqual(SyllabusLookup.gradeName(1, departmentID: department), "1年", department)
        }
        // The same number is the class's grade only within its own course.
        XCTAssertEqual(scope("AI_1").gradeInDepartment, 1)
        XCTAssertEqual(scope("1_2|1_IT").gradeInDepartment, 1)
        XCTAssertEqual(scope("3_IT", setting: "36").gradeInDepartment, 3)
        XCTAssertNil(scope("").gradeInDepartment)
        let advanced = library([subject("F1", "架空特論", grades: [1]), subject("F2", "架空特論", grades: [2])], department: "38")
        let main = library([subject("F1", "架空基礎", grades: [1]), subject("F2", "架空基礎", grades: [2])], department: "51")
        for (classes, setting, syllabus) in [("1_2", "38", advanced), ("2_IT", "38", advanced), ("AI_1", "51", main), ("AI_2", "51", main)] {
            let found = scope(classes, setting: setting)
            XCTAssertTrue(found.isComplete, classes)
            XCTAssertNil(found.gradeInDepartment, classes)
            XCTAssertNil(syllabus.grade(chosen: nil, own: found.gradeInDepartment), classes)
            XCTAssertTrue(syllabus.offersGrades(own: found.gradeInDepartment), classes)
            // A lesson of that class does not pick one of the two years either.
            guard case .candidates(let both) = SyllabusLookup.destination(
                subject: syllabus.entries[0].subject.name, className: classes, library: syllabus) else { XCTFail(classes); continue }
            XCTAssertEqual(both.count, 2, classes)
        }
        XCTAssertEqual(advanced.grade(chosen: nil, own: scope("AI_1").gradeInDepartment), 1)
        guard case .subject(let own) = SyllabusLookup.destination(subject: "架空特論", className: "AI_2", library: advanced) else { return XCTFail() }
        XCTAssertEqual(own.subject.subjectCode, "F2")
    }

    func testSubjectsAreGroupedInTheOrderOfThePublicList() {
        let syllabus = library([subject("F1", "架空A", category: "一般"), subject("F2", "架空B", category: "専門"),
                                subject("F3", "架空C", category: "一般"), subject("F4", "架空D", grades: [4], category: "一般")])
        let groups = syllabus.groups(grade: 3)
        XCTAssertEqual(groups.map(\.category), ["一般", "専門"])
        XCTAssertEqual(groups.map { $0.entries.map(\.subject.name) }, [["架空A", "架空C"], ["架空B"]])
        XCTAssertEqual(Set(syllabus.entries.map(\.id)).count, 4)
    }

    func testDataOfAnotherYearOrDepartmentIsNotUsed() {
        let syllabus = library([], year: 2032)
        XCTAssertTrue(syllabus.belongs(to: "37", schoolYear: 2032))
        XCTAssertFalse(syllabus.belongs(to: "37", schoolYear: 2033))
        XCTAssertFalse(syllabus.belongs(to: "37", schoolYear: 2031))
        XCTAssertFalse(syllabus.belongs(to: "36", schoolYear: 2032))
        XCTAssertFalse(syllabus.belongs(to: nil, schoolYear: 2032))
    }

    // MARK: Format

    private static let json = #"""
    {"schemaVersion":3,"schoolId":39,"departmentId":"37","openingYear":2032,"futureTop":{"a":1},"subjects":[
     {"subjectCode":"F001","linkParameter":"subject_id","linkYear":2031,"name":"架空科目","category":"専門","requirement":"選択","grades":[3],
      "teachers":["架空 花子"],"creditType":"学修単位","credits":1.5,"term":"前期","weeklyHours":"前期:2","classFormat":"講義","overview":"架空の概要",
      "method":"","notes":"","textbook":"","goals":"架空の目標","futureField":["架空"],
      "plan":[{"term":"前期","quarter":"1stQ","week":"1週","content":"架空の内容","goal":"","futureCell":1}],
      "evaluation":{"columns":["試験","","試験"],"rows":[{"name":"割合","values":["60","","40"]}]},
      "rubric":{"columns":[],"rows":[]}}]}
    """#

    func testUnknownFieldsAreIgnoredAndTheRestIsKeptAsWritten() throws {
        let decoded = try JSONDecoder().decode(Data3.self, from: Data(Self.json.utf8)).validated()
        let found = try XCTUnwrap(decoded.subjects.first)
        XCTAssertEqual(found.credits, 1.5)
        XCTAssertEqual(found.teachers, ["架空 花子"])
        // Without the list nothing is marked as changed.
        XCTAssertNil(found.alteredFields)
        XCTAssertFalse(Data3.Field.allCases.contains { found.isAltered($0) })
        // Repeated and blank column names stay separate.
        XCTAssertEqual(found.evaluation.columns, ["試験", "", "試験"])
        XCTAssertEqual(found.evaluation.cells(of: found.evaluation.rows[0]), [.init(column: "試験", value: "60"), .init(column: "試験", value: "40")])
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(decoded), as: UTF8.self).contains("future"))
        XCTAssertEqual(try JSONDecoder().decode(Data3.self, from: JSONEncoder().encode(decoded)), decoded)
        let entry = SyllabusLibrary(.init(revision: "r", fetchedAt: Date(timeIntervalSince1970: 0), data: decoded)).entries[0]
        XCTAssertEqual(entry.url?.absoluteString,
                       "https://syllabus.kosen-k.go.jp/Pages/PublicSyllabus?school_id=39&department_id=37&subject_id=F001&year=2031&lang=ja")
    }

    func testMalformedDataIsRefused() {
        XCTAssertNoThrow(try data([subject("F001", "架空科目")]).validated())
        XCTAssertNoThrow(try data([]).validated())
        let invalid = [
            data([], schema: 2), data([], schema: 4), data([], school: 0), data([], department: "ab"), data([], department: "1234567"),
            data([], year: 1800), data([subject("../x", "架空科目")]), data([subject("F001", "")]), data([subject("F001", " 架空科目")]),
            data([subject("F001", "架空科目", grades: [])]), data([subject("F001", "架空科目", grades: [6])]),
            data([subject("F001", "架空科目", grades: [3, 2])]), data([subject("F001", "架空科目", teachers: [""])]),
            data([subject("F001", "架空科目", credits: -1)]),
            data((0...2000).map { subject("F\($0)", "架空科目") }),
        ]
        for value in invalid { XCTAssertThrowsError(try value.validated()) }
        // A missing required field is no syllabus either.
        XCTAssertThrowsError(try JSONDecoder().decode(Data3.self, from: Data(Self.json.replacingOccurrences(of: #""openingYear":2032,"#, with: "").utf8)))
        XCTAssertEqual(Data3.maximumBytes, 4 * 1024 * 1024)
    }

    // MARK: What the pages show

    func testThePlanKeepsThePageOrderByTermAndQuarter() {
        let terms = subject("F1", "架空科目", plan: [row("前期", "1stQ", "1週"), row("前期", "1stQ", "2週"), row("前期", "2ndQ", "9週"),
                                                 row("後期", "3rdQ", "1週"), row("", "", "予備")]).planTerms
        XCTAssertEqual(terms.map(\.name), ["前期", "後期", ""])
        XCTAssertEqual(terms[0].quarters.map(\.name), ["1stQ", "2ndQ"])
        XCTAssertEqual(terms[0].quarters[0].rows.map(\.week), ["1週", "2週"])
        XCTAssertTrue(subject("F1", "架空科目").planTerms.isEmpty)
    }

    func testBlankItemsAreNotOffered() {
        let plain = subject("F1", "架空科目")
        XCTAssertFalse(plain.hasEvaluation)
        XCTAssertFalse(plain.hasMethodOrNotes)
        XCTAssertFalse(subject("F1", "架空科目", goals: " \n", method: " ").hasEvaluation)
        XCTAssertFalse(subject("F1", "架空科目", method: " ", notes: "\n").hasMethodOrNotes)
        XCTAssertTrue(subject("F1", "架空科目", goals: "架空の目標").hasEvaluation)
        XCTAssertTrue(subject("F1", "架空科目", notes: "架空の注意").hasMethodOrNotes)
        let blankRows = Data3.Table(columns: ["試験"], rows: [.init(name: "架空", values: [" "]), .init(name: "架空", values: [])])
        XCTAssertTrue(blankRows.filledRows.isEmpty)
        XCTAssertFalse(subject("F1", "架空科目", evaluation: blankRows, rubric: blankRows).hasEvaluation)
        // A value beyond the named columns is still shown, without a name.
        let wide = Data3.Table(columns: ["試験"], rows: [.init(name: "架空", values: ["60", "40"])])
        XCTAssertEqual(wide.cells(of: wide.rows[0]), [.init(column: "試験", value: "60"), .init(column: "", value: "40")])
        XCTAssertTrue(subject("F1", "架空科目", rubric: wide).hasEvaluation)
    }

    func testEveryShownFieldCanBeMarkedAsChanged() throws {
        // The names are those of the distributed data.
        let keys = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(subject("F1", "架空科目", altered: []))) as? [String: Any])
        XCTAssertEqual(Set(Data3.Field.allCases.map(\.rawValue)), Set(keys.keys).subtracting(["linkParameter", "linkYear", "alteredFields"]))
        for field in Data3.Field.allCases {
            let changed = subject("F1", "架空科目", altered: [field.rawValue, "futureField"])
            XCTAssertEqual(Data3.Field.allCases.filter { changed.isAltered($0) }, [field])
        }
        let json = Self.json.replacingOccurrences(of: #""futureField":["架空"],"#, with: #""alteredFields":["notes","plan"],"#)
        let decoded = try XCTUnwrap(JSONDecoder().decode(Data3.self, from: Data(json.utf8)).validated().subjects.first)
        XCTAssertTrue(decoded.isAltered(.notes))
        XCTAssertTrue(decoded.isAltered(.plan))
        XCTAssertFalse(decoded.isAltered(.overview, .method))
    }

    func testTextThatWasLeftOutEntirelyIsStillMentioned() {
        XCTAssertFalse(subject("F1", "架空科目", altered: []).hasPlan)
        XCTAssertTrue(subject("F1", "架空科目", altered: ["plan"]).hasPlan)
        for field in ["notes", "method"] { XCTAssertTrue(subject("F1", "架空科目", altered: [field]).hasMethodOrNotes, field) }
        for field in ["goals", "evaluation", "rubric"] { XCTAssertTrue(subject("F1", "架空科目", altered: [field]).hasEvaluation, field) }
        XCTAssertFalse(subject("F1", "架空科目", altered: ["overview"]).hasEvaluation)
    }

    // MARK: Search

    func testSearchFindsOnlyTheNamesOfSubjectsInEveryGrade() throws {
        let syllabus = library([
            subject("F1", "架空演習応用", grades: [5]),
            subject("F2", "応用架空", grades: [2]),
            subject("F3", "架空実験", grades: [3], teachers: ["応用 太郎"], textbook: "やさしい応用",
                    plan: [row("前期", "1stQ", "1週", "三角の応用")], goals: "応用できる。", method: "応用する。", notes: "応用のみ"),
            subject("F4", "架空ゼミ", grades: [4]),
        ])
        let index = try SyllabusSearchIndex(syllabus.entries)
        func codes(_ query: String) throws -> [String] {
            try index.search(normalizedQuery: LinkSearch.normalize(query)).map(\.subject.subjectCode)
        }
        XCTAssertEqual(try codes("応用"), ["F2", "F1"], "A name that starts with it comes first; other texts are not searched")
        XCTAssertEqual(try codes("架空"), ["F1", "F3", "F4", "F2"])
        for query in ["ｾﾞﾐ", "ぜみ", "zemi"] { XCTAssertEqual(try codes(query), ["F4"], query) }
        // The data has no readings, so kanji are found only as they are written.
        for query in ["おうよう", "ouyou"] { XCTAssertEqual(try codes(query), [], query) }
        for query in ["太郎", "やさしい", "三角", "  "] { XCTAssertEqual(try codes(query), [], query) }
    }

    func testACancelledSearchStops() async {
        let entries = library([subject("F1", "架空科目")]).entries
        let task = Task { () -> Bool in
            while !Task.isCancelled { await Task.yield() }
            do { _ = try SyllabusSearchIndex(entries); return false } catch { return error is CancellationError }
        }
        task.cancel()
        let stopped = await task.value
        XCTAssertTrue(stopped)
    }
}
