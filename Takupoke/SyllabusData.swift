import Foundation

/// Subjects of the public syllabus site per department and opening year (#253). The data is
/// distributed without a login and holds the teachers' names of the same public lists.
struct SyllabusData: Codable, Equatable {
    struct Subject: Codable, Equatable {
        let subjectCode: String
        let linkParameter: String
        let name: String
        let category: String
        let requirement: String
        let grades: [Int]
        let quarters: [String]
        let linkYear: Int
        /// In the order of the public list.
        var teachers: [String] = []
    }
    struct Department: Codable, Equatable {
        let departmentId: String
        let openingYear: Int
        let subjects: [Subject]
        var key: String { "\(departmentId)/\(openingYear)" }
    }
    let schemaVersion: Int
    let schoolId: Int
    let departments: [Department]

    static let maximumBytes = 1024 * 1024

    func validated() throws -> Self {
        guard schemaVersion == 2, schoolId > 0, departments.count <= 100,
              Set(departments.map { "\($0.departmentId)/\($0.openingYear)" }).count == departments.count,
              departments.reduce(0, { $0 + $1.subjects.count }) <= 5000 else { throw SyllabusError.invalidData }
        let quarterNames = ["1Q", "2Q", "3Q", "4Q"]
        for department in departments {
            guard Self.digits(department.departmentId, maximum: 6), Self.validYear(department.openingYear) else {
                throw SyllabusError.invalidData
            }
            for subject in department.subjects {
                let quarters = subject.quarters.compactMap { quarterNames.firstIndex(of: $0) }
                guard Self.validCode(subject.subjectCode), ["subject_code", "subject_id"].contains(subject.linkParameter),
                      Self.validText(subject.name, maximum: 200), Self.validText(subject.category, maximum: 40),
                      Self.validText(subject.requirement, maximum: 40), Self.validYear(subject.linkYear),
                      subject.teachers.count <= 30, Set(subject.teachers).count == subject.teachers.count,
                      subject.teachers.allSatisfy({ Self.validText($0, maximum: 80) }),
                      !subject.grades.isEmpty, subject.grades.allSatisfy({ (1...5).contains($0) }),
                      zip(subject.grades, subject.grades.dropFirst()).allSatisfy({ $0 < $1 }),
                      quarters.count == subject.quarters.count,
                      zip(quarters, quarters.dropFirst()).allSatisfy({ $0 < $1 }) else { throw SyllabusError.invalidData }
            }
        }
        return self
    }

    static func digits(_ value: String, maximum: Int) -> Bool {
        !value.isEmpty && value.utf8.count <= maximum && value.utf8.allSatisfy { (48...57).contains($0) }
    }
    static func validCode(_ value: String) -> Bool {
        !value.isEmpty && value.utf8.count <= 32 && value.utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 95
        }
    }
    static func validText(_ value: String, maximum: Int) -> Bool {
        !value.isEmpty && value.count <= maximum && value.trimmingCharacters(in: .whitespacesAndNewlines) == value &&
            !value.unicodeScalars.contains { $0.properties.generalCategory == .control }
    }
    static func validYear(_ value: Int) -> Bool { (1990...2100).contains(value) }
}

enum SyllabusError: Error, LocalizedError {
    case invalidData, unavailable, storage
    var errorDescription: String? {
        switch self {
        case .invalidData: return NSLocalizedString("シラバスの科目データの形式を確認できませんでした。", comment: "User-facing syllabus data or authentication error.")
        case .unavailable: return NSLocalizedString("シラバスの科目データを取得できませんでした。", comment: "User-facing syllabus data or authentication error.")
        case .storage: return NSLocalizedString("シラバスの科目データを保存できませんでした。", comment: "User-facing syllabus data or authentication error.")
        }
    }
}

struct SavedSyllabus: Codable, Equatable {
    let revision: String
    let fetchedAt: Date
    let data: SyllabusData
}

/// Where the syllabus section of one lesson leads (#253).
enum SyllabusDestination: Equatable {
    struct Candidate: Equatable, Identifiable {
        let name: String
        let entry: SyllabusEntry
        var id: String { entry.id }
    }
    /// The subject was found; show its syllabus.
    case subject(SyllabusEntry)
    /// The timetable names several elective subjects; let the user choose (#253 decision).
    case candidates([Candidate])
    /// No subject matches (activities): open the subject list of the public site.
    case subjectList(URL)
}

enum SyllabusLookup {
    static let host = "syllabus.kosen-k.go.jp"

    /// The grade of a timetable class such as `3_IT`, `1_2` or `AI_1`.
    static func grade(of className: String) -> Int? {
        let parts = className.split(separator: "_", maxSplits: 1)
        guard parts.count == 2 else { return nil }
        if let grade = Int(parts[0]), (1...5).contains(grade) { return grade }
        if parts[0] == "AI", let grade = Int(parts[1]), (1...2).contains(grade) { return grade }
        return nil
    }

    /// The class's grade in the list of a department. Grade 1 of the main course and of the advanced course are
    /// different years, so a class has no grade in the list of the other course.
    static func grade(of className: String, inDepartment departmentID: String) -> Int? {
        className.hasPrefix("AI_") == ["38", "27"].contains(departmentID) ? grade(of: className) : nil
    }

