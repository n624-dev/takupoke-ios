import SwiftUI
import UniformTypeIdentifiers

/// What the settings page shows while a calendar is added. The page holds it, because a section's own sheet
/// would belong to each of its rows.
struct RegisteredCalendarAdding {
    struct FileRequest: Identifiable { let id = UUID() }

    var showsAddress = false
    var fileRequest: FileRequest?
    var readsFile = false
    var fileError: String?
}

extension View {
    func addsRegisteredCalendars(_ adding: Binding<RegisteredCalendarAdding>, to model: RegisteredCalendarsModel) -> some View {
        sheet(isPresented: adding.showsAddress) { NavigationStack { RegisteredCalendarAddressView(model: model) } }
            .background(
                MaterialDocumentPicker(item: adding.fileRequest, requestID: adding.wrappedValue.fileRequest?.id,
                    type: { _ in UTType(filenameExtension: "ics") ?? .calendarEvent },
                    instruction: { _ in String(localized: "カレンダーのファイル（.ics）を選んでください。", comment: "Instruction above the file picker.") },
                    selected: { _, selection in
                        adding.wrappedValue.readsFile = true
                        adding.wrappedValue.fileError = nil
                        Task {
                            let failure = await model.add(selection)
                            adding.wrappedValue.fileError = failure
                            adding.wrappedValue.readsFile = false
                        }
                    })
                    .allowsHitTesting(false)
            )
    }
}

/// 設定 → 個人予定 → URL・ファイルのカレンダー (#265).
struct RegisteredCalendarsSection: View {
    @ObservedObject var model: RegisteredCalendarsModel
    @Binding var adding: RegisteredCalendarAdding
    @State private var confirmsReset = false

    var body: some View {
        Section {
            if model.state.failed {
                InlineWarning("登録したカレンダーを読み取れません。登録は変更していません。")
                Button("再試行") { Task { await model.activate() } }
                Button("登録を初期化", role: .destructive) { confirmsReset = true }
                    .confirmationDialog("登録を初期化しますか？", isPresented: $confirmsReset, titleVisibility: .visible) {
                        Button("初期化", role: .destructive) { Task { await model.reset() } }
                    } message: {
                        Text("登録したカレンダーと、読み取った予定をこの端末から削除します。元のカレンダーは変わりません。")
                    }
            } else {
                ForEach(model.state.calendars) { calendar in
                    NavigationLink { RegisteredCalendarView(id: calendar.id, model: model) } label: { row(calendar) }
                        .accessibilityIdentifier("registered-calendar-\(calendar.name)")
                }
                Button("URLで追加", systemImage: "link") { adding.showsAddress = true }
                    .accessibilityIdentifier("registered-calendar-add-address")
                Button("ファイルを追加", systemImage: "doc") { adding.fileRequest = .init() }
                    .disabled(adding.readsFile)
                    .accessibilityIdentifier("registered-calendar-add-file")
                if adding.readsFile { LoadingRow(title: "カレンダーを読み取っています。") }
                if let fileError = adding.fileError { InlineWarning(verbatim: fileError) }
                if model.showsAny {
                    Button("今すぐ更新", systemImage: "arrow.clockwise") { Task { await model.refresh(force: true) } }
                        .disabled(!model.updating.isEmpty)
                        .accessibilityIdentifier("registered-calendar-refresh")
                }
                if model.saveFailed { InlineWarning("変更を保存できませんでした。もう一度お試しください。") }
                if model.state.cleanupFailed { InlineWarning("削除したカレンダーのデータの一部が、この端末に残っています。次にアプリを開いたときに、もう一度削除します。") }
            }
        } header: {
            Text("URL・ファイルのカレンダー")
        } footer: {
            Text("カレンダーの共有URLや.icsファイルを追加すると、端末のカレンダーと連携しなくても予定を表示できます。アプリを開いている間は、約15分ごとに読み直します。")
        }
    }

