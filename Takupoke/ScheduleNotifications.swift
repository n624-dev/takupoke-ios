import os
import CryptoKit
import SwiftUI
import UIKit
import UserNotifications

@MainActor
final class ScheduleNotifications: NSObject, ObservableObject, UNUserNotificationCenterDelegate {
    static let updateIdentifiers = ScheduleUpdateNotice.Kind.allCases.flatMap(\.identifiers)
    private static let previousPeriodKey = "scheduleNoticesOfPreviousPeriodRemain"

    enum Status: Equatable {
        case confirmingCancellation, saveFailed, awaitingMaterials, unsupportedFormat, loadFailed, deliveryFailed, unconfirmedDelivery

        var message: String {
            switch self {
            case .confirmingCancellation:
                NSLocalizedString("処理中だった通知の取り消しを確認中です。", comment: "Notification settings: confirming cancellation of an in-flight request")
            case .saveFailed:
                NSLocalizedString("通知の更新確認を保存できませんでした。", comment: "Notification settings: failed to save the update comparison")
            case .awaitingMaterials:
                NSLocalizedString("現在の資料が準備できたら、通知の比較データを復旧します。",
                    comment: "Notification settings: comparison recovery waits for loaded documents")
            case .unsupportedFormat:
                NSLocalizedString("この版では通知の比較データを読み込めません。",
                    comment: "Notification settings: comparison data format is unsupported, the saved data is kept")
            case .loadFailed:
                NSLocalizedString("通知の比較データを読み込めませんでした。次の更新確認で再試行します。", comment: "Notification settings: comparison data could not be loaded")
            case .deliveryFailed:
                NSLocalizedString("更新通知を送信できませんでした。次の更新確認で再試行します。",
                    comment: "Notification settings: at least one enabled update alert failed to send")
            case .unconfirmedDelivery:
                NSLocalizedString("通知の送信結果を確認できません。iPhoneの応答を待っています。",
                    comment: "Notification settings: still waiting for the system to confirm delivery")
            }
        }
    }

    struct CountdownDestination: Identifiable {
        let target: CountdownNoticeTarget
        /// The scene iOS opened for the notification (UNNotificationResponse.targetScene); with several
        /// iPad windows that window shows it. Nil, or a scene that is gone, lets the first active window take it.
        var sceneID: String? = nil
        var id: CountdownNoticeTarget { target }
    }
    @Published var openedCountdown: CountdownDestination?
    @Published var openedUpdate: ScheduleUpdateNotice?
    /// The scene iOS opened for `openedUpdate`, as in `CountdownDestination.sceneID`.
    private(set) var openedUpdateSceneID: String?

    @Published private(set) var changesEnabled = UserDefaults.standard.bool(forKey: "notifyScheduleChanges")
    @Published private(set) var specialsEnabled = UserDefaults.standard.bool(forKey: "notifySpecialSchedules")
    @Published private(set) var requestingPermission = false
    @Published private var status: Status?
    @Published private(set) var permissionMessage: String?
    var message: String? { status?.message }

    private let center = UNUserNotificationCenter.current()
    private let notificationWriter = NotificationWriteOwner()
    private let retentionRemovals = NotificationRemovalOwner()
    private var baseline: ScheduleNotificationSnapshot?
    private var loaded = false
    private var reconcileTask: NotificationWork?
    private var disabledNotificationsAwaitingWrite = Set<String>()
    private var lastSpecialRemoval: [String: UUID] = [:]
    private var specialComparisonsToReset = Set<String>()
    private var pending: Request?
    /// The accepted changes prepared last, with the rows shown under the name data of that time.
    private var preparedChanges: ScheduleNotificationSnapshot.PreparedChanges?
    private var preparedVisibility: ScheduleNotificationSnapshot.ChangeVisibility?
    /// Rows, name rules or the saved baseline are read away from the main actor. Nothing is sent then, and the
    /// baseline must still be updated, so turning the notifications off does not cancel the work.
    private var preparing = false
    private var generation = UUID()
    private var latestRevision = UUID()
    private var permissionReadSequence = 0
    private var lastAppliedPermissionSequence = 0
    // The system can deny an enable action before any notification preference is saved.
    private var deniedEnableRequest = false

    /// What reconcile() was called with; prepare(_:) turns it into the input of the comparison.
    private struct Request {
        let changeDocument: String?
        let personalEdit: Bool
        let revision: UUID
        let accepted: ChangeAnalysis?
        let undonePersonalRows: Set<String>
        let manualEvidence: ChangeManualNoticeEvidence?
        let mapping: @MainActor () -> SchoolNames?
        let specials: [String: String]
        let availability: ScheduleNotificationSnapshot.Availability
        let readState: ScheduleNotificationSnapshot.ReadState
        let period: SchoolDataPeriod
    }

