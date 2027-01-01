import SwiftUI

/// Leads from a lesson to its subject in the syllabus (#253). Without syllabus data it shows nothing.
/// A Section is flattened into List rows, so it holds no browser, alert or page: with the cover on the
/// Section, 0.1.638 closed the browser at once together with the lesson's sheet. `LessonDetailList` presents them.
private struct SyllabusOpenSection: View {
    let destination: SyllabusDestination
    let show: (SyllabusEntry) -> Void
    let openList: (URL) -> Void
    @State private var choosing = false

    var body: some View {
        Section {
            switch destination {
            case .subject(let entry):
                openButton("シラバスを開く", showsPage: true) { show(entry) }
            case .candidates(let list):
                openButton("シラバスを開く", showsPage: true) { choosing = true }
                    .confirmationDialog("開く科目を選択", isPresented: $choosing, titleVisibility: .visible) {
                        ForEach(list) { candidate in
                            Button(candidate.name) { show(candidate.entry) }
                        }
                    }
            case .subjectList(let url):
                openButton("科目一覧を開く") { openList(url) }
            }
        } header: {
            Text("シラバス")
        } footer: {
            if case .subjectList = destination {
                Text("この授業に当てはまる科目が見つからないため、学科の科目一覧を開きます。")
            }
        }
    }

    private func openButton(_ title: LocalizedStringKey, showsPage: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            if showsPage {
                HStack {
                    Label { Text(title).foregroundStyle(Color.primary) } icon: { Image(systemName: "book") }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.forward").font(.footnote.bold()).foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
            } else {
                Label(title, systemImage: "book")
            }
        }
        .accessibilityIdentifier("syllabus-open")
    }
}

/// A lesson's detail fields with its syllabus section (#253). The subject's page, the browser and the alert
/// belong to the single List, so each is presented once and the lesson stays open behind it.
struct LessonDetailList<Fields: View>: View {
    let selectionID: UUID
    let subject: String
    let className: String
    let date: SchoolDate
    @ViewBuilder let fields: () -> Fields
    @EnvironmentObject private var syllabus: SyllabusDepartmentModel
    @AppStorage(SyllabusLinkPolicy.storageKey) private var departmentID = ""
    @AppStorage("timetableSelectedClasses") private var selectedClasses = ""
    @AppStorage("linkOpeningMode") private var linkOpeningMode = LinkOpeningMode.inApp.rawValue
    @Environment(\.openURL) private var openURL
    @State private var shown: SyllabusEntry?
    @State private var safariPage: SafariPage?
    @State private var openFailed = false

    private var destination: SyllabusDestination? {
        let scope = SyllabusScope(setting: departmentID, selectedClasses: selectedClasses, schoolYear: date.schoolYear)
        return syllabus.library(for: scope).map {
            SyllabusLookup.destination(subject: subject, className: className, library: $0)
        }
    }

    var body: some View {
        List {
            fields()
            if let destination {
                SyllabusOpenSection(destination: destination, show: { shown = $0 }, openList: open)
            }
        }
        .navigationDestination(item: $shown) { SyllabusSubjectView(entry: $0) }
        // The side pane keeps this list when another lesson is chosen beside it.
        .onChange(of: selectionID) { _, _ in shown = nil }
        .alert("シラバスを開けませんでした", isPresented: $openFailed) {
            Button("閉じる", role: .cancel) {}
        }
        .background(SafariPresenter(page: $safariPage))
    }

    private func open(_ url: URL) {
        guard SyllabusLookup.allowed(url) else { openFailed = true; return }
        SyllabusText.open(url, mode: linkOpeningMode, openURL: openURL, page: $safariPage, failed: $openFailed)
    }
}