    private func row(_ calendar: RegisteredCalendar) -> some View {
        let status = model.state.statuses[calendar.id]
        return HStack(spacing: 12) {
            Image(systemName: calendar.shown ? "circle.fill" : "circle")
                .font(.caption)
                .foregroundStyle(PersonalEventStyle.color(RegisteredCalendar.color(calendar.color) ?? status?.ownColor))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: calendar.name)
                Text(verbatim: calendar.source).font(.subheadline).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                RegisteredCalendarState(calendar: calendar, status: status, updating: model.updating.contains(calendar.id))
                    .font(.subheadline)
            }
        }
    }
}

/// One line about the last reading.
private struct RegisteredCalendarState: View {
    let calendar: RegisteredCalendar
    let status: RegisteredCalendarLibrary.Status?
    let updating: Bool

    var body: some View {
        if !calendar.shown {
            Text("表示しない").foregroundStyle(.secondary)
        } else if updating {
            Text("更新中…").foregroundStyle(.secondary)
        } else if status?.failure != nil {
            Text("更新できませんでした").foregroundStyle(.orange)
        } else if let date = status?.updatedAt {
            Text(verbatim: String(localized: "\(JapaneseDateDisplay.dateTime(date))に更新", comment: "When a registered calendar was last read. The argument is a date and time."))
                .foregroundStyle(.secondary)
        } else {
            Text("未取得").foregroundStyle(.secondary)
        }
    }
}

/// Adds a calendar by its shared address. The address is not shown again afterwards.
private struct RegisteredCalendarAddressView: View {
    @ObservedObject var model: RegisteredCalendarsModel
    @Environment(\.dismiss) private var dismiss
    @State private var address = ""
    @State private var name = ""
    @State private var error: String?
    @State private var adding: Task<Void, Never>?

    var body: some View {
        Form {
            Section {
                TextField("https://…", text: $address)
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityLabel(Text("カレンダーの共有URL（iCal形式）"))
                    .accessibilityIdentifier("registered-calendar-address")
                TextField("名前（空欄ならカレンダーの名前）", text: $name)
                    .accessibilityIdentifier("registered-calendar-name")
                if adding != nil { LoadingRow(title: "カレンダーを読み取っています。") }
                if let error { InlineWarning(verbatim: error).accessibilityIdentifier("registered-calendar-error") }
            } header: {
                Text("カレンダーの共有URL（iCal形式）")
            } footer: {
                Text("このURLを知っている人は、誰でも予定を見られます。ほかの人に渡さないでください。URLはこの端末のキーチェーンに保存し、追加したあとは表示しません。")
            }
            .disabled(adding != nil)
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Googleカレンダー")
                    Text("パソコンのブラウザで、カレンダーの「設定と共有」→「カレンダーの統合」にある「iCal形式の非公開URL」をコピーします。").font(.subheadline).foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Outlook")
                    Text("Web版の「設定」→「予定表」→「共有予定表」の「予定表を公開する」で公開し、ICSのリンクをコピーします。").font(.subheadline).foregroundStyle(.secondary)
                }
            } header: {
                Text("URLの調べ方")
            } footer: {
                Text("学校や職場のアカウントでは、管理者の設定で使えないことがあります。")
            }
        }
        .navigationTitle("URLで追加")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("キャンセル") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("追加", action: add)
                    .disabled(adding != nil || address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("registered-calendar-add")
            }
        }
        .onDisappear { adding?.cancel() }
    }

    private func add() {
        error = nil
        adding = Task {
            let failure = await model.add(address: address, name: name)
            adding = nil
            guard !Task.isCancelled else { return }
            if let failure { error = failure } else { dismiss() }
        }
    }
}

/// The settings of one registered calendar.
private struct RegisteredCalendarView: View {
    let id: UUID
    @ObservedObject var model: RegisteredCalendarsModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var confirmsRemoval = false
    @FocusState private var editsName: Bool

