import SwiftUI

struct SettingsView: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var mainColor: MainColorModel
    @AppStorage("linkOpeningMode") private var linkOpeningMode = LinkOpeningMode.inApp.rawValue
    @AppStorage(SyllabusLinkPolicy.storageKey) private var syllabusDepartmentID = ""
    @AppStorage(LocalAIFeaturePolicy.storageKey) private var useAiFeatures = false
    @AppStorage("timetableSelectedClasses") private var selectedClasses = ""
    // Only handed on. The rows and screens that show these models observe them.
    let materials: MaterialsModel
    let specialSchedules: SpecialSchedulesModel
    let schoolEvents: SchoolEventsModel
    let mappings: MappingModel
    @State private var showingSetup = false

    private var colorSelection: Binding<MainColor> {
        Binding(get: { mainColor.selection }, set: { mainColor.select($0) })
    }

    @ViewBuilder private func dataLabel(_ title: LocalizedStringKey, systemImage: String) -> some View {
        if mainColor.selection.usesLightYellow(in: scheme) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: systemImage).foregroundStyle(MainColor.lightYellow)
            }
        } else {
            Label(title, systemImage: systemImage)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("ステータス") {
                    NavigationLink {
                        AppStatusView(materials: materials, specialSchedules: specialSchedules,
                                      schoolEvents: schoolEvents, mappings: mappings)
                    } label: {
                        AppStatusSummaryRow(materials: materials, specialSchedules: specialSchedules,
                                            schoolEvents: schoolEvents, mappings: mappings)
                    }
                    .accessibilityIdentifier("settings-status")
                }
                Section("データ") {
                    NavigationLink {
                        MaterialsView(model: materials, specialSchedules: specialSchedules, schoolEvents: schoolEvents,
                                      mappings: mappings)
                    } label: {
                        dataLabel("時間割ファイル", systemImage: "folder")
                    }
                    NavigationLink {
                        SchoolEventsSettingsView(model: schoolEvents)
                    } label: {
                        dataLabel("学校行事", systemImage: "calendar")
                    }
                    .accessibilityIdentifier("settings-school-events")
                    NavigationLink {
                        AccountDataSettingsView()
                    } label: {
                        HStack {
                            dataLabel("リンク・名称・授業時刻", systemImage: "arrow.down.circle")
                            Spacer()
                            DistributedDataIndicator(mappings: mappings)
                        }
                    }
                }
                Section("時間割・学習") {
                    NavigationLink {
                        TimetablePrimaryClassSelection(classes: TimetableSchedule.selectableClasses, value: $selectedClasses)
                    } label: {
                        LabeledContent("クラス", value: selectedClasses.isEmpty ? String(localized: "未選択") :
                            TimetableDisplayText.classNames(selectedClasses.split(separator: "|").map(String.init)))
                    }
                    NavigationLink("カウントダウン") { CountdownManagementView(events: schoolEvents) }
                        .accessibilityIdentifier("countdown-settings")
                    NavigationLink("個人予定") { PersonalEventsSettingsView() }
                        .accessibilityIdentifier("personal-events-settings")
                    Picker("シラバスの学科", selection: $syllabusDepartmentID) {
                        Text("学科を選択しない").tag("")
                        ForEach(SyllabusLinkPolicy.departments) { department in
                            Text(department.name).tag(department.id)
                        }
                    }
                    .pickerStyle(.navigationLink)
                    .accessibilityIdentifier("syllabus-department")
                }
                Section("AI・OCR") {
                    Toggle("AI・OCRを使用する", isOn: Binding(get: { useAiFeatures }, set: { useAiFeatures = $0; LocalAIFeaturePolicy.setEnabled($0) }))
                        .accessibilityIdentifier("use-ai-features")
                    NavigationLink("端末内AIモデル") { RecoveryModelSettingsView() }
                }
                Section("アプリ設定") {
                    NavigationLink("通知") { NotificationSettingsView() }
                    Picker("メインカラー", selection: colorSelection) {
                        ForEach(MainColor.allCases) { choice in
                            Text(choice.title).tag(choice)
                        }
                    }
                    .pickerStyle(.menu)
                    Picker("リンクの開き方", selection: $linkOpeningMode) {
                        Text("デフォルトのブラウザ").tag(LinkOpeningMode.external.rawValue)
                        Text("アプリ内で開く").tag(LinkOpeningMode.inApp.rawValue)
                    }
                    .pickerStyle(.menu)
                }
                Section("サポート") {
                    Button("初期設定") { showingSetup = true }
                    NavigationLink("使い方") { UsageHelpView() }
                    NavigationLink("このアプリについて") { AboutView() }
                }
            }
            .navigationTitle("設定")
            .fullScreenCover(isPresented: $showingSetup) {
                SetupView(materials: materials, specialSchedules: specialSchedules, schoolEvents: schoolEvents,
                          mappings: mappings, finish: { showingSetup = false })
            }
        }
    }
}

private struct DistributedDataIndicator: View {
    @ObservedObject var mappings: MappingModel
    @EnvironmentObject private var links: LinksModel
    @EnvironmentObject private var times: TimetableTimesModel
    @EnvironmentObject private var syllabus: SyllabusModel

    var body: some View {
        if (mappings.current != nil && mappings.updateAvailable) || (links.saved != nil && links.updateAvailable) ||
            (times.current != nil && times.updateAvailable) || (syllabus.current != nil && syllabus.updateAvailable) {
            Text("更新あり").font(.caption).foregroundStyle(.orange)
        } else if mappings.failed || links.failed || times.failed || syllabus.failed {
            Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
        }
    }
}
