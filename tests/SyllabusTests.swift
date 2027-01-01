import Foundation
import XCTest
@testable import TakupokeParsing

/// #253: fictional subjects only; no real subject names, codes or teachers.
final class SyllabusTests: XCTestCase {
    private func subject(_ code: String, _ name: String, grades: [Int] = [3], parameter: String = "subject_code",
                         year: Int = 2030) -> SyllabusData.Subject {
        .init(subjectCode: code, linkParameter: parameter, name: name, category: "専門", requirement: "必修",
              grades: grades, quarters: ["1Q", "3Q"], linkYear: year)
    }
    private func data(_ subjects: [SyllabusData.Subject], department: String = "37", openingYear: Int = 2032) -> SyllabusData {
        .init(schemaVersion: 2, schoolId: 39, departments: [.init(departmentId: department, openingYear: openingYear, subjects: subjects)])
    }
    /// The same subjects as the app holds them for one department.
    private func library(_ subjects: [SyllabusData.Subject], department: String = "37", openingYear: Int = 2032) -> SyllabusLibrary {
        let table = SyllabusDepartmentData.Table(columns: [], rows: [])
        return SyllabusLibrary(.init(revision: String(repeating: "S", count: 43), fetchedAt: Date(timeIntervalSince1970: 0), data: .init(
            schemaVersion: 3, schoolId: 39, departmentId: department, openingYear: openingYear, subjects: subjects.map {
                .init(subjectCode: $0.subjectCode, linkParameter: $0.linkParameter, linkYear: $0.linkYear, name: $0.name,
                      category: $0.category, requirement: $0.requirement, grades: $0.grades, teachers: $0.teachers, creditType: "", credits: nil,
                      term: "", weeklyHours: "", classFormat: "", overview: "", method: "", notes: "", textbook: "", goals: "",
                      plan: [], evaluation: table, rubric: table)
            })))
    }
    private func destination(_ name: String, className: String = "3_IT", _ library: SyllabusLibrary) -> SyllabusDestination {
        SyllabusLookup.destination(subject: name, className: className, library: library)
    }
    /// The page of the subject a lesson leads to.
    private func page(_ name: String, className: String = "3_IT", _ library: SyllabusLibrary) -> URL? {
        if case .subject(let entry) = destination(name, className: className, library) { return entry.url }
        return nil
    }
    private func url(_ code: String, parameter: String = "subject_code", year: Int = 2030, department: String = "37") -> URL {
        URL(string: "https://syllabus.kosen-k.go.jp/Pages/PublicSyllabus?school_id=39&department_id=\(department)&\(parameter)=\(code)&year=\(year)&lang=ja")!
    }
    private let list = URL(string: "https://syllabus.kosen-k.go.jp/Pages/PublicSubjects?school_id=39&department_id=37&year=2032&lang=ja")!

    func testExactSubjectUsesCodeParameterAndLinkYear() {
        let syllabus = library([subject("9001", "架空科目Ⅰ"), subject("9002", "架空演習", parameter: "subject_id", year: 2029)])
        XCTAssertEqual(page("架空科目Ⅰ", syllabus), url("9001"))
        // Width and compatibility forms are compared as the mapping rules compare them.
        XCTAssertEqual(page(" 架空科目Ⅰ ", syllabus), url("9001"))
        XCTAssertEqual(page("架空演習", syllabus), url("9002", parameter: "subject_id", year: 2029))
        XCTAssertTrue(SyllabusLookup.allowed(url("9001")))
        XCTAssertTrue(SyllabusLookup.allowed(list))
    }

    func testGradeSelectsAmongSameNamedSubjects() {
        let syllabus = library([subject("9101", "架空体育", grades: [2], year: 2031), subject("9102", "架空体育", grades: [3], year: 2030)])
        XCTAssertEqual(page("架空体育", className: "3_IT", syllabus), url("9102"))
        XCTAssertEqual(page("架空体育", className: "2_IT", syllabus), url("9101", year: 2031))
        // A class without a known grade sees both.
        if case .candidates(let both) = destination("架空体育", className: "unknown", syllabus) { XCTAssertEqual(both.count, 2) }
        else { XCTFail("Expected candidates") }
        // A subject listed only for another grade is still found.
        XCTAssertEqual(destination("架空体育", className: "5_IT", syllabus), destination("架空体育", className: "unknown", syllabus))
    }

    func testCandidatesWithTheSameNameShowWhatDiffers() {
        func names(_ subjects: [SyllabusData.Subject]) -> [String] {
            if case .candidates(let candidates) = destination("架空体育", className: "unknown", library(subjects)) { return candidates.map(\.name) }
            return []
        }
        XCTAssertEqual(names([subject("9101", "架空体育", grades: [2]), subject("9102", "架空体育", grades: [3])]),
                       ["架空体育（科目コード9101）", "架空体育（科目コード9102）"])
        let years = names([subject("9101", "架空体育", grades: [2], year: 2030), subject("9101", "架空体育", grades: [3], year: 2031)])
        XCTAssertEqual(Set(years).count, 2)
        XCTAssertTrue(years.allSatisfy { $0.contains("9101") })
    }

