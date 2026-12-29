import os
import Foundation
import SwiftUI
import CryptoKit
import UserNotifications

@MainActor
final class CountdownModel: ObservableObject {
    enum StorageState { case unloaded, ready, unavailable, corrupt }

    typealias PublicEvent = CountdownPublicEvent

    @Published private(set) var library = CountdownLibrary()
    @Published private(set) var cards: [CountdownCard] = []
    /// For the widgets, which go on to the next exam while the app is not opened.
    @Published private(set) var dayCards = CountdownDayCards()
    @Published private(set) var day = SchoolDate.today()
    @Published private(set) var feedback: StatusPresentation?
    @Published private(set) var storageState = StorageState.unloaded
    @Published private(set) var storageActionInProgress = false
    @Published private(set) var notificationStatuses: [CountdownNoticeTarget: String] = [:]
    @Published private(set) var publicEvents: [PublicEvent] = []
    @Published private(set) var automaticSchoolExams: [PublicEvent] = []
    @Published private(set) var automaticProgress: CountdownExamProgress?
    @Published private(set) var classProgressUnavailable = false
    @Published private var notificationCards: [CountdownNoticeTarget: CountdownCard]?
    private var store: CountdownStore?
    private var loadedClassProgress: (file: UUID?, value: CountdownClassProgress)?
    private var legacyProgressTarget: CountdownExamProgressKey?
    private var decidedLegacyProgressTarget = false
    private let center = UNUserNotificationCenter.current()
    private let retentionRemovals = NotificationRemovalOwner()
    private let notificationWriter = NotificationWriteOwner()
    private var retentionPreservedWrite: (write: NotificationWriteOwner.Active, invalidation: UUID)?
    private var privateExpiryWrite: NotificationWriteOwner.Active?
    private var request: NoticePlan?
    private var worker: NotificationWork?
    private var applyingPlan: NoticePlan?
    private var interruptedPlan: (plan: NoticePlan, invalidation: UUID)?
    private var revision = UUID()
    private lazy var initialClassScope = classSelection().scope
    var onChange: (() -> Bool)?

    private struct NoticePlan {
        let revision: UUID
        let desired: [CountdownNotice]
        let cards: [CountdownNoticeTarget: CountdownCard]
        /// The class whose exam reservations stay because the exam dates cannot be read now.
        let keptClassScope: String?
        let keepsSchoolExams: Bool
        let activeReminderKeys: Set<String>
        let acceptsLegacyClassNotice: Bool

        func excluding(_ owners: Set<UUID>, revision: UUID) -> NoticePlan {
            let stopsAutomatic = owners.contains(CountdownAutomatic.identity)
            return NoticePlan(revision: revision, desired: desired.filter { !owners.contains($0.targetID) },
                cards: cards.filter { !owners.contains($0.key.id) }, keptClassScope: stopsAutomatic ? nil : keptClassScope,
                keepsSchoolExams: !stopsAutomatic && keepsSchoolExams,
                activeReminderKeys: activeReminderKeys, acceptsLegacyClassNotice: !stopsAutomatic && acceptsLegacyClassNotice)
        }
    }

    private struct ClassSelection {
        let classes: [String]
        let visibility: LessonVisibility

        var scope: String? {
            guard !classes.isEmpty else { return nil }
            let identity = ([visibility.revision] + classes.sorted()).joined(separator: "\u{0}")
            return SHA256.hash(data: Data(identity.utf8)).hexadecimal
        }
    }

    var isConfigured: Bool { !library.registrations.isEmpty || library.automatic.enabled }
    var homeCards: [CountdownCard] { CountdownCard.home(cards, today: day) }

    func notificationCard(for target: CountdownNoticeTarget) -> CountdownCard? { notificationCards?[target] }

    func isWaitingForNotificationTarget(_ target: CountdownNoticeTarget) -> Bool {
        if storageState == .unloaded { return true }
        guard storageState == .ready else { return false }
        guard let notificationCards else { return true }
        return notificationCards.values.contains { $0.id == target.id && $0.availability == .loading }
    }

    func load(reportFailure: Bool = false) {
        guard store == nil, !storageActionInProgress else { return }
        do {
            let store = try openStore()
            library = try store.load()
            store.discardUnusedClassProgress(keeping: library.classProgressFile)
            self.store = store
            storageState = .ready
            feedback = nil
        } catch {
            let state: StorageState
            if case CountdownStore.ReadError.corrupt = error { state = .corrupt }
            else { state = .unavailable }
            let changed = storageState != state
            if changed { storageState = state }
            if changed || reportFailure {
                feedback = .init(title: NSLocalizedString("保存したカウントダウンを読み込めません。端末内の登録は保持しています。",
                    comment: "Countdown storage could not open the existing registrations"), tone: .attention)
            }
        }
    }

    func retryStorageLoad() {
        load(reportFailure:true)
        if storageState == .ready { _ = onChange?() }
    }

    func recoverCorruptStorage() async {
        guard storageState == .corrupt, !storageActionInProgress else { return }
        storageActionInProgress = true
        do {
            let store = try openStore()
            try store.preserveCorruptFileAndReset()
            store.discardUnusedClassProgress(keeping: nil)
            let removed = await removeUnavailableStorageNotices()
            self.store = store
            library = CountdownLibrary()
            storageState = .ready
            feedback = removed
                ? .init(title: NSLocalizedString("元のファイルを保全して、カウントダウンを初期化しました。",
                    comment: "Countdown storage reset succeeded and kept the original file"), tone: .good)
                : .init(title: NSLocalizedString("元のファイルを保全して初期化しました。以前の予約済み通知は確認できていません。",
                    comment: "Countdown reset succeeded but removal of old notifications is unconfirmed"), tone: .attention)
            storageActionInProgress = false
            _ = onChange?()
        } catch CountdownStore.ReadError.noLongerCorrupt {
            storageActionInProgress = false
            retryStorageLoad()
        } catch {
            storageActionInProgress = false
            load()
            if storageState == .ready { _ = onChange?() }
            else { feedback = .init(title: NSLocalizedString("初期化できませんでした。元のファイルを保持しています。",
                comment: "Countdown reset failed and kept the original file"), tone: .attention) }
        }
    }

    func stopNoticesWhileStorageIsUnavailable() async {
        guard storageState == .unavailable || storageState == .corrupt, !storageActionInProgress else { return }
        storageActionInProgress = true
        let removed = await removeUnavailableStorageNotices()
        storageActionInProgress = false
        feedback = removed
            ? .init(title: NSLocalizedString("予約済みのカウントダウン通知を取り消しました。元のファイルは保持しています。",
                comment: "The stop-notifications recovery action canceled scheduled countdown notices"), tone: .good)
            : .init(title: NSLocalizedString("予約済みのカウントダウン通知を確認できません。もう一度お試しください。",
                comment: "The stop-notifications recovery action could not read the pending notices"), tone: .attention)
    }