    var body: some View {
        List {
            if let calendar = model.state.calendars.first(where: { $0.id == id }) {
                let status = model.state.statuses[id]
                Section {
                    Toggle("このカレンダーを表示", isOn: Binding(get: { calendar.shown }, set: { shown in Task { await model.show(id, shown) } }))
                        .accessibilityIdentifier("registered-calendar-shown")
                    LabeledContent("名前") {
                        TextField("名前", text: $name)
                            .multilineTextAlignment(.trailing)
                            .focused($editsName)
                            .onSubmit { rename(calendar) }
                            .accessibilityIdentifier("registered-calendar-rename")
                    }
                    Picker("色", selection: Binding(get: { calendar.color }, set: { color in Task { await model.recolor(id, color) } })) {
                        if status?.ownColor != nil || calendar.color == RegisteredCalendar.ownColor {
                            Text("カレンダーの色").tag(RegisteredCalendar.ownColor)
                        }
                        ForEach(RegisteredCalendar.colors, id: \.key) { color in Text(Self.label(color.key)).tag(color.key) }
                    }
                    .pickerStyle(.menu)
                    .accessibilityIdentifier("registered-calendar-color")
                    if model.saveFailed { InlineWarning("変更を保存できませんでした。もう一度お試しください。") }
                }
                Section {
                    LabeledContent {
                        Text(verbatim: calendar.source).textSelection(.enabled)
                    } label: {
                        if calendar.isFile { Text("ファイル名") } else { Text("取得元のサービス") }
                    }
                    LabeledContent("最終更新") {
                        if let date = status?.updatedAt { Text(verbatim: JapaneseDateDisplay.dateTime(date)) } else { Text("未取得") }
                    }
                    if model.updating.contains(id) { LoadingRow(title: "更新中…") }
                    else if calendar.shown, let failure = status?.failure { InlineWarning(verbatim: failure) }
                    if let count = status?.unreadable, count > 0 {
                        InlineWarning(verbatim: String(localized: "\(count)件は、日時または繰り返しの形式を読み取れませんでした。繰り返しだけを読み取れない予定は、初回だけを表示します。", comment: "Warning about events of a registered calendar. The argument is their number."))
                    }
                    if calendar.shown {
                        Button("今すぐ更新", systemImage: "arrow.clockwise") { Task { await model.refresh(force: true) } }
                            .disabled(!model.updating.isEmpty)
                    }
                }
                Section {
                    Button("このカレンダーを削除", role: .destructive) { confirmsRemoval = true }
                        .accessibilityIdentifier("registered-calendar-remove")
                        .confirmationDialog("カレンダーを削除しますか？", isPresented: $confirmsRemoval, titleVisibility: .visible) {
                            Button("削除", role: .destructive) { Task { await model.remove(id) } }
                        } message: {
                            Text("登録と、読み取った予定をこの端末から削除します。元のカレンダーは変わりません。")
                        }
                }
                .onChange(of: editsName) { _, editing in if !editing { rename(calendar) } }
            }
        }
        .navigationTitle("カレンダーの設定")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { name = model.state.calendars.first { $0.id == id }?.name ?? "" }
        .onChange(of: model.state.calendars.contains { $0.id == id }) { _, exists in if !exists { dismiss() } }
    }

    private func rename(_ calendar: RegisteredCalendar) {
        guard let changed = RegisteredCalendar.name(name) else { name = calendar.name; return }
        name = changed
        guard changed != calendar.name else { return }
        Task {
            await model.rename(id, changed)
            // The saved name can be shorter: it holds no address of the calendar.
            if !model.saveFailed, !editsName, let saved = model.state.calendars.first(where: { $0.id == id })?.name { name = saved }
        }
    }

    private static func label(_ key: String) -> LocalizedStringKey {
        switch key {
        case "teal": return "青緑"
        case "blue": return "青"
        case "purple": return "紫"
        case "pink": return "ピンク"
        case "orange": return "オレンジ"
        case "green": return "緑"
        case "yellow": return "黄色"
        default: return "赤"
        }
    }
}

/// Tells in the day's list why an event can be missing or out of date.
struct RegisteredCalendarNotes: View {
    @ObservedObject var model: RegisteredCalendarsModel
    let complete: Bool

    var body: some View {
        if !model.failures.isEmpty || !complete {
            Section {
                ForEach(model.failures) { calendar in
                    InlineWarning(verbatim: String(localized: "「\(calendar.name)」を更新できませんでした。前に読み取った予定を表示しています。", comment: "Warning in the list of a day's personal events. The argument is a calendar's name."))
                }
                if !complete { InlineWarning("予定が多すぎるため、一部を表示していません。") }
            }
        }
    }
}
