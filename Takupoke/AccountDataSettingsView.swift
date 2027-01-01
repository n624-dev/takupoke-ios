import SwiftUI

extension LinksModel {
    var acquisitionStatus: StatusPresentation {
        .downloaded(acquired: acquired, updateAvailable: false, failed: failed, busy: busy, confirmation: revisionConfirmation)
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
        .downloaded(acquired: current != nil, updateAvailable: false, failed: failed, busy: busy, confirmation: revisionConfirmation)
    }
}

extension SyllabusDepartmentModel {
    /// The department the settings and the class lead to; another one's saved data does not count.
    var acquisitionStatus: StatusPresentation {
        let acquired = library(for: .current()) != nil
        return .downloaded(acquired: acquired, updateAvailable: false, failed: failed, busy: busy,
                           confirmation: acquired ? revisionConfirmation : nil)
    }
}

extension SyllabusModel {
    /// One row stands for both kinds of syllabus data, so it also warns about the shown syllabus.
    func acquisitionStatus(with department: SyllabusDepartmentModel) -> StatusPresentation {
        !failed && department.failed ? department.acquisitionStatus : acquisitionStatus
    }
}

struct AccountDataSettingsView: View {
    @EnvironmentObject private var times: TimetableTimesModel
    @EnvironmentObject private var syllabus: SyllabusModel
    @EnvironmentObject private var syllabusDepartment: SyllabusDepartmentModel
    @EnvironmentObject private var account: AccountDataModel
    @EnvironmentObject private var links: LinksModel
    var setupMode = false

    var body: some View {
        List {
            Section {
                NavigationLink { LinksDataDetailView() } label: {
                    AcquisitionStatusRow(title: "リンク一覧", status: links.acquisitionStatus)
                }
                NavigationLink { SyllabusDetailView() } label: {
                    AcquisitionStatusRow(title: "シラバス", status: syllabus.acquisitionStatus(with: syllabusDepartment))
                }
            } header: {
                Text("自動で取得するデータ")
            } footer: {
                Text("学内限定のデータは、学内ネットワークに接続しているときに取得します。")
            }
            Section {
                NavigationLink { TimetableTimesDetailView() } label: {
                    AcquisitionStatusRow(title: "授業時刻", status: times.acquisitionStatus)
                }
                if account.busy || times.busy {
                    LoadingRow(title: account.busy ? "取得中⋯" : "更新情報を確認中⋯",
                        cancel: account.busy ? { account.cancel() } : nil)
                }
                let actionTitle: LocalizedStringKey = times.current == nil ? "学校アカウントで取得" : "更新を確認"
                Button(actionTitle) { Task { await account.refresh(times: times) } }
                    .disabled(account.busy || times.busy)
            } header: {
                Text("学校アカウントで取得するデータ")
            } footer: {
                Text("授業時刻の取得には、学校アカウントでの認証が必要です。")
            }
            LinksPreferencesWarning(model: links)
            if links.failed || times.failed || syllabus.failed || syllabusDepartment.failed {
                Section("取得・確認のエラー") {
                    if let message = links.message { InlineWarning(verbatim: message) }
                    if times.failed, let message = times.message { InlineWarning(verbatim: message) }
                    if syllabus.failed, let message = syllabus.message { InlineWarning(verbatim: message) }
                    if syllabusDepartment.failed, let message = syllabusDepartment.message,
                       !syllabus.failed || message != syllabus.message { InlineWarning(verbatim: message) }
                }
            }
        }
        .navigationTitle(setupMode ? String(localized: "データを取得") : String(localized: "accountData.navigationTitle"))
        // The Japanese title is cut off as a large one.
        .navigationBarTitleDisplayMode(setupMode ? .automatic : .inline)
        .task {
            links.loadIfNeeded(); times.loadIfNeeded(); syllabus.loadIfNeeded()
            async let linkRefresh: Void = links.refresh()
            async let syllabusRefresh: Void = syllabus.refresh()
            async let departmentRefresh: Void = syllabusDepartment.refresh()
            _ = await (linkRefresh, syllabusRefresh, departmentRefresh)
        }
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
                if let message = links.storageMessage { InlineWarning(verbatim: message) }
                if links.ready {
                    Button("更新を確認") { Task { await links.refresh(force: true) } }.disabled(links.busy)
                } else {
                    Button("保存情報を再読み込み") { links.loadIfNeeded() }
                }
            }
            list(.everyone, title: "公開リンク")
            list(.campus, title: "学内限定のリンク")
        }
        .navigationTitle("リンク一覧")
    }

    @ViewBuilder private func list(_ access: LinkAccess, title: LocalizedStringKey) -> some View {
        if let state = links.feeds[access] {
            Section(title) {
                if let saved = state.saved {
                    LabeledContent("件数", value: String(localized: "\(saved.payload.categories.flatMap(\.buttons).count)件"))
                    LabeledContent("最終取得") { Text(saved.checkedAt, format: JapaneseDateDisplay.timestamp) }
                }
                if let date = state.confirmation?.lastSuccess?.checkedAt {
                    LabeledContent("最終確認成功") { Text(date, format: JapaneseDateDisplay.timestamp) }
                }
                if let message = state.message {
                    if state.failed { InlineWarning(verbatim: message) }
                    else { Text(message).foregroundStyle(.secondary) }
                }
            }
        }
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
    @EnvironmentObject private var syllabusDepartment: SyllabusDepartmentModel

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
                if syllabus.ready {
                    Button("更新を確認") {
                        Task { await syllabus.refresh(force: true) }
                        Task { await syllabusDepartment.refresh(force: true) }
                    }
                    .disabled(syllabus.busy || syllabusDepartment.busy)
                } else {
                    Button("保存情報を再読み込み") { syllabus.loadIfNeeded() }
                }
            }
            let scope = SyllabusScope.current()
            if scope.departmentID != nil { department(syllabusDepartment.library(for: scope)) }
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

    /// What the Learning tab shows, for the department in use.
    private func department(_ library: SyllabusLibrary?) -> some View {
        Section("シラバスの内容") {
            AcquisitionStatusRow(title: "シラバスの内容", status: syllabusDepartment.acquisitionStatus)
            if syllabusDepartment.failed, let message = syllabusDepartment.message { InlineWarning(verbatim: message) }
            if let library {
                if let date = syllabusDepartment.revisionConfirmation?.lastSuccess?.checkedAt {
                    LabeledContent("最終確認成功") { Text(date, format: JapaneseDateDisplay.timestamp) }
                }
                LabeledContent("最終取得") { Text(library.saved.fetchedAt, format: JapaneseDateDisplay.timestamp) }
            }
        }
    }
}
