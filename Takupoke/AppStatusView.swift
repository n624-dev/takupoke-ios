import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Both the settings summary and detail read the same existing model evidence.
@MainActor
struct AppStatusEvidence {
    let materials: MaterialsModel
    let specials: SpecialSchedulesModel
    let events: SchoolEventsModel
    let mappings: MappingModel
    let links: LinksModel
    let times: TimetableTimesModel
    let syllabus: SyllabusModel
    let services: ServiceStatusModel
    let application: ApplicationData
    let year: Int?
    let selectedClasses: String

    private func currentEventsVersion(year: Int, at now: Date) -> FunctionalStatusSnapshot.EventVersion? {
        let format = events.saved[year]?.payload.format?.rawValue ?? "v2"
        // A version check that succeeded stays until a newer observation or a different saved
        // version replaces it; the service information expiring alone does not remove it.
        return services.recordedEventVersion(year: year, format: format, at: now)
    }

    /// Only a valid current observation can show that the publisher has a newer version. An
    /// older record that differs from the saved data just leaves the check unconfirmed.
    private func observesCurrentEventsVersion(year: Int, at now: Date) -> Bool {
        let format = events.saved[year]?.payload.format?.rawValue ?? "v2"
        return services.onlineEventVersion(year: year, format: format, at: now) != nil
    }

    private var publisherWaiting: Bool {
        guard let year else { return false }
        return services.eventsPresentation(events, year: year)?.updateWaiting == true
    }

    @MainActor var eventsStatus: StatusPresentation {
        guard let year else { return .init(title: NSLocalizedString("学校年度を確認してください", comment: "Status dashboard label describing local data or service availability."), tone: .attention) }
        let source = services.eventsPresentation(events, year: year)
        if let source, source.updateWaiting {
            return .init(title: NSLocalizedString("更新待ち", comment: "Status dashboard label describing local data or service availability."), tone: .attention, detail: source.warningMessage, updateState: .updateWaiting)
        }
        return .schoolEvents(ready: events.ready, failed: events.failed && events.resultConcerns(year: year),
            checking: events.busy || events.isChecking(year: year),
            cacheFailed: events.failedCacheYears.contains(year), acquired: events.saved[year] != nil,
            source: source)
    }

    var eventsReview: StatusPresentation {
        let now = Date()
        guard let year, let version = currentEventsVersion(year: year, at: now), version.dataVersion == events.saved[year]?.dataVersion,
              version.reviewState == "reviewed",
              let date = version.reviewCheckedAt, date <= now else { return FunctionalStatusSnapshot.unknown }
        return .init(title: NSLocalizedString("確認済み", comment: "Status dashboard label describing local data or service availability."), tone: .good)
    }

    var eventsLastReviewedAt: Date? {
        guard let year, let saved = events.saved[year],
              let version = services.eventPublisher.observation(year: year, format: saved.payload.format?.rawValue ?? "v2")?.version,
              version.dataVersion == saved.dataVersion, version.reviewState == "reviewed",
              let date = version.reviewCheckedAt, date <= Date() else { return nil }
        return date
    }

    var eventsRevision: StatusPresentation {
        guard let year, let saved = events.saved[year] else { return .init(title: NSLocalizedString("未取得", comment: "Status dashboard label describing local data or service availability."), tone: .neutral) }
        guard let version = currentEventsVersion(year: year, at: Date()), let savedVersion = saved.dataVersion else { return FunctionalStatusSnapshot.unknown }
        if savedVersion == version.dataVersion { return .init(title: NSLocalizedString("配信版と一致", comment: "Status dashboard label describing local data or service availability."), tone: .good) }
        if !observesCurrentEventsVersion(year: year, at: Date()) { return FunctionalStatusSnapshot.unknown }
        if publisherWaiting { return .init(title: NSLocalizedString("保存済み", comment: "Status dashboard label describing local data or service availability."), tone: .neutral) }
        return .init(title: NSLocalizedString("更新あり", comment: "Status dashboard label describing local data or service availability."), tone: .attention)
    }

