import os
import SwiftUI
import UIKit
import Combine
import Network

/// One owner for foreground and background work. Stores and serial import
/// workers are shared so a refresh cannot overwrite another instance's state.
@MainActor
final class ApplicationData: ObservableObject {
    static let shared = ApplicationData()
    static let signposter = OSSignposter(subsystem: "jp.n624.takupoke", category: "Launch")

    let recovery = PDFRecoveryCoordinator()
    let materials = MaterialsModel()
    let specialSchedules = SpecialSchedulesModel()
    let schoolEvents = SchoolEventsModel(canAccessData: { UIApplication.shared.isProtectedDataAvailable }, startsActive: false)
    let mappings = MappingModel()
    let links = LinksModel()
    let times = TimetableTimesModel()
    let syllabus = SyllabusModel()
    let syllabusDepartment = SyllabusDepartmentModel()
    let account = AccountDataModel()
    let notifications = ScheduleNotifications()
    let countdown = CountdownModel()
    let projections = TimetableProjectionCache(suspended:true)
    let textMeasurements = TimetableTextMeasurements()
    let homeClock = HomeScheduleClock()
    let serviceStatus = ServiceStatusModel()
    @Published private(set) var networkPath: NetworkPathState?

    func scheduleSourceIndex(materials:MaterialsModel,specials:SpecialSchedulesModel,events:SchoolEventsModel) -> TimetableSchedule.SourceIndex {
        projections.sourceIndex(for:.init(materials:materials.scheduleGeneration,specials:specials.scheduleGeneration,events:events.scheduleGeneration)) {
            TimetableSchedule.SourceIndex(materials:materials.scheduleMaterials,
                events:events.analysis,specials:specials.scheduleAnalyses)
        }
    }

    @Published private(set) var ready = false {
        didSet { if !ready { WidgetSnapshotStore.invalidate(forgetRevision: true) } }
    }
    @Published private(set) var loadedPeriod: SchoolDataPeriod?
    var readyForCurrentPeriod: Bool { ready && loadedPeriod == SchoolDataPeriod.current() }
    @Published private(set) var retentionFailure = false
    @Published var retentionNotice = false
    @Published var recoveredRetention: String?
    @Published private(set) var retentionFailureReason: SchoolDataRetention.Failure?
    var canRecoverRetention: Bool { retentionFailureReason == .invalidMarker }
    var retentionFailureMessage: String { retentionFailureReason?.message ?? SchoolDataRetention.Failure.cleanup.message }
    private var preparing = false
    private var backgroundRefresh: Task<Bool, Never>?  // true when the run checked something (#261)
    private var observations = Set<AnyCancellable>()
    private let eventsNetwork = NWPathMonitor()

