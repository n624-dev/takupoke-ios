import SwiftUI

extension LinksModel {
    var acquisitionStatus: StatusPresentation {
        .downloaded(acquired: saved != nil, updateAvailable: updateAvailable, failed: failed, busy: busy,
                    confirmation: revisionConfirmation)
    }
}

extension MappingModel {
    var acquisitionStatus: StatusPresentation {
        .downloaded(acquired: current != nil, updateAvailable: updateAvailable, failed: failed, busy: busy,
                    confirmation: revisionConfirmation)
    }
}

extension TimetableTimesModel {
    var acquisitionStatus: StatusPresentation {
        .downloaded(acquired: current != nil, updateAvailable: updateAvailable, failed: failed, busy: busy,
                    confirmation: revisionConfirmation)
    }
}

extension SyllabusModel {
    var acquisitionStatus: StatusPresentation {
        .downloaded(acquired: current != nil, updateAvailable: updateAvailable, failed: failed, busy: busy,
                    confirmation: revisionConfirmation)
    }
}

struct AccountDataSettingsView: View {
    @EnvironmentObject private var times: TimetableTimesModel
    @EnvironmentObject private var syllabus: SyllabusModel
    @EnvironmentObject private var account: AccountDataModel
    @EnvironmentObject private var links: LinksModel
    @EnvironmentObject private var mappings: MappingModel
    var setupMode = false
    @State private var selectedData: AccountDataSelection = .all

    private var busy: Bool { account.busy || links.busy || mappings.busy || times.busy || syllabus.busy }

    var body: some View {
        List {
            if setupMode {
                Section("学校アカウントで取得する") {
                    Text("リンク一覧・名称データ・授業時刻・シラバスをまとめて取得します。")
                }
            }
            Section {
                Toggle("リンク一覧", isOn: selectionBinding(.links)).disabled(busy)
                Toggle("名称データ", isOn: selectionBinding(.mappings)).disabled(busy)
                Toggle("授業時刻", isOn: selectionBinding(.times)).disabled(busy)
                Toggle("シラバス", isOn: selectionBinding(.syllabus)).disabled(busy)
                let selectionDescription: LocalizedStringKey = selectedData.permitsSchoolNetwork
                     ? "リンク一覧・シラバスだけ取得します。学内ネットワークではMicrosoft認証を省略できます。"
                     : "名称データ・授業時刻には学校アカウントでの認証が必要です。選択したデータを1回の認証で取得します。"
                Text(selectionDescription)
                    .font(.caption).foregroundStyle(.secondary)
                if busy {
                    LoadingRow(title: account.busy ? "取得中⋯" : "更新情報を確認中⋯",
                        cancel: account.busy ? { account.cancel() } : nil)
                }
                let actionTitle: LocalizedStringKey = links.saved == nil || mappings.current == nil || times.current == nil || syllabus.current == nil ?
                    "学校アカウントで取得" : "更新を確認"
                Button(actionTitle) {
                    let selection = selectedData
                    Task { await account.refresh(mappings: mappings, links: links, times: times, syllabus: syllabus, selection: selection) }
                }
                .disabled(busy || selectedData.isEmpty)
            }
            Section("データ") {
                NavigationLink { LinksDataDetailView() } label: {
                    AcquisitionStatusRow(title: "リンク一覧", status: links.acquisitionStatus)
                }
                NavigationLink { MappingSettingsView(model: mappings) } label: {
                    AcquisitionStatusRow(title: "名称データ", status: mappings.acquisitionStatus)
                }
                NavigationLink { TimetableTimesDetailView() } label: {
                    AcquisitionStatusRow(title: "授業時刻", status: times.acquisitionStatus)
                }
                NavigationLink { SyllabusDetailView() } label: {
                    AcquisitionStatusRow(title: "シラバス", status: syllabus.acquisitionStatus)
                }
            }
            LinksPreferencesWarning(model: links)
            if links.failed || mappings.failed || times.failed || syllabus.failed {
                Section("取得・確認のエラー") {
                    if links.failed, let message = links.message { InlineWarning(verbatim: message) }
                    if mappings.failed, let message = mappings.message { InlineWarning(verbatim: message) }
                    if times.failed, let message = times.message { InlineWarning(verbatim: message) }
                    if syllabus.failed, let message = syllabus.message { InlineWarning(verbatim: message) }
                }
            }
        }
        .navigationTitle(setupMode ? String(localized: "データを取得") : String(localized: "accountData.navigationTitle"))
        .task { links.loadIfNeeded(); mappings.loadIfNeeded(); times.loadIfNeeded(); syllabus.loadIfNeeded() }
    }