    @MainActor var linkStatus: StatusPresentation {
        links.acquisitionStatus
    }
    @MainActor var mappingStatus: StatusPresentation {
        mappings.acquisitionStatus
    }
    @MainActor var timesStatus: StatusPresentation {
        times.acquisitionStatus
    }
    @MainActor var syllabusStatus: StatusPresentation {
        syllabus.acquisitionStatus
    }
    @MainActor var summary: StatusPresentation {
        let missing = missingRequiredDocuments
        return .dataSummary([
            (String(localized: "学校行事"), eventsUpdateState),
            (String(localized: "リンク一覧"), .distributed(acquired: links.saved != nil, updateAvailable: links.updateAvailable,
                                  failed: links.failed, busy: links.busy || !links.ready && !links.failed,
                                  confirmation: links.revisionConfirmation)),
            (String(localized: "名称データ"), .distributed(acquired: mappings.current != nil, updateAvailable: mappings.updateAvailable,
                                  failed: mappings.failed, busy: mappings.busy || !mappings.ready && !mappings.failed,
                                  confirmation: mappings.revisionConfirmation)),
            (String(localized: "授業時刻"), .distributed(acquired: times.current != nil, updateAvailable: times.updateAvailable,
                                  failed: times.failed, busy: times.busy || !times.ready && !times.failed,
                                  confirmation: times.revisionConfirmation)),
            (String(localized: "シラバス"), .distributed(acquired: syllabus.current != nil, updateAvailable: syllabus.updateAvailable,
                                  failed: syllabus.failed, busy: syllabus.busy || !syllabus.ready && !syllabus.failed,
                                  confirmation: syllabus.revisionConfirmation)),
        ] + materialUpdates(missing: missing) + specialUpdates(missing: missing))
    }

    private var eventsUpdateState: DataUpdateState {
        guard events.ready else { return events.failed ? .unavailable : .checking }
        let year = application.loadedPeriod?.schoolYear ?? SchoolDate.today().schoolYear
        if events.failedCacheYears.contains(year) { return .unavailable }
        let checkFailed = events.didFailBodyCheck(year: year) || events.sourceErrors[year] != nil
        guard let saved = events.saved[year] else {
            return .withoutLocalData(checking: events.isChecking(year: year), failed: checkFailed)
        }
        let source = services.eventsPresentation(events, year: year)
        if source?.updateWaiting == true || source?.evidence == .differs { return .updateWaiting }
        if events.isChecking(year: year) || source?.evidence == .checking { return .checking }
        if checkFailed { return .failed }
        let now = Date()
        guard let version = currentEventsVersion(year: year, at: now),
              let savedVersion = saved.dataVersion else { return .unconfirmed }
        guard version.dataVersion == savedVersion else {
            return observesCurrentEventsVersion(year: year, at: now) ? .updateAvailable : .unconfirmed
        }
        let storedSource = events.sourcePresentation(year: year)
        guard storedSource?.evidence == .matched, storedSource?.warningMessage == nil, version.reviewState == "reviewed",
              let reviewed = version.reviewCheckedAt, reviewed <= now else { return .unconfirmed }
        return .confirmed
    }

    private var missingRequiredDocuments: Set<TimetableDaySchedule.RequiredDocument> {
        let classes = TimetableView.decode(selectedClasses)
        guard application.readyForCurrentPeriod, materials.ready, specials.ready, !classes.isEmpty else { return [] }
        let timetable = materials.state.pdfAnalyses?[MaterialKind.timetable.rawValue]
        let schedule = TimetableDaySchedule(timetable: timetable, changes: materials.state.changeAnalysis,
            events: events.analysis, specials: specials.scheduleAnalyses, includesChanges: true,
            sourceIndex: application.scheduleSourceIndex(materials: materials, specials: specials, events: events))
        let today = SchoolDate.today()
        return Set(classes.flatMap { schedule.missingDocuments(on: today, className: $0).map(\.document) })
    }

    private func materialUpdates(missing: Set<TimetableDaySchedule.RequiredDocument>) -> [(title: String, state: DataUpdateState)] {
        guard materials.ready else {
            return [(NSLocalizedString("通常時間割・時間割変更", comment: "Status dashboard label describing local data or service availability."), materials.failed ? .unavailable : .checking)]
        }
        return [MaterialKind.timetable, .changes].map { kind in
            if kind == .timetable && missing.contains(.timetable) { return (kind.title, .unavailable) }
            let state = FileStatusPresentation.material(materials.state, kind: kind, year: materials.automaticChangeSchoolYear,
                                                        recoveryRejected: materials.rejectedRecoveryKinds.contains(kind.rawValue))
            return (kind.title, state.applyingPipeline(FileRefreshDiagnostics.Source(rawValue: kind.rawValue)))
        }
    }