    init() {
        materials.$ready.sink { [weak self] _ in self?.checkNotificationsWhenActive() }.store(in: &observations)
        specialSchedules.$ready.sink { [weak self] _ in self?.checkNotificationsWhenActive() }.store(in: &observations)
        materials.$state.sink { [weak self] _ in self?.checkNotificationsWhenActive() }.store(in: &observations)
        specialSchedules.$records.sink { [weak self] _ in self?.checkNotificationsWhenActive() }.store(in: &observations)
        specialSchedules.$sources.sink { [weak self] _ in self?.checkNotificationsWhenActive() }.store(in: &observations)
        eventsNetwork.pathUpdateHandler = { [weak self] path in
            let reachable = path.status == .satisfied
            // Derived from `reachable` so the simulator fixture's offline path also reaches the status screen.
            let state: NetworkPathState = reachable ? .satisfied
                : path.status == .requiresConnection ? .requiresConnection : .unsatisfied
            Task { @MainActor [weak self] in
                if self?.networkPath != state { self?.networkPath = state }
                self?.schoolEvents.setNetworkReachable(reachable)
            }
        }
        NotificationCenter.default.publisher(for: UIApplication.protectedDataWillBecomeUnavailableNotification)
            .sink { _ in WidgetSnapshotStore.invalidate() }.store(in: &observations)
        eventsNetwork.start(queue: DispatchQueue(label: "jp.n624.takupoke.events-network"))
        countdown.onChange = { [weak self] in
            guard let self else { return false }
            return self.retentionFailure ? self.updatePublicCountdown() : self.updateCountdown()
        }
        schoolEvents.$saved.sink { [weak self] _ in self?.checkCountdownWhenActive() }.store(in: &observations)
        schoolEvents.$sourcePresentationRevision.sink { [weak self] _ in self?.checkCountdownWhenActive() }.store(in: &observations)
        materials.$state.sink { [weak self] _ in self?.checkCountdownWhenActive() }.store(in: &observations)
        materials.$ready.sink { [weak self] _ in self?.checkCountdownWhenActive() }.store(in: &observations)
        materials.$failed.sink { [weak self] _ in self?.checkCountdownWhenActive() }.store(in: &observations)
        specialSchedules.$ready.sink { [weak self] _ in self?.checkCountdownWhenActive() }.store(in: &observations)
        specialSchedules.$failed.removeDuplicates().sink { [weak self] _ in self?.checkCountdownWhenActive() }.store(in: &observations)
        specialSchedules.$records.sink { [weak self] _ in self?.checkCountdownWhenActive() }.store(in: &observations)
        specialSchedules.$sources.sink { [weak self] _ in self?.checkCountdownWhenActive() }.store(in: &observations)
        // #251: rewrite the widgets' snapshot after analysis or saving, applied changes, edited
        // countdowns, newly fetched events or names, and a new day.
        for publisher in [materials.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
                          specialSchedules.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
                          schoolEvents.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
                          mappings.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
                          times.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
                          countdown.objectWillChange.map { _ in () }.eraseToAnyPublisher(),
                          homeClock.$epoch.map { _ in () }.eraseToAnyPublisher()] {
            publisher.sink { [weak self] in self?.scheduleWidgetSnapshot() }.store(in: &observations)
        }
        // The names are made from the timetable files and the syllabus.
        for publisher in [materials.$state.map { _ in () }.eraseToAnyPublisher(), materials.$ready.map { _ in () }.eraseToAnyPublisher(),
                          materials.$failed.map { _ in () }.eraseToAnyPublisher(),
                          specialSchedules.$records.map { _ in () }.eraseToAnyPublisher(), specialSchedules.$ready.map { _ in () }.eraseToAnyPublisher(),
                          specialSchedules.$failed.map { _ in () }.eraseToAnyPublisher(),
                          syllabus.$current.map { _ in () }.eraseToAnyPublisher(), syllabus.$ready.map { _ in () }.eraseToAnyPublisher(),
                          syllabus.$failed.map { _ in () }.eraseToAnyPublisher()] {
            publisher.sink { [weak self] in self?.scheduleNames() }.store(in: &observations)
        }
        mappings.$current.sink { [weak self] _ in
            self?.checkCountdownWhenActive()
            self?.checkNotificationsWhenActive()
        }.store(in: &observations)
        homeClock.$epoch.sink { [weak self] _ in self?.checkCountdownWhenActive() }.store(in: &observations)
        NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .receive(on: RunLoop.main)
            .map { _ in
                let defaults = UserDefaults.standard
                return [defaults.string(forKey: "timetableSelectedClasses") ?? "", String(defaults.bool(forKey: "timetableInternationalStudent")),
                        defaults.string(forKey: ArtElective.storageKey) ?? "",
                        // #251: the changes widget follows the changes list's classes.
                        defaults.string(forKey: "timetableChangeClasses") ?? "",
                        defaults.string(forKey: ChangeNormalizer.schoolYearSettingKey) ?? "",
                        String(defaults.object(forKey: "timetableIncludesChanges") as? Bool ?? true)]
            }.removeDuplicates()
            .sink { [weak self] _ in
                self?.checkCountdownWhenActive()
                self?.checkNotificationsWhenActive()
                self?.scheduleWidgetSnapshot()
            }.store(in: &observations)
        NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification)
            .receive(on: RunLoop.main)
            .map { _ in
                ["timetableSelectedClasses", SyllabusLinkPolicy.storageKey].map { UserDefaults.standard.string(forKey: $0) ?? "" }
            }.removeDuplicates()
            .sink { [weak self] _ in self?.followSyllabusSettings() }.store(in: &observations)
    }

    /// A changed class or department needs the syllabus of another department.
    private func followSyllabusSettings() {
        guard readyForCurrentPeriod, UIApplication.shared.applicationState != .background else { return }
        Task { await syllabusDepartment.refresh() }
    }

    private var namesScheduled = false

    /// The publishers fire before the new value is stored, so the names follow once it is.
    private func scheduleNames() {
        guard !namesScheduled else { return }
        namesScheduled = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.namesScheduled = false
            self.updateNames()
        }
    }

    /// Waits for every source to be read, or to have failed, so the names are not made twice at launch.
    private func updateNames() {
        guard loadedPeriod != nil, materials.ready || materials.failed, specialSchedules.ready || specialSchedules.failed,
              syllabus.ready || syllabus.failed else { return }
        mappings.update(from: .init(
            key: .init(materials: materials.scheduleGeneration, specials: specialSchedules.scheduleGeneration,
                       syllabus: syllabus.current?.revision, schoolYear: SchoolDate.today().schoolYear),
            timetable: materials.state.pdfAnalyses?[MaterialKind.timetable.rawValue], changes: materials.state.changeAnalysis,
            specials: specialSchedules.scheduleAnalyses, syllabus: syllabus.current?.data))
    }

    /// The names of what is saved now, for work that decides with them once.
    private func currentNames() async {
        updateNames()
        await mappings.waitUntilCurrent()
    }

    private var widgetSnapshotScheduled = false
    /// The latest scheduled snapshot, up to its file.
    private var widgetSnapshotUpdate: Task<Void, Never>?

    /// Coalesces the changes of half a second into one snapshot (#251). objectWillChange fires before
    /// the new value is stored; the snapshot is built after it. Nothing is built while a source is
    /// loading or analyzing; the change that ends it schedules the snapshot again.
    func scheduleWidgetSnapshot() {
        guard !widgetSnapshotScheduled else { return }
        WidgetSnapshotStore.invalidate()
        widgetSnapshotScheduled = true
        widgetSnapshotUpdate = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard let self else { return }
            self.widgetSnapshotScheduled = false
            if WidgetSnapshotStore.isAvailable, self.canPublishWidgetSnapshot {
                await WidgetSnapshotBuilder.preparePersonalEvents(at: self.homeClock.currentDate)
            }
            await self.publishWidgetSnapshot()?.value
        }
    }

    /// Returns once no newer snapshot replaced the one waited for. Cancellation (the end of a
    /// background run's time) ends only this wait; the snapshot itself continues.
    private func waitForWidgetSnapshot() async {
        var waited: Task<Void, Never>?
        while !Task.isCancelled, let update = widgetSnapshotUpdate, update != waited {
            waited = update
            let finished = AsyncStream<Void> { continuation in
                Task { await update.value; continuation.finish() }
            }
            for await _ in finished {}
        }
    }

    private func publishWidgetSnapshot() -> Task<Void, Never>? {
        // Without an App Group container (UI-test builds) nothing is built.
        guard WidgetSnapshotStore.isAvailable, canPublishWidgetSnapshot else { return nil }
        switch WidgetSnapshotBuilder.capture(from: self, at: homeClock.currentDate) {
        case .input(let input):
            return WidgetSnapshotStore.publish(input) { [weak self] in
                guard let self, self.canPublishWidgetSnapshot,
                      case .input(let current) = WidgetSnapshotBuilder.capture(from: self, at: self.homeClock.currentDate)
                else { return false }
                return current.revision == input.revision
            }
        case .noClass: return WidgetSnapshotStore.removeWithoutClass()
        case .notReady: break
        }
        return nil
    }

    private var canPublishWidgetSnapshot: Bool {
        readyForCurrentPeriod && !preparing && UIApplication.shared.isProtectedDataAvailable &&
            !materials.busy && !specialSchedules.busy && !schoolEvents.busy
    }

    private var countdownUpdateScheduled = false

    private func checkCountdownWhenActive() {
        guard !countdownUpdateScheduled else { return }
        countdownUpdateScheduled = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.countdownUpdateScheduled = false
            guard UIApplication.shared.applicationState == .active, !self.preparing else { return }
            if self.retentionFailure { self.updatePublicCountdown() }
            else { self.updateCountdown() }
        }
    }

    @discardableResult
    func updateCountdown() -> Bool {
        guard readyForCurrentPeriod, UIApplication.shared.isProtectedDataAvailable else { return false }
        countdown.update(using: self, at: homeClock.currentDate)
        return true
    }

    @discardableResult
    func updatePublicCountdown() -> Bool {
        guard retentionFailure, loadedPeriod == nil, UIApplication.shared.isProtectedDataAvailable else { return false }
        countdown.update(using: self, at: Date())
        return true
    }

    private var notificationCheckScheduled = false

    private func checkNotificationsWhenActive() {
        guard !notificationCheckScheduled else { return }
        notificationCheckScheduled = true
        Task { @MainActor [weak self] in
            guard let self else { return }
            // A change during drainPending must be able to enqueue the next input.
            self.notificationCheckScheduled = false
            guard self.readyForCurrentPeriod, UIApplication.shared.applicationState == .active else { return }
            await self.currentNames()
            guard self.readyForCurrentPeriod, UIApplication.shared.applicationState == .active,
                  let period = self.loadedPeriod else { return }
            await self.notifications.reconcile(state: self.materials.state, records: self.specialSchedules.records,
                                                sources: self.specialSchedules.sources, period: period,
                                                materialsReady: self.materials.ready, specialsReady: self.specialSchedules.ready,
                                                mapping: { self.mappings.current })
        }
    }

    func prepare() async -> Bool {
        guard UIApplication.shared.isProtectedDataAvailable else { return false }
        guard !preparing else { return false }
        preparing = true
        defer { preparing = false }
        do {
            let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                                  appropriateFor: nil, create: true)
            let retention = SchoolDataRetention(root: base)
            let period = SchoolDataPeriod.current()
            let installed: SchoolDataPeriod?
            let invalid: Bool
            do { installed = try retention.installedPeriod(); invalid = false }
            catch SchoolDataRetention.Failure.invalidMarker { installed = nil; invalid = true }
            if installed == period {
                try retention.finalizeUnverifiedArchive()
                try retention.saveProofForInstalledPeriod(period)
            }
            if installed != period {
                let hadPrivateData = SchoolDataRetention.privatePaths.contains {
                    FileManager.default.fileExists(atPath: base.appendingPathComponent($0).path)
                }
                ready = false
                // #251: the widgets' snapshot holds school data; it is removed on every path of the switch
                // (it also ends on the last day of its period, WidgetSnapshotBuilder.lastDay). Like the other
                // school data, the switch is not recorded until it is gone; the next activation retries.
                // A damaged record keeps its own reason, so its recovery stays available.
                guard await WidgetSnapshotStore.remove() else {
                    throw invalid ? SchoolDataRetention.Failure.invalidMarker : SchoolDataRetention.Failure.cleanup
                }
                // iOS may not answer the removal of the old notices. The switch does not wait for it: no countdown
                // of the old period is due later, and both notification owners remove the rest at their next update.
                await stopPrivateWork(resetNotifications: true)
                try Task.checkCancellation()
                // Protected data can become unavailable while workers unwind.
                guard UIApplication.shared.isProtectedDataAvailable else { return false }
                if invalid {
                    let keptCurrent = try retention.restoreInvalidPeriod(period)
                    retentionNotice = false
                    recoveredRetention = keptCurrent ? NSLocalizedString("保存期間の記録を復旧しました。", comment: "Message after restoring the school-data retention record.") :
                        NSLocalizedString("保存期間の記録を復旧しました。期間を確認できない資料は端末に保全しています。", comment: "Message after restoring the school-data retention record.")
                } else {
                    try retention.replace(with: period)
                    retentionNotice = hadPrivateData
                }
                FileRefreshDiagnostics.shared.clear()
                materials.resumeAfterRetention()
                specialSchedules.resumeAfterRetention()
            }
            try retention.finishRecovery()
            materials.resumeAfterRetention()
            specialSchedules.resumeAfterRetention()
            if loadedPeriod != period { loadedPeriod = period }
            if retentionFailure { retentionFailure = false }
            if retentionFailureReason != nil { retentionFailureReason = nil }
            projections.resume()
            textMeasurements.resume()
            homeClock.allow()
            if !ready { ready = true }
            return true
        } catch {
            ready = false
            retentionFailure = !Task.isCancelled
            retentionFailureReason = error as? SchoolDataRetention.Failure
            loadedPeriod = nil
            await stopPrivateWork()
            return false
        }
    }

    /// Without `resetNotifications` the saved data only cannot be opened now, so the reserved notices stay.
    private func stopPrivateWork(resetNotifications: Bool = false) async {
        projections.suspend()
        textMeasurements.suspend()
        homeClock.suspend()
        recovery.cancel()
        setFileMonitoring(false)
        account.cancel()
        // Invalidate pending reads before the first suspension of cleanup.
        schoolEvents.resetForRetention()
        mappings.resetForRetention()
        times.resetForRetention()
        syllabus.resetForRetention()
        syllabusDepartment.resetForRetention()
        if resetNotifications {
            await countdown.expirePrivateNotices()
            await notifications.resetForRetention()
        } else {
            countdown.hidePrivateCards()
            _ = await notifications.suspendForUnavailableData()
        }
        await syllabusDepartment.closeForRetention()
        await account.stopForRetention()
        await materials.closeForRetention()
        await specialSchedules.closeForRetention()
        links.resetForRetention()
    }

    func recoverRetention() async {
        guard canRecoverRetention, UIApplication.shared.isProtectedDataAvailable else { return }
        if await prepare() { await activate() }
    }

    func activate() async {
        #if os(iOS)
        let interval = Self.signposter.beginInterval("Activation", id: Self.signposter.makeSignpostID())
        defer { Self.signposter.endInterval("Activation", interval) }
        #endif
        guard UIApplication.shared.applicationState != .background else { return }
        // Hide the previous half even while an older refresh is unwinding.
        if ready && !readyForCurrentPeriod { ready = false }
        backgroundRefresh?.cancel()
        if let task = backgroundRefresh { _ = await task.value }
        let opening = !readyForCurrentPeriod
        guard await prepare() else {
            await activatePublicData()
            return
        }
        guard UIApplication.shared.applicationState != .background,
              UIApplication.shared.isProtectedDataAvailable else { return }
        mappings.resumeAfterRetention()
        times.resumeAfterRetention()
        syllabus.resumeAfterRetention()
        syllabusDepartment.resumeAfterRetention()
        // The tabs open without waiting for this one; it appears once it is read.
        syllabusDepartment.beginLoading()
        // These read on their own queues, alongside the saved syllabus and times.
        materials.loadIfNeeded()
        specialSchedules.loadIfNeeded()
        if !schoolEvents.ready || !times.ready || !syllabus.ready {
            // Keep the initial loading row until the timetable can use the saved
            // times. A retry must not dismantle an existing tab.
            if opening { ready = false }
            let generation = mappings.generation
            schoolEvents.beginLoading()
            times.beginLoading()
            syllabus.beginLoading()
            await schoolEvents.waitForLoad()
            await times.waitForLoad()
            await syllabus.waitForLoad()
            guard generation == mappings.generation, loadedPeriod == .current(),
                  UIApplication.shared.isProtectedDataAvailable else { return }
            if opening { ready = true }
            guard UIApplication.shared.applicationState != .background else { return }
        }
        schoolEvents.setSourceChecksActive(true)
        schoolEvents.refreshAtStartup()
        updateCountdown()
        // Changes that arrived while `ready` was closed were dropped; do not wait for the checks below.
        checkNotificationsWhenActive()
        scheduleWidgetSnapshot()
        scheduleNames()
        if UIApplication.shared.applicationState != .background { setFileMonitoring(true) }
        Task.detached(priority: .utility) { MappingModel.removeDownloadedNames() }
        async let linkCheck: Void = links.refresh()
        async let timeCheck: Void = checkTimes()
        async let syllabusCheck: Void = syllabus.refresh()
        async let departmentCheck: Void = syllabusDepartment.refresh()
        _ = await (linkCheck, timeCheck, syllabusCheck, departmentCheck)
        checkNotificationsWhenActive()
    }

    /// School Events are public and stay usable while the saved school data cannot be opened.
    private func activatePublicData() async {
        guard retentionFailure, UIApplication.shared.applicationState != .background,
              UIApplication.shared.isProtectedDataAvailable else { return }
        schoolEvents.beginLoading()
        await schoolEvents.waitForLoad()
        guard retentionFailure, UIApplication.shared.applicationState != .background,
              UIApplication.shared.isProtectedDataAvailable else { return }
        schoolEvents.setSourceChecksActive(true)
        schoolEvents.refreshAtStartup()
        updatePublicCountdown()
    }

    func setFileMonitoring(_ foreground: Bool) {
        schoolEvents.setSourceChecksActive(foreground)
        if foreground { homeClock.start() } else { homeClock.pause() }
        if !foreground { recovery.suspendForInactivity(); LocalRecoveryModelManager.shared.cancel() }
        materials.setFileMonitoring(foreground && ready)
        specialSchedules.setFileMonitoring(foreground && ready)
    }

    func refreshInBackground() async {
        // A second call joins nothing and records nothing; the running one records its own end.
        guard backgroundRefresh == nil, UIApplication.shared.applicationState == .background else { return }
        BackgroundRefresh.recordExecution()
        guard UIApplication.shared.isProtectedDataAvailable else {
            BackgroundRefresh.recordExecutionEnd(.skipped)
            return
        }
        let task = Task { @MainActor () -> Bool in
            let opening = !self.readyForCurrentPeriod
            guard await self.prepare() else { return false }
            // Foreground activation may have to cancel and join this cold start.
            // In that case it reopens the gate after joining the saved reads.
            if opening { self.ready = false }
            guard !Task.isCancelled else { return true }
            guard UIApplication.shared.isProtectedDataAvailable else { return false }
            self.mappings.resumeAfterRetention()
            self.times.resumeAfterRetention()
            self.syllabus.resumeAfterRetention()
            self.syllabusDepartment.resumeAfterRetention()
            let generation = self.mappings.generation
            self.setFileMonitoring(false)
            // Lesson times need the school account, so only their public revision is checked here.
            async let materials = self.materials.refreshInBackground()
            async let specials = self.specialSchedules.refreshInBackground()
            async let events = self.schoolEvents.refreshInBackground()
            async let distributed: Void = self.refreshDistributedDataInBackground()
            async let calendars: Void = WidgetSnapshotBuilder.refreshRegisteredCalendars()
            _ = await (materials, specials, events, distributed, calendars)
            if !Task.isCancelled, generation == self.mappings.generation,
               UIApplication.shared.isProtectedDataAvailable, let period = self.loadedPeriod, period == .current() {
                if opening { self.ready = true }
                await self.currentNames()
                self.updateCountdown()
                async let scheduleNotices: Void = self.notifications.reconcile(state: self.materials.state,
                    records: self.specialSchedules.records, sources: self.specialSchedules.sources, period: period,
                    materialsReady: self.materials.ready, specialsReady: self.specialSchedules.ready,
                    mapping: { self.mappings.current })
                await self.countdown.waitForNotificationReconciliation()
                await scheduleNotices
                // The process can be suspended as soon as this run ends.
                if !Task.isCancelled {
                    WidgetSnapshotBuilder.refreshPersonalEvents()
                    self.scheduleWidgetSnapshot()
                    await self.waitForWidgetSnapshot()
                }
            }
            return true
        }
        backgroundRefresh = task
        let ran = await withTaskCancellationHandler {
            await task.value
        } onCancel: { task.cancel() }
        backgroundRefresh = nil
        // A run whose data could not be prepared checked nothing (#261).
        // The expired time cancels this task as well; activate() cancels only the inner one.
        BackgroundRefresh.recordExecutionEnd(!ran ? .skipped : Task.isCancelled ? .cancelled
            : task.isCancelled ? .interrupted : .completed)
    }

    /// The sign-in for the lesson times checks their revision itself.
    private func checkTimes() async {
        if !account.busy { await times.check() }
    }

    private func refreshDistributedDataInBackground() async {
        guard !Task.isCancelled else { return }
        async let links: Void = self.links.refresh()
        async let times: Void = checkTimes()
        async let syllabus: Void = self.syllabus.refresh()
        async let department: Void = self.syllabusDepartment.refresh()
        _ = await (links, times, syllabus, department)
    }
}