    /// A grade as the public site writes it: the advanced course counts its own years.
    static func gradeName(_ grade: Int, departmentID: String) -> String {
        // Two strings, because English writes the years as ordinals.
        switch (departmentID, grade) {
        case ("38", 1):
            return NSLocalizedString("専1", comment: "Year of study in the advanced course, as the English pages of the KOSEN Web Syllabus write it.")
        case ("38", 2):
            return NSLocalizedString("専2", comment: "Year of study in the advanced course, as the English pages of the KOSEN Web Syllabus write it.")
        default:
            return String.localizedStringWithFormat(NSLocalizedString("%lld年", comment: "Year group in a class selector. Argument is the year of study."), grade)
        }
    }

    static func destination(subject: String, className: String, library: SyllabusLibrary) -> SyllabusDestination {
        let data = library.saved.data
        let list = subjectListURL(school: data.schoolId, departmentID: data.departmentId, year: data.openingYear)
        let grade = grade(of: className, inDepartment: data.departmentId)
        // Prefer the class's grade; a subject listed only for another grade still counts.
        let inGrade = library.entries.filter { grade == nil || $0.subject.grades.contains(grade!) }
        func matches(_ name: String) -> [SyllabusEntry] {
            let key = MappingRules.comparable(name)
            let found = inGrade.filter { MappingRules.comparable($0.subject.name) == key }
            return found.isEmpty ? library.entries.filter { MappingRules.comparable($0.subject.name) == key } : found
        }
        func candidates(_ entries: [SyllabusEntry]) -> [SyllabusDestination.Candidate] {
            var seen = Set<String>()
            let found = entries.filter { entry in
                guard let url = entry.url else { return false }
                return seen.insert(url.absoluteString).inserted
            }
            // Subjects with the same name differ only in their code, or in the year their page belongs to.
            return found.map { item in
                let same = found.filter { $0.subject.name == item.subject.name }
                guard same.count > 1 else { return .init(name: item.subject.name, entry: item) }
                let code = item.subject.subjectCode
                let name = same.filter { $0.subject.subjectCode == code }.count > 1
                    ? String.localizedStringWithFormat(NSLocalizedString("%1$@（科目コード%2$@・%3$@）", comment: "A syllabus subject that shares its name and code with another one. The arguments are its name, code and school year."), item.subject.name, code, JapaneseDateDisplay.schoolYear(item.subject.linkYear))
                    : String.localizedStringWithFormat(NSLocalizedString("%1$@（科目コード%2$@）", comment: "A syllabus subject that shares its name with another one. The arguments are its name and subject code."), item.subject.name, code)
                return .init(name: name, entry: item)
            }
        }
        let name = MappingRules.comparable(subject)
        guard !name.isEmpty else { return .subjectList(list) }
        let exact = candidates(matches(name))
        if exact.count == 1 { return .subject(exact[0].entry) }
        if exact.count > 1 { return .candidates(exact) }
        // Electives: "芸術" lists every "芸術（…）"; "芸術（美術・書道）" lists the named ones (#253 decision).
        let (base, options) = electiveParts(name)
        let electives = inGrade.isEmpty ? library.entries : inGrade
        let named: [SyllabusEntry]
        if options.isEmpty {
            named = electives.filter { electiveParts(MappingRules.comparable($0.subject.name)).base == base &&
                !electiveParts(MappingRules.comparable($0.subject.name)).options.isEmpty }
        } else {
            named = options.flatMap { option in electives.filter { MappingRules.comparable($0.subject.name) == "\(base)(\(option))" } }
        }
        let found = candidates(named)
        if found.count == 1 { return .subject(found[0].entry) }
        return found.isEmpty ? .subjectList(list) : .candidates(found)
    }

    /// Splits a compatibility-normalized name such as `芸術(美術・書道)` into `芸術` and `[美術, 書道]`.
    static func electiveParts(_ name: String) -> (base: String, options: [String]) {
        guard name.hasSuffix(")"), let open = name.lastIndex(of: "("), open > name.startIndex else { return (name, []) }
        let inside = name[name.index(after: open)..<name.index(before: name.endIndex)]
        let options = inside.split(whereSeparator: { "・,、/".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return (String(name[..<open]).trimmingCharacters(in: .whitespaces), options)
    }

    static func subjectURL(school: Int, departmentID: String, subject: SyllabusDepartmentData.Subject) -> URL? {
        guard ["subject_code", "subject_id"].contains(subject.linkParameter) else { return nil }
        var components = URLComponents()
        components.scheme = "https"; components.host = host; components.path = "/Pages/PublicSyllabus"
        components.queryItems = [.init(name: "school_id", value: String(school)), .init(name: "department_id", value: departmentID),
            .init(name: subject.linkParameter, value: subject.subjectCode), .init(name: "year", value: String(subject.linkYear)),
            .init(name: "lang", value: "ja")]
        return components.url
    }

    static func subjectListURL(school: Int, departmentID: String, year: Int) -> URL {
        var components = URLComponents()
        components.scheme = "https"; components.host = host; components.path = "/Pages/PublicSubjects"
        components.queryItems = [.init(name: "school_id", value: String(school)), .init(name: "department_id", value: departmentID),
            .init(name: "year", value: String(year)), .init(name: "lang", value: "ja")]
        return components.url!
    }

    /// Only https pages of the syllabus site under /Pages/ are opened.
    static func allowed(_ url: URL) -> Bool {
        url.scheme == "https" && url.host == host && url.user == nil && url.password == nil && url.port == nil &&
            ["/Pages/PublicSyllabus", "/Pages/PublicSubjects"].contains(url.path)
    }
}
