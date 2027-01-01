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
    @State private var path = NavigationPath()

    private var scope: SyllabusScope {
        SyllabusScope(setting: departmentID, selectedClasses: selectedClasses, schoolYear: SchoolDate.today().schoolYear)
    }

    var body: some View {
        let scope = scope
        let library = syllabus.library(for: scope)
        let request = SearchRequest(query: LinkSearch.normalize(query), linksRevision: links.searchRevision,
                                    hiddenLinks: links.preferences.hiddenIDs, syllabusID: library?.id)
        NavigationStack(path: $path) {
            List {
                if request.query.isEmpty {
                    LearningEntries(scope: scope, selectedClasses: selectedClasses, hasSyllabus: library != nil,
                                    distributed: syllabus.distributed) { path.append($0) }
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
                    NavigationLink(value: entry) { SyllabusSubjectRow(entry: entry, showsGrade: true) }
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

/// What the tab shows before a search: one large button each, side by side in a single row without its own
/// background. They are buttons and not navigation links, because a row opens all the links it holds at once.
private struct LearningEntries: View {
    let scope: SyllabusScope
    let selectedClasses: String
    let hasSyllabus: Bool
    let distributed: Bool
    let open: (LearningView.Destination) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// The button beside "Links"; `nil` while no syllabus of this school year is distributed.
    private var first: LearningView.Destination? {
        if scope.isComplete { return hasSyllabus ? .syllabus : nil }
        return hasSyllabus || distributed ? .classes : nil
    }

    var body: some View {
        let first = first
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            if first == .syllabus {
                button(.syllabus, icon: "book") { Text("シラバス") }
                    .accessibilityIdentifier("learning-syllabus")
            } else if first == .classes {
                button(.classes, icon: "person.2") { classLabel }
                    .accessibilityIdentifier("learning-class")
            }
            button(.links, icon: "link") { Text("リンク") }
                .accessibilityIdentifier("learning-links")
        }
        // Each is as high as the higher one. Two do not spread over the whole width of an iPad; "Links" alone fills it.
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: first == nil ? .infinity : 640)
        .frame(maxWidth: .infinity)
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private func button(_ destination: LearningView.Destination, icon: String, @ViewBuilder label: () -> some View) -> some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        let content = label()
        return Button { open(destination) } label: {
            VStack(spacing: 10) {
                Image(systemName: icon).font(.title).foregroundStyle(.tint).accessibilityHidden(true)
                content
            }
            .multilineTextAlignment(.center)
            .padding(.vertical, 22)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
    }

    private var classLabel: some View {
        VStack(spacing: 6) {
            // The value moves below the name when both do not fit on one line.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { className }
                VStack(spacing: 2) { className }
            }
            if scope.needsAdditionalClass {
                Text("追加クラスで学科を選んでください").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var className: some View {
        Text("クラス")
        Text(verbatim: selectedClasses.isEmpty ? String(localized: "未選択") :
            TimetableDisplayText.classNames(selectedClasses.split(separator: "|").map(String.init)))
            .foregroundStyle(.secondary)
    }
}