    private struct Input {
        let changeDocument: String?
        let personalEdit: Bool
        let revision: UUID
        let changes: Set<ScheduleNotificationSnapshot.Change>?
        let unresolvedChanges: PendingChangeCoverage?
        let undonePersonalRows: Set<String>
        let changeScope: @MainActor () async -> ScheduleNotificationSnapshot.ChangeScope?
        let specials: [String: String]
        let availability: ScheduleNotificationSnapshot.Availability
        let readState: ScheduleNotificationSnapshot.ReadState
        let period: SchoolDataPeriod
    }

    override init() {
        super.init()
        center.delegate = self
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
        willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        if notification.request.identifier.hasPrefix(CountdownNotice.prefix) {
            Task { @MainActor in
                // While the app stays open nothing else updates the reservations. The system lists this
                // notice as delivered only after this method returns.
                try? await Task.sleep(for: .seconds(1))
                _ = ApplicationData.shared.countdown.onChange?()
            }
        }
        return [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                          didReceive response: UNNotificationResponse) async {
        let request = response.notification.request
        if let update = ScheduleUpdateNotice(identifier: request.identifier,
            revision: request.content.userInfo["revision"] as? String,
            documentRevision: request.content.userInfo["document"] as? String,
            classRevision: request.content.userInfo["selectedClassesVersion"] as? String,
            days: request.content.userInfo["targetDays"] as? [String] ?? []) {
            await MainActor.run {
                self.openedUpdateSceneID = response.targetScene?.session.persistentIdentifier
                guard self.openedUpdate != update else { return }
                self.openedUpdate = update
            }
            return
        }
        guard request.identifier.hasPrefix(CountdownNotice.prefix),
              let idValue = request.content.userInfo["countdownID"] as? String, let id = UUID(uuidString: idValue),
              let target = request.content.userInfo["targetKey"] as? String else { return }
        await MainActor.run {
            self.openedCountdown = CountdownDestination(target: .init(id: id, key: target),
                                                        sceneID: response.targetScene?.session.persistentIdentifier)
        }
    }

    func setEnabled(changes: Bool, value: Bool) async {
        guard !requestingPermission else { return }
        if value {
            requestingPermission = true
            defer { requestingPermission = false }
            guard await confirmAuthorization() else { return }
        }
        applyPreference(changes: changes, value: value)
        if !value { await disableNotifications(changes: changes) }
    }

    private func applyPreference(changes: Bool, value: Bool) {
        if changes {
            changesEnabled = value
            UserDefaults.standard.set(value, forKey: "notifyScheduleChanges")
        } else {
            specialsEnabled = value
            UserDefaults.standard.set(value, forKey: "notifySpecialSchedules")
        }
        // Manual choices also complete notification setup; reopening the
        // general setup must not enable a type the person turned off.
        UserDefaults.standard.set(true, forKey: "notificationsSetupCompleted")
        status = nil
        if value || (!changesEnabled && !specialsEnabled) {
            lastAppliedPermissionSequence = permissionReadSequence
            deniedEnableRequest = false
            permissionMessage = nil
        }
    }

    private func disableNotifications(changes: Bool) async {
        let ids = Self.identifiers(changes: changes)
        guard let worker = reconcileTask else { clearDisabledNotifications(ids); return }
        // Remove notices already in the center even when the in-flight add
        // cannot finish. Remove again once that write has actually stopped.
        disabledNotificationsAwaitingWrite.formUnion(ids)
        if !changesEnabled && !specialsEnabled && !preparing { worker.cancel() }
        removeUpdateNotifications(ids)
        let finished = await worker.waitForCompletion()
        if !finished, !Task.isCancelled, !(changes ? changesEnabled : specialsEnabled),
           ids.contains(where: disabledNotificationsAwaitingWrite.contains) {
            status = .confirmingCancellation
        }
    }

    private static func identifiers(changes: Bool) -> [String] {
        ScheduleUpdateNotice.Kind.allCases.filter { ($0 == .changes) == changes }.flatMap(\.identifiers)
    }

    private func finishDeferredNotificationRemovals() {
        let changes = Self.identifiers(changes: true)
        let ids = Self.updateIdentifiers.filter { id in
            disabledNotificationsAwaitingWrite.contains(id) &&
                (changes.contains(id) ? !changesEnabled : !specialsEnabled)
        }
        disabledNotificationsAwaitingWrite.removeAll()
        if status == .confirmingCancellation { status = nil }
        if !ids.isEmpty { clearDisabledNotifications(ids) }
    }

    private func clearDisabledNotifications(_ ids: [String]) {
        if var value = baseline {
            for id in ids { value.pending.removeValue(forKey: String(id.dropFirst("takupoke.".count))) }
            if ids.contains("takupoke.changes") { value.heldChangeTargets = nil }
            do { try save(value, to: storageFile()) }
            catch { status = .saveFailed }
        }
        removeUpdateNotifications(ids)
    }

    private func removeUpdateNotifications(_ ids: [String]) {
        center.removePendingNotificationRequests(withIdentifiers: ids)
        center.removeDeliveredNotifications(withIdentifiers: ids)
    }

    func removeSpecialSchedule(_ kind: SpecialScheduleKind) {
        let key = kind.rawValue, notice: ScheduleUpdateNotice.Kind = kind == .exam ? .exam : .examReturn
        latestRevision = UUID()
        pending = nil
        lastSpecialRemoval[key] = latestRevision
        specialComparisonsToReset.insert(key)
        removeUpdateNotifications(notice.identifiers)
        if openedUpdate?.kind.rawValue == key { openedUpdate = nil }
        do {
            let file = try storageFile()
            var value = try baseline ?? ScheduleNotificationSnapshot.load(from: file)
            value.removeSpecialSchedule(kind)
            try save(value, to: file)
            specialComparisonsToReset.remove(key)
        } catch {
            // Keep the removal pending if the comparison store could not be read.
            status = .saveFailed
        }
    }

    // Start the permission UI on this object's MainActor, then transport the
    // actual callback result. A nonisolated async entry would leave that actor.
    // Denial and errors never enable or persist a notification setting.
    static func requestAuthorization(
        from center: UNUserNotificationCenter
    ) async throws -> Bool {
        try await withCheckedThrowingContinuation { continuation in
            center.requestAuthorization(options: [.alert, .sound]) { granted, error in
                if let error { continuation.resume(throwing: error) }
                else { continuation.resume(returning: granted) }
            }
        }
    }

    func enableFromSetup() async {
        guard !Task.isCancelled, !requestingPermission,
              !UserDefaults.standard.bool(forKey: "notificationsSetupCompleted") else { return }
        requestingPermission = true
        defer { requestingPermission = false }
        let allowed = await confirmAuthorization()
        guard !Task.isCancelled else { return }
        if allowed {
            applyPreference(changes: true, value: true)
            applyPreference(changes: false, value: true)
        }
        UserDefaults.standard.set(true, forKey: "notificationsSetupCompleted")
    }

    private func confirmAuthorization() async -> Bool {
        do {
            guard try await Self.requestAuthorization(from: center) else {
                lastAppliedPermissionSequence = permissionReadSequence
                deniedEnableRequest = true
                permissionMessage = NSLocalizedString("iPhoneの設定で通知を許可してください。",
                    comment: "Notification permission was denied, direct the user to iOS Settings")
                return false
            }
            return true
        } catch {
            permissionMessage = NSLocalizedString("通知の許可を確認できませんでした。", comment: "The system notification permission request failed")
            return false
        }
    }

    func checkPermission() async {
        guard changesEnabled || specialsEnabled || deniedEnableRequest else {
            permissionMessage = nil
            return
        }
        _ = await readCurrentNotificationSettings()
    }

    private func readCurrentNotificationSettings() async -> UNNotificationSettings? {
        permissionReadSequence += 1
        let sequence = permissionReadSequence
        // Only a confirmed response can supersede an earlier read.
        guard let settings = await Self.notificationSettings(from:center), !Task.isCancelled,
              sequence > lastAppliedPermissionSequence else { return nil }
        lastAppliedPermissionSequence = sequence
        recordPermission(settings)
        return settings
    }

    // Keep the actual OS response across the callback/concurrency boundary. Missing or cancelled reads
    // are unconfirmed, so callers can preserve prior decisions and retry.
    nonisolated static func notificationSettings(
        from center: UNUserNotificationCenter, timeout: Duration = .seconds(6)
    ) async -> UNNotificationSettings? {
        await notificationQuery(timeout:timeout) { callback in
            center.getNotificationSettings { settings in
                callback(settings)
            }
        }
    }

    nonisolated static func readPending(
        from center: UNUserNotificationCenter, timeout: Duration = .seconds(6)
    ) async -> [UNNotificationRequest]? {
        await notificationQuery(timeout:timeout) { callback in
            center.getPendingNotificationRequests(completionHandler:callback)
        }
    }

    nonisolated static func readDelivered(from center: UNUserNotificationCenter) async -> [UNNotification]? {
        await notificationQuery(timeout:.seconds(6)) { callback in
            center.getDeliveredNotifications(completionHandler:callback)
        }
    }

    nonisolated static func notificationQuery<Value>(
        timeout: Duration, _ request: (@escaping @Sendable (Value) -> Void) -> Void
    ) async -> Value? {
        guard !Task.isCancelled else { return nil }
        let (results, continuation) = AsyncStream<Value>.makeStream(bufferingPolicy:.bufferingNewest(1))
        let timeoutTask = Task {
            do { try await Task.sleep(for:timeout) } catch { return }
            continuation.finish()
        }
        defer { timeoutTask.cancel(); continuation.finish() }
        request { value in
            continuation.yield(value)
            continuation.finish()
        }
        var iterator = results.makeAsyncIterator()
        let value = await iterator.next()
        return Task.isCancelled ? nil : value
    }

    /// Recovery must remain usable if the notification service never responds.
    nonisolated static func pendingStorageRecoveryIdentifiers(
        from center: UNUserNotificationCenter, timeout: Duration = .seconds(6)
    ) async -> [String]? {
        #if DEBUG && TAKUPOKE_INTERNAL_DIAGNOSTICS
        print("TAKUPOKE_COUNTDOWN_STORAGE pending-read-start")
        #endif
        let identifiers = await readPending(from:center,timeout:timeout)?.map(\.identifier)
        #if DEBUG && TAKUPOKE_INTERNAL_DIAGNOSTICS
        print("TAKUPOKE_COUNTDOWN_STORAGE pending-read-\(identifiers == nil ? "unavailable" : "complete")")
        #endif
        return identifiers
    }

    func suspendForUnavailableData() async -> Bool {
        generation = UUID()
        pending = nil
        preparedChanges = nil
        preparedVisibility = nil
        // Work that still waits for iOS belongs to the earlier generation and no longer uses the comparison.
        baseline = nil
        loaded = false
        return await reconcileTask?.stop() != false && !Task.isCancelled
    }

    /// The new half-year does not wait for iOS. What it did not remove yet is removed before the next notice.
    func resetForRetention() async {
        UserDefaults.standard.set(true, forKey: Self.previousPeriodKey)
        guard await suspendForUnavailableData() else { return }
        _ = await removeNoticesOfPreviousPeriod()
    }

    private func removeNoticesOfPreviousPeriod() async -> Bool {
        guard UserDefaults.standard.bool(forKey: Self.previousPeriodKey) else { return true }
        let identifiers = Self.updateIdentifiers
        guard await retentionRemovals.run(.all, identifiers: identifiers, { [center] in
            center.removePendingNotificationRequests(withIdentifiers: identifiers)
            center.removeDeliveredNotifications(withIdentifiers: identifiers)
        }) else { return false }
        UserDefaults.standard.removeObject(forKey: Self.previousPeriodKey)
        return true
    }

    func reconcile(state: MaterialLibraryState, records: [SpecialScheduleKind: SpecialScheduleRecord],
                   sources: [SpecialScheduleKind: SpecialScheduleSource], period: SchoolDataPeriod,
                   materialsReady: Bool = true, specialsReady: Bool = true,
                   mapping: @escaping @MainActor () -> SchoolNames? = { nil }) async {
        guard !Task.isCancelled, UIApplication.shared.isProtectedDataAvailable,
              period == SchoolDataPeriod.current() else { return }
        let year = ChangeNormalizer.effectiveSchoolYear(configured: UserDefaults.standard.string(forKey: ChangeNormalizer.schoolYearSettingKey), today: .today())
        var accepted: ChangeAnalysis?
        if let source = state.record(for: .changes), state.changeAnalysis?.matches(record: source, defaultYear: year) == true,
           ScheduleNotificationSnapshot.acceptedChanges(in: state) != nil {
            accepted = state.changeAnalysis
        }
        let specials = ScheduleNotificationSnapshot.acceptedSpecialDigests(records: records, sources: sources)
        latestRevision = UUID()
        var availability = ScheduleNotificationSnapshot.availability(materialsReady: materialsReady, specialsReady: specialsReady,
            state: state, records: records, sources: sources)
        if accepted == nil && availability.changes == .available { availability.changes = .unavailable }
        let readState = ScheduleNotificationSnapshot.readState(materialsReady: materialsReady, specialsReady: specialsReady, state: state,
            schoolYear: year, sources: sources, acceptedChanges: accepted, acceptedSpecials: specials,
            classes: selectedClasses, today: .today())
        let document = state.record(for: .changes).map { ($0.source.selectionID ?? $0.storedName) + "/" + $0.digest }
        pending = Request(changeDocument: document, personalEdit: state.changeAnalysis?.personalEdit == true, revision:latestRevision,
                          accepted: accepted, undonePersonalRows: Set(state.changeAnalysis?.undonePersonalNoticeFingerprints ?? []),
                          manualEvidence: state.changeAnalysis?.manualNoticeEvidence, mapping: mapping, specials: specials,
                          availability: availability, readState: readState, period: period)
        await drainPending()
    }

    private var selectedClasses: Set<String> {
        Set((UserDefaults.standard.string(forKey: "timetableSelectedClasses") ?? "")
            .split(separator: "|").map { ChangeNormalizer.canonicalClassName(String($0)) })
    }

    private func drainPending() async {
        guard pending != nil, !Task.isCancelled else { return }
        let task: NotificationWork
        if let current = reconcileTask { task = current }
        else {
            task = NotificationWork {
                defer {
                    self.reconcileTask = nil
                    self.finishDeferredNotificationRemovals()
                }
                while let request = self.pending, !Task.isCancelled {
                    self.pending = nil
                    if let input = await self.prepare(request) { await self.apply(input) }
                }
            }
            reconcileTask = task
        }
        let finished = await withTaskCancellationHandler {
            await task.waitForCompletion(timeout:nil)
        } onCancel: { task.cancel() }
        guard finished else { return }
        // A cancelled send can leave a newer, valid input waiting. A caller
        // still allowed to run drains it after the old task has fully stopped.
        if pending != nil, !Task.isCancelled { await drainPending() }
    }

    /// Hashes the changed rows and applies the name data away from the main actor; the screens stay usable
    /// while a launch or a file check compares hundreds of rows. An unchanged result is not prepared again.
    private func prepare(_ request: Request) async -> Input? {
        let operation = generation
        let removals = lastSpecialRemoval
        let signposter = ApplicationData.signposter
        let interval = signposter.beginInterval("Notification preparation", id: signposter.makeSignpostID())
        defer { signposter.endInterval("Notification preparation", interval) }
        if let accepted = request.accepted {
            if preparedChanges?.matches(accepted) != true {
                preparing = true
                let rows = await Task.detached(priority: .utility) { ScheduleNotificationSnapshot.PreparedChanges(accepted) }.value
                preparing = false
                // Retention or a removed schedule ended this request while its rows were prepared.
                guard operation == generation, removals == lastSpecialRemoval, !Task.isCancelled else { return nil }
                preparedChanges = rows
                preparedVisibility = nil
            }
            guard await currentVisibility(mapping: request.mapping) != nil, removals == lastSpecialRemoval else { return nil }
        } else {
            preparedChanges = nil
            preparedVisibility = nil
        }
        let prepared = preparedChanges
        let scope: @MainActor () async -> ScheduleNotificationSnapshot.ChangeScope? = {
            guard let prepared, let visibility = await self.currentVisibility(mapping: request.mapping) else { return nil }
            return .init(visibility: visibility,
                         international: UserDefaults.standard.bool(forKey: "timetableInternationalStudent"),
                         showsChanges: UserDefaults.standard.object(forKey: "timetableIncludesChanges") as? Bool ?? true,
                         previousRows: prepared.previousRows, manualEvidence: request.manualEvidence)
        }
        let unresolved = request.accepted.flatMap { $0.isPartial ? PendingChangeCoverage($0.pendingTargets) : nil }
        return Input(changeDocument: request.changeDocument, personalEdit: request.personalEdit, revision: request.revision,
                     changes: prepared?.changes, unresolvedChanges: unresolved, undonePersonalRows: request.undonePersonalRows,
                     changeScope: scope, specials: request.specials, availability: request.availability,
                     readState: request.readState, period: request.period)
    }

    /// The prepared rows shown under the current names and art elective. A choice replaced in the meantime must not decide with
    /// the older rules, so they are applied again, also away from the main actor. Returns nil when the data ended.
    private func currentVisibility(mapping: @MainActor () -> SchoolNames?) async -> ScheduleNotificationSnapshot.ChangeVisibility? {
        let operation = generation
        while let rows = preparedChanges?.rows {
            let current = mapping(), art = LessonVisibility(defaults: .standard)
            if let visibility = preparedVisibility,
               visibility.mappingRevision == ScheduleNotificationSnapshot.ChangeVisibility.revision(of: current, art: art) { return visibility }
            preparing = true
            let visibility = await Task.detached(priority: .utility) {
                ScheduleNotificationSnapshot.ChangeVisibility(rows: rows, mapping: current, art: art)
            }.value
            preparing = false
            guard operation == generation, !Task.isCancelled else { return nil }
            preparedVisibility = visibility
        }
        return nil
    }

    private func deliveryAllowed() async -> Bool? {
        // Keep the comparison baseline current even when notifications are off.
        // No notification can be delivered in that state, so an OS settings read
        // must not delay saving the baseline or the next input.
        guard changesEnabled || specialsEnabled else {
            if !deniedEnableRequest { permissionMessage = nil }
            return false
        }
        guard let settings = await readCurrentNotificationSettings() else { return nil }
        guard changesEnabled || specialsEnabled else { return false }
        return settings.authorizationStatus == .authorized ||
            settings.authorizationStatus == .provisional || settings.authorizationStatus == .ephemeral
    }

    private func recordPermission(_ settings: UNNotificationSettings) {
        let denied = settings.authorizationStatus == .denied
        deniedEnableRequest = deniedEnableRequest && denied
        permissionMessage = denied && (changesEnabled || specialsEnabled || deniedEnableRequest)
            ? NSLocalizedString("iPhoneの設定で通知を許可してください。",
                    comment: "Notification permission was denied, direct the user to iOS Settings") : nil
    }

    private func apply(_ input: Input) async {
        let operation = generation
        let removals = lastSpecialRemoval
        // A newer input waits in `pending`; an older one must not become the baseline after a wait.
        func mayContinue() -> Bool {
            operation == generation && latestRevision == input.revision && removals == lastSpecialRemoval && !Task.isCancelled &&
                input.period == SchoolDataPeriod.current() && UIApplication.shared.isProtectedDataAvailable
        }
        do {
            try Task.checkCancellation()
            guard UIApplication.shared.isProtectedDataAvailable, input.period == SchoolDataPeriod.current() else { return }
            let file = try storageFile()
            if !loaded {
                do {
                    preparing = true
                    defer { preparing = false }
                    let saved = try await Task.detached(priority: .utility) { try ScheduleNotificationSnapshot.load(from: file) }.value
                    guard mayContinue() else { return }
                    baseline = saved
                }
                catch ScheduleNotificationSnapshot.ReadError.invalidStructure {
                    guard mayContinue() else { return }
                    guard input.availability.changes != .unavailable ||
                          SpecialScheduleKind.allCases.contains(where: { input.availability.state(for: $0.rawValue) != .unavailable }) else {
                        status = .awaitingMaterials
                        return
                    }
                    let scope = await input.changeScope()
                    guard mayContinue() else { return }
                    let current = try ScheduleNotificationSnapshot().reconciling(changes: input.changes,
                        specials: input.specials, availability: input.availability, today: .today(), classes: [],
                        changesEnabled: false, specialsEnabled: false, changeDocument: input.changeDocument,
                        personalEdit: input.personalEdit, scope: scope, unresolved: input.unresolvedChanges,
                        undonePersonalRows: input.undonePersonalRows)
                    try ScheduleNotificationSnapshot.restoreKnownStructure(at: file, with: current)
                    baseline = current
                } catch ScheduleNotificationSnapshot.ReadError.unsupportedFormat {
                    guard mayContinue() else { return }
                    status = .unsupportedFormat
                    return
                } catch {
                    guard mayContinue() else { return }
                    status = .loadFailed
                    return
                }
                loaded = true
            }
            guard var next = baseline else { return }
            guard let allowed = await deliveryAllowed() else { return }
            let scope = await input.changeScope()
            try Task.checkCancellation()
            guard mayContinue() else { return }
            for kind in SpecialScheduleKind.allCases where specialComparisonsToReset.contains(kind.rawValue) {
                next.removeSpecialSchedule(kind)
            }
            let previous = next
            next = try next.reconciling(changes: input.changes, specials: input.specials, availability: input.availability,
                today: .today(), classes: selectedClasses, changesEnabled: changesEnabled && allowed, specialsEnabled: specialsEnabled && allowed,
                changeDocument: input.changeDocument, personalEdit: input.personalEdit, scope: scope,
                unresolved: input.unresolvedChanges, undonePersonalRows: input.undonePersonalRows)
            next.noteUnreadableUpdates(input.readState, previous: previous, changesEnabled: changesEnabled && allowed,
                                       specialsEnabled: specialsEnabled && allowed)
            guard operation == generation, input.period == SchoolDataPeriod.current(),
                  UIApplication.shared.isProtectedDataAvailable else { return }
            try Task.checkCancellation()
            // Commit the comparison baseline and outgoing notices together,
            // before yielding to the notification service. An interrupted send
            // can be retried without recomputing or losing the data difference.
            if next != baseline { try save(next, to: file) }
            specialComparisonsToReset.removeAll()
            // A removal that iOS answers later must not take a new notice with it.
            guard await removeNoticesOfPreviousPeriod(), mayContinue() else { return }
            func enabled(_ kind: String) -> Bool { kind.hasSuffix("changes") ? changesEnabled : specialsEnabled }
            var failedKinds: [String] = []
            for (kind, source) in ScheduleUpdateNotice.Kind.allCases.map({ ($0.rawValue, $0.rawValue) }) +
                ScheduleUpdateNotice.Kind.allCases.map({ ($0.unreadableKey, $0.rawValue) }) {
                guard enabled(kind), kind != source || input.availability.state(for: kind) == .available,
                      var notice = next.pending[kind] else { continue }
                try Task.checkCancellation()
                guard operation == generation, input.period == SchoolDataPeriod.current(),
                      UIApplication.shared.isProtectedDataAvailable else { return }
                // These lists only prevent a second notice. An update is sent even if iOS does not return them.
                let queued = await Self.readPending(from:center) ?? []
                let deliveredNotifications = await Self.readDelivered(from:center) ?? []
                let currentScope = kind == "changes" ? await input.changeScope() : nil
                try Task.checkCancellation()
                guard mayContinue() else { return }
                guard enabled(kind) else { continue }
                let delivered = deliveredNotifications.map(\.request)
                let identifier = "takupoke." + kind
                let acceptedRevisions = Set((queued + delivered).compactMap { request in
                    request.identifier == identifier ? request.content.userInfo["revision"] as? String : nil
                })
                // Selection or midnight may change while the notification service
                // suspends. Revalidate the exact slots immediately before delivery.
                if kind == "changes" {
                    guard latestRevision == input.revision else { return }
                    // Save any earlier acknowledgement before a new notice takes
                    // the shared Notification Center identifier.
                    next.acknowledgeHeldChanges(acceptedRevisions: acceptedRevisions)
                    let valid = next.validTargets(notice.changeTargets ?? [], in: input.changes ?? [], today: .today(),
                                                    classes: selectedClasses, scope: currentScope)
                    let targets = next.undeliveredTargets(valid, acceptedRevisions: acceptedRevisions)
                    if targets.isEmpty { next.pending.removeValue(forKey:kind); try save(next,to:file); continue }
                    notice = try changeNotice(targets); next.pending[kind] = notice; try save(next,to:file)
                }
                let alreadySent = acceptedRevisions.contains(notice.fingerprint)
                guard operation == generation, input.period == SchoolDataPeriod.current(),
                      UIApplication.shared.isProtectedDataAvailable else { return }
                guard latestRevision == input.revision else { return }
                if !alreadySent {
                    // A setting may change while this write is in the OS.
                    // Clean up this identifier before the next kind can wait.
                    let previousRemoval = lastSpecialRemoval[source]
                    defer {
                        if !enabled(kind) || lastSpecialRemoval[source] != previousRemoval {
                            removeUpdateNotifications([identifier])
                        }
                    }
                    do { try await send(kind: kind, notice: notice, revision: input.revision) }
                    catch {
                        try Task.checkCancellation()
                        failedKinds.append(kind)
                        continue
                    }
                }
                guard operation == generation, removals == lastSpecialRemoval, input.period == SchoolDataPeriod.current(),
                      UIApplication.shared.isProtectedDataAvailable else { return }
                // Acknowledge an accepted notice even if cancellation arrived
                // while add() was completing. Do not deliver it again on return.
                next.pending.removeValue(forKey: kind)
                try save(next, to: file)
            }
            guard operation == generation, latestRevision == input.revision, !Task.isCancelled,
                  input.period == SchoolDataPeriod.current(), UIApplication.shared.isProtectedDataAvailable else { return }
            status = failedKinds.contains(where: enabled) ? .deliveryFailed : nil
        } catch {
            if operation == generation, !Task.isCancelled { status = .saveFailed }
        }
    }

    private func changeNotice(_ targets: [ScheduleNotificationSnapshot.ChangeTarget]) throws -> ScheduleNotificationSnapshot.Pending {
        try ScheduleNotificationSnapshot.notice(targets)
    }

    private func save(_ value: ScheduleNotificationSnapshot, to file: URL) throws {
        try value.save(to:file)
        baseline = value
    }

    private func send(kind: String, notice: ScheduleNotificationSnapshot.Pending, revision: UUID) async throws {
        try Task.checkCancellation()
        let content = UNMutableNotificationContent()
        switch kind {
        case "changes":
            content.title = String(localized: "時間割変更があります", comment: "Title of a notification about updated timetable changes")
            content.body = String(localized: "\(notice.count)件の時間割変更を確認してください。",
                comment: "Body of a timetable change notification, with the count of changes")
        case "unreadable.changes":
            content.title = String(localized: "時間割変更が更新されました", comment: "Title of a notification about an updated timetable changes file that could not be read completely")
        case "exam", "unreadable.exam":
            content.title = String(localized: "試験時間割が更新されました", comment: "Title of an exam timetable update notification")
        default:
            content.title = String(localized: "試験返却時間割が更新されました", comment: "Title of an exam return timetable update notification")
        }
        if kind.hasPrefix("unreadable.") {
            content.body = String(localized: "読み取れない部分があります。元のファイルを確認してください。",
                comment: "Body of a notification about an updated timetable file that could not be read completely")
        } else if kind != "changes" {
            content.body = String(localized: "時間割で更新内容を確認してください。", comment: "Body of an exam or exam return timetable update notification")
        }
        var information: [String: Any] = ["revision": notice.fingerprint]
        if kind == "changes", let targets = notice.changeTargets, let document = baseline?.changeDocument {
            information["document"] = ScheduleUpdateNotice.digest(document)
            information["selectedClassesVersion"] = ScheduleUpdateNotice.selectedClassesRevision(selectedClasses,
                international: UserDefaults.standard.bool(forKey: "timetableInternationalStudent"),
                mappingRevision: baseline?.changeVisibility?.mappingRevision ?? "no-mapping")
            information["targetDays"] = Array(Set(targets.map(\.date)).sorted().prefix(366))
        }
        content.userInfo = information
        content.sound = .default
        let identifier = "takupoke." + kind
        try await notificationWriter.add(identifier: identifier, revision: revision, responseUnconfirmed: { [weak self] in
            guard let self, kind.hasSuffix("changes") ? self.changesEnabled : self.specialsEnabled else { return }
            self.status = .unconfirmedDelivery
        }) {
            try await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil))
        }
    }

    private func storageFile() throws -> URL {
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                               appropriateFor: nil, create: true)
        let root = base.appendingPathComponent("ScheduleNotifications", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: root.path)
        var directory = root
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try directory.setResourceValues(values)
        return root.appendingPathComponent("baseline.json")
    }
}

