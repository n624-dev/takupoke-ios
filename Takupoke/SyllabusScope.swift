import Foundation

/// Whose syllabus is shown. The department chosen in Settings always comes first; without one it follows
/// from the class, and from the additional class in the first year. The grade always comes from the class.
/// Nothing decided here is written back to the settings.
struct SyllabusScope: Equatable, Sendable {
    /// `nil` while the class is not enough to tell.
    let departmentID: String?
    let grade: Int?
    /// The class's grade in the list of `departmentID`; `nil` when Settings names a department of the other course,
    /// main or advanced, whose years are not the class's.
    let gradeInDepartment: Int?
    let schoolYear: Int
    /// A department the class could belong to, for asking whether any syllabus is distributed yet.
    let sampleDepartmentID: String?

    var isComplete: Bool { departmentID != nil && grade != nil }
    /// A first-year class such as `1_2` is chosen, and only an additional class can tell the department.
    var needsAdditionalClass: Bool { departmentID == nil && grade == 1 }

    init(setting: String, selectedClasses: String, schoolYear: Int) {
        let classes = selectedClasses.split(separator: "|").map(String.init)
        let primary = classes.first ?? ""
        let chosen = SyllabusLinkPolicy.departments.first { $0.id == setting }?.id
        let department = chosen ?? classes.prefix(2).compactMap { Self.department(of: $0, schoolYear: schoolYear) }.first
        let grade = SyllabusLookup.grade(of: primary)
        departmentID = department
        self.grade = grade
        gradeInDepartment = department.flatMap { SyllabusLookup.grade(of: primary, inDepartment: $0) }
        self.schoolYear = schoolYear
        sampleDepartmentID = department ??
            SchoolNameMatching.departmentIDs(className: grade == nil ? "1_1" : primary, schoolYear: schoolYear).min()
    }

    /// The single department of a class such as `1_CN`, `3_IT` or `AI_1`; `nil` for `1_2`.
    private static func department(of className: String, schoolYear: Int) -> String? {
        let departments = SchoolNameMatching.departmentIDs(className: className, schoolYear: schoolYear).sorted()
        if departments.count <= 1 { return departments.first }
        // The first year is given every department of its entry year, in the order CN, ES, IT.
        guard departments.count == 3, let index = ["1_CN", "1_ES", "1_IT"].firstIndex(of: className) else { return nil }
        return departments[index]
    }
}
