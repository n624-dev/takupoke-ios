import SwiftUI

/// The Learning tab: the syllabus, the links, and one search over both. Without syllabus data it is
/// the links alone, and nothing says so.
struct LearningView: View {
    enum Destination: Hashable { case syllabus, classes, links }

    private struct SearchRequest: Equatable {
        let query: String
        let linksRevision: UUID
        let hiddenLinks: Set<String>
        let syllabusID: String?
    }

    private struct SearchResult {
        let request: SearchRequest
        let subjects: [SyllabusEntry]
        let links: [LinkSearch.Hit]
    }

    @ObservedObject var links: LinksModel
    @EnvironmentObject private var syllabus: SyllabusDepartmentModel
    @AppStorage(SyllabusLinkPolicy.storageKey) private var departmentID = ""
    @AppStorage("timetableSelectedClasses") private var selectedClasses = ""
    @State private var query = ""
    @State private var result: SearchResult?
    @State private var safariPage: SafariPage?
    @State private var linkActionOwner = UUID()

    private var scope: SyllabusScope {
        SyllabusScope(setting: departmentID, selectedClasses: selectedClasses, schoolYear: SchoolDate.today().schoolYear)
    }

    var body: some View {
        let scope = scope
        let library = syllabus.library(for: scope)
        let request = SearchRequest(query: LinkSearch.normalize(query), linksRevision: links.searchRevision,
                                    hiddenLinks: links.preferences.hiddenIDs, syllabusID: library?.id)
        NavigationStack {
            List {
                if request.query.isEmpty {
                    LearningEntries(scope: scope, selectedClasses: selectedClasses, hasSyllabus: library != nil,
                                    distributed: syllabus.distributed)
                } else if let result, result.request == request {
                    results(result)
                } else {
                    ProgressView("検索中⋯")
                }
            }
            .navigationTitle("学習")
            .searchable(text: $query, prompt: library == nil ? Text("リンクを検索") : Text("科目・リンクを検索"))
            .task(id: request) { await search(request, in: library) }
            .navigationDestination(for: Destination.self) { destination in
                switch destination {
                case .syllabus: SyllabusView()
                case .classes: TimetablePrimaryClassSelection(classes: TimetableSchedule.selectableClasses, value: $selectedClasses)
                case .links: LinksView(model: links)
                }
            }
            .navigationDestination(for: SyllabusEntry.self) { SyllabusSubjectView(entry: $0) }
            .background(SafariPresenter(page: $safariPage))
        }
    }

    @ViewBuilder private func results(_ result: SearchResult) -> some View {
        if !result.subjects.isEmpty {
            Section("科目") {
                ForEach(result.subjects) { entry in
                    NavigationLink(value: entry) { SyllabusSubjectRow(subject: entry.subject, showsGrade: true) }
                }
            }
        }
        if !result.links.isEmpty {
            Section("リンク") {
                ForEach(result.links) { hit in
                    LinkRow(item: hit.item, subtitle: hit.category, model: links, actionOwner: linkActionOwner) {
                        safariPage = SafariPage(url: $0)
                    }.equatable()
                }
            }
        }
        if result.subjects.isEmpty, result.links.isEmpty {
            Text("見つかりませんでした。").foregroundStyle(.secondary)
        }
    }

    private func search(_ request: SearchRequest, in library: SyllabusLibrary?) async {
        guard !request.query.isEmpty else { result = nil; return }
        guard result?.request != request else { return }
        async let foundLinks = links.search(normalizedQuery: request.query, revision: request.linksRevision, excluding: request.hiddenLinks)
        var subjects = [SyllabusEntry]()
        if let library {
            guard let found = await syllabus.search(normalizedQuery: request.query, in: library) else { return }
            subjects = found
        }
        guard let hits = await foundLinks, !Task.isCancelled else { return }
        result = SearchResult(request: request, subjects: subjects, links: hits)
    }
}

/// What the tab shows before a search. Only the arrangement of its entries belongs here.
private struct LearningEntries: View {
    let scope: SyllabusScope
    let selectedClasses: String
    let hasSyllabus: Bool
    let distributed: Bool

    var body: some View {
        if hasSyllabus, scope.isComplete {
            NavigationLink(value: LearningView.Destination.syllabus) { Label("シラバス", systemImage: "book") }
                .accessibilityIdentifier("learning-syllabus")
        } else if !scope.isComplete, hasSyllabus || distributed {
            NavigationLink(value: LearningView.Destination.classes) { classLabel }
                .accessibilityIdentifier("learning-class")
        }
        NavigationLink(value: LearningView.Destination.links) { Label("リンク", systemImage: "link") }
            .accessibilityIdentifier("learning-links")
    }

    private var classLabel: some View {
        Label {
            VStack(alignment: .leading, spacing: 4) {
                LabeledContent("クラス", value: selectedClasses.isEmpty ? String(localized: "未選択") :
                    TimetableDisplayText.classNames(selectedClasses.split(separator: "|").map(String.init)))
                if scope.needsAdditionalClass {
                    Text("追加クラスで学科を選んでください").font(.footnote).foregroundStyle(.secondary)
                }
            }
        } icon: {
            Image(systemName: "person.2")
        }
    }
}