@MainActor
final class NotificationWriteOwner {
    struct Active: Equatable {
        let identifier: String
        let revision: UUID
        let startedAt: ContinuousClock.Instant
    }

    struct Completion: Equatable {
        let write: Active
        let endedAt: ContinuousClock.Instant
        let result: Result

        enum Result { case acknowledged, failed }
    }

    enum Failure: Error { case alreadyWriting }

    private let now: () -> ContinuousClock.Instant
    private let waitForResponse: @MainActor () async throws -> Void
    private(set) var active: Active?
    private(set) var latestCompletion: Completion?

    init(now: @escaping () -> ContinuousClock.Instant = { ContinuousClock.now },
         waitForResponse: @escaping @MainActor () async throws -> Void = { try await Task.sleep(for: .seconds(30)) }) {
        self.now = now
        self.waitForResponse = waitForResponse
    }

    func add(identifier: String, revision: UUID, responseUnconfirmed: @escaping @MainActor () -> Void = {},
             writeToCenter: () async throws -> Void) async throws {
        try Task.checkCancellation()
        guard active == nil else { throw Failure.alreadyWriting }
        let write = Active(identifier: identifier, revision: revision, startedAt: now())
        active = write
        let timer = Task { @MainActor in
            do { try await waitForResponse() } catch { return }
            guard !Task.isCancelled, active == write else { return }
            responseUnconfirmed()
        }
        var result = Completion.Result.failed
        defer {
            timer.cancel()
            latestCompletion = Completion(write: write, endedAt: now(), result: result)
            active = nil
        }
        try await writeToCenter()
        result = .acknowledged
    }
}

