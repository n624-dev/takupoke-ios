import SwiftUI

private enum LinkPalette {
    static let names: [(id: String, label: LocalizedStringKey)] = [
        ("sky", "スカイ"), ("blue", "ブルー"), ("emerald", "エメラルド"),
        ("green", "グリーン"), ("amber", "アンバー"), ("yellow", "イエロー"),
        ("orange", "オレンジ"), ("rose", "ローズ"), ("red", "レッド"),
        ("indigo", "インディゴ"), ("purple", "パープル"), ("pink", "ピンク"),
        ("teal", "ティール"), ("slate", "スレート"), ("gray", "グレー")
    ]

    static func color(_ id: String) -> Color {
        switch id {
        case "sky": return Color(red: 0.08, green: 0.65, blue: 0.91)
        case "blue": return .blue
        case "emerald": return Color(red: 0.02, green: 0.64, blue: 0.43)
        case "green": return .green
        case "amber": return Color(red: 0.85, green: 0.50, blue: 0.03)
        case "yellow": return .yellow
        case "orange": return .orange
        case "rose": return Color(red: 0.88, green: 0.25, blue: 0.38)
        case "red": return .red
        case "indigo": return .indigo
        case "purple": return .purple
        case "pink": return .pink
        case "teal": return .teal
        case "slate": return Color(red: 0.38, green: 0.44, blue: 0.54)
        default: return .gray
        }
    }
}

/// #252: several link rows share one list row in the multi-column layout, where a swipe would act on the
/// whole list row rather than the link under the finger. Those rows keep only the long-press menu.
private struct LinkRowSwipeEnabledKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    var linkRowSwipeEnabled: Bool {
        get { self[LinkRowSwipeEnabledKey.self] }
        set { self[LinkRowSwipeEnabledKey.self] = newValue }
    }
}

struct LinkRow: View, Equatable {
    let item: LinkItem
    var subtitle: String? = nil
    let model: LinksModel
    let presentation: LinkRowPresentation
    let openInApp: (URL) -> Void
    @AppStorage("linkOpeningMode") private var linkOpeningMode = LinkOpeningMode.inApp.rawValue
    @AppStorage(SyllabusLinkPolicy.storageKey) private var syllabusDepartmentID = ""
    @Environment(\.openURL) private var openURL
    @Environment(\.linkRowSwipeEnabled) private var swipeEnabled
    @State private var openFailed = false

    @MainActor init(item:LinkItem,subtitle:String? = nil,model:LinksModel,actionOwner:UUID,
                    openInApp:@escaping (URL) -> Void) {
        self.item = item; self.subtitle = subtitle; self.model = model; self.openInApp = openInApp
        presentation = LinkRowPresentation(item:item,subtitle:subtitle,preferencesReady:model.preferencesReady,
            favorite:model.isFavorite(item.id),color:model.color(for:item),
            hasColorOverride:model.preferences.colorOverrides[item.id] != nil,actionOwner:actionOwner)
    }
    nonisolated static func == (lhs:Self,rhs:Self) -> Bool {
        lhs.presentation == rhs.presentation && lhs.model === rhs.model
    }

    private var preferredMode: LinkOpeningMode {
        LinkOpeningMode(rawValue: linkOpeningMode) ?? .inApp
    }

    private func open(opposite: Bool = false) {
        guard let original = item.url else { openFailed = true; return }
        let url = SyllabusLinkPolicy.resolve(item: item, original: original,
            departmentID: syllabusDepartmentID, year: SchoolDate.today().year)
        switch preferredMode.destination(for: url, opposite: opposite) {
        case .inApp:
            openInApp(url)
        case .external:
            openURL(url) { accepted in
                if !accepted { DispatchQueue.main.async { openFailed = true } }
            }
        }
    }

    var body: some View {
        Menu {
            if item.url?.scheme?.lowercased() == "https" {
                let title: LocalizedStringKey = preferredMode == .external ? "アプリ内で開く" : "デフォルトのブラウザで開く"
                Button {
                    open(opposite: true)
                } label: {
                    Label(title,
                          systemImage: preferredMode == .external ? "safari" : "arrow.up.right.square")
                }
            }
            if presentation.preferencesReady {
                let title: LocalizedStringKey = presentation.favorite ? "お気に入りを解除" : "お気に入りに追加"
                Button {
                    model.toggleFavorite(item.id)
                } label: {
                    Label(title,
                          systemImage: presentation.favorite ? "star.slash" : "star")
                }
                Menu {
                    ForEach(LinkPalette.names.indices, id: \.self) { index in
                        let entry = LinkPalette.names[index]
                        Button(entry.label) { model.setColor(entry.id, for: item.id) }
                    }
                    if presentation.hasColorOverride {
                        Button("既定色に戻す") { model.setColor(nil, for: item.id) }
                    }
                } label: {
                    Label("色を変更", systemImage: "paintpalette")
                }
                Button(role: .destructive) { model.hide(item.id) } label: {
                    Label("非表示", systemImage: "eye.slash")
                }
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "link")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(LinkPalette.color(presentation.color), in: RoundedRectangle(cornerRadius: 9))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.label).foregroundStyle(.primary)
                    if let note = item.note { Text(note).font(.caption).foregroundStyle(.secondary) }
                    if let subtitle { Text(subtitle).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 4)
                if presentation.favorite {
                    Image(systemName: "star.fill").foregroundStyle(.yellow).accessibilityLabel("お気に入り")
                }
                Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        } primaryAction: {
            open()
        }
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .contentShape(.interaction, Rectangle())
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if presentation.preferencesReady && swipeEnabled {
                let title: LocalizedStringKey = presentation.favorite ? "解除" : "お気に入り"
                Button(role: .destructive) { model.hide(item.id) } label: {
                    Label("非表示", systemImage: "eye.slash")
                }
                Button {
                    model.toggleFavorite(item.id)
                } label: {
                    Label(title,
                          systemImage: presentation.favorite ? "star.slash" : "star")
                }
                .tint(.yellow)
            }
        }
        .alert("リンクを開けませんでした", isPresented: $openFailed) {
            Button("閉じる", role: .cancel) {}
        } message: {
            Text("対応するアプリが入っているか確認してください。")
        }
    }
}
