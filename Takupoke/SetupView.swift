import SwiftUI

/// Setup, in the order the data is needed: download, OneDrive, files, class, notifications, school events.
/// Everything is done here, so nothing has to be looked up in Settings or the link list first.
struct SetupView: View {
    enum Step: Int, CaseIterable {
        case data, oneDrive, files, classes, notifications, schoolEvents
    }

    /// Preparing OneDrive leaves the app, which iOS may end meanwhile. The reached step is kept until Setup ends.
    private static let stepKey = "setupStep"
    static var isInterrupted: Bool { UserDefaults.standard.integer(forKey: stepKey) > 0 }
    private static var checkedAtLaunch = false
    /// Whether the app ended while Setup was open. Asked once, before Setup can be opened again.
    static func takeInterruptionAtLaunch() -> Bool {
        defer { checkedAtLaunch = true }
        return !checkedAtLaunch && isInterrupted
    }

    @ObservedObject var materials: MaterialsModel
    @ObservedObject var specialSchedules: SpecialSchedulesModel
    @ObservedObject var schoolEvents: SchoolEventsModel
    @ObservedObject var mappings: MappingModel
    @AppStorage("timetableSelectedClasses") private var selectedClasses = ""
    @EnvironmentObject private var notifications: ScheduleNotifications
    @State private var step = Step(rawValue: UserDefaults.standard.integer(forKey: SetupView.stepKey)) ?? .data
    @AppStorage("notificationsSetupCompleted") private var notificationsSetupCompleted = false
    @State private var permissionTask: Task<Void, Never>?
    let finish: () -> Void

    var body: some View {
        NavigationStack {
            Group {
                switch step {
                case .data: AccountDataSettingsView(setupMode: true)
                case .oneDrive: OneDriveSetupView()
                case .files:
                    MaterialsView(model: materials, specialSchedules: specialSchedules,
                                  schoolEvents: schoolEvents, mappings: mappings, setupMode: true)
                case .classes:
                    TimetablePrimaryClassSelection(classes: TimetableSchedule.selectableClasses, value: $selectedClasses, setupMode: true)
                case .notifications: notificationStep
                case .schoolEvents: SchoolEventsSettingsView(model: schoolEvents, setupMode: true)
                }
            }
            .safeAreaInset(edge: .bottom) {
                // #252: on a book-folded iPhone Duo, keep each control on one side of the fold.
                VerticalFoldReader { fold in
                    if let fold {
                        HStack(spacing: 0) {
                            HStack {
                                backButton.fixedSize()
                                Spacer(minLength: 8)
                                stepIndicator.fixedSize()
                            }
                            .frame(width: fold.minX)
                            Color.clear.frame(width: fold.width)
                            HStack {
                                Spacer(minLength: 8)
                                nextButton.fixedSize()
                            }
                            .frame(maxWidth: .infinity)
                        }
                    } else {
                        ViewThatFits(in: .horizontal) {
                            HStack {
                                backButton.fixedSize()
                                Spacer()
                                stepIndicator.fixedSize()
                                Spacer()
                                nextButton.fixedSize()
                            }
                            VStack(spacing: 8) {
                                stepIndicator
                                HStack {
                                    backButton
                                    Spacer(minLength: 8)
                                    nextButton
                                }
                            }
                        }
                    }
                }
                .padding()
                .background(.bar)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("あとで設定") { end() }
                }
            }
        }
        .interactiveDismissDisabled()
        .onChange(of: step) { _, step in UserDefaults.standard.set(step.rawValue, forKey: Self.stepKey) }
    }

    private func end() {
        permissionTask?.cancel()
        permissionTask = nil
        UserDefaults.standard.removeObject(forKey: Self.stepKey)
        finish()
    }

    /// After the permission was asked for, the same switches as in Settings, with the way out of a refusal.
    @ViewBuilder
    private var notificationStep: some View {
        if notificationsSetupCompleted {
            NotificationSettingsView()
        } else {
            List {
                Section {
                    Text("時間割変更や試験時間割の更新を通知します。通知の種類は設定で変更できます。")
                    Button("通知をオンにする") {
                        permissionTask = Task {
                            await notifications.enableFromSetup()
                            guard !Task.isCancelled else { return }
                            permissionTask = nil
                        }
                    }
                    .disabled(permissionTask != nil)
                } footer: {
                    Text("通知を使わない場合は、そのまま「次へ」を押してください。")
                }
            }
            .navigationTitle("通知")
        }
    }

    @ViewBuilder
    private var backButton: some View {
        if let previous = Step(rawValue: step.rawValue - 1) {
            Button("戻る") { step = previous }.disabled(permissionTask != nil)
        }
    }

    private var stepIndicator: some View {
        Text("\(step.rawValue + 1) / \(Step.allCases.count)").font(.footnote).foregroundStyle(.secondary)
    }

    private var nextButton: some View {
        let next = Step(rawValue: step.rawValue + 1)
        let title: LocalizedStringKey = next == nil ? "はじめる" : "次へ"
        return Button {
            if let next { step = next } else { end() }
        } label: {
            Text(title).multilineTextAlignment(.center)
        }
        .buttonStyle(.borderedProminent)
        .disabled(permissionTask != nil)
    }
}