@MainActor
final class NotificationRemovalOwner {
    enum Kind: Equatable { case pending, delivered, all }

    private let queue = DispatchQueue(label: "jp.n624.takupoke.retention-notice-removal")
    private var active: (kind: Kind, identifiers: [String], work: NotificationWork)?

    func waitForCompletion(timeout: Duration = .seconds(6)) async -> Bool {
        await active?.work.waitForCompletion(timeout: timeout) != false && !Task.isCancelled
    }

    func run(_ kind: Kind, identifiers: [String], timeout: Duration? = .seconds(6),
             _ remove: @escaping @Sendable () -> Void) async -> Bool {
        guard !Task.isCancelled else { return false }
        let identifiers = identifiers.sorted()
        // A synchronous system call can outlive its waiter. Keep its owner
        // until it actually returns, including across another recovery attempt.
        while let active {
            guard await active.work.waitForCompletion(timeout: timeout) else { return false }
            if self.active?.work === active.work { self.active = nil }
            if active.kind == kind, active.identifiers == identifiers { return true }
        }
        guard !identifiers.isEmpty else { return true }
        let work = NotificationWork { [queue] in
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                queue.async {
                    remove()
                    continuation.resume()
                }
            }
        }
        active = (kind, identifiers, work)
        guard await work.waitForCompletion(timeout: timeout) else { return false }
        if active?.work === work { active = nil }
        return true
    }
}

