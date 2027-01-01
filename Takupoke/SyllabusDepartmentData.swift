import Foundation

/// The public syllabus of one department as written there. Nothing in it is calculated or guessed; a
/// missing value is empty. Fields this version does not know are ignored.
struct SyllabusDepartmentData: Codable, Equatable, Sendable {
    struct PlanRow: Codable, Equatable, Sendable {
        let term: String
        let quarter: String
        let week: String
        let content: String
        let goal: String
    }

    /// A table as written: column names may repeat or be blank, and are never merged.
    struct Table: Codable, Equatable, Sendable {
        struct Row: Codable, Equatable, Sendable {
            let name: String
            let values: [String]
        }
        struct Cell: Equatable {
            let column: String
            let value: String
        }
        let columns: [String]
        let rows: [Row]

        /// The values of one row that are not blank, each with the name of its column.
        func cells(of row: Row) -> [Cell] {
            row.values.enumerated().compactMap { index, text in
                let value = SyllabusDepartmentData.trimmed(text)
                guard !value.isEmpty else { return nil }
                return Cell(column: index < columns.count ? SyllabusDepartmentData.trimmed(columns[index]) : "", value: value)
            }
        }

        /// Rows with at least one value.
        var filledRows: [Row] { rows.filter { !cells(of: $0).isEmpty } }
    }

    struct Subject: Codable, Equatable, Sendable {
        let subjectCode: String
        let linkParameter: String
        let linkYear: Int
        let name: String
        let category: String
        let requirement: String
        let grades: [Int]
        /// In the order of the public list.
        let teachers: [String]
        let creditType: String
        let credits: Double?
        let term: String
        let weeklyHours: String
        let classFormat: String
        let overview: String
        let method: String
        let notes: String
        let textbook: String
        let goals: String
        let plan: [PlanRow]
        let evaluation: Table
        let rubric: Table
    }

    let schemaVersion: Int
    let schoolId: Int
    let departmentId: String
    let openingYear: Int
    let subjects: [Subject]

    static let maximumBytes = 4 * 1024 * 1024

    func validated() throws -> Self {
        guard schemaVersion == 3, schoolId > 0, SyllabusData.digits(departmentId, maximum: 6),
              SyllabusData.validYear(openingYear), subjects.count <= 2000 else { throw SyllabusError.invalidData }
        for subject in subjects {
            guard SyllabusData.validCode(subject.subjectCode), ["subject_code", "subject_id"].contains(subject.linkParameter),
                  SyllabusData.validYear(subject.linkYear), SyllabusData.validText(subject.name, maximum: 200),
                  subject.teachers.count <= 30,
                  subject.teachers.allSatisfy({ SyllabusData.validText($0, maximum: 80) }),
                  !subject.grades.isEmpty, subject.grades.allSatisfy({ (1...5).contains($0) }),
                  zip(subject.grades, subject.grades.dropFirst()).allSatisfy({ $0 < $1 }),
                  subject.credits.map({ $0.isFinite && $0 >= 0 }) ?? true else { throw SyllabusError.invalidData }
        }
        return self
    }

    static func trimmed(_ value: String) -> String { value.trimmingCharacters(in: .whitespacesAndNewlines) }
}

extension SyllabusDepartmentData.Subject {
    struct PlanQuarter: Equatable {
        let name: String
        var rows: [SyllabusDepartmentData.PlanRow]
    }
    struct PlanTerm: Equatable {
        let name: String
        var quarters: [PlanQuarter]
    }

    /// The plan by term, and by quarter in each term, in page order.
    var planTerms: [PlanTerm] {
        var terms = [PlanTerm]()
        for row in plan {
            let term = SyllabusDepartmentData.trimmed(row.term), quarter = SyllabusDepartmentData.trimmed(row.quarter)
            if !terms.contains(where: { $0.name == term }) { terms.append(PlanTerm(name: term, quarters: [])) }
            guard let index = terms.firstIndex(where: { $0.name == term }) else { continue }
            if let last = terms[index].quarters.indices.last, terms[index].quarters[last].name == quarter {
                terms[index].quarters[last].rows.append(row)
            } else {
                terms[index].quarters.append(PlanQuarter(name: quarter, rows: [row]))
            }
        }
        return terms
    }

    var hasEvaluation: Bool {
        !evaluation.filledRows.isEmpty || !rubric.filledRows.isEmpty || !SyllabusDepartmentData.trimmed(goals).isEmpty
    }

