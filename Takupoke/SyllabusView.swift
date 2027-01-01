import SwiftUI

/// The subjects of the class's department and grade. Another grade is shown only after the user switches
/// to it, and only until the page is closed.
struct SyllabusView: View {
    private struct SearchRequest: Equatable {
        let query: String
        let libraryID: String?
    }

    @EnvironmentObject private var syllabus: SyllabusDepartmentModel
    @AppStorage(SyllabusLinkPolicy.storageKey) private var departmentID = ""
    @AppStorage("timetableSelectedClasses") private var selectedClasses = ""
    @State private var chosenGrade: Int?
    @State private var query = ""
    @State private var result: (request: SearchRequest, entries: [SyllabusEntry])?

    var body: some View {
        let scope = SyllabusScope(setting: departmentID, selectedClasses: selectedClasses, schoolYear: SchoolDate.today().schoolYear)
        let library = syllabus.library(for: scope)
        let request = SearchRequest(query: LinkSearch.normalize(query), libraryID: library?.id)
        List {
            if let library {
                if request.query.isEmpty { subjects(library, ownGrade: scope.gradeInDepartment) }
                else if let result, result.request == request {
                    if result.entries.isEmpty { Text("見つかりませんでした。").foregroundStyle(.secondary) }
                    ForEach(result.entries) { entry in
                        NavigationLink(value: entry) { SyllabusSubjectRow(entry: entry, showsGrade: true) }
                    }
                } else {
                    ProgressView("検索中⋯")
                }
            }
        }
        .navigationTitle("シラバス")
        .searchable(text: $query, prompt: "科目を検索")
        .task(id: request) {
            guard !request.query.isEmpty, let library else { result = nil; return }
            guard result?.request != request,
                  let entries = await syllabus.search(normalizedQuery: request.query, in: library), !Task.isCancelled else { return }
            result = (request, entries)
        }
    }

    @ViewBuilder private func subjects(_ library: SyllabusLibrary, ownGrade: Int?) -> some View {
        let grade = library.grade(chosen: chosenGrade, own: ownGrade)
        // Only the grades the department has; the class's own alone needs no switch.
        if library.offersGrades(own: ownGrade) {
            Section {
                Picker("学年", selection: Binding(get: { grade }, set: { chosenGrade = $0 })) {
                    ForEach(library.grades, id: \.self) {
                        Text(verbatim: SyllabusLookup.gradeName($0, departmentID: library.saved.data.departmentId)).tag(Int?.some($0))
                    }
                }
                .pickerStyle(.segmented)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
                .accessibilityIdentifier("syllabus-grade")
            }
        }
        if let grade {
            ForEach(library.groups(grade: grade), id: \.category) { group in
                Section {
                    ForEach(group.entries) { entry in
                        NavigationLink(value: entry) { SyllabusSubjectRow(entry: entry) }
                    }
                } header: {
                    let altered = group.entries.contains { $0.subject.isAltered(.category) }
                    if altered || !group.category.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            if !group.category.isEmpty { Text(verbatim: group.category) }
                            if altered { SyllabusAlteredNote() }
                        }
                    }
                }
            }
        }
    }
}

enum SyllabusText {
    static func grades(_ entry: SyllabusEntry) -> String {
        entry.subject.grades.map { SyllabusLookup.gradeName($0, departmentID: entry.departmentID) }.joined(separator: String(localized: "・"))
    }

    static func teachers(_ subject: SyllabusDepartmentData.Subject) -> String {
        subject.teachers.joined(separator: String(localized: "、"))
    }

    static func credits(_ subject: SyllabusDepartmentData.Subject) -> String {
        guard let credits = subject.credits?.formatted() else { return "" }
        return String(localized: "\(credits)単位", comment: "Number of credits of a syllabus subject. The argument is the number.")
    }

    /// The parts that are not empty.
    static func summary(_ parts: [String]) -> String {
        parts.map(SyllabusDepartmentData.trimmed).filter { !$0.isEmpty }.joined(separator: String(localized: "・"))
    }
}

struct SyllabusSubjectRow: View {
    let entry: SyllabusEntry
    /// Search results come from every grade, so each row names its own.
    var showsGrade = false

    var body: some View {
        let subject = entry.subject
        let details = SyllabusText.summary(showsGrade
            ? [SyllabusText.grades(entry), subject.requirement, SyllabusText.teachers(subject)]
            : [subject.requirement, SyllabusText.credits(subject), SyllabusText.teachers(subject)])
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: subject.name)
            if !details.isEmpty { Text(verbatim: details).font(.caption).foregroundStyle(.secondary) }
        }
    }
}

