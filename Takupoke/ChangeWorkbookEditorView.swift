import SwiftUI

extension ChangeEditTable {
    /// A heading can be left empty; the column still needs a name. A new layout already holds that name in Japanese.
    func heading(_ column: Int) -> String {
        Self.label(headers[column], column: column)
    }

    static func label(_ heading: String?, column: Int) -> String {
        guard let heading, !heading.isEmpty else { return String(localized: "列\(column + 1)") }
        return shown(heading, column: column)
    }

    /// Generated names stay Japanese in saved layouts, so only their display is translated.
    private static func generated(_ column: Int) -> String { ChangeNormalizer.generatedHeading(column) }

    static func shown(_ heading: String, column: Int) -> String {
        heading == generated(column) ? label(nil, column: column) : heading
    }

    static func saved(_ heading: String, column: Int) -> String {
        heading == label(nil, column: column) ? generated(column) : heading
    }
}

struct ChangeWorkbookEditorView: View {
    @ObservedObject var model: MaterialsModel
    @ObservedObject var mappings: MappingModel
    let preview: ChangePreview
    @State private var view: ChangeWorkbookReview
    @State private var edits: [Int: ChangeRowEdit]
    @State private var issues: [Int: [ChangeParseError]] = [:]
    @State private var groups: [ChangeIssueGroup] = []
    private enum Page: Hashable { case edited, all, preview }
    // A verification result can update the group links while a row is open.
    @State private var path = NavigationPath()
    @State private var suggestions: ChangeIssueGroup?
    @State private var savedGroups: [ChangeIssueGroup] = []
    @State private var confirming = false
    @State private var viable = false
    @State private var recordCount: Int?
    @State private var pendingTargetRows = 0
    @State private var error: String?
    @State private var headerNumber: String
    @State private var verificationTask: Task<Void, Never>?
    @State private var verifiedInput: VerificationInput?
    /// Set from applying or reloading until that operation ends; what is entered meanwhile would be lost.
    @State private var submitted = false
    @Environment(\.dismiss) private var dismiss

    private struct VerificationInput: Equatable {
        let document: UUID
        let headers: [String]
        let edits: [Int: ChangeRowEdit]
        let conflicts: Set<Int>
        let requiresLayoutConfirmation: Bool
    }

    private var verificationInput: VerificationInput {
        .init(document: view.id, headers: view.table.headers, edits: edits, conflicts: view.conflicts,
              requiresLayoutConfirmation: view.requiresLayoutConfirmation)
    }

    private var canApply: Bool {
        viable && verifiedInput == verificationInput && !view.requiresLayoutConfirmation
    }

    private var locked: Bool { submitted && model.busy }