/// Adds the school's folder to the user's OneDrive and makes it available to the Files app.
struct OneDriveSetupView: View {
    @EnvironmentObject private var links: LinksModel
    @AppStorage("linkOpeningMode") private var linkOpeningMode = LinkOpeningMode.inApp.rawValue
    @Environment(\.openURL) private var openURL
    @State private var page: SafariPage?

    /// The distributed link to the page that holds the school's files.
    static let fileListLabel = "デンパポータル ファイル一覧"

    private var fileList: URL? {
        links.feeds[.everyone]?.saved?.payload.categories.flatMap(\.buttons).first { $0.label == Self.fileListLabel }?.url
    }

    var body: some View {
        List {
            Section {
                SetupInstruction(1, "下のボタンで学校のファイル一覧を開き、学校アカウントでサインインします。")
                opening
                SetupInstruction(2, "「ドキュメント」の右にある「⋯」を押します。")
                SetupInstruction(3, "「OneDrive へのショートカットの追加」を選びます。")
                SetupInstruction(4, "「ショートカット」か「マイ ファイル」を選びます。どちらでも構いません。")
            } header: {
                Text("学校のファイルをOneDriveに追加する")
            }
            Section {
                OneDriveDeviceInstructions()
            } header: {
                Text("この端末で開けるようにする")
            } footer: {
                Text("ほかのアプリに切り替えても、このページから続けられます。")
            }
        }
        .navigationTitle("OneDriveの準備")
        .background(SafariPresenter(page: $page).allowsHitTesting(false))
        .task { links.loadIfNeeded(); await links.refresh() }
    }

    @ViewBuilder
    private var opening: some View {
        if let fileList {
            Button("学校のファイル一覧を開く") {
                switch (LinkOpeningMode(rawValue: linkOpeningMode) ?? .inApp).destination(for: fileList) {
                case .inApp: page = SafariPage(url: fileList)
                case .external: openURL(fileList)
                }
            }
        } else if links.busy {
            LoadingRow(title: "一覧を取得中⋯")
        } else {
            InlineWarning("ファイル一覧のリンクを取得できませんでした。")
            Button("再試行") { Task { await links.refresh(force: true) } }
        }
    }
}

/// The part done in OneDrive, Files, and the iOS settings. Help shows the same steps.
struct OneDriveDeviceInstructions: View {
    var body: some View {
        SetupInstruction(1, "OneDriveアプリを開き、学校アカウントでサインインします。")
        SetupInstruction(2, "追加したフォルダーの「⋯」を押し、「オフラインで利用可能にする」をオンにします。中のファイルを1つずつ設定する必要はありません。")
        SetupInstruction(3, "ダウンロードが完了するまで待ちます。")
        SetupInstruction(4, "「ファイル」アプリの「ブラウズ」を開き、「⋯」→「編集」でOneDriveをオンにします。")
        SetupInstruction(5, "端末の「設定」→「一般」→「Appのバックグラウンド更新」で、OneDriveをオンにします。")
    }
}

struct SetupInstruction: View {
    private let number: Int
    private let text: LocalizedStringKey

    init(_ number: Int, _ text: LocalizedStringKey) {
        self.number = number
        self.text = text
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(number, format: .number).monospacedDigit().foregroundStyle(.secondary)
            Text(text)
        }
        .accessibilityElement(children: .combine)
    }
}
