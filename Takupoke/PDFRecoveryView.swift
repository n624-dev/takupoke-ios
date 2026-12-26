import SwiftUI

struct PDFRecoveryView: View {
    @AppStorage(LocalAIFeaturePolicy.storageKey) private var useAiFeatures = false
    let kind: RecoveryDocumentKind
    let screen: UUID
    @ObservedObject private var coordinator = ApplicationData.shared.recovery
    @ObservedObject private var models = LocalRecoveryModelManager.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var selectedClass = ""
    private struct SourcePage: Identifiable { let id = UUID(); let url: URL }
    @State private var sourcePage: SourcePage?
    @State private var zoomedField: String?
    @State private var manualValues = [String:String]()
    @State private var manualAcknowledged = [String:Bool]()
    @FocusState private var editingManualField: String?
    private var title: String {
        switch kind {
        case .timetable: return String(localized: "時間割の復旧")
        case .exam: return String(localized: "試験時間割の復旧")
        case .return: return String(localized: "試験返却時間割の復旧")
        }
    }
    private var elsewhere: Bool { coordinator.screen.map { $0 != screen } ?? false }
    var body: some View {
        if elsewhere { openElsewhere }
        else { recovery.onAppear { coordinator.open(screen) } }
    }
    private var recovery: some View {
        NavigationStack {
            List {
                Section {
                    Text("学校の資料・OCR文字・授業情報は端末内で処理され、外部のAIへ送信されません。")
                        .font(.subheadline).foregroundStyle(.secondary)
                    if coordinator.endingRecovery.contains(kind) {
                        if coordinator.wait.notEnding.contains(kind) {
                            InlineWarning("中止した処理がまだ終わっていません。アプリを終了してから、開き直してください。保存済みの内容は変わりません。")
                                .accessibilityIdentifier("recovery-not-ending")
                        } else {
                            Text("中止しました。端末内復旧の終了を待っています。")
                        }
                    } else if coordinator.running {
                        LoadingRow(verbatimTitle:coordinator.status,cancel:{ coordinator.cancel() })
                        if coordinator.wait.takingLong {
                            Text("時間がかかっています。このまま続けるか、中止するかを選んでください。")
                                .font(.callout).accessibilityIdentifier("recovery-taking-long")
                            Button("このまま続ける") { coordinator.continueWaiting() }
                                .accessibilityIdentifier("recovery-continue")
                        }
                    }
                    else if let failure = coordinator.failure { InlineWarning(verbatim: failure) }
                    else { Text(coordinator.status) }
                }
                if let preview = coordinator.preview {
                    previewSections(preview)
                } else if let review = coordinator.manualReview, let draft = coordinator.manualDraft {
                    Section("訂正箇所を先に確認") {
                        Text("まだ採用していません。入力した内容と前回からの変更を確認してください。")
                        Button("元のPDFを確認",systemImage:"doc.richtext") { showSource() }
                    }
                    ForEach(draft.fields) { field in
                        Section(role(field.target.role)) {
                            fieldLocation(field,draft:draft)
                            VStack(alignment:.leading,spacing:4) {
                                Text("自動読取").font(.caption).foregroundStyle(.secondary)
                                Text(field.originalText).fixedSize(horizontal:false,vertical:true)
                                Text("確認した入力").font(.caption).foregroundStyle(.secondary)
                                Text(review.candidate.result.humanCorrections?.first(where:{ $0.target == field.target })?.value ?? "")
                                    .fixedSize(horizontal:false,vertical:true).textSelection(.enabled)
                            }
                            Button("対象セルを拡大して確認",systemImage:"plus.magnifyingglass") { zoomedField = field.id }
                                .disabled(coordinator.manualContextImages[field.id] == nil)
                        }
                    }
                    Section("前回の結果からの変更") {
                        if review.comparison.available {
                            if let date = review.previousDate { LabeledContent("比較した前回の解析") { Text(date,format:JapaneseDateDisplay.timestamp) } }
                            Text(review.comparison.changes.isEmpty ? "比較できる本文に変更はありません。" : "本文の変更: \(review.comparison.changes.count)箇所")
                            ForEach(review.comparison.changes) { change in
                                VStack(alignment:.leading,spacing:8) {
                                    Text("\(TimetableDisplayText.className(change.slot.className)) · \(day(change.slot.day)) · \(change.slot.period)限").font(.headline)
                                    Text("前回: \(lessons(change.before))")
                                    Text("今回: \(lessons(change.after))")
                                }
                            }
                        } else {
                            Text("前回の結果と比較できないため、変更箇所は表示していません。")
                        }
                    }
                    Section {
                        Button("入力を見直す",systemImage:"pencil") { coordinator.editManualReview() }.disabled(!useAiFeatures || coordinator.running)
                        Button("訂正と変更を確認して資料全体へ",systemImage:"doc.text.magnifyingglass") { coordinator.showManualPreview() }
                            .buttonStyle(.glassProminent).disabled(!useAiFeatures || coordinator.running)
                    }
                } else if let draft = coordinator.manualDraft {
                    Section("元のPDFとの照合") {
                        Text("確認が必要な\(draft.fields.count)項目を元のPDFと照合してください。")
                        Button("元のPDFを確認",systemImage:"doc.richtext") { showSource() }
                    }
                    ForEach(draft.fields) { field in
                        Section(role(field.target.role)) {
                            fieldLocation(field,draft:draft)
                            if let image = coordinator.manualImages[field.id] {
                                Image(uiImage:image).resizable().interpolation(.none).scaledToFit()
                                    .accessibilityLabel("元のPDFの該当箇所")
                            }
                            Button("対象セルを拡大して確認",systemImage:"plus.magnifyingglass") { zoomedField = field.id }
                                .disabled(coordinator.manualContextImages[field.id] == nil)
                            Text("自動読取: \(field.originalText)").font(.caption).foregroundStyle(.secondary)
                            HStack(alignment:.top) {
                            TextField("PDFに記載された全文",text:Binding(get:{ manualValues[field.id] ?? field.originalText },set:{ guard coordinator.manualDraft?.id == draft.id else { return }; if coordinator.manualReview != nil { return }; RecoveryManualInput.update($0,id:field.id,original:field.originalText,values:&manualValues,acknowledged:&manualAcknowledged) }),axis:.vertical)
                                .autocorrectionDisabled().textInputAutocapitalization(.never).disabled(!useAiFeatures || coordinator.running)
                                .focused($editingManualField,equals:field.id)
                                .contentShape(Rectangle())
                                .simultaneousGesture(TapGesture().onEnded {
                                    guard useAiFeatures, !coordinator.running else { return }
                                    editingManualField = field.id
                                })
                            // Keep the editor's width and row identity stable
                            // when clearing its value or changing focus.
                            // A button tap can end native text-field focus before
                            // its action is delivered. Keep clear enabled from
                            // the input value, rather than transient focus.
                            let canClear = useAiFeatures && !coordinator.running && !(manualValues[field.id] ?? field.originalText).isEmpty
                                Button {
                                    guard useAiFeatures, !coordinator.running, coordinator.manualDraft?.id == draft.id, coordinator.manualReview == nil else { return }
                                    RecoveryManualInput.update("",id:field.id,original:field.originalText,values:&manualValues,acknowledged:&manualAcknowledged)
                                    editingManualField = field.id
                                } label: {
                                    Image(systemName:"xmark.circle.fill").foregroundStyle(.secondary)
                                        .frame(minWidth:44,minHeight:44)
                                        .contentShape(Rectangle())
                                }.buttonStyle(.borderless).accessibilityLabel("入力を消去")
                                    .accessibilityIdentifier("manual-clear-" + field.id)
                                    .opacity(canClear ? 1:0).disabled(!canClear).accessibilityHidden(!canClear)
                            }
                            let acknowledged = manualAcknowledged[field.id] ?? false
                            Button {
                                guard coordinator.manualDraft?.id == draft.id, coordinator.manualReview == nil else { return }
                                let newAcknowledgement = !(manualAcknowledged[field.id] ?? false)
                                manualAcknowledged[field.id] = newAcknowledgement
                            } label: {
                                HStack {
                                    Text("元のPDFと一致することを確認")
                                    Spacer()
                                    Image(systemName: acknowledged ? "checkmark.circle.fill" : "circle")
                                        .accessibilityHidden(true)
                                }
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.borderless)
                            .accessibilityAddTraits(acknowledged ? .isSelected : [])
                            .disabled(!useAiFeatures || coordinator.running)
                            if draft.optionalTargets.contains(field.target) {
                                Button("訂正対象から外す", systemImage: "minus.circle") {
                                    coordinator.removeOptionalCorrection(field, values: manualValues,
                                        acknowledged: Set(manualAcknowledged.filter(\.value).keys))
                                }
                                .accessibilityIdentifier("manual-remove-" + field.id)
                                .disabled(!useAiFeatures || coordinator.running)
                            }
                        }
                    }
                    Section {
                        Button("訂正箇所と前回からの変更を確認",systemImage:"checkmark.circle") {
                            coordinator.submitManual(Dictionary(uniqueKeysWithValues:draft.fields.map { ($0.id,manualValues[$0.id] ?? $0.originalText) }),acknowledged:Set(manualAcknowledged.filter(\.value).keys))
                        }.buttonStyle(.glassProminent)
                            .disabled(!useAiFeatures || coordinator.running || draft.fields.contains { !(manualAcknowledged[$0.id] ?? false) || (manualValues[$0.id] ?? $0.originalText).trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || (manualValues[$0.id] ?? $0.originalText).utf16.count > RecoveryManualAssistance.maximumCorrectedUTF16 })
                    }
                } else if let action = coordinator.modelAction {
                    Section("端末内AI") {
                        if action == .installModel {
                            Button("復旧を続ける") { coordinator.retryModel() }
                                .disabled(!useAiFeatures || models.busy || !models.installableCatalog.contains { models.installed[$0.runtime] == $0 })
                        } else if action != .unavailable {
                            Button("準備状況を再確認") { coordinator.retryModel() }.disabled(!useAiFeatures || models.busy)
                        }
                        if coordinator.modelSourceURL != nil {
                            Button("元のPDFを確認", systemImage: "doc.richtext") { showSource() }
                        }
                    }
                    if action == .installModel { modelSection }
                } else if !coordinator.running, let failure = coordinator.failureReason,
                          failure.canRetrySameInput || failure.canRestartRecovery || coordinator.failedSourceURL != nil {
                    Section {
                        if failure.canRetrySameInput {
                            Button("復旧を再試行", systemImage: "arrow.clockwise") { coordinator.retryModel() }
                                .disabled(!useAiFeatures)
                        } else if failure.canRestartRecovery {
                            Button("復旧を最初からやり直す", systemImage: "arrow.clockwise") { coordinator.start(kind) }
                                .disabled(!useAiFeatures)
                        }
                        if coordinator.failedSourceURL != nil {
                            Button("元のPDFを確認", systemImage: "doc.richtext") { showSource() }
                        }
                    }
                } else if !coordinator.running, !coordinator.endingRecovery.contains(kind), coordinator.failureReason == nil {
                    Section { Button("端末内で復旧を開始",systemImage:"doc.text.magnifyingglass") { coordinator.start(kind) }.buttonStyle(.glassProminent).disabled(!useAiFeatures) }
                }
            }
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("閉じる") { coordinator.close(screen); dismiss() } }
                if editingManualField != nil {
                    ToolbarItem(placement:.confirmationAction) {
                        Button("完了") { editingManualField = nil }
                            .accessibilityIdentifier("manual-edit-done")
                    }
                }
            }
            .sheet(item:$sourcePage) { page in
                SavedPDFView(url:page.url,title:String(localized: "元のPDF"))
            }
            .sheet(isPresented:Binding(get:{ zoomedField != nil },set:{ if !$0 { zoomedField = nil } })) {
                if let id = zoomedField, let image = coordinator.manualContextImages[id] {
                    RecoveryManualImageView(context:image)
                }
            }
            .onChange(of:coordinator.preview?.id) { _,_ in sourcePage = nil; selectedClass = coordinator.preview?.document.classes.first ?? "" }
            .onChange(of:coordinator.manualDraft?.id) { _,_ in
                manualValues = Dictionary(uniqueKeysWithValues:coordinator.manualDraft?.fields.map { ($0.id,coordinator.manualInitialValues[$0.id] ?? $0.originalText) } ?? [])
                manualAcknowledged = Dictionary(uniqueKeysWithValues: coordinator.manualInitialAcknowledged.map { ($0, true) })
                zoomedField = nil; editingManualField = nil; sourcePage = nil
            }
            .onChange(of:phase) { _,phase in
                if phase != .active { sourcePage = nil; coordinator.suspendForInactivity(); models.cancel() }
                else { coordinator.resumeAfterInactivity() }
            }
            .onReceive(ApplicationData.shared.materials.$state) { _ in Task { @MainActor in coordinator.invalidateManualIfSourceChanged() } }
            .onReceive(ApplicationData.shared.specialSchedules.$sources) { _ in Task { @MainActor in coordinator.invalidateManualIfSourceChanged() } }
            .onReceive(ApplicationData.shared.$loadedPeriod) { _ in Task { @MainActor in coordinator.invalidateManualIfSourceChanged() } }
            .task { await models.refresh() }
        }
    }
    private func showSource() {
        guard let url = coordinator.preview?.source.url ?? coordinator.manualSourceURL ??
            coordinator.modelSourceURL ?? coordinator.failedSourceURL else { return }
        sourcePage = SourcePage(url:url)
    }
    @ViewBuilder private func previewSections(_ preview:RecoveryPreview) -> some View {
        Section("採用する資料全体") {
            LabeledContent("年度") {
                Text(verbatim: JapaneseDateDisplay.schoolYear(preview.document.schoolYear))
                    .accessibilityIdentifier("recovery-school-year")
            }
            if let term = preview.document.term { LabeledContent("学期",value:term) }
            LabeledContent("対象",value:String(localized: "\(preview.document.classes.count)クラス・\(preview.document.days.count)日分"))
            Text("選択クラスだけでなく、以下の資料全体を採用します。元のPDFと読み取り結果を確認してください。")
                .font(.caption).foregroundStyle(.secondary)
            Button("元のPDFを確認",systemImage:"doc.richtext") { showSource() }
            if let corrections = preview.result.humanCorrections {
                Text("元のPDFを確認して入力した\(corrections.count)項目を含みます。")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        Section("読み取り結果") {
            if preview.document.nativeCapture != nil {
                Text("科目名を長押しして訂正できます（最大3項目）。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Picker("クラス",selection:$selectedClass) {
                ForEach(preview.document.classes,id:\.self) { Text(TimetableDisplayText.className($0)).tag($0) }
            }
            let input = Dictionary(uniqueKeysWithValues:preview.document.cells.map { ($0.id,$0) })
            ForEach(preview.result.cells.filter { input[$0.cellId]?.slots.first?.className == (selectedClass.isEmpty ? preview.document.classes.first : selectedClass) },id:\.cellId) { result in
                if let cell = input[result.cellId], let slot = cell.slots.first {
                    let periods = cell.slots.map(\.period).sorted()
                    VStack(alignment:.leading,spacing:5) {
                        Text("\(day(slot.day)) · \(TimetableDisplayText.periodListLabel(periods))").font(.headline)
                        if result.state == .empty { Text("空欄").foregroundStyle(.secondary) }
                        ForEach(Array(result.lessons.enumerated()),id:\.offset) { lessonIndex,lesson in
                            Text(lesson.subject.value)
                                .accessibilityIdentifier("recovery-correction-menu-"+cell.id+"-\(lessonIndex)")
                                .contextMenu {
                                    if preview.document.nativeCapture != nil {
                                        manualCorrectionMenu(lesson,cellId:cell.id,lessonIndex:lessonIndex)
                                    }
                                }
                            let destination = PDFClassAssignment.destination(sourceClass:slot.className,rawSubject:lesson.subject.value)
                            if destination != slot.className {
                                LabeledContent("保存先クラス",value:TimetableDisplayText.className(destination))
                                    .font(.caption)
                            }
                            Text("教員: \(lesson.teacher.state == .empty ? String(localized: "記載なし") : lesson.teacher.value) / 教室: \(lesson.room.state == .empty ? String(localized: "記載なし") : lesson.room.value)")
                                .font(.caption).foregroundStyle(.secondary)
                                .accessibilityIdentifier("recovery-preview-details-"+cell.id+"-\(lessonIndex)")
                        }
                        let key = periods.count > 1 ? "\(slot.day):\(periods.first!)-\(periods.last!)" : "\(slot.day):\(slot.period)"
                        if let time = periods.count > 1 ? preview.document.spanTimes[key] : preview.document.times[key] { Text(TimetableDisplayText.clockRange(time)).font(.caption).foregroundStyle(.secondary) }
                    }
                }
            }
        }
        Section {
            Button("この資料全体の結果を使用",systemImage:"checkmark.circle") { coordinator.adopt() }
                .buttonStyle(.glassProminent).disabled(!useAiFeatures || coordinator.running || coordinator.previewNeedsRevalidation)
        }
    }
    private var openElsewhere: some View {
        NavigationStack {
            List {
                Section {
                    Text("別のウインドウで復旧を操作しています。この画面で操作すると、別のウインドウの復旧は中止されます。")
                    Button("この画面で操作する") { coordinator.takeOver(screen) }.accessibilityIdentifier("recovery-take-over")
                }
            }
            .navigationTitle(Text(verbatim: title))
            .toolbar { ToolbarItem(placement:.cancellationAction) { Button("閉じる") { dismiss() } } }
        }
    }
    private var modelSection: some View { RecoveryModelControls(models:models) }
    private func manualCorrectionMenu(_ lesson:RecoveryLesson,cellId:String,lessonIndex:Int) -> some View {
        ForEach(RecoveryRole.allCases,id:\.self) { value in
            let field:RecoveryField = value == .subject ? lesson.subject : value == .teacher ? lesson.teacher : lesson.room
            let target = RecoveryManualTarget(cellId:cellId,lessonIndex:lessonIndex,role:value)
            if coordinator.manualCorrectionTargets.contains(target) {
                manualCorrectionButton(target,field:field)
            }
        }
    }
    private func manualCorrectionButton(_ target:RecoveryManualTarget,field:RecoveryField) -> some View {
        Button("\(role(target.role))を訂正") { coordinator.selectManualCorrection(target) }
            .disabled(!useAiFeatures || coordinator.running || coordinator.previewNeedsRevalidation || field.state != .present)
            .accessibilityIdentifier("recovery-select-"+target.key)
    }
    @ViewBuilder private func fieldLocation(_ field:RecoveryManualField,draft:RecoveryManualDraft) -> some View {
        if let cell = draft.document.cells.first(where:{ $0.id == field.target.cellId }), let slot = cell.slots.first {
            let periods = TimetableDisplayText.periodListLabel(cell.slots.map(\.period).sorted())
            Text("\(TimetableDisplayText.className(slot.className)) · \(day(slot.day)) · \(periods)").font(.subheadline)
        }
    }
    private func lessons(_ values: [RecoveryManualComparison.Lesson]) -> String {
        guard !values.isEmpty else { return String(localized: "空欄") }
        return values.map { lesson in
            let teacher = lesson.teacher.isEmpty ? String(localized: "記載なし") : lesson.teacher
            let room = lesson.room.isEmpty ? String(localized: "記載なし") : lesson.room
            let periods = JapaneseDateDisplay.isEnglish(JapaneseDateDisplay.locale)
                ? TimetableDisplayText.periodLabel(lesson.spanStart, lesson.spanEnd)
                : "\(lesson.spanStart)-\(lesson.spanEnd)限"
            if let time = lesson.time {
                return String(localized: "\(lesson.subject) / 教員: \(teacher) / 教室: \(room) / \(periods) / \(TimetableDisplayText.clockRange(time))")
            }
            return String(localized: "\(lesson.subject) / 教員: \(teacher) / 教室: \(room) / \(periods)")
        }.joined(separator: "\n")
    }

    private func role(_ value: RecoveryRole) -> String {
        switch value {
        case .subject: return String(localized: "科目")
        case .teacher: return String(localized: "教員")
        case .room: return String(localized: "教室")
        }
    }

    private func day(_ value: String) -> String {
        if kind != .timetable { return JapaneseDateDisplay.full(iso8601: value) }
        guard let weekday = Int(value), String(weekday) == value else { return value }
        return JapaneseDateDisplay.pdfWeekday(weekday, full: true) ?? value
    }
}

struct RecoveryModelControls: View {
    @AppStorage(LocalAIFeaturePolicy.storageKey) private var useAiFeatures = false
    @ObservedObject var models: LocalRecoveryModelManager
    var body: some View {
        Section("追加AIモデル") {
            Text("モデルの取得には通信します。")
                .font(.caption).foregroundStyle(.secondary)
            if models.isInUse { Text("復旧処理の終了後にモデルを変更できます。").foregroundStyle(.secondary) }
            if models.busy { LoadingRow(verbatimTitle:models.message ?? String(localized: "準備中⋯"),cancel:{ models.cancel() }) }
            else if let failure = models.failure { InlineWarning(verbatim: failure) }
            else if let message = models.message { Text(message) }
            if models.catalog.isEmpty { Text("追加モデルは品質評価後に提供します。OSの端末内AIが利用可能な端末では追加ダウンロードは不要です。") }
            if !models.catalog.isEmpty && models.installableCatalog.isEmpty {
                Text("この端末で取得できる追加モデルはありません。")
            }
            ForEach(models.installableCatalog,id:\.sha256) { manifest in
                VStack(alignment:.leading,spacing:5) {
                    Text(manifest.modelId)
                    Text("約\(ByteCountFormatter.string(fromByteCount:manifest.size,countStyle:.file))のAIモデルをダウンロードします。学校の資料は外部へ送信されません。")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("モデルをダウンロード") { models.install(manifest) }.disabled(!useAiFeatures || models.busy || models.isInUse || !manifest.validated)
                }
            }
            ForEach(models.installed.keys.sorted(),id:\.self) { runtime in
                if let model = models.installed[runtime] { Button("\(model.modelId)を削除",role:.destructive) { models.delete(runtime) }.disabled(models.busy || models.isInUse) }
            }
        }
    }
}
private struct RecoveryManualImageView: View {
    let context: RecoveryManualImage
    @Environment(\.dismiss) private var dismiss
    @State private var zoom = 1.0
    var body: some View {
        NavigationStack {
            VStack(spacing:12) {
                Text("オレンジの枠が訂正箇所です。元のPDFの対象セルを拡大し、スクロールして確認できます。")
                    .font(.subheadline).padding(.horizontal)
                HStack {
                    Slider(value:$zoom,in:1...4,step:0.5) { Text("原画像の拡大率") }
                    Text("\(zoom,format:.number.precision(.fractionLength(1)))倍").monospacedDigit()
                    Button("等倍") { zoom = 1 }.buttonStyle(.glass)
                }.padding(.horizontal)
                GeometryReader { geometry in
                    let width=max(1,geometry.size.width-32)*zoom
                    let height=width*context.image.size.height/max(1,context.image.size.width)
                    ScrollView([.horizontal,.vertical]) {
                        Image(uiImage:context.image).resizable().interpolation(.none)
                            .frame(width:width,height:height)
                            .overlay(alignment:.topLeading) {
                                Rectangle().stroke(.orange,lineWidth:3)
                                    .frame(width:width*context.highlight.width,height:height*context.highlight.height)
                                    .offset(x:width*context.highlight.x,y:height*context.highlight.y)
                                    .accessibilityElement().accessibilityLabel("訂正する本文の範囲")
                                    .allowsHitTesting(false)
                            }
                            .accessibilityElement(children:.contain)
                            .accessibilityLabel("元のPDFの対象セル・訂正箇所を強調")
                            .padding(16)
                    }
                }
            }
            .navigationTitle("原画像の確認")
            .toolbar { ToolbarItem(placement:.confirmationAction) { Button("確認を終える") { dismiss() } } }
        }
    }
}
struct RecoveryModelSettingsView: View {
    @AppStorage(LocalAIFeaturePolicy.storageKey) private var useAiFeatures = false
    @ObservedObject private var models = LocalRecoveryModelManager.shared
    @Environment(\.scenePhase) private var phase
    var body: some View {
        List {
            RecoveryModelControls(models:models)
        }
            .navigationTitle("端末内AIモデル")
            .task { await models.refresh() }
            .onChange(of:useAiFeatures) { _,enabled in if !enabled { models.cancel() } }
            .onChange(of:phase) { _,phase in if phase != .active { models.cancel() } }
    }
}