    init(model: MaterialsModel, mappings: MappingModel, preview: ChangePreview, initial: ChangeWorkbookReview) {
        self.model = model
        self.mappings = mappings
        self.preview = preview
        _view = State(initialValue: initial)
        _edits = State(initialValue: initial.edits)
        _headerNumber = State(initialValue: String(initial.layout.headerRow))
    }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                let pending = Set(issues.keys).union(view.conflicts)
                Section {
                    if let analysis = model.state.changeAnalysis {
                        if analysis.isPartial {
                            Text(analysis.records.isEmpty ? "対象クラスを確認中です。" : "確認できた範囲は反映済みです。")
                        } else {
                            Text("前回の正常結果を表示中です。")
                        }
                    }
                    Text("修正は「反映する」を押すまで時間割に反映されません。")
                    if !pending.isEmpty {
                        Text("あと\(pending.count)行の確認が必要です。").font(.headline)
                            .accessibilityIdentifier("change-pending-row-count")
                    }
                }
                Section {
                    if let message = error ?? model.changeFailureMessage ?? model.changePreviewActionFailure(preview) {
                        InlineWarning(verbatim: message)
                            .accessibilityIdentifier("change-review-operation-warning")
                    }
                    if model.busy {
                        LoadingRow(title: model.cancellationRequested ? "中止して処理の終了を待っています⋯" : "資料を確認中⋯",
                                   cancel: model.cancellationRequested ? nil : { model.cancelCurrentOperation() })
                    }
                    if view.requiresLayoutConfirmation {
                        Text("対象シートと見出しを確認してください。").font(.callout)
                    }
                    DisclosureGroup("シート・見出しの設定", isExpanded: layoutExpanded) {
                        if view.sheets.count > 1 {
                            Picker("対象シート", selection: Binding(get: { view.table.sheet }, set: { sheet in
                                if sheet != view.table.sheet { reload(sheet: sheet) }
                            })) {
                                ForEach(view.sheets, id: \.self) { Text($0).tag($0) }
                            }
                        } else { LabeledContent("シート", value: view.table.sheet) }
                        TextField("見出しの行番号", text: $headerNumber).keyboardType(.numberPad)
                        Button("指定した行を見出しにする") {
                            // Reading the same heading again would only discard the corrections.
                            if let number = Int(headerNumber), number != view.layout.headerRow { reload(sheet: view.table.sheet, headerRow: number) }
                        }
                        ForEach(view.table.headers.indices, id: \.self) { column in
                            let original = view.layout.original.indices.contains(column) ? view.layout.original[column] : ""
                            TextField(original.isEmpty ? "列\(column + 1)の項目名" : "列\(column + 1)（\(original)）",
                                      text: headerText(column))
                                .textFieldStyle(.roundedBorder)
                        }
                        if view.requiresLayoutConfirmation {
                            Button("このシートと見出しを使う") {
                                view.layout.headers = view.table.headers
                                view.requiresLayoutConfirmation = false
                                verify()
                            }
                        }
                    }
                    .disabled(locked)
                }
                if !pending.isEmpty {
                    Section("確認が必要な行（\(pending.count)行）") {
                        ForEach(groups) { group in
                            NavigationLink(value: group) {
                                VStack(alignment: .leading) {
                                    Text(groupTitle(group))
                                    Text("\(group.rows.count)行　\(ChangeReviewGroup.rangeLabel(group.rows))")
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                }
                            }
                            .accessibilityIdentifier("change-group-\(group.id)")
                        }
                        let grouped = Set(groups.filter { $0.carryover != nil }.flatMap(\.rows))
                        ForEach(view.conflicts.subtracting(grouped).sorted(), id: \.self) { row in rowLink(row) }
                    }
                    .disabled(locked)
                }
                if let suggestions {
                    Section("日付から補完できる項目") {
                        NavigationLink("空欄の曜日（\(suggestions.rows.count)行）", value: suggestions)
                    }
                    .disabled(locked)
                }
                Section {
                    if !editedRows.isEmpty {
                        NavigationLink("修正済み（\(editedRows.count)行）", value: Page.edited)
                            .accessibilityIdentifier("change-edited-rows")
                    }
                    NavigationLink("すべての行", value: Page.all)
                    NavigationLink("時間割のプレビュー", value: Page.preview).disabled(view.requiresLayoutConfirmation)
                }
                .disabled(locked)
                if !view.previous.isEmpty {
                    Section("更新前の個人修正") {
                        ForEach(view.previous.indices, id: \.self) { index in
                            let entry = view.previous[index]
                            DisclosureGroup("以前の\(entry.row)行目") {
                                Text(entry.original.values.indices.filter { !entry.original.values[$0].isEmpty }
                                    .map { entry.displayValue(column: $0, edited: false, dateFallback: String(localized: "月日を確認")) }.joined(separator: " ・ "))
                                if entry.edit.excluded { Text("除外") }
                                if entry.edit.deriveWeekday { Text("曜日を日付から補完") }
                                ForEach(entry.edit.values.keys.sorted(), id: \.self) { column in
                                    LabeledContent(ChangeEditTable.label(entry.valueLabels?[column], column: column),
                                                   value: entry.displayValue(column: column, edited: true, dateFallback: String(localized: "月日を確認"),
                                                                             displayLocale: JapaneseDateDisplay.locale))
                                }
                                Button("この履歴を削除", role: .destructive) { view.previous.remove(at: index) }
                            }
                        }
                    }
                    .disabled(locked)
                }
            }
            .navigationDestination(for: Page.self) { page in
                switch page {
                case .edited:
                    List {
                        ForEach(savedGroups) { group in
                            NavigationLink(value: group) {
                                VStack(alignment: .leading) {
                                    Text(groupTitle(group))
                                    Text("\(group.rows.count)行　\(ChangeReviewGroup.rangeLabel(group.rows))").font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                }
                            }.accessibilityIdentifier("change-saved-\(group.id)")
                        }
                    }.navigationTitle("修正済み")
                case .all: List { ForEach(view.table.rowIDs, id: \.self) { row in rowLink(row) } }.navigationTitle("すべての行")
                case .preview: ChangePreviewView(table: view.table, edits: edits, pending: Set(issues.compactMap { row, problems in
                    problems.contains { $0.code != .unknownAll } ? row : nil
                }).union(view.conflicts),
                                                 year: preview.defaultYear ?? 0, mappings: mappings)
                }
            }
            .navigationDestination(for: Int.self) { row in rowEditor(row) }
            .navigationDestination(for: ChangeIssueGroup.self) { group in
                ChangeGroupEditor(group: group, title: groupTitle(group), table: view.table,
                    year: preview.defaultYear ?? 0, activeRows: activeRows(in: group), issues: issues,
                    edits: $edits, conflicts: $view.conflicts, verify: verify)
            }
            .navigationTitle("内容を確認・修正")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("閉じる") { dismiss() }.disabled(model.busy) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("反映する") { confirming = true }
                        .buttonStyle(.glassProminent)
                        .disabled(!canApply || model.busy || model.changePreviewActionFailure(preview) != nil)
                }
            }
            .alert("個人修正を反映しますか？", isPresented: $confirming) {
                Button("反映する") {
                    guard canApply else { verify(); return }
                    view.layout.headers = view.table.headers
                    error = model.savePersonalChanges(preview, view: view, edits: edits)
                    submitted = error == nil && model.busy
                }
                Button("キャンセル", role: .cancel) {}
            } message: {
                let skipped = edits.keys.filter { edits[$0]?.excluded == true }
                Text(pendingTargetRows > 0 ? "確認できた範囲を時間割に反映します。\(pendingTargetRows)行に対象クラスの確認が残ります。" :
                     recordCount == 0 ? "すべての行を除外し、時間割変更を0件として反映します。" :
                     skipped.isEmpty ? "確認した内容で時間割を更新します。" :
                       "除外する行：\(ChangeReviewGroup.rangeLabel(skipped))")
            }
            .onChange(of: view.table.headers) { _, _ in verify() }
            .onChange(of: model.busy) { _, busy in if !busy { submitted = false } }
            .onAppear { verify() }
        }
        .interactiveDismissDisabled(model.busy)
        .onDisappear { verificationTask?.cancel(); verificationTask = nil }
    }

    @State private var openedLayout = false
    private var layoutExpanded: Binding<Bool> {
        Binding(get: { view.requiresLayoutConfirmation || openedLayout }, set: { openedLayout = $0 })
    }

    private var editedRows: [Int] { edits.keys.filter { edits[$0]?.isEmpty == false }.sorted() }

    private func activeRows(in group: ChangeIssueGroup) -> Set<Int> {
        if let saved = group.saved {
            // Read from the corrections themselves: a verification can still be running for the latest one.
            return Set(ChangeIssueGroup.savedGroups(edits).first { $0.saved == saved && $0.column == group.column }?.rows ?? [])
                .intersection(group.rows).subtracting(view.conflicts)
        }
        // The other groups come from the verification, so they wait for that of the latest input.
        guard verifiedInput == verificationInput else { return [] }
        let live = group.optional ? (suggestions.map { [$0] } ?? []) : groups
        let matching = Set(live.filter {
            $0.code == group.code && $0.column == group.column && $0.printed == group.printed
                && $0.formula == group.formula && $0.blankField == group.blankField && $0.carryover == group.carryover
        }.flatMap(\.rows))
            .intersection(group.rows)
        return group.carryover == nil ? matching.subtracting(view.conflicts) : matching.intersection(view.conflicts)
    }

    private func reload(sheet: String, headerRow: Int? = nil) {
        model.openChangeEditor(sheet: sheet, headerRow: headerRow)
        submitted = model.busy
    }

    private func verify() {
        let requested = verificationInput
        verificationTask?.cancel()
        if requested == verifiedInput { return }
        let snapshot = view
        let year = preview.defaultYear ?? 0
        verificationTask = Task { @MainActor in
            let worker = Task.detached(priority: .userInitiated) {
                try ChangeWorkbookVerification.evaluate(snapshot, edits: requested.edits, year: year,
                                                        check: { try Task.checkCancellation() })
            }
            guard let result = try? await CancellationLinkedTask.value(of: worker),
                  !Task.isCancelled, verificationInput == requested else { return }
            issues = result.issues
            groups = result.groups
            suggestions = result.suggestions
            savedGroups = result.savedGroups
            viable = result.viable
            recordCount = result.recordCount
            pendingTargetRows = result.pendingTargetRows
            error = result.error
            verifiedInput = requested
        }
    }

    private func headerText(_ column: Int) -> Binding<String> {
        Binding(get: { ChangeEditTable.shown(view.table.headers[column], column: column) },
                set: { view.table.headers[column] = ChangeEditTable.saved($0, column: column) })
    }

    private func problemLabel(_ issue: ChangeParseError) -> String {
        let column = issue.column.flatMap { view.table.headers.indices.contains($0) ? view.table.heading($0) : nil }
        let competing = issue.competingColumn.flatMap { view.table.headers.indices.contains($0) ? view.table.heading($0) : nil }
        let headings = [column, competing].compactMap { $0 }.joined(separator: "・")
        var problem = issue
        problem.row = nil
        let detail = problem.localizedDescription
        return headings.isEmpty ? detail : String(localized: "\(headings)　\(detail)")
    }

    private func groupTitle(_ group: ChangeIssueGroup) -> String {
        if let saved = group.saved {
            switch saved {
            case .excluded: return String(localized: "除外した行")
            case .derived: return String(localized: "曜日を補完した行")
            case .printed: return String(localized: "記載の曜日を使う行")
            case .field(let value):
                guard view.table.headers.indices.contains(group.column), let row = group.rows.first else { return String(localized: "列") }
                let shown = view.table.displayCell(row: row, column: group.column, edit: edits[row] ?? ChangeRowEdit(),
                                                   year: preview.defaultYear ?? 0, dateFallback: String(localized: "月日を確認"),
                                                   displayLocale: JapaneseDateDisplay.locale)
                return String(localized: "\(view.table.heading(group.column))　\(value.isEmpty ? String(localized: "空欄") : shown)")
            }
        }
        switch group.code {
        case .weekdayOnly: return group.printed.isEmpty ? String(localized: "曜日の数式だけの行") : String(localized: "「\(group.printed)」だけの行")
        case .weekdayMismatch: return String(localized: "曜日を日付から補完")
        case .formulaCache: return String(localized: "曜日の数式を確認")
        case .year: return group.blankField ? String(localized: "学年が空欄の変更") : String(localized: "学年を確認")
        case .date: return String(localized: "月日を確認")
        case .classes: return group.blankField ? String(localized: "学科・クラスが空欄の変更") : String(localized: "学科・クラスを確認")
        case .unknownAll: return String(localized: "「全」の対象クラスを確認")
        default: return problemLabel(ChangeParseError(code: group.code, column: group.column))
        }
    }

    private func rowLink(_ row: Int) -> some View {
        NavigationLink(value: row) {
            VStack(alignment: .leading) {
                Text(edits[row]?.excluded == true ? String(localized: "\(row)行目（除外）") : String(localized: "\(row)行目"))
                Text(view.table.summary(row: row, edit: edits[row] ?? ChangeRowEdit(), year: preview.defaultYear ?? 0))
                    .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                if let count = issues[row]?.count, count > 0 { Text("要確認\(count)項目").font(.callout) }
                if view.conflicts.contains(row) { InlineWarning("以前の修正を選んでください。") }
            }
        }
        .accessibilityIdentifier("change-editor-row-\(row)")
    }

    private func rowEditor(_ row: Int) -> some View {
        Form {
            if view.conflicts.contains(row) {
                Section("同じ内容の行の確認") {
                    ForEach(view.previous.indices.filter { view.previous[$0].original == view.table.original(at: row) }, id: \.self) { index in
                        let entry = view.previous[index]
                        let canUsePrior = view.table.priorEdit(entry, on: row, defaultYear: preview.defaultYear ?? 0) != nil
                        VStack(alignment: .leading, spacing: 4) {
                            if entry.edit.excluded { Text("除外") }
                            if entry.edit.deriveWeekday { Text("曜日を日付から補完") }
                            ForEach(entry.edit.values.keys.sorted(), id: \.self) { column in
                                let title = ChangeEditTable.label(entry.valueLabels?[column], column: column)
                                LabeledContent(title, value: entry.displayValue(column: column, edited: true, dateFallback: String(localized: "月日を確認"),
                                                                              displayLocale: JapaneseDateDisplay.locale))
                            }
                            Button("以前の\(entry.row)行目の修正を使う") {
                                guard let edit = view.table.priorEdit(entry, on: row, defaultYear: preview.defaultYear ?? 0) else { return }
                                edits[row] = edit
                                view.conflicts.remove(row)
                            }
                            .disabled(!canUsePrior)
                            if !canUsePrior {
                                InlineWarning("以前の修正を適用する列を確認できません。現在の項目に修正値を入力してください。")
                            }
                        }
                    }
                    Button("この行の入力を使う") { view.conflicts.remove(row) }
                }
            }
            if let problems = issues[row], !problems.isEmpty {
                Section("確認する項目") {
                    ForEach(problems.indices, id: \.self) { index in InlineWarning(verbatim: problemLabel(problems[index])) }
                }
            }
            Section("元の記載と訂正") {
                ForEach(view.table.headers.indices, id: \.self) { column in
                    let original = view.table.rows[row-1].indices.contains(column) ? view.table.rows[row-1][column] : ""
                    VStack(alignment: .leading) {
                        Text(view.table.heading(column)).font(.headline)
                        let originalDisplay = view.table.displayCell(row: row, column: column, year: preview.defaultYear ?? 0,
                                                                     dateFallback: String(localized: "月日を確認"))
                        Text(original.isEmpty ? String(localized: "元のファイルは空欄") : String(localized: "元のファイル　\(originalDisplay)"))
                            .font(.footnote).foregroundStyle(.secondary)
                        let isDate = ChangeNormalizer.text(view.table.headers[column]) == "月日"
                        let field = Binding<String>(get: {
                            let edit = edits[row] ?? ChangeRowEdit()
                            let year = preview.defaultYear ?? 0
                            let values = view.table.values(at: row, edit: edit, defaultYear: year)
                            if isDate {
                                if JapaneseDateDisplay.isEnglish(JapaneseDateDisplay.locale) {
                                    return view.table.normalizedDate(values, row: row, edit: edit, defaultYear: year) ?? ""
                                }
                                return view.table.displayDate(values, row: row, edit: edit, year: year) ?? ""
                            }
                            return values[column]
                        }, set: { value in
                            edits[row, default: ChangeRowEdit()].values[column] = value
                            if ChangeNormalizer.text(view.table.headers[column]) == "月日", edits[row]?.keepPrintedWeekday != true {
                                edits[row, default: ChangeRowEdit()].deriveWeekday = true
                            }
                            if ["曜日", "曜"].contains(ChangeNormalizer.token(view.table.headers[column])) {
                                edits[row, default: ChangeRowEdit()].chooseDateDerivedWeekday(false)
                            }
                        })
                        Group {
                            if isDate { EditableMonthDay(value: field) }
                            else { TextField("修正値", text: field) }
                        }.textFieldStyle(.roundedBorder)
                            .accessibilityIdentifier("change-editor-field-\(column)")
                        if view.table.cellIssues[row]?[column] != nil && edits[row]?.values[column] == nil {
                            Button("この値で確定") { edits[row, default: ChangeRowEdit()].values[column] = original }
                        }
                    }
                }
            }
            Section {
                if view.table.headers.contains(where: { ["曜日", "曜"].contains(ChangeNormalizer.token($0)) }) {
                    Toggle("曜日を日付から補完", isOn: Binding(get: { edits[row]?.deriveWeekday == true },
                        set: { edits[row, default: ChangeRowEdit()].chooseDateDerivedWeekday($0) }))
                }
                Toggle("この行を除外", isOn: Binding(get: { edits[row]?.excluded == true },
                    set: { edits[row, default: ChangeRowEdit()].excluded = $0 }))
                Button("この行を元のファイルの値に戻す") { edits.removeValue(forKey: row) }
            }
        }
        .accessibilityIdentifier("change-editor-form-\(row)")
        .navigationTitle("\(row)行目")
        .task(id: edits[row]) {
            // Let a sequence of keystrokes finish before rescanning the workbook.
            do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
            verify()
        }
        .onDisappear { verify() }
    }

}

private struct EditableMonthDay: View {
    @Binding var value: String
    @State private var draft = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField("月日を入力", text: Binding(get: { focused ? draft : value }, set: {
            draft = $0
            value = $0
        }))
        .focused($focused)
        .onChange(of: focused) { _, editing in
            if editing { draft = value }
        }
    }
}