    private func specialUpdates(missing: Set<TimetableDaySchedule.RequiredDocument>) -> [(title: String, state: DataUpdateState)] {
        guard specials.ready else { return [(NSLocalizedString("試験・返却時間割", comment: "Status dashboard label describing local data or service availability."), specials.failed ? .unavailable : .checking)] }
        return SpecialScheduleKind.allCases.map { kind in
            if missing.contains(.special(kind)) { return (kind.title, .unavailable) }
            let state = FileStatusPresentation.special(specials.availability, kind: kind,
                                                       recoveryRejected: specials.rejectedRecoveryKinds.contains(kind))
            return (kind.title, state.applyingPipeline(FileRefreshDiagnostics.Source(rawValue: kind.rawValue)))
        }
    }

    /// The status screen's one Timetable Files row: which file needs attention, if any (#237).
    @MainActor var fileSummary: StatusPresentation {
        let missing = missingRequiredDocuments
        return .dataSummary(materialUpdates(missing: missing) + specialUpdates(missing: missing))
    }

    var serviceWarnings: [MonitoredService] {
        let now = Date()
        return MonitoredService.allCases.filter { service in
            let monitor = services.cache.presentation(for: service, at: now)
            return monitor.needsAttention || service.featureIDs.contains {
                services.featureStatus($0, for: service, at: now).needsAttention
            }
        }
    }

    var networkStatus: StatusPresentation { .network(application.networkPath) }
    var storageStatus: StatusPresentation {
        if application.retentionFailure { return .init(title: NSLocalizedString("保存データを利用できません", comment: "Status dashboard label describing local data or service availability."), tone: .unavailable, detail: application.retentionFailureMessage) }
        if (!materials.ready && materials.failed) || (!specials.ready && specials.failed) || (!events.ready && events.failed) ||
            (!links.ready && links.failed) || (!mappings.ready && mappings.failed) || (!times.ready && times.failed) ||
            (!syllabus.ready && syllabus.failed) {
            return .init(title: NSLocalizedString("保存データを読み込めません", comment: "Status dashboard label describing local data or service availability."), tone: .unavailable)
        }
        if !application.readyForCurrentPeriod || !materials.ready || !specials.ready || !events.ready || !links.ready || !mappings.ready || !times.ready || !syllabus.ready {
            return .init(title: NSLocalizedString("保存データを確認中", comment: "Status dashboard label describing local data or service availability."), tone: .checking)
        }
        return .init(title: NSLocalizedString("保存先を利用可能", comment: "Status dashboard label describing local data or service availability."), tone: .good)
    }

    static func selectedYear(_ value: String, today: SchoolDate) -> Int? {
        let value = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.isEmpty { return today.schoolYear }
        guard value.count == 4, let year = Int(value), (1900...9998).contains(year) else { return nil }
        return year
    }
}

@MainActor
private extension FileStatusPresentation {
    func applyingPipeline(_ source: FileRefreshDiagnostics.Source?) -> DataUpdateState {
        guard let source, let operation = FilePipeline.shared.snapshot[source] else { return updateState }
        switch operation.stage {
        case .queued, .access, .acquiring, .checkingDigest, .parsing, .validating, .saving:
            return .checking
        case .failed, .timedOut, .recovering:
            return hasSavedAnalysis ? .failed : .unavailable
        case .succeeded, .unchanged, .cancelled:
            return updateState
        }
    }
}

struct AppStatusSummaryRow: View {
    @ObservedObject var materials: MaterialsModel
    @ObservedObject var specialSchedules: SpecialSchedulesModel
    @ObservedObject var schoolEvents: SchoolEventsModel
    @ObservedObject var mappings: MappingModel
    @EnvironmentObject private var links: LinksModel
    @EnvironmentObject private var times: TimetableTimesModel
    @EnvironmentObject private var syllabus: SyllabusModel
    @ObservedObject private var services = ApplicationData.shared.serviceStatus
    @ObservedObject private var application = ApplicationData.shared
    @ObservedObject private var fileStages = FileStageActivity.shared
    @AppStorage("eventsSelectedSchoolYear") private var yearValue = ""
    @AppStorage("timetableSelectedClasses") private var selectedClasses = ""