/// One subject, the same page from the syllabus, the search and a lesson. The browser and the alert belong
/// to the single List, as in `LessonDetailList`.
struct SyllabusSubjectView: View {
    let entry: SyllabusEntry
    @AppStorage("linkOpeningMode") private var linkOpeningMode = LinkOpeningMode.inApp.rawValue
    @Environment(\.openURL) private var openURL
    @State private var safariPage: SafariPage?
    @State private var openFailed = false

    private var subject: SyllabusDepartmentData.Subject { entry.subject }

    var body: some View {
        List {
            Section {
                Text(verbatim: subject.name)
                    .font(.title3)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("syllabus-subject-name")
                if subject.isAltered(.name) { SyllabusAlteredNote() }
                field("科目番号", subject.subjectCode, altered: subject.isAltered(.subjectCode))
                field("単位", SyllabusText.summary([subject.creditType, SyllabusText.credits(subject)]),
                      altered: subject.isAltered(.creditType, .credits))
                field("必修・選択", subject.requirement, altered: subject.isAltered(.requirement))
                field("学年", SyllabusText.grades(entry), altered: subject.isAltered(.grades))
                field("開設期", subject.term, altered: subject.isAltered(.term))
                field("週時間数", subject.weeklyHours, altered: subject.isAltered(.weeklyHours))
                field("授業形態", subject.classFormat, altered: subject.isAltered(.classFormat))
                field("担当教員", SyllabusText.teachers(subject), altered: subject.isAltered(.teachers))
            }
            SyllabusTextSection(title: "概要", text: subject.overview, altered: subject.isAltered(.overview))
            SyllabusTextSection(title: "教科書", text: subject.textbook, altered: subject.isAltered(.textbook))
            if subject.hasPlan || subject.hasEvaluation || subject.hasMethodOrNotes {
                Section {
                    if subject.hasPlan {
                        NavigationLink("授業計画") { SyllabusPlanView(subject: subject) }
                            .accessibilityIdentifier("syllabus-plan")
                    }
                    if subject.hasEvaluation {
                        NavigationLink("評価") { SyllabusEvaluationView(subject: subject) }
                            .accessibilityIdentifier("syllabus-evaluation")
                    }
                    if subject.hasMethodOrNotes {
                        NavigationLink("進め方・注意点") { SyllabusMethodView(subject: subject) }
                            .accessibilityIdentifier("syllabus-method")
                    }
                }
            }
            Section {
                Button("高専Webシラバスで開く", action: open)
                    .accessibilityIdentifier("syllabus-web")
            } footer: {
                Text(verbatim: JapaneseDateDisplay.schoolYear(entry.openingYear))
                    .accessibilityIdentifier("syllabus-year")
            }
        }
        .navigationTitle("科目詳細")
        .navigationBarTitleDisplayMode(.inline)
        .alert("シラバスを開けませんでした", isPresented: $openFailed) {
            Button("閉じる", role: .cancel) {}
        }
        .background(SafariPresenter(page: $safariPage))
    }

    @ViewBuilder private func field(_ title: LocalizedStringKey, _ value: String, altered: Bool) -> some View {
        let value = SyllabusDepartmentData.trimmed(value)
        if altered {
            VStack(alignment: .leading, spacing: 4) {
                LabeledContent(title, value: value)
                SyllabusAlteredNote()
            }
        } else if !value.isEmpty {
            LabeledContent(title, value: value)
        }
    }

    private func open() {
        guard let url = entry.url, SyllabusLookup.allowed(url) else { openFailed = true; return }
        SyllabusText.open(url, mode: linkOpeningMode, openURL: openURL, page: $safariPage, failed: $openFailed)
    }
}

extension SyllabusText {
    /// Opens a page of the public site as "Open Links In" says.
    @MainActor static func open(_ url: URL, mode: String, openURL: OpenURLAction,
                                page: Binding<SafariPage?>, failed: Binding<Bool>) {
        switch (LinkOpeningMode(rawValue: mode) ?? .inApp).destination(for: url) {
        case .inApp:
            page.wrappedValue = SafariPage(url: url)
        case .external:
            openURL(url) { accepted in
                if !accepted { DispatchQueue.main.async { failed.wrappedValue = true } }
            }
        }
    }
}

/// Stands directly under every item whose text is not exactly that of the public site.
private struct SyllabusAlteredNote: View {
    var body: some View {
        Text("原文から一部を変更しています。「高専Webシラバスで開く」から原文を読めます。")
            .font(.footnote)
            .foregroundStyle(.secondary)
            .accessibilityIdentifier("syllabus-altered")
    }
}

/// Text of the syllabus under its heading; nothing when it is empty.
private struct SyllabusTextSection: View {
    let title: LocalizedStringKey
    let text: String
    let altered: Bool