    var hasMethodOrNotes: Bool {
        !SyllabusDepartmentData.trimmed(method).isEmpty || !SyllabusDepartmentData.trimmed(notes).isEmpty
    }
}

struct SavedSyllabusDepartment: Codable, Equatable, Sendable {
    let revision: String
    let fetchedAt: Date
    let data: SyllabusDepartmentData
}

/// One subject to show, with what its page on the public site needs. Two are the same when they come from
/// the same position of the same revision, so navigation does not compare the whole text.
struct SyllabusEntry: Identifiable, Hashable, Sendable {
    let id: String
    let subject: SyllabusDepartmentData.Subject
    let schoolID: Int
    let departmentID: String
    let openingYear: Int

    var url: URL? { SyllabusLookup.subjectURL(school: schoolID, departmentID: departmentID, subject: subject) }

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

/// The saved syllabus of one department, ready to be shown.
struct SyllabusLibrary: Identifiable, Sendable {
    let saved: SavedSyllabusDepartment
    var id: String { "\(saved.data.departmentId)/\(saved.revision)" }
    let entries: [SyllabusEntry]
    /// The grades that have subjects, in order.
    let grades: [Int]

    init(_ saved: SavedSyllabusDepartment) {
        self.saved = saved
        let data = saved.data
        entries = data.subjects.enumerated().map { position, subject in
            SyllabusEntry(id: "\(data.departmentId)/\(saved.revision)/\(position)", subject: subject, schoolID: data.schoolId,
                          departmentID: data.departmentId, openingYear: data.openingYear)
        }
        grades = Set(data.subjects.flatMap(\.grades)).sorted()
    }

    struct Group: Equatable {
        let category: String
        var entries: [SyllabusEntry]
    }

    /// The subjects of one grade by category, both in the order of the public list.
    func groups(grade: Int) -> [Group] {
        var groups = [Group]()
        for entry in entries where entry.subject.grades.contains(grade) {
            let category = SyllabusDepartmentData.trimmed(entry.subject.category)
            if let index = groups.firstIndex(where: { $0.category == category }) { groups[index].entries.append(entry) }
            else { groups.append(Group(category: category, entries: [entry])) }
        }
        return groups
    }

    /// The grade to show: the user's choice, else the class's grade. `nil` leaves the choice to the user,
    /// when the department chosen in Settings has several grades but not the class's.
    func grade(chosen: Int?, own: Int?) -> Int? {
        if grades.count == 1 { return grades.first }
        return [chosen, own].compactMap { $0 }.first { grades.contains($0) }
    }

    /// The data of another department or school year is not used.
    func belongs(to departmentID: String?, schoolYear: Int) -> Bool {
        saved.data.departmentId == departmentID && saved.data.openingYear == schoolYear
    }
}

/// Finds subjects of every grade by name, teacher, textbook and lesson content.
struct SyllabusSearchIndex: Sendable {
    private struct Terms: Sendable {
        let entry: SyllabusEntry
        let name: [String]
        let teachers: [String]
        /// Each text is normalized by itself, so that a query cannot match across two of them.
        let texts: String
    }

    private let terms: [Terms]

    init(_ entries: [SyllabusEntry]) throws {
        terms = try entries.map { entry in
            try Task.checkCancellation()
            let subject = entry.subject
            let texts = [subject.textbook] + subject.plan.map(\.content)
            return Terms(entry: entry, name: LinkSearch.prepareTerms(subject.name),
                         teachers: subject.teachers.flatMap { LinkSearch.prepareTerms($0) },
                         texts: texts.map { LinkSearch.normalize($0) }.joined(separator: "\n"))
        }
    }

    /// Names come first, then teachers, then the texts; the order of the public list decides the rest.
    func search(normalizedQuery query: String) throws -> [SyllabusEntry] {
        guard !query.isEmpty else { return [] }
        var found: [(entry: SyllabusEntry, score: Int, position: Int)] = []
        for (position, item) in terms.enumerated() {
            try Task.checkCancellation()
            let name = LinkSearch.score(prepared: item.name, query: query)
            let score: Int
            if name >= 0 { score = 10_000 + name }
            else if item.teachers.contains(where: { $0.contains(query) }) { score = 2 }
            else if item.texts.contains(query) { score = 1 }
            else { continue }
            found.append((item.entry, score, position))
        }
        return found.sorted { $0.score == $1.score ? $0.position < $1.position : $0.score > $1.score }.map(\.entry)
    }
}