    func testElectivesListEveryOptionOrTheNamedOnes() {
        let options = [subject("9201", "架空芸術（音楽）", grades: [1]), subject("9202", "架空芸術（美術）", grades: [1]),
                       subject("9203", "架空芸術（書道）", grades: [1]), subject("9204", "架空芸術論", grades: [1])]
        let syllabus = library(options, department: "51")
        func names(_ destination: SyllabusDestination) -> [String] {
            if case .candidates(let candidates) = destination { return candidates.map(\.name) }
            return []
        }
        XCTAssertEqual(names(destination("架空芸術", className: "1_2", syllabus)),
                       ["架空芸術（音楽）", "架空芸術（美術）", "架空芸術（書道）"])
        XCTAssertEqual(names(destination("架空芸術（美術・書道）", className: "1_2", syllabus)),
                       ["架空芸術（美術）", "架空芸術（書道）"])
        XCTAssertEqual(page("架空芸術（音楽）", className: "1_2", syllabus),
                       url("9201", department: "51"))
        // One remaining option opens directly.
        XCTAssertEqual(page("架空芸術（書道・工芸）", className: "1_2", syllabus),
                       url("9203", department: "51"))
    }

    func testUnknownSubjectsOpenTheSubjectListOfTheirDepartmentAndYear() {
        let syllabus = library([subject("9001", "架空科目Ⅰ")])
        XCTAssertEqual(destination("架空活動", syllabus), .subjectList(list))
        XCTAssertEqual(destination("", syllabus), .subjectList(list))
        XCTAssertEqual(destination("架空科目Ⅰ", library([], openingYear: 2033)),
                       .subjectList(URL(string: "https://syllabus.kosen-k.go.jp/Pages/PublicSubjects?school_id=39&department_id=37&year=2033&lang=ja")!))
        XCTAssertEqual(destination("架空科目Ⅰ", library([], department: "36")),
                       .subjectList(URL(string: "https://syllabus.kosen-k.go.jp/Pages/PublicSubjects?school_id=39&department_id=36&year=2032&lang=ja")!))
    }

    func testGradesOfClasses() {
        XCTAssertEqual(SyllabusLookup.grade(of: "3_IT"), 3)
        XCTAssertEqual(SyllabusLookup.grade(of: "1_2"), 1)
        XCTAssertEqual(SyllabusLookup.grade(of: "AI_2"), 2)
        XCTAssertNil(SyllabusLookup.grade(of: "AI_3"))
        XCTAssertNil(SyllabusLookup.grade(of: "6_IT"))
        XCTAssertNil(SyllabusLookup.grade(of: "IT"))
    }

    func testValidationRejectsMalformedData() throws {
        let valid = data([subject("9001", "架空科目Ⅰ")])
        XCTAssertNoThrow(try valid.validated())
        func withTeachers(_ teachers: [String]) -> SyllabusData {
            var value = subject("9001", "架空科目Ⅰ")
            value.teachers = teachers
            return data([value])
        }
        XCTAssertNoThrow(try withTeachers(["架空太郎", "架空花子"]).validated())
        let invalid: [SyllabusData] = [
            data([subject("9001", "架空科目Ⅰ", grades: [])]),
            data([subject("9001", "架空科目Ⅰ", grades: [6])]),
            data([subject("9001", "架空科目Ⅰ", grades: [3, 2])]),
            data([subject("9001", "架空科目Ⅰ", parameter: "subject")]),
            data([subject("../x", "架空科目Ⅰ")]),
            data([subject("9001", " 架空科目Ⅰ")]),
            data([subject("9001", "架空科目Ⅰ", year: 1800)]),
            data([subject("9001", "架空科目Ⅰ")], department: "ab"),
            .init(schemaVersion: 1, schoolId: 39, departments: []),
            withTeachers([""]), withTeachers(["架空　太郎 "]), withTeachers(["架空太郎", "架空太郎"]),
            withTeachers((1...31).map { "架空\($0)" }),
            .init(schemaVersion: 2, schoolId: 39, departments: valid.departments + valid.departments),
        ]
        for value in invalid { XCTAssertThrowsError(try value.validated()) }
        // Teachers are kept in their order. Unknown fields are not part of the decoded data.
        func decode(_ teachers: String) throws -> SyllabusData {
            let json = #"{"schemaVersion":2,"schoolId":39,"departments":[{"departmentId":"37","openingYear":2032,"subjects":[{"subjectCode":"9001","linkParameter":"subject_code","name":"架空科目Ⅰ","category":"専門","requirement":"必修","grades":[3],"quarters":["1Q"],"linkYear":2030,"# + teachers + #""memo":"架空メモ"}]}]}"#
            return try JSONDecoder().decode(SyllabusData.self, from: Data(json.utf8)).validated()
        }
        let decoded = try decode(#""teachers":["架空花子","架空太郎"],"#)
        XCTAssertEqual(decoded.departments[0].subjects[0].teachers, ["架空花子", "架空太郎"])
        XCTAssertFalse(String(decoding: try JSONEncoder().encode(decoded), as: UTF8.self).contains("架空メモ"))
        // The distributed data always has the list, so data without it is not used.
        XCTAssertThrowsError(try decode(""))
    }

    func testOnlySyllabusPagesAreAllowed() {
        for text in ["http://syllabus.kosen-k.go.jp/Pages/PublicSyllabus", "https://example.invalid/Pages/PublicSyllabus",
                     "https://syllabus.kosen-k.go.jp/Pages/Other", "https://user@syllabus.kosen-k.go.jp/Pages/PublicSyllabus",
                     "https://syllabus.kosen-k.go.jp:444/Pages/PublicSubjects"] {
            XCTAssertFalse(SyllabusLookup.allowed(URL(string: text)!), text)
        }
    }
}