    private func removeUnavailableStorageNotices() async -> Bool {
        // Reconciliation only runs after load succeeds. Never race a previously
        // issued notification add if the storage lifecycle changes later.
        guard store == nil, worker == nil else { return false }
        revision = UUID()
        request = nil
        guard let pending = await ScheduleNotifications.pendingStorageRecoveryIdentifiers(from:center) else { return false }
        let owned = pending.filter { $0.hasPrefix(CountdownNotice.prefix) }
        if !owned.isEmpty { center.removePendingNotificationRequests(withIdentifiers:owned) }
        return true
    }

    private func openStore() throws -> CountdownStore {
        let root = try FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,
                                               appropriateFor:nil,create:true)
        return CountdownStore(root:root)
    }

    /// False when what an editor was opened with was changed or deleted in another window meanwhile.
    func accepts(editOf opened: CountdownRegistration?) -> Bool {
        guard let opened else { return true }
        return accept(opened.isSameSetting(as: library.registrations.first { $0.id == opened.id }))
    }

    func accepts(editOf opened: CountdownAutomatic) -> Bool { accept(opened.isSameSetting(as: library.automatic)) }

    private func accept(_ unchanged: Bool) -> Bool {
        if !unchanged {
            feedback = .init(title: NSLocalizedString("このカウントダウンは別の画面で変更されました。編集を開き直してください。",
                comment: "Saving a countdown edit was refused because the same countdown was changed or deleted in another window"), tone: .attention)
        }
        return unchanged
    }

    @discardableResult
    func save(_ registration: CountdownRegistration) -> Bool {
        var next = library
        if let index = next.registrations.firstIndex(where: { $0.id == registration.id }) {
            next.registrations[index] = registration
        } else { next.registrations.append(registration) }
        return commit(next)
    }

    @discardableResult
    func save(_ automatic: CountdownAutomatic, originEdit: CountdownOriginEdit? = nil) -> Bool {
        var next = library
        next.automatic = automatic
        next.automatic.customOrigins = library.automatic.customOrigins
        next.automatic.unlinkedProgressStart = library.automatic.unlinkedProgressStart
        var privateProgress: CountdownClassProgress?
        switch originEdit {
        case nil: break
        case .discardUnlinked: next.automatic.unlinkedProgressStart = nil
        case .change(let key, let date, let replaced, let useUnlinked):
            let app = ApplicationData.shared
            guard let current = previewAutomatic(next.automatic, using: app, at: Date()).progress, current.key == key else {
                feedback = .init(title: NSLocalizedString("対象の試験が変わりました。起点日を選び直してください。",
                    comment: "The target exam changed while a countdown progress date was being edited"), tone: .attention)
                return false
            }
            guard accept(current.origin.customDate == replaced && (!useUnlinked || next.automatic.unlinkedProgressStart != nil)) else { return false }
            guard date.map({ $0.isValidCalendarDay && $0 < current.goal }) != false else {
                feedback = .init(title: NSLocalizedString("進捗の起点日は、目標日より前に設定してください。",
                    comment: "Validation of the countdown progress start date"), tone: .attention)
                return false
            }
            if useUnlinked { next.automatic.unlinkedProgressStart = nil }
            if key.isPrivate {
                guard let period = app.loadedPeriod, let store, var scoped = classProgress(in: store, period: period) else {
                    feedback = .init(title: NSLocalizedString("この試験の起点日の保存先を確認できません。しばらく待って再試行してください。",
                        comment: "The countdown progress start date for a selected class could not be saved safely"), tone: .attention)
                    return false
                }
                // The fallback key describes just this one day. Remove it
                // when the user explicitly edits the now-known period.
                if case .classPeriod(let scope, _) = key {
                    scoped.entries = CountdownCustomProgress.replacing(.classDay(scope: scope, day: current.goal),
                                                                        with: nil, in: scoped.entries)
                }
                scoped.entries = CountdownCustomProgress.replacing(key, with: date, in: scoped.entries)
                privateProgress = scoped
            } else {
                next.automatic.customOrigins = CountdownCustomProgress.replacing(key, with: date,
                    in: next.automatic.customOrigins ?? [])
            }
        }
        return commit(next, privateProgress: privateProgress)
    }

    func delete(_ id: UUID) -> Bool {
        var next = library; next.registrations.removeAll { $0.id == id }
        return commit(next)
    }

    @discardableResult
    private func commit(_ draft: CountdownLibrary, notify: Bool = true,
                        privateProgress: CountdownClassProgress? = nil) -> Bool {
        guard let store else { return false }
        do {
            let next: CountdownLibrary
            if let privateProgress {
                next = try store.save(draft, with: privateProgress)
                loadedClassProgress = (next.classProgressFile, privateProgress)
            } else {
                try store.save(draft)
                next = draft
            }
            let previous = library
            library = next
            feedback = nil
            if notify {
                removeDisabledNotices(from: previous)
                _ = onChange?()
            }
            return true
        } catch {
            feedback = .init(title: NSLocalizedString("カウントダウンを保存できません。前の設定を保持しています。",
                comment: "Countdown storage could not save a change"), tone: .attention)
            return false
        }
    }

    private func removeDisabledNotices(from previous: CountdownLibrary) {
        let active = Set(library.registrations.filter { $0.preferences.notifications }.map(\.id))
        let disabled = previous.registrations.filter { $0.preferences.notifications && !active.contains($0.id) }
        var owners = Set(disabled.map(\.id))
        var identifiers = Set(disabled.flatMap { registration in
            let target = CountdownNoticeTarget(id: registration.id, key: registration.reference?.key ?? registration.id.uuidString)
            return registration.preferences.reminders.map {
                CountdownNotice.identifier(for: target, isPrivate: false, reminder: $0)
            }
        })
        let automatic = previous.automatic
        if automatic.enabled && automatic.preferences.notifications && !notificationEnabled(for: automatic.id) {
            owners.insert(automatic.id)
            let automaticCards = notificationCards?.values.filter { $0.id == automatic.id } ?? []
            for card in automaticCards {
                identifiers.formUnion(automatic.preferences.reminders.map {
                    CountdownNotice.identifier(for: card.noticeTarget, isPrivate: card.isPrivate, reminder: $0)
                })
            }
        }
        guard !owners.isEmpty else { return }
        let activePlan = applyingPlan.flatMap { $0.revision == revision ? $0 : nil }
        let suspended = interruptedPlan?.invalidation == revision ? interruptedPlan?.plan : nil
        let nextRevision = UUID()
        revision = nextRevision
        request = (request ?? activePlan)?.excluding(owners, revision: nextRevision)
        interruptedPlan = suspended.map { ($0.excluding(owners, revision: nextRevision), nextRevision) }
        if let applyingPlan {
            identifiers.formUnion(applyingPlan.desired.lazy.filter { owners.contains($0.targetID) }.map(\.identifier))
        }
        let statuses = notificationStatuses.filter { !owners.contains($0.key.id) }
        if notificationStatuses != statuses { notificationStatuses = statuses }
        // Known identifiers can be withdrawn immediately, even while another
        // reservation is waiting for the system's completion callback.
        removeNotices(identifiers.sorted())
    }

    private func notificationEnabled(for id: UUID) -> Bool {
        if id == library.automatic.id { return library.automatic.enabled && library.automatic.preferences.notifications }
        return library.registrations.contains { $0.id == id && $0.preferences.notifications }
    }

    private func removeNotices(_ identifiers: [String]) {
        guard !identifiers.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    func update(using app: ApplicationData, at now: Date) {
        let signposter = ApplicationData.signposter
        let interval = signposter.beginInterval("Countdown update", id: signposter.makeSignpostID())
        defer { signposter.endInterval("Countdown update", interval) }
        load()
        guard let store else { return }
        let today = TimetableDaySchedule.schoolDay(at: now)
        if today != day { day = today }
        let events = app.schoolEvents
        let projection = publishedEvents.index(for: events.saved.mapValues(\.payload))
        let nextEvents = projection.events, completeYears = projection.completeYears
        if publicEvents != nextEvents { publicEvents = nextEvents }
        let indexed = projection.byReference
        var updated = library
        for index in updated.registrations.indices {
            guard case .school(let reference, let old, let alias) = updated.registrations[index].target,
                  let item = indexed[reference], item.dates != old else { continue }
            updated.registrations[index].target = .school(reference, lastSaved: item.dates, alias: alias)
        }
        if updated.version == CountdownLibrary.currentVersion, updated != library { commit(updated, notify: false) }
        let fixed = library.registrations.map { registration -> CountdownCard in
            switch registration.target {
            case .personal(let dates):
                return .init(id: registration.id, title: dates.title, dates: dates,
                             preferences: registration.preferences, availability: .available)
            case .school(let reference, let saved, let alias):
                let availability: CountdownAvailability
                if indexed[reference] == nil {
                    availability = events.saved[reference.year]?.payload.identifiedEvents == nil ? .missingYear : .missingEvent
                } else if indexed[reference]?.dates != saved {
                    availability = .sourcePending
                } else { availability = events.countdownSourceState(year: reference.year, at: now) }
                return .init(id: registration.id, title: alias ?? saved.title, dates: saved,
                             preferences: registration.preferences, availability: availability, reference: reference)
            }
        }
        let selection = classSelection()
        let initialScope = initialClassScope
        let automatic = library.automatic
        var privateProgress: CountdownClassProgress?
        if automatic.enabled, automatic.mode == .selectedClass,
           let period = app.loadedPeriod, period == SchoolDataPeriod(day: today) {
            privateProgress = classProgress(in: store, period: period)
            loadedClassProgress = privateProgress.map { (library.classProgressFile, $0) }
        }
        let evaluated = evaluateAutomatic(automatic, selection: selection, using: app, today: today, now: now,
            events: nextEvents, completeYears: completeYears, fixedReferences: Set(fixed.compactMap(\.reference)),
            privateProgress: privateProgress)
        let automaticCards = evaluated.cards
        let schoolExams = evaluated.schoolExams
        let keepsExams = automatic.preferences.notifications && automaticCards.displayed.map {
            $0.dates == nil && $0.availability.keepsReservations
        } == true
        let keptClassScope = keepsExams && automatic.mode == .selectedClass ? selection.scope : nil
        let currentExam = automaticCards.displayed
        if library.canMigrateProgress(availability: currentExam?.availability) {
            if !decidedLegacyProgressTarget {
                if let currentExam, currentExam.availability.usesSavedDates {
                    legacyProgressTarget = currentExam.examProgress?.key
                }
                decidedLegacyProgressTarget = true
            }
            let currentKey = currentExam?.examProgress?.key
            let target = currentKey == legacyProgressTarget ? currentKey : nil
            do {
                library = try store.saveMigratingProgress(updated, to: target, classProgress: privateProgress)
                loadedClassProgress = nil
                legacyProgressTarget = nil
                feedback = nil
                update(using: app, at: now)
                return
            } catch {
                feedback = .init(title: NSLocalizedString("カウントダウンを移行できません。前の設定を保持しています。",
                    comment: "Countdown storage migration failed"), tone: .attention)
            }
        }
        let nextProgress = currentExam?.examProgress
        if automaticProgress != nextProgress { automaticProgress = nextProgress }
        let classUnavailable = nextProgress?.key.isPrivate == true && privateProgress == nil
        if classProgressUnavailable != classUnavailable { classProgressUnavailable = classUnavailable }
        if schoolExams != automaticSchoolExams { automaticSchoolExams = schoolExams }
        var resolved = fixed
        if let displayed = automaticCards.displayed { resolved.append(displayed) }
        let sorted = CountdownCard.sorted(resolved, today: today)
        if cards != sorted { cards = sorted }
        let days = CountdownDayCards(fixed: fixed, automatic: automaticCards.ordered)
        if dayCards != days { dayCards = days }
        planNotifications(for: fixed + automaticCards.notificationTargets, at: now,
                          keptClassScope: keptClassScope, keepsSchoolExams: keepsExams && automatic.mode == .school,
                          acceptsLegacyClassNotice: keptClassScope == initialScope)
    }

    private let publishedEvents = CountdownEventCache()

    private func classProgress(in store: CountdownStore, period: SchoolDataPeriod) -> CountdownClassProgress? {
        if let cached = loadedClassProgress, cached.file == library.classProgressFile, cached.value.period == period {
            return cached.value
        }
        return try? store.loadClassProgress(file: library.classProgressFile, period: period)
    }

    struct AutomaticDraftPreview: Equatable {
        let progress: CountdownExamProgress?
        let availability: CountdownAvailability?
        let classProgressUnavailable: Bool
    }

    func previewAutomatic(_ draft: CountdownAutomatic, using app: ApplicationData, at now: Date) -> AutomaticDraftPreview {
        let unavailable = AutomaticDraftPreview(progress: nil, availability: nil, classProgressUnavailable: false)
        guard draft.enabled, let store else { return unavailable }
        let today = TimetableDaySchedule.schoolDay(at: now)
        let projection = publishedEvents.index(for: app.schoolEvents.saved.mapValues(\.payload))
        let events = projection.events, completeYears = projection.completeYears
        let fixedReferences = Set(library.registrations.compactMap { item -> CountdownEventReference? in
            guard case .school(let reference, _, _) = item.target else { return nil }
            return reference
        })
        let privateProgress: CountdownClassProgress?
        if draft.mode == .selectedClass, let period = app.loadedPeriod, period == SchoolDataPeriod(day: today) {
            privateProgress = classProgress(in: store, period: period)
        } else { privateProgress = nil }
        let evaluated = evaluateAutomatic(draft, selection: classSelection(), using: app, today: today, now: now,
            events: events, completeYears: completeYears, fixedReferences: fixedReferences, privateProgress: privateProgress)
        let card = evaluated.cards.displayed
        let progress = card?.availability.usesSavedDates == true ? card?.examProgress : nil
        return AutomaticDraftPreview(progress: progress, availability: card?.availability,
            classProgressUnavailable: progress?.key.isPrivate == true && privateProgress == nil)
    }

    private func evaluateAutomatic(_ automatic: CountdownAutomatic, selection: ClassSelection, using app: ApplicationData,
                                   today: SchoolDate, now: Date, events nextEvents: [PublicEvent], completeYears: Set<Int>,
                                   fixedReferences: Set<CountdownEventReference>,
                                   privateProgress: CountdownClassProgress?) -> (cards: CountdownAutomaticCards, schoolExams: [PublicEvent]) {
        guard automatic.enabled else { return (CountdownAutomaticCards([]), []) }
        let events = app.schoolEvents
        switch automatic.mode {
        case .school:
            let candidates = nextEvents.filter { $0.tag == "テスト" && $0.dates.end >= today }.sorted {
                let lhs = $0.dates.phase(on: today).active, rhs = $1.dates.phase(on: today).active
                return lhs == rhs ? ($0.dates.start, $0.dates.end, $0.id) < ($1.dates.start, $1.dates.end, $1.id) : lhs
            }
            guard !candidates.isEmpty else {
                let availability: CountdownAvailability = events.saved[today.schoolYear]?.payload.identifiedEvents == nil
                    ? .missingYear : .noExam
                return (CountdownAutomaticCards([placeholder(automatic, availability)]), [])
            }
            let targets = candidates.map { event in
                return CountdownCard(id: automatic.id, title: event.dates.title, dates: event.dates,
                    preferences: automatic.preferences,
                    availability: events.countdownSourceState(year: event.reference.year, at: now),
                    reference: event.reference, examProgress: resolveProgress(key: .school(event.reference),
                        examStart: event.dates.start, goal: event.dates.start, events: nextEvents,
                        completeYears: completeYears, custom: automatic.customOrigins ?? [],
                        unconfirmedYear: events.countdownAnnouncementCoverage))
            }
            return (CountdownAutomaticCards(targets, fixedReferences: fixedReferences), candidates)
        case .selectedClass:
            let targets = selectedClassCards(automatic, selection: selection, using: app, today: today, now: now).map { card in
                var card = card
                if let scope = card.classScope, let goal = card.dates?.start {
                    let (key, start) = CountdownExamProgressKey.forClass(scope: scope, day: goal, events: nextEvents)
                    card.examProgress = resolveProgress(key: key, examStart: start, goal: goal, events: nextEvents,
                        completeYears: completeYears, custom: privateProgress?.entries,
                        fallback: .classDay(scope: scope, day: goal), unconfirmedYear: events.countdownAnnouncementCoverage)
                }
                return card
            }
            return (CountdownAutomaticCards(targets), [])
        }
    }

    private func resolveProgress(key: CountdownExamProgressKey, examStart: SchoolDate, goal: SchoolDate,
                                 events: [PublicEvent], completeYears: Set<Int>, custom: [CountdownCustomProgress]?,
                                 fallback: CountdownExamProgressKey? = nil,
                                 unconfirmedYear: (Int) -> CountdownAnnouncementCoverage) -> CountdownExamProgress {
        let entries = custom ?? []
        let saved = entries.first { $0.key == key } ?? entries.first { $0.key == fallback }
        let origin = saved.map { CountdownProgressOrigin.custom($0.date) } ??
            CountdownProgressOrigin.announcement(before: examStart, events: events, completeYears: completeYears,
                                                 unconfirmedYear: unconfirmedYear)
        return .init(key: key, goal: goal, origin: origin)
    }

    private func placeholder(_ automatic: CountdownAutomatic, _ availability: CountdownAvailability) -> CountdownCard {
        CountdownCard(id: automatic.id, title: automatic.mode.label, dates: nil,
                      preferences: automatic.preferences, availability: availability)
    }

    private func classSelection() -> ClassSelection {
        let defaults = UserDefaults.standard
        let classes = TimetableView.decode(defaults.string(forKey: "timetableSelectedClasses") ?? "")
            .filter(TimetableSchedule.selectableClasses.contains)
        return ClassSelection(classes: classes, visibility: LessonVisibility(defaults: defaults))
    }

    private func selectedClassCards(_ automatic: CountdownAutomatic, selection: ClassSelection, using app: ApplicationData,
                                    today: SchoolDate, now: Date) -> [CountdownCard] {
        guard let classScope = selection.scope else { return [placeholder(automatic, .noClass)] }
        let classes = selection.classes
        // The saved files are not open: that says nothing about the exams, and no reservation is later than its period.
        guard app.ready, let period = app.loadedPeriod else { return [placeholder(automatic, .loading)] }
        guard period == SchoolDataPeriod(day: today),
              let expiry = period.endsAt, now < expiry else { return [placeholder(automatic, .expired)] }
        let specials = app.specialSchedules
        let materials = app.materials
        let inputIssue = CountdownAvailability.classExamInputIssue(in: materials.state, ready: materials.ready,
            failed: materials.failed, schoolYear: materials.automaticChangeSchoolYear,
            rejectedExamRecovery: specials.ready && specials.rejectedRecoveryKinds.contains(.exam),
            renewing: materials.renewsStoredChanges)
        if let inputIssue, !inputIssue.usesSavedDates {
            return [placeholder(automatic, inputIssue)]
        }
        guard specials.ready else { return [placeholder(automatic, specials.failed ? .analysisFailed : .loading)] }
        let source = specials.sources[.exam]
        guard let record = specials.records[.exam] else {
            return [placeholder(automatic, source == nil ? .noDocument : source?.failure != nil ? .analysisFailed : .notAnalysed)]
        }
        guard SchoolDataPeriod.current(at: record.acquiredAt) == period else { return [placeholder(automatic, .expired)] }
        guard record.digest == record.analysis.sourceDigest else { return [placeholder(automatic, .analysisFailed)] }
        // While the saved copy is read again after an app update, the reservations stay. If it cannot be
        // read again, the dates of the previous result are used.
        if specials.busy || specials.waitsToRenew, source?.needsRenewal(of: record) == true {
            return [placeholder(automatic, .loading)]
        }
        let examAvailability: CountdownAvailability = specials.availability.state(for: .exam) == .current ? .available : .previousResult
        let availability = inputIssue ?? examAvailability
        let schedule = TimetableDaySchedule(timetable: materials.state.pdfAnalyses?[MaterialKind.timetable.rawValue],
            changes: materials.state.changeAnalysis, events: app.schoolEvents.analysis,
            specials: specials.scheduleAnalyses, includesChanges: true, customTimes: app.times.current?.data,
            sourceIndex: app.scheduleSourceIndex(materials: app.materials, specials: specials, events: app.schoolEvents))
        let candidates = Set(record.analysis.coveredDates.compactMap(SchoolDate.init(iso8601:))).sorted()
        var results: [CountdownCard] = []
        for candidate in candidates where candidate >= today {
            guard let date = candidate.dateInJapan(), date < expiry else { continue }
            let subjects = schedule.examSubjects(on: candidate, classes: classes, visibility: selection.visibility) { subject, name, year in
                app.mappings.current?.rules.isInternationalStudentChangeField(subject, className: name, schoolYear: year) == true
            }
            guard !subjects.isEmpty else { continue }
            let evidence = ([candidate.iso8601, record.digest, app.materials.state.changeAnalysis?.sourceDigest ?? "",
                app.mappings.current?.revision ?? "", selection.visibility.revision] + classes + subjects).joined(separator: "\u{0}")
            let key = SHA256.hash(data: Data(evidence.utf8)).hexadecimal
            results.append(CountdownCard(id: automatic.id, title: automatic.mode.label,
                dates: .init(title: automatic.mode.label, ranges: [.init(start: candidate, end: candidate)]),
                preferences: automatic.preferences, availability: availability, expiry: expiry,
                classSubjects: subjects, evidence: key, classScope: classScope,
                sourceReplaced: source.map { $0.digest != record.digest } == true))
        }
        return results.isEmpty ? [placeholder(automatic, inputIssue ?? .noExam)] : results
    }

    func notificationPermission() async {
        // This runs after explicitly enabling notifications in an editor. The
        // system remembers its prior answer and presents only the first request.
        do { _ = try await ScheduleNotifications.requestAuthorization(from: center) }
        catch { feedback = .init(title: NSLocalizedString("通知の許可を確認できません。端末の通知設定を確認してください。",
            comment: "Countdown could not verify notification authorization"), tone: .attention) }
    }

    /// The saved school data cannot be opened now. The reservations stay: none is due after its period ends.
    func hidePrivateCards() {
        loadedClassProgress = nil
        if legacyProgressTarget?.isPrivate == true { legacyProgressTarget = nil }
        if automaticProgress?.key.isPrivate == true { automaticProgress = nil }
        cards.removeAll { $0.isPrivate }
        dayCards.automatic.removeAll { $0.isPrivate }
        notificationCards = notificationCards?.filter { !$0.value.isPrivate }
    }

    /// Removes what belongs to a half-year that ended. If iOS does not answer, the next plan removes the rest.
    @discardableResult
    func expirePrivateNotices() async -> Bool {
        hidePrivateCards()
        // Invalidate the old plan without cancelling an in-flight add. It may
        // be a personal or public reminder that must survive private expiry.
        invalidatePrivateNotificationPlan()
        guard await worker?.waitForCompletion() != false, !Task.isCancelled else { return false }
        guard await retentionRemovals.waitForCompletion() else { return false }
        let queued = await ScheduleNotifications.readPending(from:center)
        if let queued, !Task.isCancelled {
            let pending = queued.map(\.identifier).filter { $0.hasPrefix(CountdownNotice.privatePrefix) }
            guard await retentionRemovals.run(.pending, identifiers: pending, { [center] in
                center.removePendingNotificationRequests(withIdentifiers: pending)
            }) else { return false }
        }
        guard let listed = await ScheduleNotifications.readDelivered(from:center), !Task.isCancelled else { return false }
        let delivered = listed.map(\.request.identifier).filter { $0.hasPrefix(CountdownNotice.privatePrefix) }
        guard await retentionRemovals.run(.delivered, identifiers: delivered, { [center] in
            center.removeDeliveredNotifications(withIdentifiers: delivered)
        }) else { return false }
        return queued != nil && !Task.isCancelled
    }

    private func invalidatePrivateNotificationPlan() {
        let nextRevision = UUID()
        let write = notificationWriter.active
        if let write, write.identifier.hasPrefix(CountdownNotice.privatePrefix) {
            // The expiry applies to this OS write across later cancellations and plans.
            privateExpiryWrite = write
        }
        let publicWrite = write.flatMap {
            $0.identifier.hasPrefix(CountdownNotice.privatePrefix) ? nil : $0
        }
        interruptedPlan = write.flatMap { _ in planBeforeInterruption() }.map { ($0, nextRevision) }
        if let active = publicWrite,
           active.revision == revision || (retentionPreservedWrite?.write == active && retentionPreservedWrite?.invalidation == revision) {
            retentionPreservedWrite = (active, nextRevision)
        } else {
            retentionPreservedWrite = nil
        }
        revision = nextRevision
        request = nil
    }

    private func planNotifications(for cards: [CountdownCard], at now: Date,
                                   keptClassScope: String?, keepsSchoolExams: Bool, acceptsLegacyClassNotice: Bool) {
        let indexed: [CountdownNoticeTarget: CountdownCard]
        if let notificationCards, CountdownNotice.matchesIndex(notificationCards, cards: cards) {
            indexed = notificationCards
        } else {
            indexed = Dictionary(uniqueKeysWithValues: cards.map { ($0.noticeTarget, $0) })
            notificationCards = indexed
        }
        let token = UUID(); revision = token
        request = .init(revision: token, desired: CountdownNotice.planned(for: cards, at: now),
                        cards: indexed, keptClassScope: keptClassScope, keepsSchoolExams: keepsSchoolExams,
                        activeReminderKeys: Set(library.automatic.preferences.reminders.map(\.key)),
                        acceptsLegacyClassNotice: acceptsLegacyClassNotice)
        startNotificationWorker()
    }

    func waitForNotificationReconciliation() async {
        let token = revision
        while let worker {
            let finished = await withTaskCancellationHandler {
                await worker.waitForCompletion(timeout:nil)
            } onCancel: {
                Task { @MainActor [weak self] in self?.cancelNotificationReconciliation(token) }
            }
            guard finished else { return }
        }
    }

    private func cancelNotificationReconciliation(_ token: UUID) {
        guard revision == token else { return }
        let interrupted = planBeforeInterruption()
        revision = UUID()
        interruptedPlan = interrupted.map { ($0, revision) }
        request = nil
        worker?.cancel()
    }

    private func planBeforeInterruption() -> NoticePlan? {
        request ?? applyingPlan.flatMap { $0.revision == revision ? $0 : nil }
            ?? (interruptedPlan?.invalidation == revision ? interruptedPlan?.plan : nil)
    }

    private func startNotificationWorker() {
        guard worker == nil else { return }
        worker = NotificationWork { [weak self] in
            guard let self else { return }
            while !Task.isCancelled, let plan = self.request {
                self.request = nil
                self.applyingPlan = plan
                await self.reconcile(plan)
                self.applyingPlan = nil
            }
            self.interruptedPlan = nil
            self.privateExpiryWrite = nil
            self.worker = nil
            if self.request != nil { self.startNotificationWorker() }
        }
    }

    private func reconcile(_ plan: NoticePlan) async {
        guard await retentionRemovals.waitForCompletion() else { return reportUnconfirmedNotices(plan) }
        guard revision == plan.revision else { return }
        let allowed: Bool
        if plan.cards.values.contains(where: { $0.preferences.notifications }) {
            let settings = await ScheduleNotifications.notificationSettings(from: center)
            guard let settings else { return reportUnconfirmedNotices(plan) }
            allowed = [.authorized, .provisional, .ephemeral].contains(settings.authorizationStatus)
        } else { allowed = false }
        guard !Task.isCancelled, revision == plan.revision else { return }
        let pending = await ScheduleNotifications.readPending(from:center)
        guard let pending, !Task.isCancelled, revision == plan.revision else { return reportUnconfirmedNotices(plan) }
        // Delivery history can be unavailable independently of verified reservations.
        let delivered = await ScheduleNotifications.readDelivered(from:center)
        guard !Task.isCancelled, revision == plan.revision else { return }
        let desired = allowed ? Dictionary(uniqueKeysWithValues: plan.desired.map { ($0.identifier, $0) }) : [:]
        func keeps(_ existing: UNNotificationRequest) -> Bool { allowed && keepsReservation(existing, for: plan) }
        let owned = pending.filter { $0.identifier.hasPrefix(CountdownNotice.prefix) }
        let obsolete = owned.filter { existing in
            if keeps(existing) { return false }
            guard let proposed = desired[existing.identifier] else { return true }
            // A reservation whose text differs only by its note stays until the new one replaces it.
            return !reserves(existing, proposed)
        }
        center.removePendingNotificationRequests(withIdentifiers: obsolete.map(\.identifier))
        let outdated = delivered?.map(\.request).filter { existing in
            guard existing.identifier.hasPrefix(CountdownNotice.prefix) else { return false }
            return !allowed || !keepsDelivered(existing, for: plan)
        }
        if let outdated {
            center.removeDeliveredNotifications(withIdentifiers: outdated.map(\.identifier))
        }
        guard let current = await reserveNotifications(plan, allowed:allowed, startingWith:owned),
              !Task.isCancelled, revision == plan.revision else { return reportUnconfirmedNotices(plan) }
        let desiredByTarget = Dictionary(grouping: plan.desired, by: \.target)
        var statuses: [CountdownNoticeTarget: String] = [:]
        for (target, card) in plan.cards where card.preferences.notifications {
            let expected = desiredByTarget[target] ?? []
            if !allowed {
                statuses[target] = NSLocalizedString("端末で通知が許可されていません。", comment: "The device has not authorized countdown notifications")
            }
            else if card.availability == .loading && plan.keptClassScope != nil {
                statuses[target] = NSLocalizedString("資料の読み込み後に予約を確認します。", comment: "Countdown notification status while documents are loading")
            }
            else if card.dates == nil && current.contains(where: keeps) {
                statuses[target] = NSLocalizedString("前に予約した通知を残しています。",
                    comment: "Countdown notification status: the dates cannot be read now, so the earlier reservations stay")
            }
            else if card.dates == nil || !card.availability.usesSavedDates {
                statuses[target] = NSLocalizedString("通知する日程がありません。", comment: "Countdown notification status: the target has no dates")
            }
            else if expected.isEmpty {
                statuses[target] = NSLocalizedString("これからの通知日時はありません。",
                    comment: "No countdown notifications will be scheduled because there are no future reminder times")
            }
            else {
                let count = expected.filter { notice in current.contains { reserves($0, notice) } }.count
                statuses[target] = CountdownNotificationText.reservationStatus(count: count, expected: expected.count)
            }
        }
        if notificationStatuses != statuses { notificationStatuses = statuses }

        guard allowed else { return }
        for existing in current where existing.identifier.hasPrefix(CountdownNotice.prefix) {
            guard !Task.isCancelled, revision == plan.revision else { return }
            guard CountdownNotificationText.needsLocalization(existing.content) else { continue }
            if keeps(existing) {
                await localizePending(existing, classScope: plan.keptClassScope, for: plan)
            } else if let notice = desired[existing.identifier], notice.canReserve(at: Date()), matches(existing, notice) {
                await localizePending(existing, classScope: notice.classScope, for: plan)
            }
        }
    }

    private func reportUnconfirmedNotices(_ plan: NoticePlan) {
        guard !Task.isCancelled, revision == plan.revision else { return }
        let statuses = plan.cards.filter { $0.value.preferences.notifications }
            .mapValues { _ in NSLocalizedString("通知の予約状況を確認できません。",
                comment: "The app could not verify whether countdown notifications are scheduled") }
        if notificationStatuses != statuses { notificationStatuses = statuses }
    }

    private func reserveNotifications(_ plan: NoticePlan, allowed: Bool,
                                      startingWith known: [UNNotificationRequest],
                                      waitBeforeRetry: ((Duration) async throws -> Void)? = nil) async -> [UNNotificationRequest]? {
        guard allowed else { return known }
        var current = known
        var remaining = plan.desired
        var displaced = [CountdownNotice]()
        var observedCapacity = 0
        let delays: [Duration] = [.zero,.seconds(1),.seconds(3)]
        // Read the actual pending list before retrying a rejected request. It
        // may have appeared after the error, and a newer plan takes precedence.
        for delay in delays {
            if delay != .zero {
                do {
                    if let waitBeforeRetry { try await waitBeforeRetry(delay) }
                    else { try await Task.sleep(for: delay) }
                } catch { return nil }
            }
            guard !Task.isCancelled, revision == plan.revision else { return nil }
            if delay != .zero {
                let latest = await ScheduleNotifications.readPending(from:center)
                guard let latest, !Task.isCancelled, revision == plan.revision else { return nil }
                current = latest
                remaining = plan.desired.filter { notice in
                    notice.canReserve(at: Date()) && !current.contains { matches($0, notice) }
                }
                if remaining.isEmpty { return current }
                if delay == .seconds(3) {
                    let now = Date()
                    let eligible = plan.desired.filter { $0.canReserve(at: now) }
                    let confirmed = Set(eligible.filter { notice in current.contains { reserves($0, notice) } }.map(\.identifier))
                    let moved = CountdownNotice.displacedReservations(eligible, confirmed: confirmed)
                    if !moved.isEmpty {
                        observedCapacity = confirmed.count
                        displaced = eligible.filter { moved.contains($0.identifier) }
                        center.removePendingNotificationRequests(withIdentifiers: moved.sorted())
                        current.removeAll { moved.contains($0.identifier) }
                        let earlier = eligible.prefix(confirmed.count)
                        remaining = earlier.filter { notice in !current.contains { matches($0, notice) } }
                    }
                }
            }
            for notice in remaining where !current.contains(where: { matches($0, notice) }) {
                guard await reserve(notice, for: plan) else { return nil }
            }
            let listed = await ScheduleNotifications.readPending(from:center)
            guard let listed, !Task.isCancelled, revision == plan.revision else { return nil }
            current = listed
            if !displaced.isEmpty {
                let count = plan.desired.filter { notice in current.contains { matches($0, notice) } }.count
                let vacant = max(0, observedCapacity - count)
                if vacant > 0 {
                    for notice in displaced.prefix(vacant) {
                        guard await reserve(notice, for: plan) else { return nil }
                    }
                    let supplemented = await ScheduleNotifications.readPending(from: center)
                    guard let supplemented, !Task.isCancelled, revision == plan.revision else { return nil }
                    current = supplemented
                }
            }
            remaining = plan.desired.filter { notice in
                notice.canReserve(at: Date()) && !current.contains { matches($0,notice) }
            }
            if remaining.isEmpty { break }
        }
        return current
    }

    private func reserve(_ notice: CountdownNotice, for plan: NoticePlan) async -> Bool {
        guard !Task.isCancelled, revision == plan.revision else { return false }
        guard notice.canReserve(at: Date()) else { return true }
        let content = UNMutableNotificationContent()
        content.title = notice.title
        content.sound = .default
        content.userInfo = ["countdownID": notice.targetID.uuidString, "targetKey": notice.targetKey,
                            "fireAt": notice.fireAt.timeIntervalSince1970]
        if let scope = notice.classScope { content.userInfo["classScope"] = scope }
        CountdownNotificationText.apply(to: content, selectedClass: notice.classScope != nil, caveat: notice.caveat)
        let fields = SchoolDate.japanCalendar.dateComponents([.calendar, .timeZone, .year, .month, .day, .hour, .minute], from: notice.fireAt)
        let trigger = UNCalendarNotificationTrigger(dateMatching: fields, repeats: false)
        do {
            try await notificationWriter.add(identifier: notice.identifier, revision: plan.revision,
                responseUnconfirmed: { [weak self] in
                    guard let self, self.revision == plan.revision, self.notificationEnabled(for: notice.targetID) else { return }
                    self.notificationStatuses[notice.target] = NSLocalizedString("予約結果を確認できません。iPhoneの応答を待っています。",
                        comment: "Still waiting for the system to confirm a countdown reservation")
                }) {
                guard notice.canReserve(at: Date()) else { throw CancellationError() }
                try await center.add(UNNotificationRequest(identifier: notice.identifier, content: content, trigger: trigger))
            }
        } catch {
            // The actual pending list decides what has been reserved.
        }
        return await finishReservationWrite(identifier: notice.identifier, owner: notice.targetID, for: plan) { next in
            // The next plan can have no dates and only keep what was reserved.
            let request = UNNotificationRequest(identifier: notice.identifier, content: content, trigger: trigger)
            if notice.canReserve(at: Date()), self.keepsReservation(request, for: next) { return true }
            return next.desired.contains {
                $0.identifier == notice.identifier && $0.fireAt == notice.fireAt && $0.target == notice.target
                    && $0.classScope == notice.classScope && ($0.classScope != nil || $0.title == notice.title)
                    && $0.canReserve(at: Date())
            }
        }
    }

    private func finishReservationWrite(identifier: String, owner: UUID, for plan: NoticePlan,
                                        matchesDelivered: ((NoticePlan) -> Bool)? = nil,
                                        matchesNext: (NoticePlan) -> Bool) async -> Bool {
        let write = (notificationWriter.latestCompletion?.write).flatMap { write in
            write.identifier == identifier && write.revision == plan.revision ? write : nil
        }
        let exactRetainedWrite = write != nil && retentionPreservedWrite?.write == write
        let preservingDuringRetention = exactRetainedWrite && retentionPreservedWrite?.invalidation == revision
        if exactRetainedWrite {
            retentionPreservedWrite = nil
        }
        let expired = write != nil && privateExpiryWrite == write
        if expired { privateExpiryWrite = nil }
        if !notificationEnabled(for: owner) {
            await undoReservation(identifier, includeDelivered: true)
            return false
        }
        if revision != plan.revision {
            // A replacement can use the last applicable plan even if a
            // cancellation or private retention invalidated its worker.
            let interrupted = matchesDelivered != nil && interruptedPlan?.invalidation == revision ? interruptedPlan?.plan : nil
            let current = request ?? interrupted
            // A localizing replacement owns a reservation that was already
            // accepted. An expired half-year also ends that reservation.
            let replacesExpiredReservation = expired && matchesDelivered != nil
            let stillDesired = !replacesExpiredReservation &&
                (current.map(matchesNext) ?? (preservingDuringRetention && !Task.isCancelled))
            if !stillDesired {
                let keepHistory = !expired && current.map { matchesDelivered?($0) == true } == true
                await undoReservation(identifier, includeDelivered: !keepHistory)
            }
            return false
        }
        if Task.isCancelled {
            if matchesDelivered == nil { await undoReservation(identifier, includeDelivered: false) }
            return false
        }
        return true
    }

    private func localizePending(_ request: UNNotificationRequest, classScope: String?, for plan: NoticePlan,
                                 now: () -> Date = Date.init) async {
        guard let trigger = request.trigger as? UNCalendarNotificationTrigger, !trigger.repeats,
              let rawFireAt = request.content.userInfo["fireAt"] as? Double, rawFireAt.isFinite,
              let owner = (request.content.userInfo["countdownID"] as? String).flatMap(UUID.init(uuidString:)),
              let content = request.content.mutableCopy() as? UNMutableNotificationContent else { return }
        let fireAt = Date(timeIntervalSince1970: rawFireAt)
        CountdownNotificationText.apply(to: content, selectedClass: classScope != nil,
                                        caveat: CountdownNotificationText.caveat(of: content))
        var enteredCenter = false
        do {
            try await notificationWriter.add(identifier: request.identifier, revision: plan.revision) {
                // A pending request can be replaced in place. Never convert it
                // into an immediate alert or replace one whose fire time passed.
                guard revision == plan.revision, fireAt > now(), trigger.nextTriggerDate() == fireAt else {
                    throw CancellationError()
                }
                enteredCenter = true
                try await center.add(UNNotificationRequest(identifier: request.identifier, content: content, trigger: trigger))
            }
        } catch {
            // The old pending request is still usable if the replacement fails.
        }
        guard enteredCenter else { return }
        _ = await finishReservationWrite(identifier: request.identifier, owner: owner, for: plan, matchesDelivered: { next in
            self.keepsDelivered(request, for: next) { $0 == classScope }
        }) { next in
            let currentTime = now()
            if fireAt > currentTime, next.keptClassScope == classScope, self.keepsReservation(request, for: next) { return true }
            return next.desired.contains { proposed in
                proposed.targetID == owner && proposed.classScope == classScope &&
                    proposed.canReserve(at: currentTime) && self.reserves(request, proposed)
            }
        }
    }

    private func keepsDelivered(_ existing: UNNotificationRequest, for plan: NoticePlan,
                                matchesClassScope: ((String?) -> Bool)? = nil) -> Bool {
        if keepsReservation(existing, for: plan) { return matchesClassScope?(plan.keptClassScope) != false }
        guard let uuid = existing.content.userInfo["countdownID"] as? String, let id = UUID(uuidString: uuid),
              let key = existing.content.userInfo["targetKey"] as? String,
              let card = plan.cards[.init(id: id, key: key)], let start = card.dates?.start,
              card.preferences.notifications, card.availability.usesSavedDates, matchesClassScope?(card.classScope) != false,
              CountdownNotificationText.matchesTitle(existing.content, original: card.title, selectedClass: card.classScope != nil)
        else { return false }
        // A valid delivery remains in history when its fire date passes. Match
        // the current card and reminder rather than the future-only plan.
        return card.preferences.reminders.contains { reminder in
            existing.identifier.hasSuffix("." + reminder.key) &&
                existing.content.userInfo["fireAt"] as? Double == reminder.fireDate(start: start)?.timeIntervalSince1970
        }
    }

    private func keepsReservation(_ request: UNNotificationRequest, for plan: NoticePlan) -> Bool {
        if plan.keepsSchoolExams {
            return CountdownNotice.keepsSchoolExam(identifier: request.identifier, activeReminderKeys: plan.activeReminderKeys)
        }
        guard let scope = plan.keptClassScope else { return false }
        return CountdownNotice.keepsClassExam(identifier: request.identifier,
            storedScope: request.content.userInfo["classScope"] as? String,
            currentScope: scope, activeReminderKeys: plan.activeReminderKeys,
            acceptsLegacy: plan.acceptsLegacyClassNotice)
    }

    private func undoReservation(_ identifier: String, includeDelivered: Bool) async {
        // Reconciliation cancellation cannot undo the native add. Withdraw it
        // independently, letting this worker own the withdrawal until it runs.
        let cleanup = Task { [center, retentionRemovals] in
            await retentionRemovals.run(includeDelivered ? .all : .pending, identifiers: [identifier], timeout: nil) {
                center.removePendingNotificationRequests(withIdentifiers: [identifier])
                if includeDelivered { center.removeDeliveredNotifications(withIdentifiers: [identifier]) }
            }
        }
        _ = await cleanup.value
    }

    private func matches(_ request: UNNotificationRequest, _ notice: CountdownNotice) -> Bool {
        reserves(request, notice) && CountdownNotificationText.caveat(of: request.content) == notice.caveat
    }

    /// Whether the request is for the same target and time, with or without the note about an uncertain date.
    private func reserves(_ request: UNNotificationRequest, _ notice: CountdownNotice) -> Bool {
        request.identifier == notice.identifier &&
            CountdownNotificationText.matchesTitle(request.content, original: notice.title, selectedClass: notice.classScope != nil) &&
            request.content.userInfo["targetKey"] as? String == notice.targetKey &&
            request.content.userInfo["fireAt"] as? Double == notice.fireAt.timeIntervalSince1970
    }
}