    private func selectionBinding(_ item: AccountDataSelection) -> Binding<Bool> {
        Binding(get: { selectedData.contains(item) }, set: { selected in
            if selected { selectedData.insert(item) } else { selectedData.remove(item) }
        })
    }
}

struct AcquisitionStatusRow: View {
    let title: LocalizedStringKey
    let status: StatusPresentation

    var body: some View {
        HStack(spacing: 8) {
            Text(title)
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
            Spacer(minLength: 0)
            Image(systemName: status.symbol)
                .imageScale(.medium)
                .foregroundStyle(status.color)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("\(Text(title)), \(status.title)"))
    }
}

struct LinksDataDetailView: View {
    @EnvironmentObject private var links: LinksModel

    var body: some View {
        List {
            LinksPreferencesWarning(model: links)
            Section("状態") {
                AcquisitionStatusRow(title: "リンク一覧", status: links.acquisitionStatus)
                if let date = links.revisionConfirmation?.lastSuccess?.checkedAt {
                    LabeledContent("最終確認成功") { Text(date, format: JapaneseDateDisplay.timestamp) }
                }
                if let message = links.message {
                    if links.failed { InlineWarning(verbatim: message) }
                    else { Text(message).foregroundStyle(.secondary) }
                }
                if !links.ready { Button("保存情報を再読み込み") { links.loadIfNeeded() } }
            }
            if let saved = links.saved {
                Section("取得情報") {
                    LabeledContent("最終取得") { Text(saved.checkedAt, format: JapaneseDateDisplay.timestamp) }
                    LabeledContent("件数", value: String(localized: "\(saved.payload.categories.flatMap(\.buttons).count)件"))
                }
            }
        }
        .navigationTitle("リンク一覧")
    }
}

struct TimetableTimesDetailView: View {
    @EnvironmentObject private var times: TimetableTimesModel

    var body: some View {
        List {
            Section("状態") {
                AcquisitionStatusRow(title: "授業時刻", status: times.acquisitionStatus)
                if let date = times.revisionConfirmation?.lastSuccess?.checkedAt {
                    LabeledContent("最終確認成功") { Text(date, format: JapaneseDateDisplay.timestamp) }
                }
                if let message = times.message {
                    if times.failed { InlineWarning(verbatim: message) }
                    else { Text(message).foregroundStyle(.secondary) }
                }
                if !times.ready { Button("保存情報を再読み込み") { times.loadIfNeeded() } }
            }
            if let current = times.current {
                Section("取得情報") {
                    LabeledContent("最終取得") { Text(current.fetchedAt, format: JapaneseDateDisplay.timestamp) }
                    LabeledContent("件数", value: String(localized: "\(current.data.days.reduce(0) { $0 + $1.periods.count })件"))
                }
                ForEach(current.data.days, id: \.date) { day in
                    Section(JapaneseDateDisplay.full(iso8601: day.date)) {
                        ForEach(day.periods, id: \.period) { period in
                            LabeledContent("\(period.period)限", value: JapaneseDateDisplay.timeRange(period.start, period.end))
                        }
                    }
                }
            }
        }
        .navigationTitle("授業時刻")
    }
}

/// The syllabus subjects of the public syllabus site, per department and opening year (#253).
struct SyllabusDetailView: View {
    @EnvironmentObject private var syllabus: SyllabusModel

    var body: some View {
        List {
            Section("状態") {
                AcquisitionStatusRow(title: "シラバス", status: syllabus.acquisitionStatus)
                if let date = syllabus.revisionConfirmation?.lastSuccess?.checkedAt {
                    LabeledContent("最終確認成功") { Text(date, format: JapaneseDateDisplay.timestamp) }
                }
                if let message = syllabus.message {
                    if syllabus.failed { InlineWarning(verbatim: message) }
                    else { Text(message).foregroundStyle(.secondary) }
                }
                if !syllabus.ready { Button("保存情報を再読み込み") { syllabus.loadIfNeeded() } }
            }
            if let current = syllabus.current {
                Section("取得情報") {
                    LabeledContent("最終取得") { Text(current.fetchedAt, format: JapaneseDateDisplay.timestamp) }
                    LabeledContent("件数", value: String(localized: "\(current.data.departments.reduce(0) { $0 + $1.subjects.count })件"))
                }
                Section("学科") {
                    ForEach(current.data.departments, id: \.key) { department in
                        let name = SyllabusLinkPolicy.departments.first { $0.id == department.departmentId }?.name ?? department.departmentId
                        LabeledContent(name, value: String(localized: "\(department.subjects.count)件"))
                    }
                }
            }
        }
        .navigationTitle("シラバス")
        .task { syllabus.loadIfNeeded() }
    }
}