@MainActor
final class NotificationWork {
    let task: Task<Void, Never>
    private let completion: Completion

    init(_ operation: @escaping @MainActor () async -> Void) {
        let completion = Completion()
        self.completion = completion
        task = Task {
            await operation()
            completion.finish()
        }
    }

    var value: Void { get async { await task.value } }

    nonisolated func cancel() { task.cancel() }

    func stop() async -> Bool {
        cancel()
        return await waitForCompletion()
    }

    /// A timed-out wait leaves the write with this worker until it finishes.
    func waitForCompletion(timeout: Duration? = .seconds(6)) async -> Bool {
        return await completion.wait(timeout:timeout)
    }

    @MainActor
    private final class Completion {
        private var finished = false
        private var waiters: [UUID: AsyncStream<Void>.Continuation] = [:]

        func finish() {
            finished = true
            for continuation in waiters.values { continuation.finish() }
            waiters.removeAll()
        }

        func wait(timeout: Duration?) async -> Bool {
            guard !Task.isCancelled else { return false }
            if finished { return true }
            let id = UUID()
            let (stream, continuation) = AsyncStream<Void>.makeStream()
            waiters[id] = continuation
            let deadline = timeout.map { duration in
                Task {
                    do { try await Task.sleep(for:duration) } catch { return }
                    continuation.finish()
                }
            }
            defer { deadline?.cancel(); waiters.removeValue(forKey:id) }
            var iterator = stream.makeAsyncIterator()
            _ = await iterator.next()
            return finished && !Task.isCancelled
        }
    }
}