private enum CountdownNotificationText {
    private static let versionKey = "countdownNotificationTextVersion"
    private static let caveatKey = "caveat"
    private static let selectedClassTitle = "選択クラスの次の試験日"

    static func needsLocalization(_ content: UNNotificationContent) -> Bool {
        content.userInfo[versionKey] as? Int != 1
    }

    static func caveat(of content: UNNotificationContent) -> CountdownCaveat? {
        (content.userInfo[caveatKey] as? String).flatMap(CountdownCaveat.init(rawValue:))
    }

    static func matchesTitle(_ content: UNNotificationContent, original: String, selectedClass: Bool) -> Bool {
        // The generated class reminder title can have different rendered languages.
        selectedClass || content.title == original
    }

    static func apply(to content: UNMutableNotificationContent, selectedClass: Bool, caveat: CountdownCaveat?) {
        // iOS resolves these catalog keys at delivery using the app language.
        // The title stays literal for school events and user-entered names.
        if selectedClass {
            content.title = NSString.localizedUserNotificationString(forKey: selectedClassTitle, arguments: nil)
        }
        content.body = NSString.localizedUserNotificationString(
            forKey: caveat?.notificationText ?? "カウントダウンを確認してください。", arguments: nil)
        content.userInfo[caveatKey] = caveat?.rawValue
        content.userInfo[versionKey] = 1
    }

    static func reservationStatus(count: Int, expected: Int) -> String {
        if count == expected {
            let format = NSLocalizedString("%lld件予約済み", comment: "Number of Countdown notifications successfully scheduled")
            return String.localizedStringWithFormat(format, count)
        }
        let format = NSLocalizedString("%lld件予約済み・%lld件を予約できません。",
            comment: "Countdown notification status: the first count succeeded and the second failed")
        return String.localizedStringWithFormat(format, count, expected - count)
    }
}