    var body: some View {
        let evidence = AppStatusEvidence(materials: materials, specials: specialSchedules, events: schoolEvents,
            mappings: mappings, links: links, times: times, syllabus: syllabus, services: services, application: application,
            year: AppStatusEvidence.selectedYear(yearValue, today: SchoolDate.today()), selectedClasses: selectedClasses)
        VStack(alignment: .leading, spacing: 4) {
            StatusLabel(value: evidence.summary)
            Text("利用中のデータ").font(.caption).foregroundStyle(.secondary)
            ForEach(evidence.serviceWarnings) { service in
                Text("\(service.title)の稼働状況を確認してください。").font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct AppStatusView: View {
    @ObservedObject var materials: MaterialsModel
    @ObservedObject var specialSchedules: SpecialSchedulesModel
    @ObservedObject var schoolEvents: SchoolEventsModel
    @ObservedObject var mappings: MappingModel
    @EnvironmentObject private var links: LinksModel
    @EnvironmentObject private var times: TimetableTimesModel
    @EnvironmentObject private var syllabus: SyllabusModel
    @EnvironmentObject private var account: AccountDataModel
    @ObservedObject private var application = ApplicationData.shared
    @ObservedObject private var fileStages = FileStageActivity.shared
    @ObservedObject private var services = ApplicationData.shared.serviceStatus
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("eventsSelectedSchoolYear") private var yearValue = ""
    @AppStorage("timetableSelectedClasses") private var selectedClasses = ""
    @State private var visible = false
    @State private var owner = UUID()
    @State private var backgroundRefreshPending: Bool?
    @ObservedObject private var statusCheck = StatusCheckCenter.shared
    @ObservedObject private var fileChecks = FileCheckCenter.shared

    private var evidence: AppStatusEvidence {
        .init(materials: materials, specials: specialSchedules, events: schoolEvents, mappings: mappings,
              links: links, times: times, syllabus: syllabus, services: services, application: application,
              year: AppStatusEvidence.selectedYear(yearValue, today: SchoolDate.today()), selectedClasses: selectedClasses)
    }

    private var canRefreshDistributedData: Bool {
        visible && scenePhase == .active && application.readyForCurrentPeriod && !account.busy
    }

    var body: some View {
        List {
            Section {
                StatusRow(title: String(localized: "利用中のデータの確認状況"), status: evidence.summary)
                    .accessibilityIdentifier("status-data-summary")
                ForEach(evidence.serviceWarnings) { service in
                    Text("\(service.title)の稼働状況を確認してください。").font(.caption).foregroundStyle(.secondary)
                }
                statusCheckSection
            }
            distributedData
            fileData
            Section("サービス稼働状況") {
                ForEach(MonitoredService.allCases) { service in
                    NavigationLink {
                        ServiceStatusView(service: service, model: services)
                    } label: {
                        StatusRow(title: service.title, status: services.cache.presentation(for: service, at: Date()))
                    }.accessibilityIdentifier("status-service-\(service.id)")
                }
                Link("公開ステータスページ", destination: ServiceStatusModel.pageURL)
                if let checked = services.cache.checkedAt {
                    LabeledContent("稼働情報の取得") { Text(checked, format: JapaneseDateDisplay.timestamp) }
                        .font(.caption)
                }
                if services.checking { LoadingRow(title: "稼働状況を確認中⋯") }
                if services.cache.failed {
                    Text("稼働情報を取得できませんでした。サービスの停止を示すものではありません。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            deviceData
        }
        .navigationTitle("ステータス")
        .navigationBarTitleDisplayMode(.inline)
        // Pull to refresh is the same check as the button; its progress stays in the first section.
        .refreshable { startStatusCheck() }
        .onAppear { visible = true }
        .onDisappear { visible = false; services.endObserving(owner) }
        .task(id: visible && scenePhase == .active) {
            guard visible, scenePhase == .active else { services.endObserving(owner); return }
            services.beginObserving(owner)
            await services.refresh()
            while !Task.isCancelled {
                do { try await Task.sleep(nanoseconds: ServiceStatusModel.refreshNanoseconds) }
                catch { break }
                guard !Task.isCancelled else { break }
                await services.refresh()
            }
        }
        .task(id: canRefreshDistributedData) {
            await refreshDistributedData()
        }
    }

    private var distributedData: some View {
        Section {
            NavigationLink { SchoolEventsStatusDetailView(events: schoolEvents, evidence: evidence) } label: {
                StatusRow(title: String(localized: "学校行事"), status: evidence.eventsStatus, showsDetail: false)
            }.accessibilityIdentifier("status-events")
            NavigationLink { LinksDataDetailView() } label: {
                StatusRow(title: String(localized: "リンク一覧"), status: evidence.linkStatus, showsDetail: false)
            }.accessibilityIdentifier("status-links")
            NavigationLink { MappingSettingsView(model: mappings) } label: {
                StatusRow(title: String(localized: "名称データ"), status: evidence.mappingStatus, showsDetail: false)
            }.accessibilityIdentifier("status-mappings")
            NavigationLink { TimetableTimesDetailView() } label: {
                StatusRow(title: String(localized: "授業時刻"), status: evidence.timesStatus, showsDetail: false)
            }.accessibilityIdentifier("status-times")
            NavigationLink { SyllabusDetailView() } label: {
                StatusRow(title: String(localized: "シラバス"), status: evidence.syllabusStatus, showsDetail: false)
            }.accessibilityIdentifier("status-syllabus")
            NavigationLink("学校アカウントで更新") { AccountDataSettingsView() }
        } header: { Text("配信データ") }
    }

    /// One row; each file's state, the check of selected files and its result are on the
    /// Timetable Files screen (#237).
    private var fileData: some View {
        Section {
            NavigationLink { materialSettings } label: {
                StatusRow(title: String(localized: "時間割ファイル"), status: evidence.fileSummary, showsDetail: false)
            }.accessibilityIdentifier("status-files")
        }
    }

    private var materialSettings: some View {
        MaterialsView(model: materials, specialSchedules: specialSchedules, schoolEvents: schoolEvents, mappings: mappings)
    }

    /// The device's own state. The network and the saved data appear here only when they stop a
    /// check; in the normal case they are under Diagnostics (#237).
    private var deviceData: some View {
        Section("この端末") {
            if evidence.networkStatus.needsAttention {
                StatusRow(title: String(localized: "ネットワーク"), status: evidence.networkStatus)
                    .accessibilityIdentifier("status-device-network")
            }
            if evidence.storageStatus.needsAttention {
                StatusRow(title: String(localized: "ローカル保存データ"), status: evidence.storageStatus)
                    .accessibilityIdentifier("status-device-storage")
            }
            backgroundRefreshStatus
            NavigationLink("診断") { StatusDiagnosticsView(evidence: evidence) }
                .accessibilityIdentifier("status-diagnostics")
        }
    }

    /// Only the short state here; requests, the current reservation and runs are on the details screen (#261).
    private var backgroundRefreshStatus: some View {
        NavigationLink { BackgroundRefreshDetailView() } label: {
            StatusRow(title: String(localized: "バックグラウンド更新"), status: .backgroundRefresh(backgroundRefreshState), showsDetail: false)
        }
        .accessibilityIdentifier("status-background-refresh")
        .task(id: scenePhase == .active) {
            guard scenePhase == .active else { return }
            backgroundRefreshPending = await BackgroundRefresh.pendingRequestExists()
        }
    }

    private var backgroundRefreshState: BackgroundRefreshState {
        .derive(BackgroundRefresh.diagnostics(), deniedInSettings: UIApplication.shared.backgroundRefreshStatus == .denied,
                pending: backgroundRefreshPending)
    }

    /// 「更新状況を確認」: the data in use and the service information, in one operation (#237).
    /// It never starts a school account sign-in, a file picker or a first download. Its progress
    /// and result are shared, so they stay after leaving and reopening the screen.
    @ViewBuilder private var statusCheckSection: some View {
        Button("更新状況を確認", systemImage: "arrow.clockwise") { startStatusCheck() }
            .disabled(statusCheck.running || account.busy)
            .accessibilityIdentifier("status-check")
        if statusCheck.running {
            LoadingRow(title: "更新状況を確認中⋯")
            if let run = fileChecks.statusFiles, run.id == statusCheck.files { FileCheckRunView(run: run) }
            Button("中止", systemImage: "xmark.circle", role: .cancel) { statusCheck.cancel() }
                .disabled(statusCheck.cancelled)
                .accessibilityIdentifier("status-check-cancel")
        } else if let finished = statusCheck.finishedAt {
            VStack(alignment: .leading, spacing: 4) {
                StatusLabel(value: .init(title: statusCheck.headline, tone: statusCheck.tone)).font(.subheadline)
                ForEach(statusCheck.details, id: \.self) { line in
                    Text(line).font(.caption).foregroundStyle(.secondary)
                }
                Text("\(Text(finished, format: JapaneseDateDisplay.timestamp))に完了").font(.caption).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("status-check-result")
        }
    }

    private func startStatusCheck() {
        guard visible, scenePhase == .active else { return }
        statusCheck.start(.init(materials: materials, specials: specialSchedules, events: schoolEvents, mappings: mappings,
                                links: links, times: times, syllabus: syllabus, account: account, services: services, application: application,
                                year: evidence.year))
    }

    private func refreshDistributedData() async {
        guard !Task.isCancelled, canRefreshDistributedData else { return }
        schoolEvents.reevaluate()
        async let linkCheck: Void = links.refresh(force: true)
        async let mappingCheck: Void = mappings.checkInBackground()
        async let timesCheck: Void = times.check()
        async let syllabusCheck: Void = syllabus.check()
        _ = await (linkCheck, mappingCheck, timesCheck, syllabusCheck)
    }
}

/// Background updates in detail (#257, #261): the last request, whether iOS holds a reservation
/// now, and the last run. It shows fixed kinds, times and an error code only.
struct BackgroundRefreshDetailView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var pending: Bool?

    var body: some View {
        let record = BackgroundRefresh.diagnostics()
        let state = BackgroundRefreshState.derive(record, deniedInSettings: UIApplication.shared.backgroundRefreshStatus == .denied,
                                                  pending: pending)
        List {
            Section {
                StatusRow(title: String(localized: "バックグラウンド更新"), status: .backgroundRefresh(state))
            } footer: {
                Text("最短で1時間後に予約します。実行する時刻はiPhoneが決め、毎時の実行は保証されません。")
            }
            Section("予約") {
                Self.date(String(localized: "最後に依頼"), record.lastAttemptAt)
                Self.date(String(localized: "最後に受付"), record.lastScheduledAt)
                LabeledContent("現在の予約") {
                    switch pending {
                    case true?: Text("あり")
                    case false?: Text("なし")
                    case nil: Text("未確認")
                    }
                }
                if let reservation = record.reservation, reservation != .scheduled {
                    LabeledContent("エラー") {
                        Text(verbatim: Self.errorText(reservation, code: record.lastErrorCode))
                    }
                }
            }
            Section("実行") {
                Self.date(String(localized: "最後に実行"), record.lastExecutionAt)
                Self.date(String(localized: "最後に完了"), record.lastExecutionFinishedAt)
                LabeledContent("実行結果") { Text(Self.executionTitle(record)) }
            }
        }
        .navigationTitle("バックグラウンド更新")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("status-background-refresh-detail")
        .task(id: scenePhase == .active) {
            guard scenePhase == .active else { return }
            pending = await BackgroundRefresh.pendingRequestExists()
        }
    }

    static func errorText(_ reservation: BackgroundRefreshDiagnostics.Reservation, code: Int?) -> String {
        let kind = switch reservation {
        case .unavailable: NSLocalizedString("利用できません", comment: "Background update error kind.")
        case .notPermitted: NSLocalizedString("許可されていません", comment: "Background update error kind.")
        case .pendingLimit: NSLocalizedString("予約数の上限", comment: "Background update error kind.")
        case .otherFailure, .scheduled: NSLocalizedString("その他", comment: "Background update error kind.")
        }
        guard let code else { return kind }
        return String.localizedStringWithFormat(NSLocalizedString("%1$@（コード %2$lld）", comment: "Background update error kind and the scheduler's error code."), kind, code)
    }

    static func executionTitle(_ record: BackgroundRefreshDiagnostics) -> String {
        guard record.lastExecutionAt != nil else { return NSLocalizedString("記録なし", comment: "Background update run result.") }
        return switch record.lastExecutionResult {
        case .completed: NSLocalizedString("完了", comment: "Background update run result.")
        case .cancelled: NSLocalizedString("時間切れで中断", comment: "Background update run result: iOS ended the run's time first.")
        case .interrupted: NSLocalizedString("アプリを開いたため中断", comment: "Background update run result: the user opened the app during the run.")
        case .skipped: NSLocalizedString("実行できる状態でないため省略", comment: "Background update run result: the saved data was locked or could not be prepared.")
        case nil: NSLocalizedString("実行中または終了を記録できませんでした", comment: "Background update run result: no end was recorded.")
        }
    }

    static func date(_ label: String, _ date: Date?) -> some View {
        LabeledContent(label) {
            if let date { Text(date, format: JapaneseDateDisplay.timestamp) }
            else { Text("記録なし") }
        }
    }
}

/// Device details for investigating a problem (#237). They are not part of whether the data
/// is up to date, so the status screen shows them only when they stop a check.
struct StatusDiagnosticsView: View {
    let evidence: AppStatusEvidence
    @State private var copied = false

    var body: some View {
        List {
            Section {
                StatusRow(title: String(localized: "ネットワーク"), status: evidence.networkStatus)
                    .accessibilityIdentifier("status-diagnostics-network")
                StatusRow(title: String(localized: "ローカル保存データ"), status: evidence.storageStatus)
                    .accessibilityIdentifier("status-diagnostics-storage")
            }
            Section {
                Button("ファイル更新の記録をコピー", systemImage: "doc.on.doc") {
                    UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: FileRefreshDiagnostics.shared.report]],
                        options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(600)])
                    copied = true
                }
                if copied { Text("ファイル更新の記録をコピーしました。").font(.footnote).foregroundStyle(.secondary) }
            } footer: {
                Text("ファイル更新の処理記録だけをコピーします。ファイル名・本文・認証情報は含めず、自動送信もしません。")
            }
        }
        .navigationTitle("診断")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The status screen's 「更新状況を確認」 (#237). One shared run, so its progress and result
/// survive leaving the screen. Its files are their own scope and never replace the result of
/// the Timetable Files screen's check.
@MainActor
final class StatusCheckCenter: ObservableObject {
    static let shared = StatusCheckCenter()

    struct Models {
        let materials: MaterialsModel
        let specials: SpecialSchedulesModel
        let events: SchoolEventsModel
        let mappings: MappingModel
        let links: LinksModel
        let times: TimetableTimesModel
        let syllabus: SyllabusModel
        let account: AccountDataModel
        let services: ServiceStatusModel
        let application: ApplicationData
        let year: Int?
    }

    @Published private(set) var running = false
    @Published private(set) var files: UUID?
    @Published private(set) var finishedAt: Date?
    /// The first sentence of the result, for example 「確認が完了しました。」.
    @Published private(set) var headline = ""
    /// One line per kind of data that has something to tell.
    @Published private(set) var details: [String] = []
    @Published private(set) var tone: StatusPresentation.Tone = .good
    private var task: Task<Void, Never>?
    private var models: Models?
    private var eventsYear: Int?
    /// This check's own School Events request is still running.
    private var eventsRunning = false
    /// The distributed data was actually checked by this run (not skipped).
    private var distributedChecked = false
    @Published private(set) var cancelled = false
    /// After a cancel, how long to wait for running files to report their end.
    private static let cancelWait: TimeInterval = 60

    func start(_ models: Models) {
        guard !running else { return }
        running = true
        cancelled = false
        self.models = models
        eventsYear = nil
        eventsRunning = false
        distributedChecked = false
        files = FileCheckCenter.shared.checkSelectedFiles(materials: models.materials, specials: models.specials, scope: .statusCheck)
        task = Task { [weak self] in
            guard let self else { return }
            async let serviceCheck: Void = models.services.refresh()
            if models.application.readyForCurrentPeriod, !models.account.busy, !Task.isCancelled {
                models.events.reevaluate()
                async let linkCheck: Void = models.links.refresh(force: true)
                async let mappingCheck: Void = models.mappings.checkInBackground()
                async let timesCheck: Void = models.times.check()
                async let syllabusCheck: Void = models.syllabus.check()
                _ = await (linkCheck, mappingCheck, timesCheck, syllabusCheck)
                self.distributedChecked = !Task.isCancelled
            }
            // Only a year that is already saved; a first download stays an explicit operation.
            if !Task.isCancelled, let year = models.year, models.events.saved[year] != nil, let events = models.events.fetch(year: year) {
                self.eventsYear = year
                self.eventsRunning = true
                await events.value
                self.eventsRunning = false
            }
            if let files = self.files { await FileCheckCenter.shared.waitUntilFinished(files) }
            // A cancel ends the waits above early; files that were running still report how
            // they ended, so the result can count them.
            if self.cancelled, let files = self.files {
                await FileCheckCenter.shared.waitUntilFinished(files, honoringCancellation: false, limit: Self.cancelWait)
            }
            await serviceCheck
            self.finish()
        }
    }

    /// Stops this check only: its own files, its own School Events request and its requests
    /// for the distributed data. Other operations are left alone.
    func cancel() {
        guard running, !cancelled, let models else { return }
        cancelled = true
        task?.cancel()
        if let run = FileCheckCenter.shared.run(files), !run.isFinished {
            // Only this run's own work is stopped. A file another unfinished check also waits
            // for is left to that check. A file busy with a selection, a re-download or an
            // automatic check, or waiting in a queue, is left alone too.
            let center = FileCheckCenter.shared
            for source in run.sources where !run.outcome(source).isFinished && !center.isAwaited(source, byOtherThan: run.id) {
                if let kind = MaterialKind(rawValue: source.rawValue) { models.materials.pendingManualChecks.remove(kind) }
                if let kind = SpecialScheduleKind(rawValue: source.rawValue) { models.specials.pendingManualChecks.remove(kind) }
            }
            // The run is read again here so a check that began since the last refresh counts as ours.
            // One observation, so the statuses and the busy files agree with each other.
            let observation = FilePipeline.shared.observation
            var current = run
            current.adopt(operations: models.materials.checkOperations.merging(models.specials.checkOperations) { $1 })
            current.update(statuses: observation.statuses)
            let running = Set([models.materials.currentOperationID, models.specials.currentOperationID].compactMap { $0 })
            let stop = current.sourcesToStop(statuses: observation.statuses, running: running, active: observation.activeSources)
                .filter { !center.isAwaited($0, byOtherThan: run.id) }
            // A file left to another request is still skipped by this run's own operation when it gets there.
            func ownUnfinished(of operation: UUID?) -> Set<FileRefreshDiagnostics.Source> {
                guard let operation else { return [] }
                return Set(current.sources.filter {
                    !current.outcome($0).isFinished && current.requests[$0]?.contains(operation) == true && !center.isAwaited($0, byOtherThan: run.id)
                })
            }
            models.materials.skipInCurrentOperation(ownUnfinished(of: models.materials.currentOperationID))
            models.specials.skipInCurrentOperation(ownUnfinished(of: models.specials.currentOperationID))
            if !stop.isEmpty { FilePipeline.shared.cancel(stop) }
            center.cancel(files)
        }
        if eventsRunning { models.events.cancel() }
    }

    private func finish() {
        guard let models else { return }
        var lines: [String] = []
        var attention = false
        let fileRun = FileCheckCenter.shared.run(files)
        if let message = fileRun?.resultMessage {
            lines.append(message)
            if fileRun?.resultTone == .attention { attention = true }
        }
        // The files can also be stopped from the Timetable Files screen or a file's details.
        let filesCancelled = FileCheckCenter.shared.wasCancelledByUser(files)
        if !cancelled && distributedChecked {
            // Data that was never acquired has nothing to update; its own row says so.
            let distributed: [(String, Bool, Bool)] = [
                (String(localized: "リンク一覧"), models.links.saved != nil && models.links.updateAvailable, models.links.failed),
                (String(localized: "名称データ"), models.mappings.current != nil && models.mappings.updateAvailable, models.mappings.failed),
                (String(localized: "授業時刻"), models.times.current != nil && models.times.updateAvailable, models.times.failed),
                (String(localized: "シラバス"), models.syllabus.current != nil && models.syllabus.updateAvailable, models.syllabus.failed),
            ]
            let separator = NSLocalizedString("、", comment: "Separator between file type names.")
            let updates = distributed.filter { $0.1 }.map(\.0), failures = distributed.filter { $0.2 }.map(\.0)
            if !updates.isEmpty {
                lines.append(String.localizedStringWithFormat(NSLocalizedString("%@に更新があります。学校アカウントで更新できます。", comment: "Result of the status check: distributed data with a newer version. The argument lists the data names."), updates.joined(separator: separator)))
                attention = true
            }
            if !failures.isEmpty {
                lines.append(String.localizedStringWithFormat(NSLocalizedString("%@の更新状況を確認できませんでした。", comment: "Result of the status check: distributed data whose version could not be checked. The argument lists the data names."), failures.joined(separator: separator)))
                attention = true
            }
        }
        if !cancelled, let year = eventsYear, let line = Self.eventsResult(models: models, year: year) {
            lines.append(line.text)
            attention = attention || line.attention
        }
        if cancelled || filesCancelled {
            headline = NSLocalizedString("更新状況の確認を中止しました。", comment: "Result of the status check after the user cancelled it.")
            tone = .neutral
        } else if attention {
            headline = NSLocalizedString("確認が必要なデータがあります。", comment: "Result of the status check when something needs the user's attention.")
            tone = .attention
        } else {
            headline = NSLocalizedString("確認が完了しました。", comment: "Result of the status check when nothing needs the user's attention. The lines below say what was checked.")
            tone = .good
        }
        details = lines
        finishedAt = Date()
        running = false
        task = nil
    }

    private static func eventsResult(models: Models, year: Int) -> (text: String, attention: Bool)? {
        if models.events.failed && models.events.resultConcerns(year: year) {
            return (NSLocalizedString("学校行事を確認できませんでした。", comment: "Result of the status check: the School Events check failed."), true)
        }
        let source = models.services.eventsPresentation(models.events, year: year)
        if source?.updateWaiting == true {
            return (NSLocalizedString("学校行事は配信元の更新待ちです。", comment: "Result of the status check: the publisher has not yet updated School Events."), true)
        }
        if source?.evidence == .checking || models.events.isChecking(year: year) {
            return (NSLocalizedString("学校行事を確認しました。元PDFは配信元で確認中です。", comment: "Result of the status check: School Events checked while the publisher still checks the original PDF."), false)
        }
        return (NSLocalizedString("学校行事を確認しました。", comment: "Result of the status check: School Events were checked."), false)
    }
}
