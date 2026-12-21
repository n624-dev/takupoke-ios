import SwiftUI

/// Opens the syllabus page of a lesson (#253). Uses the distributed syllabus data and the
/// syllabus department chosen in Settings; falls back to the subject list when no subject matches.
struct SyllabusOpenSection: View {
    let subject: String
    let className: String
    let date: SchoolDate
    @EnvironmentObject private var syllabus: SyllabusModel
    @AppStorage(SyllabusLinkPolicy.storageKey) private var departmentID = ""
    @AppStorage("linkOpeningMode") private var linkOpeningMode = LinkOpeningMode.inApp.rawValue
    @Environment(\.openURL) private var openURL
    @State private var safariPage: SafariPage?
    @State private var candidates: [SyllabusDestination.Candidate] = []
    @State private var choosing = false
    @State private var openFailed = false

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
        .confirmationDialog("開く科目を選択", isPresented: $choosing, titleVisibility: .visible) {
            ForEach(candidates) { candidate in
                Button(candidate.name) { open(candidate.url) }
            }
        }
        .alert("シラバスを開けませんでした", isPresented: $openFailed) {
            Button("閉じる", role: .cancel) {}
        }
        .fullScreenCover(item: $safariPage) { page in
            SafariLinkView(url: page.url) { safariPage = nil }
                .ignoresSafeArea()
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
