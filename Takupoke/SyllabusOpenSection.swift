import SwiftUI

/// Opens the syllabus page of a lesson (#253). Uses the distributed syllabus data and the
/// syllabus department chosen in Settings; falls back to the subject list when no subject matches.
/// A Section is flattened into List rows, so it holds no browser or alert: with the cover on the Section,
/// 0.1.638 closed the browser at once together with the lesson's sheet. `LessonDetailList` presents them.
private struct SyllabusOpenSection: View {
    let subject: String
    let className: String
    let date: SchoolDate
    @Binding var safariPage: SafariPage?
    @Binding var openFailed: Bool
    @EnvironmentObject private var syllabus: SyllabusModel
    @AppStorage(SyllabusLinkPolicy.storageKey) private var departmentID = ""
    @AppStorage("linkOpeningMode") private var linkOpeningMode = LinkOpeningMode.inApp.rawValue
    @Environment(\.openURL) private var openURL
    @State private var candidates: [SyllabusDestination.Candidate] = []
    @State private var choosing = false

    private var destination: SyllabusDestination {
        SyllabusLookup.destination(subject: subject, className: className, departmentID: departmentID,
                                   schoolYear: date.schoolYear, data: syllabus.current?.data)
    }

    var body: some View {
        Section {
            switch destination {
            case .needsDepartment:
                Text("設定の「時間割・学習」で「シラバスの学科」を選ぶと、この授業のシラバスを開けます。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("syllabus-needs-department")
            case .subject(let url):
                openButton("シラバスを開く") { open(url) }
            case .candidates(let list):
                openButton("シラバスを開く") { candidates = list; choosing = true }
                    .confirmationDialog("開く科目を選択", isPresented: $choosing, titleVisibility: .visible) {
                        ForEach(candidates) { candidate in
                            Button(candidate.name) { open(candidate.url) }
                        }
                    }
            case .needsData(let url):
                Group {
                    if let warning = syllabus.storedReadWarning { InlineWarning(verbatim: warning) }
                    else { Text("シラバスの科目データが未取得です。取得すると、この授業のシラバスを開けます。") }
                    if syllabus.failed, let message = syllabus.message, syllabus.storedReadWarning == nil { InlineWarning(verbatim: message) }
                }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("syllabus-needs-data")
                if syllabus.busy { LoadingRow(title: "取得中⋯") }
                Button("シラバスの科目データを取得") { Task { await syllabus.refresh(force: true) } }.disabled(syllabus.busy)
                openButton("科目一覧を開く") { open(url) }
            case .subjectList(let url):
                openButton("科目一覧を開く") { open(url) }
            }
        } header: {
            Text("シラバス")
        } footer: {
            if case .subjectList = destination {
                Text("この授業に当てはまる科目が見つからないため、学科の科目一覧を開きます。")
            }
        }
    }

    private func openButton(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: "book")
        }
        .accessibilityIdentifier("syllabus-open")
    }

    private func open(_ url: URL) {
        guard SyllabusLookup.allowed(url) else { openFailed = true; return }
        switch (LinkOpeningMode(rawValue: linkOpeningMode) ?? .inApp).destination(for: url) {
        case .inApp:
            safariPage = SafariPage(url: url)
        case .external:
            openURL(url) { accepted in
                if !accepted { DispatchQueue.main.async { openFailed = true } }
            }
        }
    }
}

/// A lesson's detail fields with its syllabus section (#253). The browser and the alert belong to the
/// single List, so each is presented once and the lesson's sheet stays open behind it.
struct LessonDetailList<Fields: View>: View {
    let subject: String
    let className: String
    let date: SchoolDate
    @ViewBuilder let fields: () -> Fields
    @State private var safariPage: SafariPage?
    @State private var openFailed = false

    var body: some View {
        List {
            fields()
            SyllabusOpenSection(subject: subject, className: className, date: date,
                                safariPage: $safariPage, openFailed: $openFailed)
        }
        .alert("シラバスを開けませんでした", isPresented: $openFailed) {
            Button("閉じる", role: .cancel) {}
        }
        .background(SafariPresenter(page: $safariPage))
    }
}
