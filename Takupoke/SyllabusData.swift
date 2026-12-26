import Foundation

/// Subjects of the public syllabus site per department and opening year (#253). The data is
/// distributed behind the links permission and holds no teachers.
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
        guard schemaVersion == 1, schoolId > 0, departments.count <= 100,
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
                      !subject.grades.isEmpty, subject.grades.allSatisfy({ (1...5).contains($0) }),
                      zip(subject.grades, subject.grades.dropFirst()).allSatisfy({ $0 < $1 }),
                      quarters.count == subject.quarters.count,
                      zip(quarters, quarters.dropFirst()).allSatisfy({ $0 < $1 }) else { throw SyllabusError.invalidData }
            }
        }
        return self
    }

    private static func digits(_ value: String, maximum: Int) -> Bool {
        !value.isEmpty && value.utf8.count <= maximum && value.utf8.allSatisfy { (48...57).contains($0) }
    }
    private static func validCode(_ value: String) -> Bool {
        !value.isEmpty && value.utf8.count <= 32 && value.utf8.allSatisfy {
            (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45 || $0 == 95
        }
    }
    private static func validText(_ value: String, maximum: Int) -> Bool {
        !value.isEmpty && value.count <= maximum && value.trimmingCharacters(in: .whitespacesAndNewlines) == value &&
            !value.unicodeScalars.contains { $0.properties.generalCategory == .control }
    }
    private static func validYear(_ value: Int) -> Bool { (1990...2100).contains(value) }
}

enum SyllabusError: Error, LocalizedError {
    case invalidData, unavailable, storage, authentication, changed
    var errorDescription: String? {
        switch self {
        case .invalidData: return NSLocalizedString("シラバスの科目データの形式を確認できませんでした。", comment: "User-facing syllabus data or authentication error.")
        case .unavailable: return NSLocalizedString("シラバスの科目データを取得できませんでした。", comment: "User-facing syllabus data or authentication error.")
        case .storage: return NSLocalizedString("シラバスの科目データを保存できませんでした。", comment: "User-facing syllabus data or authentication error.")
        case .authentication: return NSLocalizedString("認証を完了できませんでした。", comment: "User-facing syllabus data or authentication error.")
        case .changed: return NSLocalizedString("取得中にシラバスの科目データが更新されました。もう一度お試しください。", comment: "User-facing syllabus data or authentication error.")
        }
    }
}

struct SavedSyllabus: Codable, Equatable {
    let revision: String
    let fetchedAt: Date
    let data: SyllabusData
}

/// Where "Open Syllabus" goes for one lesson (#253).
enum SyllabusDestination: Equatable {
    struct Candidate: Equatable, Identifiable {
        let name: String
        let url: URL
        var id: String { url.absoluteString }
    }
    /// The subject was found; open its syllabus.
    case subject(URL)
    /// The timetable names several elective subjects; let the user choose (#253 decision).
    case candidates([Candidate])
    /// No subject matches (activities, or the data lacks the department or year): open the subject list.
    case subjectList(URL)
    /// The syllabus data is not on this device yet; guide to its download, and offer the subject list.
    case needsData(URL)
    /// No syllabus department is selected; guide to Settings.
    case needsDepartment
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

    static func destination(subject: String, className: String, departmentID: String, schoolYear: Int,
                            data: SyllabusData?, schoolID: Int = 39) -> SyllabusDestination {
        guard SyllabusLinkPolicy.departments.contains(where: { $0.id == departmentID }) else { return .needsDepartment }
        let school = data?.schoolId ?? schoolID
        let list = subjectListURL(school: school, departmentID: departmentID, year: schoolYear)
        guard let data else { return .needsData(list) }
        guard let department = data.departments.first(where: { $0.departmentId == departmentID && $0.openingYear == schoolYear }) else {
            return .subjectList(list)
        }
        let grade = grade(of: className)
        // Prefer the class's grade; a subject listed only for another grade still counts.
        let inGrade = department.subjects.filter { grade == nil || $0.grades.contains(grade!) }
        func matches(_ name: String) -> [SyllabusData.Subject] {
            let key = MappingRules.comparable(name)
            let found = inGrade.filter { MappingRules.comparable($0.name) == key }
            return found.isEmpty ? department.subjects.filter { MappingRules.comparable($0.name) == key } : found
        }
        func candidates(_ subjects: [SyllabusData.Subject]) -> [SyllabusDestination.Candidate] {
            var seen = Set<String>()
            let found = subjects.compactMap { subject -> (subject: SyllabusData.Subject, url: URL)? in
                guard let url = subjectURL(school: school, departmentID: departmentID, subject: subject),
                      seen.insert(url.absoluteString).inserted else { return nil }
                return (subject, url)
            }
            // Subjects with the same name differ only in their code, or in the year their page belongs to.
            return found.map { item in
                let same = found.filter { $0.subject.name == item.subject.name }
                guard same.count > 1 else { return .init(name: item.subject.name, url: item.url) }
                let code = item.subject.subjectCode
                let name = same.filter { $0.subject.subjectCode == code }.count > 1
                    ? String.localizedStringWithFormat(NSLocalizedString("%1$@（科目コード%2$@・%3$@）", comment: "A syllabus subject that shares its name and code with another one. The arguments are its name, code and school year."), item.subject.name, code, JapaneseDateDisplay.schoolYear(item.subject.linkYear))
                    : String.localizedStringWithFormat(NSLocalizedString("%1$@（科目コード%2$@）", comment: "A syllabus subject that shares its name with another one. The arguments are its name and subject code."), item.subject.name, code)
                return .init(name: name, url: item.url)
            }
        }
        let name = MappingRules.comparable(subject)
        guard !name.isEmpty else { return .subjectList(list) }
        let exact = candidates(matches(name))
        if exact.count == 1 { return .subject(exact[0].url) }
        if exact.count > 1 { return .candidates(exact) }
        // Electives: "芸術" lists every "芸術（…）"; "芸術（美術・書道）" lists the named ones (#253 decision).
        let (base, options) = electiveParts(name)
        let electives = inGrade.isEmpty ? department.subjects : inGrade
        let named: [SyllabusData.Subject]
        if options.isEmpty {
            named = electives.filter { electiveParts(MappingRules.comparable($0.name)).base == base &&
                !electiveParts(MappingRules.comparable($0.name)).options.isEmpty }
        } else {
            named = options.flatMap { option in electives.filter { MappingRules.comparable($0.name) == "\(base)(\(option))" } }
        }
        let found = candidates(named)
        if found.count == 1 { return .subject(found[0].url) }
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

    static func subjectURL(school: Int, departmentID: String, subject: SyllabusData.Subject) -> URL? {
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