    var body: some View {
        let text = SyllabusDepartmentData.trimmed(text)
        if !text.isEmpty || altered {
            Section(title) {
                if !text.isEmpty { Text(verbatim: text).textSelection(.enabled) }
                if altered { SyllabusAlteredNote() }
            }
        }
    }
}

private struct SyllabusPlanView: View {
    let subject: SyllabusDepartmentData.Subject
    @State private var chosenTerm = 0

    var body: some View {
        let terms = subject.planTerms
        List {
            if terms.count > 1 {
                Section {
                    Picker("開設期", selection: $chosenTerm) {
                        ForEach(terms.indices, id: \.self) { Text(verbatim: terms[$0].name).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .accessibilityIdentifier("syllabus-plan-term")
                }
            }
            if terms.indices.contains(chosenTerm) {
                ForEach(Array(terms[chosenTerm].quarters.enumerated()), id: \.offset) { _, quarter in
                    Section {
                        ForEach(Array(quarter.rows.enumerated()), id: \.offset) { _, row in SyllabusPlanRowView(row: row) }
                    } header: {
                        // A plan of one term has no switch, so its heading names the term.
                        let title = SyllabusText.summary([terms.count > 1 ? "" : terms[chosenTerm].name, quarter.name])
                        if !title.isEmpty { Text(verbatim: title) }
                    }
                }
            }
            if subject.isAltered(.plan) { Section { SyllabusAlteredNote() } }
        }
        .navigationTitle("授業計画")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct SyllabusPlanRowView: View {
    let row: SyllabusDepartmentData.PlanRow
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric private var weekWidth: CGFloat = 46

    var body: some View {
        // The largest texts leave no room for a column of weeks.
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        let week = SyllabusDepartmentData.trimmed(row.week), content = SyllabusDepartmentData.trimmed(row.content)
        let goal = SyllabusDepartmentData.trimmed(row.goal)
        layout {
            if !week.isEmpty {
                Text(verbatim: week).foregroundStyle(.secondary)
                    .frame(minWidth: dynamicTypeSize.isAccessibilitySize ? nil : weekWidth, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 2) {
                if !content.isEmpty { Text(verbatim: content) }
                if !goal.isEmpty {
                    Text(verbatim: goal).font(.footnote).foregroundStyle(.secondary)
                        .accessibilityLabel(Text("目標：\(goal)"))
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct SyllabusEvaluationView: View {
    let subject: SyllabusDepartmentData.Subject

    var body: some View {
        List {
            table("割合", subject.evaluation, altered: subject.isAltered(.evaluation))
            SyllabusTextSection(title: "到達目標", text: subject.goals, altered: subject.isAltered(.goals))
            table("ルーブリック", subject.rubric, altered: subject.isAltered(.rubric))
        }
        .navigationTitle("評価")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Each row of the table is one list row with every column under it, so nothing scrolls sideways.
    @ViewBuilder private func table(_ title: LocalizedStringKey, _ table: SyllabusDepartmentData.Table,
                                    altered: Bool) -> some View {
        let rows = table.filledRows
        if !rows.isEmpty || altered {
            Section(title) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    VStack(alignment: .leading, spacing: 8) {
                        let name = SyllabusDepartmentData.trimmed(row.name)
                        if !name.isEmpty { Text(verbatim: name).font(.subheadline.bold()) }
                        ForEach(Array(table.cells(of: row).enumerated()), id: \.offset) { _, cell in
                            SyllabusTableCell(cell: cell)
                        }
                    }
                    .padding(.vertical, 2)
                }
                if altered { SyllabusAlteredNote() }
            }
        }
    }
}

/// A value that fits on the line stands beside its column name, a longer one below it. Every line of it is shown.
private struct SyllabusTableCell: View {
    let cell: SyllabusDepartmentData.Table.Cell

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .firstTextBaseline) {
                if !cell.column.isEmpty {
                    Text(verbatim: cell.column).foregroundStyle(.secondary)
                    Spacer(minLength: 12)
                }
                Text(verbatim: cell.value)
            }
            VStack(alignment: .leading, spacing: 2) {
                if !cell.column.isEmpty { Text(verbatim: cell.column).font(.caption).foregroundStyle(.secondary) }
                Text(verbatim: cell.value)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct SyllabusMethodView: View {
    let subject: SyllabusDepartmentData.Subject

    var body: some View {
        List {
            SyllabusTextSection(title: "進め方", text: subject.method, altered: subject.isAltered(.method))
            SyllabusTextSection(title: "注意点", text: subject.notes, altered: subject.isAltered(.notes))
        }
        .navigationTitle("進め方・注意点")
        .navigationBarTitleDisplayMode(.inline)
    }
}
