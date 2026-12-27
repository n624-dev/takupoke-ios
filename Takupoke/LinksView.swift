import SafariServices
import SwiftUI

private struct VisibleLinkCategory: Identifiable {
    let category: LinkCategory
    let items: [LinkItem]
    var id: String { category.id }
}

struct LinksView: View {
    private struct SearchRequest: Equatable {
        let query: String
        let revision: UUID
        let hidden: Set<String>
    }

    @ObservedObject var model: LinksModel
    @State private var safariPage: SafariPage?
    @State private var linkActionOwner = UUID()
    @State private var query = ""
    @State private var completedSearch: (request: SearchRequest, hits: [LinkSearch.Hit])?
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var listGeometry = LinkListGeometry(width: 0, verticalFold: false)

    /// #252: rows go into columns in a horizontally regular window; one column otherwise.
    private var columns: Int {
        AdaptiveLayout.linkColumns(horizontal: AdaptiveLayout.sizeClass(horizontalSizeClass),
                                   width: listGeometry.width, verticalFold: listGeometry.verticalFold)
    }

    private var visibleCategories: [VisibleLinkCategory] {
        model.categories.compactMap { category in
            let items = category.buttons.filter { $0.visible && !model.isHidden($0.id) }
            return items.isEmpty ? nil : VisibleLinkCategory(category: category, items: items)
        }
    }

    private var retryButton: some View {
        Button("再試行") { Task { await model.refresh(force: true) } }.disabled(model.busy)
    }

    var body: some View {
        let request = SearchRequest(query:LinkSearch.normalize(query),revision:model.searchRevision,
                                    hidden:model.preferences.hiddenIDs)
        NavigationStack {
            List {
                LinksPreferencesWarning(model: model)
                if model.acquired, let message = model.message {
                    Section {
                        InlineWarning(verbatim: message)
                        retryButton
                    }
                }
                if !model.acquired {
                    Section {
                        if model.busy || !model.ready && !model.failed { LoadingRow(title: "一覧を取得中⋯") }
                        else {
                            if let message = model.message { InlineWarning(verbatim: message) }
                            else { Text("一覧はまだ取得されていません。").foregroundStyle(.secondary) }
                            retryButton
                        }
                    }
                } else if request.query.isEmpty {
                    let categories = visibleCategories
                    ForEach(categories) { entry in
                        Section(entry.category.label) {
                            LinkColumns(items: entry.items, columns: columns) { item in
                                LinkRow(item: item, model: model, actionOwner: linkActionOwner) { safariPage = SafariPage(url: $0) }.equatable()
                            }
                        }
                    }
                    if categories.isEmpty {
                        Section { Text("表示できるリンクがありません。").foregroundStyle(.secondary) }
                    }
                    if model.needsSchoolNetwork || model.campusUnavailable {
                        let hint: LocalizedStringKey = model.needsSchoolNetwork
                            ? "学内ネットワークに接続すると、学内限定のリンクも表示されます。" : "学内限定のリンクを取得できませんでした。"
                        Section {
                            Text(hint)
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                } else {
                    Section("検索結果") {
                        if let completedSearch, completedSearch.request == request {
                            if completedSearch.hits.isEmpty {
                                Text("該当するリンクがありません。").foregroundStyle(.secondary)
                            } else {
                                LinkColumns(items: completedSearch.hits, columns: columns) { hit in
                                    LinkRow(item: hit.item, subtitle: hit.category, model: model, actionOwner: linkActionOwner) {
                                        safariPage = SafariPage(url: $0)
                                    }.equatable()
                                }
                            }
                        } else {
                            ProgressView("検索中⋯")
                        }
                    }
                }
            }
            .onGeometryChange(for: LinkListGeometry.self) { proxy in
                LinkListGeometry(width: proxy.size.width, verticalFold:
                    AdaptiveLayout.verticalFold(AdaptiveLayout.activeFold(in: proxy), width: proxy.size.width) != nil)
            } action: { listGeometry = $0 }
            .navigationTitle("一覧")
            .searchable(text: $query, prompt: "リンクを検索")
            .task(id:request) {
                guard !request.query.isEmpty else { completedSearch = nil; return }
                guard completedSearch?.request != request else { return }
                guard let hits = await model.search(normalizedQuery:request.query,revision:request.revision,excluding:request.hidden),
                      !Task.isCancelled else { return }
                completedSearch = (request, hits)
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    NavigationLink {
                        HiddenLinksView(model: model)
                    } label: {
                        Image(systemName: "eye.slash")
                    }
                    .accessibilityLabel("非表示のリンク")
                }
            }
            .fullScreenCover(item: $safariPage) { page in
                SafariLinkView(url: page.url) { safariPage = nil }
                    .ignoresSafeArea()
            }
        }
    }
}

private struct LinkListGeometry: Equatable {
    let width: CGFloat
    let verticalFold: Bool
}

/// Link rows laid out in `columns` equal columns (#252). One column keeps the plain list rows.
private struct LinkColumns<Item: Identifiable, Row: View>: View {
    let items: [Item]
    let columns: Int
    @ViewBuilder let row: (Item) -> Row

    var body: some View {
        if columns <= 1 {
            ForEach(items) { item in row(item) }
        } else {
            ForEach(Array(stride(from: 0, to: items.count, by: columns)), id: \.self) { start in
                let slice = items[start..<min(start + columns, items.count)]
                HStack(alignment: .top, spacing: 20) {
                    ForEach(slice) { item in
                        row(item).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    ForEach(slice.count..<columns, id: \.self) { _ in
                        Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
                    }
                }
                .environment(\.linkRowSwipeEnabled, false)
            }
        }
    }
}

private struct HiddenLinksView: View {
    @ObservedObject var model: LinksModel

    private var hidden: [LinkItem] {
        model.categories.flatMap(\.buttons)
            .filter { $0.visible && model.isHidden($0.id) }
    }

    var body: some View {
        List {
            if hidden.isEmpty {
                Text("非表示のリンクはありません。").foregroundStyle(.secondary)
            } else {
                ForEach(hidden) { item in
                    HStack {
                        Text(item.label)
                        Spacer()
                        Button("再表示") { model.restore(item.id) }
                            .disabled(!model.preferencesReady)
                    }
                }
            }
        }
        .navigationTitle("非表示のリンク")
    }
}

struct LinksPreferencesWarning: View {
    @ObservedObject var model: LinksModel
    var body: some View {
        if let message = model.preferencesError {
            Section("一覧の個人設定") {
                InlineWarning(verbatim: message)
                Button("一覧の個人設定を再読み込み") { model.reloadPreferences() }
            }
        }
    }
}
