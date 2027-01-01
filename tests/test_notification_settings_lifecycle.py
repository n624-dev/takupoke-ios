"""Execute the actual OS callback bridge with controlled native boundary responses.

The stubs verify concurrency and value transport, not Apple availability or UI.
"""
from pathlib import Path
import os
import shutil
import subprocess
import tempfile
import unittest

from test_manual_input_lifecycle import block

ROOT = Path(__file__).resolve().parents[1]


class ForegroundNotificationTests(unittest.TestCase):
    def test_bursts_read_final_values_even_during_reconciliation(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift required for the foreground notification worker")
        app = (ROOT / "Takupoke/ApplicationData.swift").read_text(encoding="utf-8")
        source = r"""
import Foundation
@MainActor final class UIApplication {
    static let shared = UIApplication()
    enum State { case active, background }
    var applicationState = State.active
}
@MainActor final class App {
    var readyForCurrentPeriod = true
    var loadedPeriod: Int? = 1
    var materials = (state: 0, ready: true)
    var specialSchedules = (records: 0, sources: 0, ready: true)
    var mappings = (current: 0, ready: true)
    var notifications: App { self }
    func currentNames() async {}
    var inputs = [[Int]]()
    var release: CheckedContinuation<Void, Never>?
    func reconcile(state: Int, records: Int, sources: Int, period: Int,
                   materialsReady: Bool, specialsReady: Bool, mapping: @MainActor () -> Int) async {
        inputs.append([state, records, sources, mapping()])
        if inputs.count == 1 { await withCheckedContinuation { release = $0 } }
    }
    WORKER
    func burst(_ value: Int) {
        checkNotificationsWhenActive()
        materials.state = value
        checkNotificationsWhenActive()
        specialSchedules.records = value
        specialSchedules.sources = value
        checkNotificationsWhenActive()
        mappings.current = value
    }
}
@main struct Probe {
    @MainActor static func main() async {
        let app = App()
        app.burst(1)
        while app.release == nil { await Task.yield() }
        app.burst(2)
        app.burst(3)
        app.release?.resume()
        while app.inputs.count < 2 { await Task.yield() }
        await Task { @MainActor in }.value
        precondition(app.inputs == [[1,1,1,1], [3,3,3,3]])
    }
}
"""
        worker = app[app.index("    private var notificationCheckScheduled"):app.index("    func prepare(")]
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "Probe.swift"
            path.write_text(source.replace("WORKER", worker), encoding="utf-8")
            program = path.with_suffix("")
            subprocess.run([compiler, "-swift-version", "6", "-parse-as-library", path, "-o", program], check=True)
            subprocess.run([program], check=True, timeout=10)


class CountdownInputObservationTests(unittest.TestCase):
    def test_countdown_observers_refresh_available_data_and_hold_during_cleanup(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift is required to execute the countdown observation")
        application = (ROOT / "Takupoke/ApplicationData.swift").read_text(encoding="utf-8")
        subscriptions = "\n".join(
            line for line in application.splitlines()
            if ("specialSchedules.$" in line or "schoolEvents.$" in line) and "checkCountdownWhenActive" in line
        )
        source = r'''import Foundation
struct Token: Hashable {
    let id = UUID()
    func store(in tokens: inout Set<Self>) { tokens.insert(self) }
}
@propertyWrapper final class Published<Value: Equatable> {
    private var value: Value
    private var callbacks = [(Value) -> Void]()
    init(wrappedValue: Value) { value = wrappedValue }
    var projectedValue: Published<Value> { self }
    var wrappedValue: Value {
        get { value }
        set {
            for callback in callbacks { callback(newValue) }
            value = newValue
        }
    }
    func removeDuplicates() -> Self { self }
    func sink(_ receive: @escaping (Value) -> Void) -> Token {
        callbacks.append(receive); receive(value); return Token()
    }
}
final class Sources {
    @Published var ready = false
    @Published var failed = false
    @Published var records = 0
    @Published var sources = 0
}
final class PublicEvents {
    @Published var saved = 0
    @Published var sourcePresentationRevision = 0
}
struct UIApplication {
    static let shared = UIApplication()
    enum State { case active }
    var applicationState: State { .active }
}
@MainActor final class Application {
    let specialSchedules = Sources()
    let schoolEvents = PublicEvents()
    var observations = Set<Token>()
    var countdownUpdateScheduled = false
    var preparing = false
    var retentionFailure = false
    var evaluatedFailures = [Bool]()
    var publicSnapshots = [[Int]]()
    func updateCountdown() { evaluatedFailures.append(specialSchedules.failed) }
    func updatePublicCountdown() {
        publicSnapshots.append([schoolEvents.saved, schoolEvents.sourcePresentationRevision])
    }
    init() {
''' + subscriptions + '''
    }
''' + block(application, "    private func checkCountdownWhenActive()") + r'''
}
@main struct Probe {
    @MainActor static func flush(_ app: Application) async {
        while app.countdownUpdateScheduled { await Task.yield() }
    }
    @MainActor static func main() async {
        let app = Application()
        await flush(app)
        precondition(app.evaluatedFailures == [false]) // Other inputs already showed a loading state.
        app.specialSchedules.failed = true
        await flush(app)
        precondition(app.evaluatedFailures == [false, true]) // No other publisher or clock changed.
        precondition(!app.specialSchedules.ready)
        app.specialSchedules.ready = true
        app.specialSchedules.failed = false
        await flush(app)
        precondition(app.evaluatedFailures == [false, true, false])

        app.retentionFailure = true
        app.schoolEvents.saved = 8
        await flush(app)
        precondition(app.publicSnapshots == [[8, 0]], "Public event changes must refresh the recovery screen")
        app.schoolEvents.sourcePresentationRevision = 3
        await flush(app)
        precondition(app.publicSnapshots == [[8, 0], [8, 3]])
        precondition(app.evaluatedFailures == [false, true, false])

        app.preparing = true
        app.schoolEvents.sourcePresentationRevision = 4
        await flush(app)
        precondition(app.publicSnapshots == [[8, 0], [8, 3]], "Do not start countdown reconciliation during recovery cleanup")
    }
}
'''
        with tempfile.TemporaryDirectory(prefix="countdown-special-load-") as scratch:
            path = Path(scratch)
            (path / "probe.swift").write_text(source, encoding="utf-8")
            subprocess.run([compiler, "-parse-as-library", str(path / "probe.swift"), "-o", str(path / "probe")],
                           check=True, timeout=60)
            subprocess.run([str(path / "probe")], check=True, timeout=10)

COUNTDOWN_EXPIRY_STATE = r'''
    struct ProgressKey { let isPrivate: Bool }
    struct Progress { let key: ProgressKey }
    var loadedClassProgress: Int? = 1
    var legacyProgressTarget: ProgressKey? = .init(isPrivate: true)
    var automaticProgress: Progress? = .init(key: .init(isPrivate: true))
'''


class NotificationSettingsLifecycleTests(unittest.TestCase):
    def test_background_reservation_and_execution_preserve_separate_diagnostics(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift required to exercise the actual reservation diagnostic")
        source = (ROOT / "Takupoke/BackgroundRefreshStatus.swift").read_text(encoding="utf-8").replace("import Foundation\n", "") + \
            (ROOT / "Takupoke/BackgroundRefresh.swift").read_text(encoding="utf-8")
        boundary = r'''
import Foundation
class BGTaskRequest { let identifier: String; init(identifier: String) { self.identifier = identifier } }
final class BGAppRefreshTaskRequest {
    let identifier: String
    var earliestBeginDate: Date?
    init(identifier: String) { self.identifier = identifier }
}
@MainActor final class BGTaskScheduler {
    struct Error: Swift.Error {
        enum Code { case unavailable, notPermitted, tooManyPendingTaskRequests }
        let code: Code
    }
    static let shared = BGTaskScheduler()
    var submitted = 0
    func submit(_ request: BGAppRefreshTaskRequest) throws { submitted += 1 }
    func pendingTaskRequests() async -> [BGTaskRequest] { [] }
}
'''
        probe = r'''
enum FictionalServerError: Error { case unexpected }
@main struct Probe {
    @MainActor static func main() {
        let suite = "fictional-refresh-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let t = Date(timeIntervalSince1970: 5000)
        precondition(BackgroundRefresh.diagnostics(defaults: defaults) == BackgroundRefreshDiagnostics())
        var pending = [String: Date]()
        let submit: (BGAppRefreshTaskRequest) throws -> Void = { request in
            let date = request.earliestBeginDate!
            precondition(request.identifier == BackgroundRefresh.identifier)
            pending[request.identifier] = date
        }
        BackgroundRefresh.schedule(at: t, defaults: defaults, submit: submit)
        precondition(BackgroundRefresh.diagnostics(defaults: defaults) == .init(
            reservation: .scheduled, lastAttemptAt: t, lastScheduledAt: t, lastExecutionAt: nil))
        let replacement = t.addingTimeInterval(5)
        BackgroundRefresh.schedule(at: replacement, defaults: defaults, submit: submit)
        precondition(pending == [BackgroundRefresh.identifier: replacement.addingTimeInterval(3600)])

        let errors: [(Error, BackgroundRefreshDiagnostics.Reservation)] = [
            (BGTaskScheduler.Error(code: .unavailable), .unavailable),
            (BGTaskScheduler.Error(code: .notPermitted), .notPermitted),
            (BGTaskScheduler.Error(code: .tooManyPendingTaskRequests), .pendingLimit),
            (FictionalServerError.unexpected, .otherFailure)
        ]
        for (offset, failure) in errors.enumerated() {
            let date = t.addingTimeInterval(Double(10 + offset))
            BackgroundRefresh.schedule(at: date, defaults: defaults) { _ in throw failure.0 }
            let reopened = UserDefaults(suiteName: suite)!
            var failed = BackgroundRefresh.diagnostics(defaults: reopened)
            precondition(failed.lastErrorCode != nil)
            failed.lastErrorCode = nil
            precondition(failed == .init(
                reservation: failure.1, lastAttemptAt: date, lastScheduledAt: replacement, lastExecutionAt: nil))
            precondition(pending.count == 1)
        }
        let run = t.addingTimeInterval(600)
        BackgroundRefresh.recordExecution(at: run, defaults: defaults)
        let reopened = UserDefaults(suiteName: suite)!
        var started = BackgroundRefresh.diagnostics(defaults: reopened)
        precondition(started.lastExecutionAt == run && started.lastExecutionFinishedAt == nil && started.lastExecutionResult == nil)
        started.lastErrorCode = nil
        precondition(started == .init(
            reservation: .otherFailure, lastAttemptAt: t.addingTimeInterval(13),
            lastScheduledAt: replacement, lastExecutionAt: run))
        BackgroundRefresh.recordExecutionEnd(.cancelled, at: run.addingTimeInterval(20), defaults: defaults)
        precondition(BackgroundRefresh.diagnostics(defaults: reopened).lastExecutionResult == .cancelled)
        precondition(BackgroundRefresh.diagnostics(defaults: reopened).lastExecutionFinishedAt == run.addingTimeInterval(20))
        BackgroundRefresh.schedule(at: run, defaults: defaults, submit: submit)
        precondition(BackgroundRefresh.diagnostics(defaults: reopened) == .init(
            reservation: .scheduled, lastAttemptAt: run, lastScheduledAt: run, lastExecutionAt: run,
            lastExecutionFinishedAt: run.addingTimeInterval(20), lastExecutionResult: .cancelled))
        // A new run clears the previous end, so an unfinished run is not shown as the old result.
        BackgroundRefresh.recordExecution(at: run.addingTimeInterval(60), defaults: defaults)
        precondition(BackgroundRefresh.diagnostics(defaults: reopened).lastExecutionResult == nil)
        precondition(BackgroundRefresh.diagnostics(defaults: reopened).lastExecutionFinishedAt == nil)

        // #261: the scene phase and the app notification for one move to the background send one request;
        // the foreground starts a new period, and a background run always asks for its next one.
        let scheduler = BGTaskScheduler.shared
        BackgroundRefresh.noteForeground()
        BackgroundRefresh.scheduleOnEnteringBackground()
        BackgroundRefresh.scheduleOnEnteringBackground()
        precondition(scheduler.submitted == 1)
        BackgroundRefresh.schedule()
        precondition(scheduler.submitted == 2)
        BackgroundRefresh.scheduleOnEnteringBackground()
        precondition(scheduler.submitted == 2)
        BackgroundRefresh.noteForeground()
        BackgroundRefresh.scheduleOnEnteringBackground()
        precondition(scheduler.submitted == 3)
        UserDefaults.standard.removeObject(forKey: "backgroundRefreshDiagnostics")

        // The short state: the setting first, then a failed request, then whether iOS holds one now.
        let none = BackgroundRefreshDiagnostics()
        var ok = none; ok.reservation = .scheduled
        precondition(BackgroundRefreshState.derive(none, deniedInSettings: false, pending: nil) == .unknown)
        precondition(BackgroundRefreshState.derive(none, deniedInSettings: false, pending: true) == .scheduled)
        precondition(BackgroundRefreshState.derive(ok, deniedInSettings: false, pending: true) == .scheduled)
        precondition(BackgroundRefreshState.derive(ok, deniedInSettings: false, pending: false) == .unknown)
        precondition(BackgroundRefreshState.derive(ok, deniedInSettings: false, pending: nil) == .unknown)
        precondition(BackgroundRefreshState.derive(ok, deniedInSettings: true, pending: true) == .disabled)
        for (reservation, state) in [(BackgroundRefreshDiagnostics.Reservation.unavailable, BackgroundRefreshState.unavailable),
                                     (.notPermitted, .notPermitted), (.pendingLimit, .pendingLimit), (.otherFailure, .otherFailure)] {
            var failed = none; failed.reservation = reservation
            precondition(BackgroundRefreshState.derive(failed, deniedInSettings: false, pending: true) == state)
            precondition(BackgroundRefreshState.derive(failed, deniedInSettings: true, pending: nil) == .disabled)
        }
        // Records saved before #261 still decode.
        let legacy = try! PropertyListEncoder().encode(["reservation": "scheduled"])
        precondition(try! PropertyListDecoder().decode(BackgroundRefreshDiagnostics.self, from: legacy) == ok)
    }
}
'''
        with tempfile.TemporaryDirectory(prefix="background-reservation-") as directory:
            root = Path(directory)
            swift = root / "probe.swift"
            binary = root / "probe"
            swift.write_text(boundary + source.replace("import BackgroundTasks\n", "") + probe, encoding="utf-8")
            compiled = subprocess.run([compiler, "-swift-version", "5", "-parse-as-library", str(swift), "-o", str(binary)],
                                      capture_output=True, text=True, timeout=60)
            self.assertEqual(compiled.returncode, 0, compiled.stdout + compiled.stderr)
            actual = subprocess.run([str(binary)], capture_output=True, text=True, timeout=10)
            self.assertEqual(actual.returncode, 0, actual.stdout + actual.stderr)

    def test_changed_rows_are_prepared_off_the_main_actor_once_per_accepted_result(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift required to execute the notification preparation")
        source = (ROOT / "Takupoke/ScheduleNotifications.swift").read_text(encoding="utf-8")
        methods = "\n".join(block(source, name) for name in (
            "private struct Request {", "private struct Input {", "private func prepare(", "private func currentVisibility("))
        program = r"""import Foundation
struct SchoolNames: Sendable { let archive: String }
struct LessonVisibility: Sendable {
    let art: String
    init(defaults: UserDefaults) { art = defaults.string(forKey: "fictionalArtElective") ?? "" }
}
struct ChangeManualNoticeEvidence: Sendable {}
struct SchoolDataPeriod: Sendable {}
struct PendingChangeCoverage { init(_ targets: [Int]) {} }
struct ChangeAnalysis: Sendable { let id: Int; var isPartial = false; var pendingTargets: [Int] = [] }
final class Work: @unchecked Sendable {
    static let shared = Work()
    private let lock = NSLock()
    private var mainThread = false, rows = 0, rules = 0
    var paused: DispatchSemaphore?
    func record(row: Bool) {
        lock.withLock { if Thread.isMainThread { mainThread = true }; if row { rows += 1 } else { rules += 1 } }
        if row { paused?.wait() }
    }
    var counts: [Int] { lock.withLock { [rows, rules] } }
    var usedMainThread: Bool { lock.withLock { mainThread } }
}
struct ScheduleNotificationSnapshot {
    struct Change: Hashable, Sendable { let id: Int }
    struct Availability { }
    struct ReadState { }
    struct PreparedChanges: Sendable {
        let id: Int, rows: [Change: Int], changes: Set<Change>, previousRows: Set<Change>
        init(_ analysis: ChangeAnalysis) {
            Work.shared.record(row: true)
            id = analysis.id; rows = [Change(id: id): id]; changes = [Change(id: id)]; previousRows = []
        }
        func matches(_ other: ChangeAnalysis) -> Bool { id == other.id }
    }
    struct ChangeVisibility: Sendable {
        let mappingRevision: String
        init(rows: [Change: Int], mapping: SchoolNames?, art: LessonVisibility) {
            Work.shared.record(row: false); mappingRevision = Self.revision(of: mapping, art: art)
        }
        static func revision(of mapping: SchoolNames?, art: LessonVisibility) -> String { (mapping?.archive ?? "none") + art.art }
    }
    struct ChangeScope {
        let visibility: ChangeVisibility, international: Bool
        var showsChanges = true
        var previousRows: Set<Change> = []
        var manualEvidence: ChangeManualNoticeEvidence? = nil
    }
}
@MainActor enum ApplicationData {
    struct Signposter {
        func makeSignpostID() -> Int { 0 }
        func beginInterval(_ name: StaticString, id: Int) -> Int { 0 }
        func endInterval(_ name: StaticString, _ interval: Int) {}
    }
    static let signposter = Signposter()
}
@MainActor final class Schedule {
    var generation = UUID(), lastSpecialRemoval = [String: UUID]()
    var preparedChanges: ScheduleNotificationSnapshot.PreparedChanges?
    var preparedVisibility: ScheduleNotificationSnapshot.ChangeVisibility?
    var names: SchoolNames? = SchoolNames(archive: "fictional-1")
    var preparing = false
METHODS
    /// The prepared row, or nil when the request was dropped or had no accepted result.
    func run(_ analysis: ChangeAnalysis?, afterwards: () -> Void = {}) async -> (dropped: Bool, row: Int?, names: String?) {
        let input = await prepare(Request(changeDocument: nil, personalEdit: false, revision: UUID(), accepted: analysis,
            undonePersonalRows: [], manualEvidence: nil, mapping: { self.names }, specials: [:], availability: .init(),
            readState: .init(), period: .init()))
        afterwards()
        return (input == nil, input?.changes?.first?.id, await input?.changeScope()?.visibility.mappingRevision)
    }
}
@main struct Probe {
    @MainActor static func main() async {
        let work = Work.shared, schedule = Schedule()
        let first = await schedule.run(.init(id: 1))
        precondition(!first.dropped && first.row == 1 && first.names == "fictional-1" && work.counts == [1, 1])
        for _ in 0..<5 { _ = await schedule.run(.init(id: 1)) }
        precondition(work.counts == [1, 1], "An unchanged result must not be hashed again")
        schedule.names = SchoolNames(archive: "fictional-2")
        let renamed = await schedule.run(.init(id: 1))
        precondition(renamed.names == "fictional-2" && work.counts == [1, 2], "New name data only repeats the name rules")
        let replaced = await schedule.run(.init(id: 2))
        precondition(replaced.row == 2 && work.counts == [2, 3], "A new result must never reuse the older rows")
        let late = await schedule.run(.init(id: 2)) { schedule.names = SchoolNames(archive: "fictional-3") }
        precondition(late.names == "fictional-3", "Names replaced after the preparation must decide the visible rows")
        let afterwards = await schedule.run(.init(id: 2))
        precondition(afterwards.names == "fictional-3" && work.counts == [2, 4], "The replaced names must be applied once")
        UserDefaults.standard.set("-elective", forKey: "fictionalArtElective")
        let chosen = await schedule.run(.init(id: 2))
        precondition(chosen.names == "fictional-3-elective" && work.counts == [2, 5], "A new art elective only repeats the name rules")
        UserDefaults.standard.removeObject(forKey: "fictionalArtElective")
        precondition(!work.usedMainThread, "Rows and name rules must be prepared away from the main thread")

        let empty = await schedule.run(nil)
        precondition(!empty.dropped && empty.row == nil && empty.names == nil && schedule.preparedChanges == nil)

        let gate = DispatchSemaphore(value: 0)
        work.paused = gate
        let before = work.counts[0]
        let removed = Task { await schedule.run(.init(id: 3)) }
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while work.counts[0] == before { precondition(ContinuousClock.now < deadline); await Task.yield() }
        // Reaching this line while the rows wait also shows that the main actor stays free.
        precondition(schedule.preparing, "Turning notifications off must not cancel the preparation")
        schedule.generation = UUID()
        gate.signal()
        let dropped = await removed.value
        precondition(dropped.dropped && schedule.preparedChanges == nil && !schedule.preparing, "Removed data must not return from a late preparation")
        print("Verified one background preparation per accepted result.")
    }
}
""".replace("METHODS", methods)
        self.run_probe(compiler, program)

    def test_disabling_update_notices_removes_owned_ids_now_and_after_a_late_write(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift required to execute the actual update notice settings and worker")
        source = (ROOT / "Takupoke/ScheduleNotifications.swift").read_text(encoding="utf-8")
        methods = "\n".join(block(source, name) for name in (
            "func setEnabled(", "func applyPreference(", "func confirmAuthorization()",
            "func disableNotifications(", "static func identifiers(changes:", "func finishDeferredNotificationRemovals(",
            "func clearDisabledNotifications(", "func removeUpdateNotifications(", "func drainPending()"))
        declarations = next(line for line in source.splitlines() if "static let updateIdentifiers" in line)
        declarations += "\n" + block(source, "enum Status: Equatable {")
        program = r'''import Foundation
@MainActor final class UserDefaults {
    static let standard = UserDefaults()
    var values = [String:Bool]()
    func set(_ value: Bool, forKey key: String) { values[key] = value }
}
struct Snapshot { var pending = ["changes":1,"exam":2,"examReturn":3]; var heldChangeTargets: [String]? = ["fictional held slot"] }
@MainActor final class Center {
    let initial = ["takupoke.changes","takupoke.exam","takupoke.examReturn","fictional.unrelated"]
    lazy var pending = initial
    lazy var delivered = initial
    var waiting: CheckedContinuation<Void,Never>?
    var removals = [[String]]()
    func add(_ id: String) async {
        await withCheckedContinuation { waiting = $0 }
        pending.append(id); delivered.append(id)
    }
    func complete() { let callback = waiting; waiting = nil; callback?.resume() }
    func removePendingNotificationRequests(withIdentifiers ids: [String]) {
        pending.removeAll { ids.contains($0) }
        removals.append(ids)
    }
    func removeDeliveredNotifications(withIdentifiers ids: [String]) { delivered.removeAll { ids.contains($0) } }
}
@MainActor final class Schedule {
DECLARATIONS
    let center = Center()
    var changesEnabled = true, specialsEnabled = true, requestingPermission = false
    var status: Status?, permissionMessage: String?
    var message: String? { status?.message }
    private var deniedEnableRequest = false
    var lastAppliedPermissionSequence = 0, permissionReadSequence = 0
    var baseline: Snapshot? = Snapshot(), pending: String?
    var reconcileTask: NotificationWork?
    var disabledNotificationsAwaitingWrite = Set<String>()
    static func requestAuthorization(from center: Center) async throws -> Bool { true }
    func storageFile() throws -> URL { URL(fileURLWithPath:"/fictional-discarded") }
    func save(_ snapshot: Snapshot, to url: URL) throws { baseline = snapshot }
    var preparing = false, holdsPreparation = false
    func prepare(_ id: String) async -> String? {
        guard holdsPreparation else { return id }
        preparing = true
        while holdsPreparation { await Task.yield() }
        preparing = false
        return Task.isCancelled ? nil : id
    }
    func apply(_ id: String) async { await center.add(id) }
    func start(_ id: String) -> Task<Void,Never> {
        Task { pending = id; await drainPending() }
    }
METHODS
}
@main struct Probe {
    @MainActor static func observe(_ condition: () -> Bool) async {
        let deadline = ContinuousClock.now.advanced(by:.seconds(3))
        while !condition() { precondition(ContinuousClock.now < deadline); await Task.yield() }
    }
    @MainActor static func main() async {
        let slow = Schedule(), reenabled = Schedule()
        let writeChanges = slow.start("takupoke.changes"), writeExam = reenabled.start("takupoke.exam")
        await observe { slow.center.waiting != nil && reenabled.center.waiting != nil }
        let offChanges = Task { await slow.setEnabled(changes:true,value:false) }
        let offExams = Task { await reenabled.setEnabled(changes:false,value:false) }
        let owned = Schedule.updateIdentifiers
        precondition(owned.count == 6 && Set(owned).count == 6 && owned.contains("takupoke.unreadable.exam"))
        await observe {
            UserDefaults.standard.values["notifyScheduleChanges"] == false &&
            UserDefaults.standard.values["notifySpecialSchedules"] == false &&
            !slow.center.pending.contains("takupoke.changes") && !reenabled.center.pending.contains("takupoke.exam")
        }
        let otherNotifications = ["takupoke.exam","takupoke.examReturn","fictional.unrelated"]
        precondition(slow.center.pending == otherNotifications && slow.center.delivered == otherNotifications)
        precondition(slow.reconcileTask?.task.isCancelled == false && slow.center.waiting != nil)
        precondition(reenabled.center.pending == ["takupoke.changes","fictional.unrelated"])

        await reenabled.setEnabled(changes:false,value:true)
        reenabled.center.complete()
        await writeExam.value; await offExams.value
        precondition(reenabled.specialsEnabled && reenabled.center.pending.contains("takupoke.exam"))
        precondition(reenabled.center.delivered.contains("takupoke.exam") && reenabled.center.removals.count == 1)
        precondition(reenabled.baseline?.pending == Snapshot().pending)
        precondition(reenabled.baseline?.heldChangeTargets == Snapshot().heldChangeTargets)

        await offChanges.value
        precondition(!slow.changesEnabled && slow.specialsEnabled && slow.center.waiting != nil && slow.message != nil)
        precondition(slow.baseline?.pending == Snapshot().pending)
        slow.center.complete()
        await writeChanges.value
        precondition(slow.center.pending == otherNotifications && slow.center.delivered == otherNotifications)
        precondition(slow.center.removals == Array(repeating: ["takupoke.changes","takupoke.unreadable.changes"], count: 2))
        precondition(slow.baseline?.pending == ["exam":2,"examReturn":3] && slow.message == nil)
        precondition(slow.baseline?.heldChangeTargets == nil)
        precondition(slow.reconcileTask == nil && slow.disabledNotificationsAwaitingWrite.isEmpty)

        let idle = Schedule()
        await idle.setEnabled(changes:false,value:false)
        precondition(idle.center.pending == ["takupoke.changes","fictional.unrelated"] && idle.center.pending == idle.center.delivered)
        precondition(idle.baseline?.pending == ["changes":1] && idle.message == nil)
        precondition(idle.baseline?.heldChangeTargets == Snapshot().heldChangeTargets)

        let early = Schedule()
        early.specialsEnabled = false
        early.holdsPreparation = true
        let writeEarly = early.start("takupoke.changes")
        await observe { early.preparing }
        let offEarly = Task { await early.setEnabled(changes:true,value:false) }
        await observe { !early.changesEnabled }
        precondition(early.reconcileTask?.task.isCancelled == false, "The baseline must still be compared when updates are turned off")
        early.holdsPreparation = false
        await observe { early.center.waiting != nil }
        early.center.complete()
        await writeEarly.value; await offEarly.value
        precondition(!early.center.pending.contains("takupoke.changes"))

        let last = Schedule()
        last.specialsEnabled = false
        let writeLast = last.start("takupoke.changes")
        await observe { last.center.waiting != nil }
        let offLast = Task { await last.setEnabled(changes:true,value:false) }
        await observe { !last.changesEnabled }
        precondition(last.reconcileTask?.task.isCancelled == true)
        last.center.complete()
        await writeLast.value; await offLast.value
        precondition(!last.center.pending.contains("takupoke.changes"))
        print("Verified immediate owned removals, bounded stop, late write cleanup, and a newer explicit opt-in.")
    }
}
'''.replace("DECLARATIONS", declarations).replace("METHODS", methods)
        program += "\n@MainActor\n" + block(source, "final class NotificationWork {")
        program += "\n" + "enum ScheduleUpdateNotice {\n" + block(
            (ROOT / "Takupoke/ScheduleNotificationSnapshot.swift").read_text(encoding="utf-8"),
            "enum Kind: String, CaseIterable, Sendable {") + "\n}\n"
        self.run_probe(compiler, program, swift_version="6")

    def test_countdown_only_withdraws_disabled_owners_after_saving(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift required to execute the production countdown save and withdrawal")
        model = (ROOT / "Takupoke/CountdownModel.swift").read_text(encoding="utf-8")
        planning = (ROOT / "Takupoke/Countdown.swift").read_text(encoding="utf-8")
        methods = "\n".join(block(model, name) for name in (
            "private struct NoticePlan", "private func accept(", "func save(_ registration:", "func save(_ automatic:", "func delete(_ id:", "private func commit(",
            "private func removeDisabledNotices(", "private func notificationEnabled(", "private func removeNotices("))
        program = r'''import Foundation
struct StatusPresentation: Equatable {
    enum Tone: Equatable { case good, attention }
    let title: String
    let tone: Tone
}
struct CountdownReminder { let key: String }
struct Preferences { var notifications = true; var reminders = [CountdownReminder(key:"7-20-0")] }
struct Reference { let key: String }
struct SchoolDate: Comparable, Codable, Hashable {
    let day: Int
    var isValidCalendarDay: Bool { (1...31).contains(day) }
    static func < (lhs: Self, rhs: Self) -> Bool { lhs.day < rhs.day }
}
enum CountdownExamProgressKey: Codable, Hashable {
    case school(String), classPeriod(scope: String, exam: String), classDay(scope: String, day: SchoolDate)
    var isPrivate: Bool { if case .school = self { return false }; return true }
    var valid: Bool { true }
}
@MainActor final class ApplicationData { static let shared = ApplicationData(); var loadedPeriod: Int? = 1 }
struct CountdownExamProgress {
    struct Origin { var customDate: SchoolDate? }
    let key: CountdownExamProgressKey; let goal: SchoolDate
    var origin = Origin()
}
struct CountdownClassProgress { var entries: [CountdownCustomProgress] = [] }
PROGRESS
struct CountdownRegistration {
    let id: UUID
    var preferences = Preferences()
    var reference: Reference?
}
struct CountdownAutomatic {
    static let identity = UUID()
    var id: UUID { Self.identity }
    var enabled = true
    var mode = "school"
    var preferences = Preferences()
    var customOrigins: [CountdownCustomProgress]?
    var unlinkedProgressStart: SchoolDate?
}
struct CountdownLibrary {
    var registrations: [CountdownRegistration]
    var automatic = CountdownAutomatic()
    var classProgressFile: UUID?
}
struct CountdownNoticeTarget: Hashable { let id: UUID; let key: String }
struct CountdownNotice {
    static let prefix = "takupoke.countdown."
    static let privatePrefix = prefix + "private."
    let identifier: String
    let targetID: UUID
IDENTIFIER
}
struct CountdownCard { let id: UUID; let noticeTarget: CountdownNoticeTarget; let isPrivate: Bool }
@MainActor final class Store {
    var reject = false
    var saves = 0
    func save(_ library: CountdownLibrary) throws {
        if reject { throw CocoaError(.fileWriteOutOfSpace) }
        saves += 1
    }
    func save(_ library: CountdownLibrary, with progress: CountdownClassProgress) throws -> CountdownLibrary {
        try save(library)
        var written = library
        written.classProgressFile = UUID()
        return written
    }
}
@MainActor final class Center {
    var pending = Set<String>(), delivered = Set<String>()
    func removePendingNotificationRequests(withIdentifiers ids: [String]) { pending.subtract(ids) }
    func removeDeliveredNotifications(withIdentifiers ids: [String]) { delivered.subtract(ids) }
}
@MainActor final class Harness {
    let center = Center()
    var store: Store? = Store()
    var library: CountdownLibrary
    var feedback: StatusPresentation?, onChange: (() -> Bool)?
    var automaticProgress: CountdownExamProgress?
    var previewReady = true
    func previewAutomatic(_ draft: CountdownAutomatic, using app: ApplicationData, at now: Date) -> (progress: CountdownExamProgress?, available: Bool) {
        guard previewReady, draft.enabled, var progress = automaticProgress else { return (nil, previewReady) }
        // As in the app, the date of a school exam comes from the draft that is passed.
        // That of a class exam is stored apart, possibly for its day only.
        if !progress.key.isPrivate { progress.origin.customDate = draft.customOrigins?.first { $0.key == progress.key }?.date }
        return (progress, true)
    }
    func classProgress(in store: Store, period: Int) -> CountdownClassProgress? { loadedClassProgress?.value }
    var loadedClassProgress: (file: UUID?, value: CountdownClassProgress)?
    var notificationCards: [CountdownNoticeTarget:CountdownCard]?
    var notificationStatuses = [CountdownNoticeTarget:String]()
    private var request: NoticePlan?, applyingPlan: NoticePlan?
    private var interruptedPlan: (plan: NoticePlan, invalidation: UUID)?
    var revision = UUID()
    var queuedIdentifiers: Set<String> { Set(request?.desired.map(\.identifier) ?? []) }
    var keepsSchoolExams: Bool? { request?.keepsSchoolExams }
    var loadingScope: String? { request?.keptClassScope }
    var acceptsLegacy: Bool? { request?.acceptsLegacyClassNotice }
    var interruptedIdentifiers: Set<String> { Set(interruptedPlan?.plan.desired.map(\.identifier) ?? []) }
    init(_ initial: CountdownLibrary) { library = initial }
    func queue(_ pending: [CountdownNotice], applying: [CountdownNotice]) {
        request = .init(revision: revision, desired: pending, cards: notificationCards ?? [:],
                        keptClassScope: "fictional-scope", keepsSchoolExams: true, activeReminderKeys: ["7-20-0"], acceptsLegacyClassNotice: true)
        applyingPlan = .init(revision: revision, desired: applying, cards: notificationCards ?? [:],
                             keptClassScope: nil, keepsSchoolExams: false, activeReminderKeys: [], acceptsLegacyClassNotice: false)
    }
    func clearQueuedPlan() { request = nil }
    func suspendPlanForTest() {
        revision = UUID()
        interruptedPlan = request.map { ($0, revision) }
        request = nil
    }
METHODS
}
@main struct Probe {
    @MainActor static func main() {
        let first = CountdownRegistration(id:UUID(), reference:.init(key:"2032:fictional-registration"))
        let second = CountdownRegistration(id:UUID())
        let h = Harness(.init(registrations:[first, second]))
        let manual = CountdownNoticeTarget(id:first.id,key:first.id.uuidString)
        let school = CountdownNoticeTarget(id:CountdownAutomatic.identity,key:"2032:fictional-exam")
        let classExam = CountdownNoticeTarget(id:CountdownAutomatic.identity,key:"fictional-private")
        let firstKey = "takupoke.countdown.personal.\(first.id.uuidString).7-20-0"
        let secondKey = "takupoke.countdown.personal.\(second.id.uuidString).7-20-0"
        let knownSchool = "takupoke.countdown.personal.\(school.id.uuidString).\(school.key).7-20-0"
        let applyingClass = "takupoke.countdown.private.\(classExam.id.uuidString).\(classExam.key).1-20-0"
        h.notificationCards = [school:.init(id:school.id,noticeTarget:school,isPrivate:false)]
        h.notificationStatuses = [manual:"予約済み", school:"予約済み"]
        h.queue([.init(identifier:firstKey,targetID:first.id), .init(identifier:secondKey,targetID:second.id),
                 .init(identifier:knownSchool,targetID:school.id)], applying:[.init(identifier:applyingClass,targetID:school.id)])
        h.center.pending = [firstKey, secondKey, knownSchool, applyingClass, "fixture.unrelated"]
        h.center.delivered = h.center.pending
        let initial = h.center.pending, token = h.revision
        var stopped = first
        stopped.preferences.notifications = false
        h.store!.reject = true
        precondition(!h.save(stopped) && h.center.pending == initial && h.center.delivered == initial && h.revision == token)
        h.store!.reject = false
        precondition(h.save(stopped) && h.revision != token)
        precondition(h.queuedIdentifiers == [secondKey,knownSchool] && h.loadingScope == "fictional-scope" && h.keepsSchoolExams == true && h.acceptsLegacy == true)
        precondition(h.center.pending == initial.subtracting([firstKey]) && h.center.delivered == h.center.pending)
        precondition(h.notificationStatuses == [school:"予約済み"])
        precondition(h.delete(second.id) && !h.library.registrations.contains { $0.id == second.id })
        precondition(h.center.pending == [knownSchool,applyingClass,"fixture.unrelated"] && h.queuedIdentifiers == [knownSchool])
        precondition(h.save(CountdownAutomatic(enabled:false)))
        precondition(h.center.pending == ["fixture.unrelated"] && h.center.delivered == h.center.pending)
        precondition(h.queuedIdentifiers.isEmpty && h.loadingScope == nil && h.keepsSchoolExams == false && h.acceptsLegacy == false)
        precondition(h.notificationStatuses.isEmpty && h.store!.saves == 3)

        let originEdit = Harness(.init(registrations: []))
        let origin = SchoolDate(day: 10), goal = SchoolDate(day: 20)
        let firstExam = CountdownExamProgressKey.school("fictional-first")
        originEdit.automaticProgress = .init(key: firstExam, goal: goal)
        originEdit.previewReady = false
        let change = CountdownOriginEdit.change(firstExam, date: origin, replacing: nil, useUnlinked: false)
        precondition(!originEdit.save(originEdit.library.automatic, originEdit: change))
        originEdit.previewReady = true
        var draft = originEdit.library.automatic
        draft.mode = "changed-mode"
        precondition(originEdit.save(draft, originEdit: change))
        precondition(originEdit.library.automatic.mode == "changed-mode")
        precondition(originEdit.library.automatic.customOrigins?.first?.date == origin)
        // Another window set a date after this edit began.
        precondition(!originEdit.save(draft, originEdit: .change(firstExam, date: SchoolDate(day: 12), replacing: nil, useUnlinked: false)))
        precondition(originEdit.library.automatic.customOrigins?.first?.date == origin && originEdit.store!.saves == 1)
        let privateExam = CountdownExamProgressKey.classPeriod(scope: "fictional", exam: "fictional-exam")
        originEdit.automaticProgress = .init(key: privateExam, goal: goal, origin: .init(customDate: origin))
        precondition(!originEdit.save(draft, originEdit: .change(privateExam, date: SchoolDate(day: 12), replacing: nil, useUnlinked: false)))
        precondition(originEdit.store!.saves == 1)
        originEdit.automaticProgress = .init(key: .school("fictional-next"), goal: goal)
        // Another window discarded the earlier date that this edit applies.
        precondition(!originEdit.save(draft, originEdit: .change(.school("fictional-next"), date: origin, replacing: nil, useUnlinked: true)))
        precondition(!originEdit.save(originEdit.library.automatic, originEdit: change))
        precondition(originEdit.library.automatic.customOrigins?.first?.key == firstExam && originEdit.store!.saves == 1)

        for invalidated in [false,true] {
            let interrupted = Harness(.init(registrations:[first,second]))
            interrupted.queue([], applying:[.init(identifier:firstKey,targetID:first.id), .init(identifier:secondKey,targetID:second.id)])
            interrupted.clearQueuedPlan()
            if invalidated { interrupted.revision = UUID() }
            interrupted.center.pending = [firstKey,secondKey]
            precondition(interrupted.save(stopped) && interrupted.center.pending == [secondKey])
            precondition(interrupted.queuedIdentifiers == (invalidated ? [] : [secondKey]))
        }
        let suspended = Harness(.init(registrations:[first,second]))
        suspended.queue([.init(identifier:firstKey,targetID:first.id), .init(identifier:secondKey,targetID:second.id)], applying:[])
        suspended.suspendPlanForTest()
        suspended.center.pending = [firstKey,secondKey]
        precondition(suspended.save(stopped) && suspended.center.pending == [secondKey])
        precondition(suspended.queuedIdentifiers.isEmpty && suspended.interruptedIdentifiers == [secondKey])
    }
}
'''.replace("IDENTIFIER", block(planning, "static func identifier(for target:")) \
           .replace("PROGRESS", "\n".join(block(planning, marker) for marker in (
               "struct CountdownCustomProgress:", "enum CountdownOriginEdit:"))) \
           .replace("METHODS", methods)
        self.run_probe(compiler, program)

    def test_countdown_retries_missing_reservations_and_prioritizes_confirmed_capacity(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift required to execute the production reservation loop")
        source = (ROOT / "Takupoke/CountdownModel.swift").read_text(encoding="utf-8")
        notice_plan = (ROOT / "Takupoke/Countdown.swift").read_text(encoding="utf-8")
        application = (ROOT / "Takupoke/ApplicationData.swift").read_text(encoding="utf-8")
        prepare = block(application, "    func prepare(")
        original_root = ('try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,\n'
                         '                                                  appropriateFor: nil, create: true)')
        self.assertEqual(prepare.count(original_root), 1)
        notifications = (ROOT / "Takupoke/ScheduleNotifications.swift").read_text()
        owners = "\n@MainActor\n".join(block(notifications, f"final class {name} {{") for name in (
            "NotificationWriteOwner", "NotificationWork", "NotificationRemovalOwner"))
        program = r'''import Foundation
@MainActor
NOTIFICATION_OWNERS
enum SchoolDate {
    static var japanCalendar: Calendar {
        var calendar = Calendar(identifier:.gregorian)
        calendar.timeZone = TimeZone(identifier:"Asia/Tokyo")!
        return calendar
    }
}
struct CountdownNoticeTarget: Hashable { let id: UUID; let key: String }
enum CountdownAutomatic { static let identity = UUID() }
struct FixtureCard {
    enum Availability { case loading, available; var usesSavedDates: Bool { self == .available } }
    struct Reminder { let key: String; func fireDate(start: Date) -> Date? { start } }
    struct Preferences { let notifications = true; let reminders: [Reminder] }
    struct Dates { let start: Date }
    let title = "架空通知"
    let classScope: String?
    var isPrivate: Bool { classScope != nil }
    let preferences: Preferences
    var availability = Availability.available
    var dates: Dates?
    init(_ notice: CountdownNotice) {
        classScope = notice.classScope
        preferences = Preferences(reminders: [Reminder(key: String(notice.identifier.split(separator: ".").last!))])
        dates = Dates(start: notice.fireAt)
    }
}
struct CountdownNotice {
    static let prefix = "takupoke.countdown."
    static let privatePrefix = prefix + "private."
    let identifier: String
    let title = "架空通知"
    let fireAt: Date
    let targetID: UUID
    let targetKey: String
    var target: CountdownNoticeTarget { .init(id:targetID,key:targetKey) }
    let classScope: String?
    let caveat: CountdownCaveat?
    init(_ id: String, fromNow interval: TimeInterval = 3600, caveat: CountdownCaveat? = nil, classScope: String? = nil,
         targetID: UUID = UUID(), fireAt: Date? = nil, targetKey: String = "fictional") {
        identifier = id
        let minute = ((Date().timeIntervalSince1970 + interval) / 60).rounded(.down)
        self.fireAt = fireAt ?? Date(timeIntervalSince1970: minute * 60)
        self.caveat = caveat
        self.classScope = classScope
        self.targetID = targetID
        self.targetKey = targetKey
    }
KEEPS_CLASS_EXAM
KEEPS_SCHOOL_EXAM
CAN_RESERVE
DISPLACED
}
class UNNotificationTrigger {}
final class UNCalendarNotificationTrigger: UNNotificationTrigger {
    let dateMatching: DateComponents
    let repeats: Bool
    init(dateMatching: DateComponents, repeats: Bool) { self.dateMatching = dateMatching; self.repeats = repeats }
    func nextTriggerDate() -> Date? { dateMatching.date }
}
struct Sound { static let `default` = Sound() }
class UNNotificationContent {
    var title = "", body = ""
    var sound: Sound?
    var userInfo = [String:Any]()
    func mutableCopy() -> Any {
        let result = UNMutableNotificationContent()
        result.title = title
        result.body = body
        result.sound = sound
        result.userInfo = userInfo
        return result
    }
}
final class UNMutableNotificationContent: UNNotificationContent {}
#if os(Linux)
extension NSString {
    static func localizedUserNotificationString(forKey key: String, arguments: [Any]?) -> String { "deferred:" + key }
}
#endif
struct UNNotificationRequest {
    let identifier: String
    let content: UNNotificationContent
    let trigger: UNNotificationTrigger?
}
struct Delivered { let request: UNNotificationRequest }
struct Settings {
    enum Status { case authorized, provisional, ephemeral }
    let authorizationStatus = Status.authorized
}
@MainActor final class Center {
    nonisolated(unsafe) var requests = [String:UNNotificationRequest]()
    nonisolated(unsafe) var delivered = [Delivered]()
    var canReadDelivered = true
    var called = [String]()
    nonisolated(unsafe) var removals = [String](), deliveredRemovals = [String]()
    var failOnce = Set<String>(), failPermanently = Set<String>()
    var rejectedButAppearsLater: UNNotificationRequest?
    var withheldRead: Int?
    var pausesAdd = false
    var unfinishedAdd: CheckedContinuation<Void, Never>?
    var waitingRequest: UNNotificationRequest?
    var failsAfterPause = false
    var deliveredWhileWaiting = false
    var reads = 0
    var measuredLimit: Int?
    func pendingNotificationRequests() async -> [UNNotificationRequest]? {
        reads += 1
        if reads == withheldRead { return nil }
        if reads == 2, let rejectedButAppearsLater { requests[rejectedButAppearsLater.identifier] = rejectedButAppearsLater }
        return Array(requests.values)
    }
    nonisolated func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {
        for id in identifiers { requests.removeValue(forKey:id); removals.append(id) }
    }
    nonisolated func removeDeliveredNotifications(withIdentifiers identifiers: [String]) {
        deliveredRemovals += identifiers
        delivered.removeAll { identifiers.contains($0.request.identifier) }
    }
    func add(_ request: UNNotificationRequest) async throws {
        let id = request.identifier
        called.append(id)
        let trigger = request.trigger as! UNCalendarNotificationTrigger
        precondition(!trigger.repeats && trigger.dateMatching.timeZone?.identifier == "Asia/Tokyo")
        if id == "late" { rejectedButAppearsLater = request; throw CocoaError(.fileReadUnknown) }
        if failOnce.remove(id) != nil || failPermanently.contains(id) { throw CocoaError(.fileReadUnknown) }
        if pausesAdd {
            waitingRequest = request
            await withCheckedContinuation { unfinishedAdd = $0 }
            waitingRequest = nil
            if failsAfterPause { throw CocoaError(.fileReadUnknown) }
            if deliveredWhileWaiting { return }
        }
        if let measuredLimit, requests[id] == nil, requests.count >= measuredLimit { return }
        requests[id] = request
    }
    func deliverWaitingRequest(useOriginal: Bool = false) {
        let replacement = waitingRequest!
        let original = requests.removeValue(forKey: replacement.identifier)!
        delivered.append(.init(request: useOriginal ? original : replacement))
        deliveredWhileWaiting = true
    }
}
@MainActor enum ScheduleNotifications {
    static func readPending(from center: Center) async -> [UNNotificationRequest]? {
        await center.pendingNotificationRequests()
    }
    static func readDelivered(from center: Center) async -> [Delivered]? { center.canReadDelivered ? center.delivered : nil }
    static func notificationSettings(from center: Center) async -> Settings? { Settings() }
}
@MainActor final class Harness {
    struct NoticePlan {
        let revision: UUID
        let desired: [CountdownNotice]
        var cards = [CountdownNoticeTarget:FixtureCard]()
        var keptClassScope: String? = nil
        var keepsSchoolExams = false
        var activeReminderKeys = Set<String>()
        let acceptsLegacyClassNotice = false
    }
    var revision = UUID()
    var request: NoticePlan?
    var applyingPlan: NoticePlan?
    var interruptedPlan: (plan: NoticePlan, invalidation: UUID)?
    var worker: NotificationWork?
    var disabledTargets = Set<UUID>()
    var waits = [Duration]()
    var notificationStatuses = [CountdownNoticeTarget:String]()
    var cards = [FixtureCard]()
    var notificationCards: [CountdownNoticeTarget:FixtureCard]?
    struct DayCards { var automatic: [FixtureCard] = [] }
    var dayCards = DayCards()
EXPIRY_STATE
    let center = Center()
    let notificationWriter: NotificationWriteOwner
    let retentionRemovals = NotificationRemovalOwner()
    var retentionPreservedWrite: (write: NotificationWriteOwner.Active, invalidation: UUID)?
    var privateExpiryWrite: NotificationWriteOwner.Active?
    init(writer: NotificationWriteOwner? = nil) { notificationWriter = writer ?? NotificationWriteOwner() }
    func notificationEnabled(for id: UUID) -> Bool { !disabledTargets.contains(id) }
    func apply(_ desired: [CountdownNotice], allowed: Bool = true) async -> [String]? {
        let known = Array(center.requests.values)
        return await reserveNotifications(.init(revision:revision,desired:desired),allowed:allowed,startingWith:known,
            waitBeforeRetry: { delay in
                self.waits.append(delay)
                try await Task.sleep(for: .milliseconds(30))
            })?.map(\.identifier).sorted()
    }
    /// The dates of the automatic countdown cannot be read, so nothing is planned.
    func reconcileWithoutDates(target: CountdownNoticeTarget, classScope: String?, keepsSchoolExams: Bool, keys: Set<String>) async {
        var card = FixtureCard(CountdownNotice("fictional", targetID: target.id, targetKey: target.key))
        card.dates = nil
        await reconcile(.init(revision: revision, desired: [], cards: [target: card], keptClassScope: classScope,
                              keepsSchoolExams: keepsSchoolExams, activeReminderKeys: keys))
    }
    func reconcile(_ notice: CountdownNotice) async {
        await reconcile(.init(revision:revision,desired:[notice],cards:[notice.target:FixtureCard(notice)]))
    }
    func startMigration(_ existing: UNNotificationRequest, notice: CountdownNotice,
                        now: @escaping () -> Date) -> NotificationWork {
        let plan = NoticePlan(revision:revision,desired:[notice],cards:[notice.target:FixtureCard(notice)])
        applyingPlan = plan
        let work = NotificationWork { await self.localizePending(existing, classScope: notice.classScope, for: plan, now: now) }
        worker = work
        return work
    }
    func startFreshReservation(_ notice: CountdownNotice) -> NotificationWork {
        let plan = NoticePlan(revision:revision,desired:[notice],cards:[notice.target:FixtureCard(notice)])
        applyingPlan = plan
        let work = NotificationWork { _ = await self.reserve(notice, for:plan) }
        worker = work
        return work
    }
    func interrupt() { cancelNotificationReconciliation(revision) }
    func invalidateForTest() { invalidatePrivateNotificationPlan() }
RECONCILE
REPORT
RESERVE
RESERVE_ONE
MATCH
LOCALIZE_PENDING
FINISH_RESERVATION_WRITE
KEEPS_DELIVERED
CANCEL_RECONCILIATION
PLAN_BEFORE_INTERRUPTION
KEEPS_RESERVATION
UNDO_RESERVATION
RETENTION_INVALIDATE
HIDE_PRIVATE_CARDS
EXPIRE_PRIVATE_NOTICES
}
CAVEAT
COUNTDOWN_NOTIFICATION_TEXT
@MainActor enum UIApplication {
    static let shared = UIApplicationState()
    struct UIApplicationState { let isProtectedDataAvailable = true }
}
struct SchoolDataPeriod: Equatable {
    static let currentPeriod = Self(half: 2)
    static func current() -> Self { currentPeriod }
    let half: Int
}
@MainActor struct SchoolDataRetention {
    let root: URL
    enum Failure: Error, Equatable { case invalidMarker, cleanup }
    static let privatePaths = [String]()
    static var temporaryFailure = false
    static var replaced = false
    func installedPeriod() throws -> SchoolDataPeriod? {
        .init(half: Self.temporaryFailure ? 2 : 1)
    }
    func finalizeUnverifiedArchive() throws {
        if Self.temporaryFailure { throw CocoaError(.fileReadNoPermission) }
    }
    func saveProofForInstalledPeriod(_ period: SchoolDataPeriod) throws {}
    func restoreInvalidPeriod(_ period: SchoolDataPeriod) throws -> Bool { false }
    func replace(with period: SchoolDataPeriod) throws { Self.replaced = true }
    func finishRecovery() throws {}
}
@MainActor final class FileRefreshDiagnostics {
    static let shared = FileRefreshDiagnostics()
    func clear() {}
}
enum WidgetSnapshotStore {
    static var removed = 0
    @discardableResult static func remove() -> Bool { removed += 1; return true }
}
@MainActor final class RetentionDependency {
    func suspend() {}
    func resume() {}
    func allow() {}
    func cancel() {}
    func resumeAfterRetention() {}
    func closeForRetention() async {}
    func stopForRetention() async {}
    func resetForRetention() {}
}
@MainActor final class RetentionUpdateNotifications {
    var calls = [String]()
    func suspendForUnavailableData() async -> Bool { calls.append("suspend"); return true }
    func resetForRetention() async { calls.append("reset") }
}
@MainActor final class RetentionApplication {
    let testRoot = FileManager.default.temporaryDirectory
    let countdown: Harness
    init(countdown: Harness) { self.countdown = countdown }
    let notifications = RetentionUpdateNotifications()
    let projections = RetentionDependency(), textMeasurements = RetentionDependency(), homeClock = RetentionDependency()
    let recovery = RetentionDependency(), account = RetentionDependency(), materials = RetentionDependency()
    let schoolEvents = RetentionDependency()
    let specialSchedules = RetentionDependency(), mappings = RetentionDependency(), links = RetentionDependency(), times = RetentionDependency(), syllabus = RetentionDependency(), syllabusDepartment = RetentionDependency()
    var ready = true, preparing = false, retentionFailure = false, retentionNotice = false
    var retentionFailureReason: SchoolDataRetention.Failure?
    var loadedPeriod: SchoolDataPeriod?
    var recoveredRetention: String?
    func setFileMonitoring(_ enabled: Bool) { precondition(!enabled) }
APPLICATION_PREPARE
APPLICATION_STOP_PRIVATE_WORK
}
@main struct Probe {
    @MainActor static func waitForRead(_ center: Center) async {
        let deadline = ContinuousClock.now.advanced(by:.seconds(3))
        while center.reads == 0 { precondition(ContinuousClock.now < deadline); await Task.yield() }
    }
    @MainActor static func main() async {
        let h = Harness()
        let confirmed = CountdownNotice("already-confirmed")
        let first = await h.apply([confirmed])
        precondition(first == ["already-confirmed"])
        h.center.called.removeAll(); h.center.reads = 0
        h.center.failOnce = ["transient"]
        h.center.failPermanently = ["persistent"]
        let result = await h.apply([confirmed,.init("ordinary"),.init("transient"),.init("persistent"),.init("expired",fromNow:-1)])
        precondition(result == ["already-confirmed","ordinary","transient"] && h.center.reads == 5)
        precondition(h.center.called == ["ordinary","transient","persistent","transient","persistent","persistent"])
        precondition(h.center.removals.isEmpty && h.waits == [.seconds(1), .seconds(3)])
        let disabled = await h.apply([.init("disabled")],allowed:false)
        precondition(disabled == result && !h.center.called.contains("disabled"))

        let limited = Harness()
        limited.center.measuredLimit = 2
        let soon = CountdownNotice("soon", fromNow: 3600)
        let mid = CountdownNotice("middle", fromNow: 7200)
        let far = CountdownNotice("far", fromNow: 10800)
        let initial = await limited.apply([mid, far])
        precondition(initial == ["far", "middle"])
        let reordered = await limited.apply([soon, mid, far, .init("past", fromNow: -120)])
        precondition(reordered == ["middle", "soon"])
        precondition(limited.center.removals == ["far"] && !limited.center.called.contains("past"))

        let late = Harness()
        let revealed = await late.apply([.init("late")])
        precondition(revealed == ["late"] && late.center.called == ["late"] && late.center.reads == 2)

        for stoppedRead in [1,2] {
            let unknown = Harness()
            unknown.center.failOnce = ["unknown"]
            unknown.center.withheldRead = stoppedRead
            let result = await unknown.apply([.init("unknown")])
            precondition(result == nil && unknown.center.called == ["unknown"] && unknown.center.reads == stoppedRead)
        }

        for supersede in [false,true] {
            let stale = Harness()
            stale.center.failOnce = ["rejected"]
            let task = Task { await stale.apply([.init("rejected")]) }
            await waitForRead(stale.center)
            if supersede { stale.revision = UUID() } else { task.cancel() }
            let stopped = await task.value
            precondition(stopped == nil && stale.center.called == ["rejected"] && stale.center.reads == 1)
        }

        var timeElapsed: CheckedContinuation<Void, Never>?
        let unconfirmed = Harness(writer: NotificationWriteOwner(waitForResponse: {
            await withCheckedContinuation { timeElapsed = $0 }
        }))
        unconfirmed.center.pausesAdd = true
        let heldNotice = CountdownNotice("fictional.slow-response")
        let unconfirmedWrite = Task { await unconfirmed.apply([heldNotice]) }
        let responseDeadline = ContinuousClock.now.advanced(by: .seconds(3))
        while timeElapsed == nil || unconfirmed.center.unfinishedAdd == nil {
            precondition(ContinuousClock.now < responseDeadline); await Task.yield()
        }
        timeElapsed?.resume(); timeElapsed = nil
        while unconfirmed.notificationStatuses[heldNotice.target] == nil {
            precondition(ContinuousClock.now < responseDeadline); await Task.yield()
        }
        precondition(unconfirmed.notificationStatuses[heldNotice.target]?.contains("予約結果を確認できません") == true)
        precondition(unconfirmed.notificationWriter.active?.identifier == heldNotice.identifier)
        precondition(unconfirmed.center.called == [heldNotice.identifier])
        unconfirmed.center.unfinishedAdd?.resume(); unconfirmed.center.unfinishedAdd = nil
        _ = await unconfirmedWrite.value
        precondition(unconfirmed.notificationWriter.active == nil)

        for cancel in [false,true] {
            let stale = Harness()
            stale.center.pausesAdd = true
            let personal = CountdownNotice("fictional.personal")
            let privateNotice = CountdownNotice("fictional.private")
            let task = Task { await stale.apply([personal,privateNotice]) }
            let deadline = ContinuousClock.now.advanced(by:.seconds(3))
            while stale.center.unfinishedAdd == nil {
                precondition(ContinuousClock.now < deadline); await Task.yield()
            }
            let active = stale.notificationWriter.active
            precondition(active?.identifier == personal.identifier && active?.revision == stale.revision)
            precondition(stale.notificationWriter.latestCompletion == nil)
            stale.revision = UUID()
            if cancel { task.cancel() }
            do {
                try await stale.notificationWriter.add(identifier: personal.identifier, revision: stale.revision) {
                    preconditionFailure("A competing OS write crossed the ownership boundary")
                }
                preconditionFailure("A competing OS write was allowed")
            } catch NotificationWriteOwner.Failure.alreadyWriting {}
            catch { preconditionFailure("Unexpected duplicate write failure") }
            precondition(stale.notificationWriter.active == active && stale.notificationWriter.latestCompletion == nil)
            stale.center.unfinishedAdd?.resume(); stale.center.unfinishedAdd = nil
            let stopped = await task.value
            precondition(stopped == nil && stale.center.called == [personal.identifier])
            precondition(stale.notificationWriter.active == nil && stale.notificationWriter.latestCompletion?.write == active)
            precondition(stale.notificationWriter.latestCompletion?.result == .acknowledged)
            precondition(stale.center.requests[personal.identifier] == nil)
            precondition(stale.center.removals == [personal.identifier])
        }

        for reenabled in [false,true] {
            let stopped = Harness()
            stopped.center.pausesAdd = true
            stopped.center.withheldRead = 1
            let acceptedLate = CountdownNotice("disabled-during-write")
            let unrelated = CountdownNotice("verified-other")
            let task = Task { await stopped.apply([acceptedLate, unrelated]) }
            let deadline = ContinuousClock.now.advanced(by:.seconds(3))
            while stopped.center.unfinishedAdd == nil {
                precondition(ContinuousClock.now < deadline); await Task.yield()
            }
            stopped.revision = UUID()
            stopped.disabledTargets.insert(acceptedLate.targetID)
            if reenabled {
                stopped.disabledTargets.remove(acceptedLate.targetID)
                stopped.request = .init(revision: stopped.revision, desired: [acceptedLate])
            }
            stopped.center.unfinishedAdd?.resume(); stopped.center.unfinishedAdd = nil
            let result = await task.value
            precondition(result == nil)
            precondition(stopped.center.called == [acceptedLate.identifier])
            let removed = reenabled ? [] : [acceptedLate.identifier]
            precondition(stopped.center.removals == removed && stopped.center.deliveredRemovals == removed)
            precondition((stopped.center.requests[acceptedLate.identifier] != nil) == reenabled)
        }

        for (identifier, disabled, hasReplacement, wasStale, keep) in [
            ("fictional.public", false, false, false, true),
            ("fictional.public", true, false, false, false),
            ("fictional.public", false, true, false, false),
            ("fictional.public", false, false, true, false),
            (CountdownNotice.privatePrefix + "1", false, false, false, false)
        ] {
            let expiring = Harness()
            expiring.center.pausesAdd = true
            let notice = CountdownNotice(identifier)
            let task = Task { await expiring.apply([notice, .init("must-not-be-added")]) }
            let deadline = ContinuousClock.now.advanced(by:.seconds(3))
            while expiring.center.unfinishedAdd == nil {
                precondition(ContinuousClock.now < deadline); await Task.yield()
            }
            if wasStale { expiring.revision = UUID() }
            expiring.invalidateForTest()
            expiring.invalidateForTest()
            if disabled { expiring.disabledTargets.insert(notice.targetID) }
            if hasReplacement { expiring.request = .init(revision: expiring.revision, desired: [.init("new")]) }
            expiring.center.unfinishedAdd?.resume(); expiring.center.unfinishedAdd = nil
            let result = await task.value
            precondition(result == nil && expiring.center.called == [identifier])
            precondition((expiring.center.requests[identifier] != nil) == keep, "Keep only an enabled public reservation during retention")
            precondition(expiring.center.removals == (keep ? [] : [identifier]))
        }

        for (canReadPending, canReadDelivered) in [(true,true),(true,false),(false,true)] {
            let history = Harness()
            if !canReadPending { history.center.withheldRead = 1 }
            history.center.canReadDelivered = canReadDelivered
            let notice = CountdownNotice(CountdownNotice.prefix + "fictional.reservation")
            let obsolete = CountdownNotice.prefix + "fictional.delivered"
            history.center.delivered = [obsolete, "fictional.external"].map { id in
                Delivered(request:.init(identifier:id,content:UNMutableNotificationContent(),
                    trigger:UNCalendarNotificationTrigger(dateMatching:.init(),repeats:false)))
            }
            await history.reconcile(notice)
            let expectedReservations = canReadPending ? [notice.identifier] : []
            precondition(history.center.called == expectedReservations)
            precondition(Set(history.center.requests.keys) == Set(expectedReservations))
            let status = canReadPending ? "1件予約済み" : "通知の予約状況を確認できません。"
            precondition(history.notificationStatuses[notice.target] == status)
            let expectedHistoryRemoval = canReadPending && canReadDelivered ? [obsolete] : []
            precondition(history.center.deliveredRemovals == expectedHistoryRemoval)
            precondition(history.center.delivered.contains { $0.request.identifier == "fictional.external" })
        }

        // A note about an uncertain date replaces the text in place. The reservation stays when that fails.
        for note in [CountdownCaveat.dateMayHaveChanged, .changesUnconfirmed] {
            let noted = Harness()
            let owner = UUID(), id = CountdownNotice.prefix + "personal." + owner.uuidString + ".1-20-0"
            func notice(_ caveat: CountdownCaveat?) -> CountdownNotice {
                .init(id, caveat: caveat, targetID: owner, targetKey: owner.uuidString)
            }
            func body(_ key: String) -> String { NSString.localizedUserNotificationString(forKey: key, arguments: nil) }
            let certain = notice(nil), uncertain = notice(note)
            await noted.reconcile(certain)
            precondition(noted.center.requests[id]?.content.body == body("カウントダウンを確認してください。"))
            if note == .dateMayHaveChanged {
                noted.center.failPermanently = [id]
                await noted.reconcile(uncertain)
                precondition(noted.center.requests[id]?.content.body == body("カウントダウンを確認してください。"))
                precondition(noted.notificationStatuses[uncertain.target] == "1件予約済み" && noted.center.removals.isEmpty)
                noted.center.failPermanently = []
            }
            await noted.reconcile(uncertain)
            precondition(noted.center.requests[id]?.content.body == body(note.notificationText))
            let calls = noted.center.called.count
            await noted.reconcile(uncertain)
            precondition(noted.center.called.count == calls, "An unchanged note must not be reserved again")
            await noted.reconcile(certain)
            precondition(noted.center.requests[id]?.content.body == body("カウントダウンを確認してください。"))
            precondition(noted.center.removals.isEmpty && noted.center.deliveredRemovals.isEmpty)
        }

        // Reservations made before stay while the dates of the automatic countdown cannot be read.
        for (classScope, storedScope, keepsSchool, keys, stays) in [
            ("scope", "scope", false, ["1-20-0"], true), ("scope", "other", false, ["1-20-0"], false),
            ("scope", "scope", false, ["7-20-0"], false), (nil, "scope", false, ["1-20-0"], false),
            (nil, nil, true, ["1-20-0"], true), (nil, nil, true, ["7-20-0"], false), (nil, nil, false, ["1-20-0"], false)
        ] as [(String?, String?, Bool, Set<String>, Bool)] {
            let kept = Harness()
            let id = (storedScope == nil ? CountdownNotice.prefix + "personal." : CountdownNotice.privatePrefix) +
                CountdownAutomatic.identity.uuidString + ".fictional-exam.1-20-0"
            let earlier = CountdownNotice(id, classScope: storedScope, targetID: CountdownAutomatic.identity, targetKey: "fictional-exam")
            await kept.reconcile(earlier)
            kept.center.delivered = [.init(request: kept.center.requests[id]!)]
            let target = CountdownNoticeTarget(id: CountdownAutomatic.identity, key: "fictional-placeholder")
            await kept.reconcileWithoutDates(target: target, classScope: classScope, keepsSchoolExams: keepsSchool, keys: keys)
            precondition((kept.center.requests[id] != nil) == stays && kept.center.delivered.isEmpty != stays)
            precondition(kept.notificationStatuses[target] == (stays ? "前に予約した通知を残しています。" : "通知する日程がありません。"))
        }

        // Also a reservation that iOS accepts only after the dates became unreadable.
        for (classScope, keepsSchool, storedScope, stays) in [
            ("scope", false, "scope", true), ("other", false, "scope", false), (nil, true, nil, true), (nil, false, nil, false)
        ] as [(String?, Bool, String?, Bool)] {
            let late = Harness()
            let id = (storedScope == nil ? CountdownNotice.prefix + "personal." : CountdownNotice.privatePrefix) +
                CountdownAutomatic.identity.uuidString + ".fictional-exam.1-20-0"
            late.center.pausesAdd = true
            let writing = late.startFreshReservation(CountdownNotice(id, classScope: storedScope,
                targetID: CountdownAutomatic.identity, targetKey: "fictional-exam"))
            let deadline = ContinuousClock.now.advanced(by:.seconds(3))
            while late.center.unfinishedAdd == nil {
                precondition(ContinuousClock.now < deadline); await Task.yield()
            }
            late.revision = UUID()
            late.request = .init(revision: late.revision, desired: [], keptClassScope: classScope,
                                 keepsSchoolExams: keepsSchool, activeReminderKeys: ["1-20-0"])
            late.center.unfinishedAdd?.resume()
            await writing.value
            precondition((late.center.requests[id] != nil) == stays && late.center.removals.isEmpty == stays)
        }

        for (selectedClass, schoolEvent) in [(false,false), (false,true), (true,false)] {
            let migration = Harness()
            let owner = UUID()
            let id = (selectedClass ? CountdownNotice.privatePrefix : CountdownNotice.prefix + "personal.") + owner.uuidString + ".0-10-0"
            let reminder = CountdownNotice(id, classScope: selectedClass ? "fictional-scope" : nil, targetID: owner,
                targetKey: schoolEvent ? "2032:fictional-school-event" : owner.uuidString)
            let content = UNMutableNotificationContent()
            content.title = selectedClass ? "選択クラスの次の試験日" : reminder.title
            content.body = "カウントダウンを確認してください。"
            content.sound = .default
            content.userInfo = ["countdownID": reminder.targetID.uuidString, "targetKey": reminder.targetKey,
                "fireAt": reminder.fireAt.timeIntervalSince1970, "fictionalExtra": "unchanged"]
            if let scope = reminder.classScope { content.userInfo["classScope"] = scope }
            let fields: Set<Calendar.Component> = [.calendar,.timeZone,.year,.month,.day,.hour,.minute]
            let trigger = UNCalendarNotificationTrigger(dateMatching: SchoolDate.japanCalendar.dateComponents(fields, from:reminder.fireAt), repeats:false)
            precondition(trigger.nextTriggerDate() == reminder.fireAt)
            migration.center.requests[id] = UNNotificationRequest(identifier:id,content:content,trigger:trigger)
            migration.center.failPermanently.insert(id)
            await migration.reconcile(reminder)
            precondition(migration.center.requests[id]?.content === content && migration.center.called == [id])
            precondition(migration.notificationStatuses[reminder.target] == "1件予約済み")
            migration.center.failPermanently.remove(id)
            await migration.reconcile(reminder)
            await migration.reconcile(reminder)
            let localized = migration.center.requests[id]!
            let expectedTitle = selectedClass ? NSString.localizedUserNotificationString(forKey:"選択クラスの次の試験日",arguments:nil) : reminder.title
            precondition(localized.content.title == expectedTitle)
            precondition(localized.content.body == NSString.localizedUserNotificationString(forKey:"カウントダウンを確認してください。",arguments:nil))
            precondition(localized.content.sound != nil && localized.trigger === trigger && localized.identifier == id)
            for (key, value) in content.userInfo {
                precondition(localized.content.userInfo[key] as? NSObject == value as? NSObject)
            }
            precondition(localized.content.userInfo.count == content.userInfo.count + 1)
            precondition(migration.center.called == [id,id] && migration.center.requests.count == 1)
            precondition(migration.center.removals.isEmpty && migration.center.deliveredRemovals.isEmpty)

            // The owner stays enabled when a new reminder time, class scope,
            // or canceled reconciliation invalidates an in-flight replacement.
            for change in ["same", "time", "scope", "cancel", "disable", "retention"] {
                let late = Harness()
                late.center.requests[id] = UNNotificationRequest(identifier:id,content:content,trigger:trigger)
                late.center.pausesAdd = true
                let replacement = Task { await late.reconcile(reminder) }
                let deadline = ContinuousClock.now.advanced(by:.seconds(3))
                while late.center.unfinishedAdd == nil {
                    precondition(ContinuousClock.now < deadline)
                    await Task.yield()
                }
                if change == "cancel" {
                    replacement.cancel()
                } else if change == "disable" {
                    late.disabledTargets.insert(reminder.targetID)
                    late.center.removePendingNotificationRequests(withIdentifiers:[id])
                } else if change == "retention" {
                    late.invalidateForTest()
                } else {
                    late.revision = UUID()
                    let updated = change == "same" ? reminder : CountdownNotice(id,
                        classScope: change == "scope" ? "fictional-reassigned-scope" : reminder.classScope,
                        targetID: reminder.targetID, fireAt: reminder.fireAt.addingTimeInterval(change == "time" ? 3600 : 0),
                        targetKey: reminder.targetKey)
                    late.request = .init(revision: late.revision, desired: [updated])
                }
                late.center.unfinishedAdd?.resume()
                await replacement.value
                let keepsReservation = ["same", "cancel"].contains(change) || (change == "retention" && !selectedClass)
                precondition((late.center.requests[id] != nil) == keepsReservation && late.center.called == [id])
                precondition(late.center.removals == (keepsReservation ? [] : change == "disable" ? [id,id] : [id]))
                precondition(late.center.deliveredRemovals == (keepsReservation || change == "cancel" ? [] : [id]))
            }

            let existing = UNNotificationRequest(identifier:id, content:content, trigger:trigger)
            for change in ["same", "time", "scope", "removed-target", "cancel", "cancel-new-time", "disable", "retention"] {
                let late = Harness()
                late.center.requests[id] = existing
                late.center.pausesAdd = true
                var clock = reminder.fireAt.addingTimeInterval(-1)
                let replacement = late.startMigration(existing, notice:reminder, now:{ clock })
                let deadline = ContinuousClock.now.advanced(by:.seconds(3))
                while late.center.unfinishedAdd == nil {
                    precondition(ContinuousClock.now < deadline); await Task.yield()
                }
                clock = reminder.fireAt
                late.center.deliverWaitingRequest()
                let newReminder = CountdownNotice(id,
                    classScope: change == "scope" ? "fictional-reassigned-scope" : reminder.classScope,
                    targetID: reminder.targetID,
                    fireAt: reminder.fireAt.addingTimeInterval(["time", "cancel-new-time"].contains(change) ? 3600 : 0),
                    targetKey: reminder.targetKey)
                if change == "disable" {
                    late.disabledTargets.insert(reminder.targetID)
                } else if change == "retention" {
                    late.invalidateForTest()
                } else if change != "cancel" {
                    late.revision = UUID()
                    let cards = change == "removed-target" ? [:] : [newReminder.target:FixtureCard(newReminder)]
                    let pending = newReminder.canReserve(at: clock) ? [newReminder] : []
                    late.request = .init(revision:late.revision,desired:pending,cards:cards)
                }
                if change.hasPrefix("cancel") {
                    let previousRevision = late.revision
                    late.interrupt()
                    precondition(late.revision != previousRevision && late.request == nil && replacement.task.isCancelled)
                }
                late.center.unfinishedAdd?.resume()
                await replacement.value
                let legitimate = ["same", "cancel"].contains(change) || (change == "retention" && !selectedClass)
                precondition(late.center.requests.isEmpty && late.center.called == [id])
                precondition(late.center.delivered.map(\.request.identifier) == (legitimate ? [id] : []), change)
                precondition(late.center.deliveredRemovals == (legitimate ? [] : [id]))
                precondition(late.center.removals == [id])
            }

            for (fails, changesTime) in [(false,false), (true,false), (true,true)] {
                let interrupted = Harness()
                interrupted.center.requests[id] = existing
                interrupted.center.pausesAdd = true
                interrupted.center.failsAfterPause = fails
                let replacement = interrupted.startMigration(existing, notice:reminder, now:{ reminder.fireAt.addingTimeInterval(-1) })
                let deadline = ContinuousClock.now.advanced(by:.seconds(3))
                while interrupted.center.unfinishedAdd == nil {
                    precondition(ContinuousClock.now < deadline); await Task.yield()
                }
                if changesTime {
                    let later = CountdownNotice(id, classScope: reminder.classScope, targetID: reminder.targetID,
                        fireAt: reminder.fireAt.addingTimeInterval(3600), targetKey: reminder.targetKey)
                    interrupted.revision = UUID()
                    interrupted.request = .init(revision:interrupted.revision,desired:[later],cards:[later.target:FixtureCard(later)])
                }
                let previousRevision = interrupted.revision
                interrupted.interrupt()
                precondition(interrupted.revision != previousRevision && interrupted.request == nil && replacement.task.isCancelled)
                interrupted.interrupt()
                interrupted.center.unfinishedAdd?.resume()
                await replacement.value
                if let outstanding = interrupted.center.requests[id] {
                    precondition(outstanding.identifier == id && outstanding.trigger === trigger && !changesTime)
                    precondition((outstanding.content === content) == fails)
                } else {
                    precondition(changesTime)
                }
                let removed = changesTime ? [id] : []
                precondition(interrupted.center.removals == removed && interrupted.center.deliveredRemovals == removed)
            }

            let overlapOrders = [["cancel", "expire"], ["expire", "cancel"],
                                 ["cancel", "expire", "expire", "cancel"], ["expire", "cancel", "cancel", "expire"]]
            for events in overlapOrders {
                for edit in ["unchanged", "same-plan", "moved", "disabled"] {
                    for delivered in [false, true] {
                        let overlap = Harness()
                        overlap.center.requests[id] = existing
                        overlap.center.pausesAdd = true
                        var clock = reminder.fireAt.addingTimeInterval(-1)
                        let replacement = overlap.startMigration(existing, notice:reminder, now:{ clock })
                        let deadline = ContinuousClock.now.advanced(by:.seconds(3))
                        while overlap.center.unfinishedAdd == nil {
                            precondition(ContinuousClock.now < deadline); await Task.yield()
                        }
                        if delivered {
                            clock = reminder.fireAt
                            overlap.center.deliverWaitingRequest()
                        }
                        if edit == "moved" || edit == "same-plan" {
                            let later = CountdownNotice(id, classScope: reminder.classScope, targetID: reminder.targetID,
                                fireAt: reminder.fireAt.addingTimeInterval(edit == "moved" ? 3600 : 0), targetKey: reminder.targetKey)
                            overlap.revision = UUID()
                            let pending = later.canReserve(at: clock) ? [later] : []
                            overlap.request = .init(revision:overlap.revision,desired:pending,cards:[later.target:FixtureCard(later)])
                        } else if edit == "disabled" {
                            overlap.disabledTargets.insert(reminder.targetID)
                        }
                        for event in events {
                            let before = overlap.revision
                            if event == "cancel" { overlap.interrupt() }
                            else { overlap.invalidateForTest() }
                            precondition(overlap.revision != before && overlap.request == nil)
                        }
                        precondition(replacement.task.isCancelled)
                        overlap.center.unfinishedAdd?.resume()
                        await replacement.value
                        let kept = ["unchanged", "same-plan"].contains(edit) && !selectedClass
                        let context = "\(events) edit=\(edit) class=\(selectedClass) school=\(schoolEvent) delivered=\(delivered)"
                        precondition((overlap.center.requests[id] != nil) == (kept && !delivered), context)
                        precondition(overlap.center.delivered.map(\.request.identifier) == (kept && delivered ? [id] : []), context)
                        precondition(overlap.center.deliveredRemovals == (kept ? [] : [id]), context)
                        precondition(overlap.center.removals == (kept && !delivered ? [] : [id]), context)
                        precondition(overlap.center.called == [id])
                    }
                }
            }

            if selectedClass {
                // School data that cannot be opened now says nothing about the exams. Their reservations stay.
                let unavailable = Harness()
                unavailable.center.requests[id] = existing
                unavailable.cards = [FixtureCard(reminder)]
                SchoolDataRetention.replaced = false
                SchoolDataRetention.temporaryFailure = true
                let blocked = RetentionApplication(countdown: unavailable)
                let opened = await blocked.prepare()
                precondition(!opened && blocked.retentionFailure && !SchoolDataRetention.replaced)
                precondition(unavailable.cards.isEmpty && blocked.notifications.calls == ["suspend"])
                precondition(unavailable.center.requests[id] != nil && unavailable.center.removals.isEmpty)
                SchoolDataRetention.temporaryFailure = false

                do {
                    for delivered in [true, false] {
                        for writeSucceeds in [true, false] {
                            for readsSucceed in [true, false] {
                                let late = Harness()
                                late.center.requests[id] = existing
                                late.center.pausesAdd = true
                                late.center.failsAfterPause = !writeSucceeds
                                late.center.withheldRead = readsSucceed ? nil : 1
                                late.center.canReadDelivered = readsSucceed
                                var clock = reminder.fireAt.addingTimeInterval(-1)
                                let replacement = late.startMigration(existing, notice:reminder, now:{ clock })
                                let deadline = ContinuousClock.now.advanced(by:.seconds(3))
                                while late.center.unfinishedAdd == nil {
                                    precondition(ContinuousClock.now < deadline); await Task.yield()
                                }
                                if delivered {
                                    clock = reminder.fireAt
                                    late.center.deliverWaitingRequest(useOriginal: !writeSucceeds)
                                }
                                SchoolDataRetention.replaced = false
                                let app = RetentionApplication(countdown: late)
                                let previous = late.revision
                                let preparation = Task { await app.prepare() }
                                while late.revision == previous {
                                    precondition(ContinuousClock.now < deadline); await Task.yield()
                                }
                                precondition(!replacement.task.isCancelled && app.preparing)
                                late.center.unfinishedAdd?.resume()
                                let prepared = await preparation.value
                                await replacement.value
                                let details = "delivered=\(delivered) write=\(writeSucceeds) reads=\(readsSucceed)"
                                precondition(late.center.requests.isEmpty, details)
                                precondition(late.center.delivered.isEmpty && late.center.deliveredRemovals == [id], details)
                                precondition(late.center.called == [id], details)
                                precondition(app.notifications.calls == ["reset"], details)
                                precondition(prepared && SchoolDataRetention.replaced, "The new half-year must not wait for iOS: " + details)
                                precondition(app.ready && !app.retentionFailure, details)
                            }
                        }
                    }
                }

                do {
                    for cancellation in ["before", "between", "after"] {
                        for changeTime in [false, true] {
                            let late = Harness()
                            late.center.requests[id] = existing
                            late.center.pausesAdd = true
                            var clock = reminder.fireAt.addingTimeInterval(-1)
                            let replacement = late.startMigration(existing, notice:reminder, now:{ clock })
                            let deadline = ContinuousClock.now.advanced(by:.seconds(3))
                            while late.center.unfinishedAdd == nil {
                                precondition(ContinuousClock.now < deadline); await Task.yield()
                            }
                            clock = reminder.fireAt
                            late.center.deliverWaitingRequest()
                            if cancellation == "before" { late.interrupt() }
                            let beforeFirst = late.revision
                            let first = Task { await late.expirePrivateNotices() }
                            while late.revision == beforeFirst {
                                precondition(ContinuousClock.now < deadline); await Task.yield()
                            }
                            first.cancel()
                            let firstFinished = await first.value
                            precondition(!firstFinished && late.center.delivered.count == 1)
                            if cancellation == "between" { late.interrupt() }
                            let beforeSecond = late.revision
                            let second = Task { await late.expirePrivateNotices() }
                            while late.revision == beforeSecond {
                                precondition(ContinuousClock.now < deadline); await Task.yield()
                            }
                            if cancellation == "after" { late.interrupt() }
                            if changeTime {
                                let later = CountdownNotice(id, classScope:reminder.classScope, targetID:reminder.targetID,
                                    fireAt:reminder.fireAt.addingTimeInterval(3600), targetKey:reminder.targetKey)
                                late.revision = UUID()
                                late.request = .init(revision:late.revision,desired:[later],cards:[later.target:FixtureCard(later)])
                            }
                            late.center.unfinishedAdd?.resume()
                            let secondFinished = await second.value
                            await replacement.value
                            let details = "cancel=\(cancellation), moved=\(changeTime)"
                            precondition(secondFinished && late.center.requests.isEmpty && late.center.called == [id], details)
                            precondition(late.center.delivered.isEmpty && late.center.deliveredRemovals == [id], details)
                        }
                    }
                }

                // An in-flight fresh write has no existing reservation to preserve.
                let fresh = Harness()
                fresh.center.pausesAdd = true
                let writing = fresh.startFreshReservation(reminder)
                let deadline = ContinuousClock.now.advanced(by:.seconds(3))
                while fresh.center.unfinishedAdd == nil {
                    precondition(ContinuousClock.now < deadline); await Task.yield()
                }
                fresh.center.delivered.append(.init(request: fresh.center.waitingRequest!))
                fresh.center.deliveredWhileWaiting = true
                let before = fresh.revision
                let suspension = Task { await fresh.expirePrivateNotices() }
                while fresh.revision == before {
                    precondition(ContinuousClock.now < deadline); await Task.yield()
                }
                fresh.center.unfinishedAdd?.resume()
                let suspended = await suspension.value
                await writing.value
                precondition(suspended && fresh.center.delivered.isEmpty && fresh.center.deliveredRemovals == [id])
            }
        }
    }
}
'''.replace("NOTIFICATION_OWNERS", owners).replace("RESERVE_ONE", block(source, "private func reserve(_ notice:")).replace(
    "RETENTION_INVALIDATE", block(source, "private func invalidatePrivateNotificationPlan(")).replace(
    "CAN_RESERVE", block(notice_plan, "func canReserve(at")).replace(
    "DISPLACED", block(notice_plan, "static func displacedReservations(")).replace(
    "RESERVE", block(source, "private func reserveNotifications(")).replace(
    "LOCALIZE_PENDING", block(source, "private func localizePending(")).replace(
    "FINISH_RESERVATION_WRITE", block(source, "private func finishReservationWrite(")).replace(
    "KEEPS_DELIVERED", block(source, "private func keepsDelivered(")).replace(
    "CANCEL_RECONCILIATION", block(source, "private func cancelNotificationReconciliation(")).replace(
    "PLAN_BEFORE_INTERRUPTION", block(source, "private func planBeforeInterruption(")).replace(
    "KEEPS_RESERVATION", block(source, "private func keepsReservation(")).replace(
    "COUNTDOWN_NOTIFICATION_TEXT", block(source, "private enum CountdownNotificationText {")).replace(
    "MATCH", block(source, "private func reserves(_ request:") + "\n" + block(source, "private func matches(")).replace("UNDO_RESERVATION", block(source, "private func undoReservation(")).replace(
    "RECONCILE", block(source, "private func reconcile(_ plan:")).replace(
    "EXPIRE_PRIVATE_NOTICES", block(source, "func expirePrivateNotices(")).replace(
    "HIDE_PRIVATE_CARDS", block(source, "func hidePrivateCards(")).replace(
    "CAVEAT", block(notice_plan, "enum CountdownCaveat:")).replace(
    "KEEPS_CLASS_EXAM", block(notice_plan, "static func keepsClassExam(")).replace(
    "KEEPS_SCHOOL_EXAM", block(notice_plan, "static func keepsSchoolExam(")).replace(
    "EXPIRY_STATE", COUNTDOWN_EXPIRY_STATE).replace(
    "APPLICATION_PREPARE", prepare.replace(original_root, "testRoot")).replace(
    "APPLICATION_STOP_PRIVATE_WORK", block(application, "private func stopPrivateWork(")).replace(
    "REPORT", block(source, "private func reportUnconfirmedNotices("))
        self.run_probe(compiler, program)

    def test_setup_uses_one_actual_permission_result_for_both_notification_types(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift required to execute the production setup permission owner")
        source = (ROOT / "Takupoke/ScheduleNotifications.swift").read_text(encoding="utf-8")
        methods = "\n".join(block(source, name) for name in (
            "func enableFromSetup()", "func applyPreference(", "func confirmAuthorization()"))
        program = r'''import Foundation
@MainActor final class UserDefaults {
    static let standard = UserDefaults()
    var values = [String:Bool]()
    func set(_ value: Bool, forKey key: String) { values[key] = value }
    func bool(forKey key: String) -> Bool { values[key] == true }
}
@MainActor final class Schedule {
    let center = Center()
    var changesEnabled = false, specialsEnabled = false, requestingPermission = false
    var status: Int?, permissionMessage: String?
    private var deniedEnableRequest = false
    var lastAppliedPermissionSequence = 0, permissionReadSequence = 0
    final class Center {
        var requests = 0
        var callback: CheckedContinuation<Bool, any Error>?
    }
    static func requestAuthorization(from center: Center) async throws -> Bool {
        center.requests += 1
        return try await withCheckedThrowingContinuation { center.callback = $0 }
    }
METHODS
}
@main struct Probe {
    @MainActor static func main() async {
        for answer: Result<Bool,CocoaError> in [.success(true), .success(false), .failure(CocoaError(.fileReadUnknown))] {
            UserDefaults.standard.values = [:]
            let schedule = Schedule()
            let first = Task { await schedule.enableFromSetup() }
            let deadline = ContinuousClock.now.advanced(by:.seconds(3))
            while schedule.center.callback == nil {
                precondition(ContinuousClock.now < deadline); await Task.yield()
            }
            await schedule.enableFromSetup()
            precondition(schedule.center.requests == 1 && schedule.requestingPermission)
            precondition(!schedule.changesEnabled && !schedule.specialsEnabled && UserDefaults.standard.values.isEmpty)
            guard let callback = schedule.center.callback else { preconditionFailure() }
            schedule.center.callback = nil
            callback.resume(with: answer.mapError { $0 as any Error })
            await first.value
            let granted = (try? answer.get()) == true
            precondition(schedule.changesEnabled == granted && schedule.specialsEnabled == granted)
            precondition(!schedule.requestingPermission && schedule.center.requests == 1)
            precondition((schedule.permissionMessage == nil) == granted)
            precondition(UserDefaults.standard.bool(forKey:"notificationsSetupCompleted"))
            await schedule.enableFromSetup()
            precondition(schedule.center.requests == 1)
        }
        UserDefaults.standard.values = [:]
        let skipped = Schedule()
        let pending = Task { await skipped.enableFromSetup() }
        let deadline = ContinuousClock.now.advanced(by:.seconds(3))
        while skipped.center.callback == nil {
            precondition(ContinuousClock.now < deadline); await Task.yield()
        }
        pending.cancel()
        skipped.center.callback?.resume(returning: true)
        skipped.center.callback = nil
        await pending.value
        precondition(!skipped.requestingPermission && !skipped.changesEnabled && !skipped.specialsEnabled)
        precondition(UserDefaults.standard.values.isEmpty && skipped.center.requests == 1)
    }
}
'''.replace("METHODS", methods)
        self.run_probe(compiler, program)

    def test_explicit_countdown_authorization_starts_without_a_settings_read(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift required to execute the production countdown permission action")
        source = (ROOT / "Takupoke/CountdownModel.swift").read_text(encoding="utf-8")
        action = block(source, "func notificationPermission()")
        program = r'''import Foundation
struct StatusPresentation: Equatable {
    enum Tone: Equatable { case good, attention }
    let title: String
    let tone: Tone
}
final class Center {
    enum Authorization { case notDetermined }
    let authorizationStatus = Authorization.notDetermined
    var requests = 0, settingsReads = 0
    var response: Result<Bool,CocoaError> = .success(true)
}
@MainActor enum ScheduleNotifications {
    static func notificationSettings(from center:Center) async -> Center {
        center.settingsReads += 1
        return center
    }
    static func requestAuthorization(from center:Center) async throws -> Bool {
        center.requests += 1
        return try center.response.get()
    }
}
@MainActor final class CountdownProbe {
    let center = Center()
    var feedback: StatusPresentation?
ACTION
}
@main struct Probe {
    @MainActor static func main() async {
        for granted in [false,true] {
            let model = CountdownProbe()
            model.center.response = .success(granted)
            await model.notificationPermission()
            precondition(model.center.requests == 1 && model.center.settingsReads == 0 && model.feedback == nil)
        }
        let failure = CountdownProbe()
        failure.center.response = .failure(CocoaError(.fileReadUnknown))
        await failure.notificationPermission()
        precondition(failure.center.requests == 1 && failure.center.settingsReads == 0 && failure.feedback?.tone == .attention)
    }
}
'''.replace("ACTION", action)
        self.run_probe(compiler, program)

    def test_countdown_storage_actions_remove_only_owned_pending_notifications(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift required to execute the production storage recovery actions")
        source = (ROOT / "Takupoke/CountdownModel.swift").read_text(encoding="utf-8")
        notifications = (ROOT / "Takupoke/ScheduleNotifications.swift").read_text(encoding="utf-8")
        prefix = next(line for line in (ROOT / "Takupoke/Countdown.swift").read_text(encoding="utf-8").splitlines()
                      if line.startswith('    static let prefix = "takupoke.countdown.'))
        program = r'''import Foundation
struct StatusPresentation: Equatable {
    enum Tone: Equatable { case good, attention }
    let title: String
    let tone: Tone
}
enum CountdownNotice {
PREFIX
}
struct CountdownLibrary { var classProgressFile: UUID? }
final class CountdownStore {
    enum ReadError: Error { case noLongerCorrupt, corrupt, unsafeFile }
    var fails = false, writes = 0
    var clearedSnapshots = [UUID?]()
    var readError: ReadError? = .corrupt
    func load() throws -> CountdownLibrary {
        if let readError { throw readError }
        return CountdownLibrary()
    }
    func preserveCorruptFileAndReset() throws {
        if fails { throw CocoaError(.fileWriteOutOfSpace) }
        writes += 1
    }
    func discardUnusedClassProgress(keeping file: UUID?) { clearedSnapshots.append(file) }
}
@MainActor final class FakeCenter {
    struct Request: Sendable { var identifier: String }
    var state = ["takupoke.countdown.personal.example", "takupoke.countdown.private.example", "takupoke.materials", "takupoke.countdown-other"]
    var reads = 0, responds = true
    var removals: [[String]] = []
    var held: (@Sendable ([Request]) -> Void)?
    nonisolated func getPendingNotificationRequests(completionHandler: @escaping @Sendable ([Request]) -> Void) {
        Task { @MainActor in
            reads += 1
            if responds { completionHandler(state.map { Request(identifier: $0) }) }
            else { held = completionHandler }
        }
    }
    func removePendingNotificationRequests(withIdentifiers ids: [String]) {
        removals.append(ids)
        state.removeAll(where: ids.contains)
    }
}
typealias UNUserNotificationCenter = FakeCenter
typealias UNNotificationRequest = FakeCenter.Request
@MainActor enum ScheduleNotifications {
    BRIDGE
}
@MainActor final class Harness {
    STATE
    let center = FakeCenter(), availableStore = CountdownStore()
    var store: CountdownStore?, library = CountdownLibrary(), feedback: StatusPresentation?
    var storageState = StorageState.unavailable, storageActionInProgress = false
    var onChange: (() -> Bool)?, revision = UUID(), request: Int? = 1, worker: Task<Void, Never>?
    func openStore() throws -> CountdownStore { availableStore }
    LOAD
    RETRY
    RECOVER
    STOP
    REMOVE
}
@main struct Probe {
    @MainActor static func main() async {
        let unchanged = ["takupoke.materials", "takupoke.countdown-other"]
        let stop = Harness()
        await stop.stopNoticesWhileStorageIsUnavailable()
        precondition(stop.center.state == unchanged && stop.center.reads == 1)
        precondition(stop.request == nil && !stop.storageActionInProgress && stop.storageState == .unavailable)
        precondition(stop.availableStore.writes == 0 && stop.feedback?.tone == .good)
        stop.availableStore.readError = .unsafeFile
        stop.retryStorageLoad()
        precondition(stop.feedback?.title.contains("読み込めません") == true)

        let reset = Harness()
        await reset.recoverCorruptStorage()
        precondition(reset.center.reads == 0 && reset.availableStore.writes == 0)
        reset.storageState = .corrupt
        reset.availableStore.fails = true
        await reset.recoverCorruptStorage()
        precondition(reset.storageState == .corrupt && !reset.storageActionInProgress && reset.center.reads == 0)
        reset.availableStore.readError = .unsafeFile
        await reset.recoverCorruptStorage()
        precondition(reset.storageState == .unavailable && reset.center.reads == 0)
        reset.availableStore.readError = .corrupt
        reset.retryStorageLoad()
        precondition(reset.storageState == .corrupt)
        reset.availableStore.fails = false
        var callbacks = 0
        reset.onChange = {
            precondition(reset.storageState == .ready && !reset.storageActionInProgress)
            precondition(reset.center.state == unchanged)
            callbacks += 1
            return true
        }
        await reset.recoverCorruptStorage()
        precondition(callbacks == 1 && reset.availableStore.writes == 1 && reset.center.reads == 1)
        precondition(reset.availableStore.clearedSnapshots == [nil] && reset.feedback?.tone == .good)
        await reset.stopNoticesWhileStorageIsUnavailable()
        precondition(reset.center.reads == 1)

        let delayed = FakeCenter()
        delayed.responds = false
        let query = Task { await ScheduleNotifications.pendingStorageRecoveryIdentifiers(from:delayed) }
        let deadline = ContinuousClock.now.advanced(by:.seconds(3))
        while delayed.held == nil {
            precondition(ContinuousClock.now < deadline)
            await Task.yield()
        }
        delayed.held?([.init(identifier:"actual-response")])
        let result = await query.value
        precondition(result == ["actual-response"] && delayed.reads == 1)

        let stalledStop = Harness(), stalledReset = Harness()
        for model in [stalledStop, stalledReset] { model.center.responds = false }
        stalledReset.storageState = .corrupt
        async let stopping: Void = stalledStop.stopNoticesWhileStorageIsUnavailable()
        async let resetting: Void = stalledReset.recoverCorruptStorage()
        _ = await (stopping, resetting)
        precondition(stalledStop.storageState == .unavailable && stalledStop.feedback?.title.contains("確認できません") == true)
        precondition(stalledReset.availableStore.writes == 1 && stalledReset.storageState == .ready)
        precondition(stalledReset.feedback?.title.contains("確認できていません") == true && stalledReset.feedback?.tone == .attention)
        for model in [stalledStop, stalledReset] {
            precondition(model.center.reads == 1 && model.center.held != nil)
            let feedback = model.feedback
            model.center.held?(model.center.state.map { .init(identifier:$0) })
            await Task.yield()
            precondition(model.center.removals.isEmpty && model.center.state.count == 4)
            precondition(!model.storageActionInProgress && model.feedback == feedback)
        }
    }
}
'''.replace("PREFIX", prefix) \
           .replace("BRIDGE", "\n".join(block(notifications, marker) for marker in (
               "nonisolated static func notificationQuery", "nonisolated static func readPending",
               "nonisolated static func pendingStorageRecoveryIdentifiers"))) \
           .replace("STATE", block(source, "enum StorageState")) \
           .replace("LOAD", block(source, "func load(reportFailure:")) \
           .replace("RETRY", block(source, "func retryStorageLoad()")) \
           .replace("RECOVER", block(source, "func recoverCorruptStorage()")) \
           .replace("STOP", block(source, "func stopNoticesWhileStorageIsUnavailable()")) \
           .replace("REMOVE", block(source, "private func removeUnavailableStorageNotices()"))
        self.run_probe(compiler, program)

    def test_authorization_bridge_requires_one_real_callback_and_preserves_denial_and_errors(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift required to execute the production authorization bridge")
        source = (ROOT / "Takupoke/ScheduleNotifications.swift").read_text(encoding="utf-8")
        start = source.index("    static func requestAuthorization(")
        end = source.index("    func enableFromSetup()", start)
        program = r'''import Foundation
struct UNAuthorizationOptions: OptionSet, Sendable {
    let rawValue: Int
    static let alert = Self(rawValue: 4), sound = Self(rawValue: 2)
}
final class UNUserNotificationCenter: @unchecked Sendable {
    typealias Callback = @Sendable (Bool, Error?) -> Void
    private let lock = NSLock()
    private var calls = 0
    private var callback: Callback?
    private var requested: UNAuthorizationOptions = []
    let immediate: (Bool, Error?)?
    init(_ immediate: (Bool, Error?)? = nil) { self.immediate = immediate }
    var count: Int { lock.lock(); defer { lock.unlock() }; return calls }
    var options: UNAuthorizationOptions { lock.lock(); defer { lock.unlock() }; return requested }
    func requestAuthorization(options: UNAuthorizationOptions, completionHandler: @escaping Callback) {
        MainActor.assertIsolated()
        lock.lock(); calls += 1; callback = completionHandler; requested = options; lock.unlock()
        if let immediate { completionHandler(immediate.0, immediate.1) }
    }
    func complete(_ granted: Bool, _ error: Error? = nil) {
        lock.lock(); let handler = callback; lock.unlock()
        precondition(handler != nil); handler?(granted, error)
    }
}
final class Completion: @unchecked Sendable {
    private let lock = NSLock()
    private var finished = false
    func finish() { lock.lock(); finished = true; lock.unlock() }
    var value: Bool { lock.lock(); defer { lock.unlock() }; return finished }
}
@MainActor final class Harness {
BRIDGE
    nonisolated static func request(_ center: UNUserNotificationCenter) async throws -> Bool {
        try await requestAuthorization(from: center)
    }
}
@main struct Probe {
    static func main() async throws {
        let failure = NSError(domain: "fictional-authorization", code: 7)
        for granted in [false, true] {
            let center = UNUserNotificationCenter((granted, nil))
            let result = try await Harness.request(center)
            precondition(result == granted && center.count == 1 && center.options == [.alert, .sound])
            // The actual OS error wins even if its Boolean is contradictory.
            let failing = UNUserNotificationCenter((granted, failure))
            do {
                _ = try await Harness.request(failing)
                preconditionFailure("An OS error must not grant permission")
            } catch { precondition((error as NSError) === failure && failing.count == 1) }
        }
        for granted in [false, true] {
            let center = UNUserNotificationCenter(), observed = Completion()
            let task = Task {
                let result = try await Harness.request(center)
                observed.finish(); return result
            }
            let deadline = ContinuousClock.now.advanced(by: .seconds(5))
            while center.count == 0 {
                precondition(ContinuousClock.now < deadline); await Task.yield()
            }
            precondition(center.count == 1 && !observed.value)
            task.cancel()
            // Cancellation cannot fabricate a result or a second OS request.
            precondition(!observed.value && center.count == 1)
            center.complete(granted)
            let result = try await task.value
            precondition(result == granted && task.isCancelled && center.count == 1 && observed.value)
        }
        print("Verified production authorization bridge: one request, actual callback, denial and exact errors.")
    }
}
'''.replace("BRIDGE", source[start:end])
        self.run_probe(compiler, program)

    def test_actual_bridge_preserves_os_objects_and_finishes_cancelled_or_missing_reads(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift required to execute the production callback bridge")
        source = (ROOT / "Takupoke/ScheduleNotifications.swift").read_text(encoding="utf-8")
        bridge = "\n".join(block(source, "nonisolated static func " + name) for name in (
            "notificationSettings(", "notificationQuery"))
        program = r'''import Foundation
final class UNNotificationSettings: @unchecked Sendable {
    let authorizationStatus: Int
    init(_ value: Int) { authorizationStatus = value }
}
final class UNUserNotificationCenter: @unchecked Sendable {
    let immediate: UNNotificationSettings?
    private let lock = NSLock()
    private var callbacks = [@Sendable (UNNotificationSettings) -> Void]()
    init(_ value: UNNotificationSettings? = nil) { immediate = value }
    var count: Int {
        lock.lock(); defer { lock.unlock() }
        return callbacks.count
    }
    func getNotificationSettings(completionHandler: @escaping @Sendable (UNNotificationSettings) -> Void) {
        lock.lock(); callbacks.append(completionHandler); lock.unlock()
        if let immediate { completionHandler(immediate) }
    }
    func complete(_ index: Int, _ value: UNNotificationSettings) {
        lock.lock(); let callback = callbacks[index]; lock.unlock()
        callback(value)
    }
}
final class Harness {
BRIDGE
    nonisolated static func read(_ center: UNUserNotificationCenter,
                                 timeout: Duration = .seconds(6)) async -> UNNotificationSettings? {
        await notificationSettings(from:center,timeout:timeout)
    }
}
@main struct Probe {
    static func waitForReads(_ count: Int, _ center: UNUserNotificationCenter) async {
        let deadline = ContinuousClock.now.advanced(by: .seconds(5))
        while center.count != count {
            precondition(ContinuousClock.now < deadline, "OS read was not issued")
            await Task.yield()
        }
    }
    static func main() async {
        // Return the exact OS object, including a future unknown raw status.
        for status in [0, 1, 2, 3, 4, 99] {
            let original = UNNotificationSettings(status)
            let center = UNUserNotificationCenter(original)
            let result = await Harness.read(center)
            precondition(result === original && result?.authorizationStatus == status)
            precondition(center.count == 1)
        }
        let center = UNUserNotificationCenter()
        let first = Task { await Harness.read(center) }
        await waitForReads(1, center)
        let second = Task { await Harness.read(center) }
        await waitForReads(2, center)
        let later = UNNotificationSettings(2), earlier = UNNotificationSettings(1)
        // Two overlapping reads keep their own continuations. Completing the
        // second first must not complete the first or manufacture permission.
        center.complete(1, later)
        let secondResult = await second.value
        precondition(secondResult === later && center.count == 2)
        first.cancel()
        let firstResult = await first.value
        precondition(firstResult == nil && first.isCancelled && center.count == 2)
        let expired = await Harness.read(center,timeout:.milliseconds(40))
        precondition(expired == nil && center.count == 3)
        let next = Task { await Harness.read(center) }
        await waitForReads(4,center)
        center.complete(0,earlier)
        center.complete(2,earlier)
        center.complete(3,later)
        let nextResult = await next.value
        precondition(nextResult === later && center.count == 4)
        print("Verified actual bridge: exact OS objects, one read per call, cancellation, deadlines, and late callback isolation.")
    }
}
'''.replace("BRIDGE", bridge)
        self.run_probe(compiler, program)

    def test_disabled_delivery_never_reads_os_settings_and_enabled_delivery_requires_real_status(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift required to execute the production delivery gate")
        source = (ROOT / "Takupoke/ScheduleNotifications.swift").read_text(encoding="utf-8")
        bridge = "\n".join(block(source, "nonisolated static func " + name) for name in (
            "notificationSettings(", "notificationQuery"))
        observed = block(source, "    private func readCurrentNotificationSettings(")
        permission = block(source, "    func checkPermission() async")
        enable = "\n".join(block(source, name) for name in (
            "func setEnabled(", "func applyPreference(", "func confirmAuthorization()"))
        status = block(source, "enum Status: Equatable {")
        gate_start = source.index("    private func deliveryAllowed() async -> Bool? {")
        gate_end = source.index("    private func apply(", gate_start)
        program = r'''import Foundation
@MainActor final class UserDefaults {
    static let standard = UserDefaults()
    var values = [String: Bool]()
    func set(_ value: Bool, forKey key: String) { values[key] = value }
}
enum Authorization: Int {
    case notDetermined = 0, denied = 1, authorized = 2, provisional = 3, ephemeral = 4, unknown = 99
}
final class UNNotificationSettings: @unchecked Sendable {
    let authorizationStatus: Authorization
    init(_ value: Authorization) { authorizationStatus = value }
}
final class UNUserNotificationCenter: @unchecked Sendable {
    private let lock = NSLock()
    private var response: UNNotificationSettings?
    private var reads = [@Sendable (UNNotificationSettings) -> Void]()
    @MainActor var requests = 0
    init(_ response: UNNotificationSettings?) { self.response = response }
    var count: Int { lock.lock(); defer { lock.unlock() }; return reads.count }
    func respond(with status: Authorization?) {
        lock.lock(); defer { lock.unlock() }
        response = status.map(UNNotificationSettings.init)
    }
    func getNotificationSettings(completionHandler: @escaping @Sendable (UNNotificationSettings) -> Void) {
        lock.lock(); reads.append(completionHandler); let current = response; lock.unlock()
        // nil models an OS service that never responds. The disabled branch
        // must complete without touching it, not wait for a synthesized reply.
        if let current { completionHandler(current) }
    }
    func complete(_ index: Int, authorization: Authorization) {
        lock.lock(); let callback = reads[index]; lock.unlock()
        callback(UNNotificationSettings(authorization))
    }
}
@MainActor final class Harness {
    var changesEnabled: Bool
    var specialsEnabled: Bool
    var requestingPermission = false
    let center: UNUserNotificationCenter
    STATUS
    var status: Status?
    var message: String? { status?.message }
    var permissionMessage: String?
    private var deniedEnableRequest = false
    private var permissionReadSequence = 0, lastAppliedPermissionSequence = 0
    init(_ changes: Bool, _ specials: Bool, _ center: UNUserNotificationCenter) {
        changesEnabled = changes; specialsEnabled = specials; self.center = center
    }
BRIDGE
OBSERVED
GATE
PERMISSION
ENABLE
    static func requestAuthorization(from center: UNUserNotificationCenter) async throws -> Bool {
        center.requests += 1
        return false
    }
    func disableNotifications(changes: Bool) async { preconditionFailure("Expected no disable operation") }
    func evaluate() async -> Bool? { await deliveryAllowed() }
}
@main struct Probe {
    static func waitForReads(_ count: Int, _ center: UNUserNotificationCenter) async {
        let deadline = ContinuousClock.now.advanced(by:.seconds(3))
        while center.count != count { precondition(ContinuousClock.now < deadline); await Task.yield() }
    }

    @MainActor static func verifyReadOrder(newerDelivery: Bool, earlierStatus: Authorization,
                                           currentStatus: Authorization) async {
        let center = UNUserNotificationCenter(nil)
        let harness = Harness(true,false,center)
        harness.status = .saveFailed
        let earlier = Task { () -> Bool? in
            if !newerDelivery { return await harness.evaluate() }
            await harness.checkPermission()
            return nil
        }
        await waitForReads(1,center)
        let current = Task { () -> Bool? in
            if newerDelivery { return await harness.evaluate() }
            await harness.checkPermission()
            return nil
        }
        await waitForReads(2,center)
        center.complete(1,authorization:currentStatus)
        let confirmed = await current.value
        if newerDelivery { precondition(confirmed == (currentStatus == .authorized)) }
        let expected = currentStatus == .denied ? "iPhoneの設定で通知を許可してください。" : nil
        precondition(harness.permissionMessage == expected)
        center.complete(0,authorization:earlierStatus)
        let stale = await earlier.value
        precondition(stale == nil && harness.permissionMessage == expected)
        precondition(harness.status == .saveFailed && harness.message == "通知の更新確認を保存できませんでした。" && center.count == 2)
    }

    @MainActor static func main() async {
        let unavailable = UNUserNotificationCenter(nil)
        let disabled = Harness(false, false, unavailable)
        let disabledResult = await disabled.evaluate()
        precondition(disabledResult == false && unavailable.count == 0)
        disabled.permissionMessage = "iPhoneの設定で通知を許可してください。"
        await disabled.checkPermission()
        precondition(disabled.permissionMessage == nil && disabled.message == nil && unavailable.count == 0)
        disabled.status = .loadFailed
        await disabled.checkPermission()
        precondition(disabled.status == .loadFailed && disabled.message == "通知の比較データを読み込めませんでした。次の更新確認で再試行します。" && unavailable.count == 0)

        let denialCenter = UNUserNotificationCenter(UNNotificationSettings(.denied))
        let denied = Harness(false, false, denialCenter)
        let warning = "iPhoneの設定で通知を許可してください。"
        await denied.setEnabled(changes: true, value: true)
        precondition(denied.permissionMessage == warning && denialCenter.requests == 1 && denialCenter.count == 0)
        await denied.checkPermission()
        precondition(denied.permissionMessage == warning, "Foreground refresh must retain the user's actual denial")
        let deniedDelivery = await denied.evaluate()
        precondition(deniedDelivery == false && denialCenter.count == 1 && denied.permissionMessage == warning)
        precondition(!denied.changesEnabled && !denied.specialsEnabled && UserDefaults.standard.values.isEmpty)

        denialCenter.respond(with: nil)
        let interrupted = Task { await denied.checkPermission() }
        await waitForReads(2, denialCenter)
        interrupted.cancel(); await interrupted.value
        precondition(denied.permissionMessage == warning)
        denialCenter.complete(1, authorization: .authorized)
        precondition(denied.permissionMessage == warning, "A cancelled OS read is unconfirmed")

        denialCenter.respond(with: .authorized)
        await denied.checkPermission()
        precondition(denied.permissionMessage == nil, "A confirmed grant clears the guidance")
        await denied.checkPermission()
        precondition(denialCenter.count == 3 && denialCenter.requests == 1)
        precondition(!denied.changesEnabled && !denied.specialsEnabled && UserDefaults.standard.values.isEmpty)

        for status in [Authorization.notDetermined, .denied, .authorized, .provisional, .ephemeral, .unknown] {
            for (changes, specials) in [(false, false), (true, false), (false, true), (true, true)] {
                let center = UNUserNotificationCenter(UNNotificationSettings(status))
                let result = await Harness(changes, specials, center).evaluate()
                let enabled = changes || specials
                let allowed = [.authorized, .provisional, .ephemeral].contains(status)
                precondition(result == (enabled && allowed))
                precondition(center.count == (enabled ? 1 : 0))
                let harness = Harness(changes, specials, center)
                for previous in [nil, "iPhoneの設定で通知を許可してください。", "unrelated failure"] {
                    harness.permissionMessage = previous
                    harness.status = .saveFailed
                    await harness.checkPermission()
                    let expected = enabled && status == .denied
                        ? "iPhoneの設定で通知を許可してください。"
                        : nil
                    precondition(harness.permissionMessage == expected)
                    precondition(harness.status == .saveFailed && harness.message == "通知の更新確認を保存できませんでした。")
                }
                precondition(center.count == (enabled ? 4 : 0))
            }
        }
        for newerDelivery in [false,true] {
            await verifyReadOrder(newerDelivery:newerDelivery,earlierStatus:.denied,currentStatus:.authorized)
            await verifyReadOrder(newerDelivery:newerDelivery,earlierStatus:.authorized,currentStatus:.denied)
        }
        print("Verified production gate: disabled delivery skips OS reads, explicit denial survives foreground refresh, and stale reads cannot overwrite permission.")
    }
}
'''.replace("BRIDGE", bridge).replace("OBSERVED", observed).replace("GATE", source[gate_start:gate_end]).replace(
    "PERMISSION", permission).replace("ENABLE", enable).replace("STATUS", status)
        self.run_probe(compiler, program)

    def test_actual_apply_keeps_denial_storage_and_independent_delivery_results_separate(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift required for the production permission/apply methods")
        source = (ROOT / "Takupoke/ScheduleNotifications.swift").read_text(encoding="utf-8")
        permission = block(source, "    func checkPermission() async")
        bridge = "\n".join(block(source, "nonisolated static func " + name) for name in (
            "notificationSettings(", "notificationQuery", "readPending", "readDelivered"))
        observed = block(source, "    private func readCurrentNotificationSettings(")
        gate_start = source.index("    private func deliveryAllowed() async -> Bool? {")
        methods = source[gate_start:source.index("    private func changeNotice(", gate_start)]
        methods += "\n" + block(source, "func removeSpecialSchedule(_ kind:")
        methods += "\n" + block(source, "private var selectedClasses: Set<String> {")
        methods += "\n" + block(source, "enum Status: Equatable {")
        program = r'''import Foundation
enum Authorization { case denied, authorized, provisional, ephemeral }
final class UNNotificationSettings: @unchecked Sendable { let authorizationStatus:Authorization; init(_ status:Authorization){authorizationStatus=status} }
final class UNUserNotificationCenter: @unchecked Sendable {
 var response:UNNotificationSettings?=UNNotificationSettings(.denied)
 private let lock=NSLock()
 private var count=0
 var reads:Int{lock.lock();defer{lock.unlock()};return count}
 func getNotificationSettings(completionHandler:@escaping @Sendable (UNNotificationSettings)->Void){
  lock.lock();count+=1;lock.unlock()
  if let response{completionHandler(response)}
 }
 func getPendingNotificationRequests(completionHandler:@escaping @Sendable ([UNNotificationRequest])->Void){completionHandler([])}
 var returnsDelivered=true
 func getDeliveredNotifications(completionHandler:@escaping @Sendable ([UNNotification])->Void){if returnsDelivered{completionHandler([])}}
}
struct UNNotificationRequest { let identifier:String; let content:Content }
struct Content { let userInfo:[AnyHashable:Any] }
struct UNNotification { let request:UNNotificationRequest }
struct SchoolDate { static func today()->Self{Self()} }
enum SpecialScheduleKind: String, CaseIterable { case exam, examReturn }
struct ScheduleUpdateNotice {
UPDATE_KIND
 let kind: Kind
}
struct SchoolDataPeriod:Equatable { static func current()->Self{Self()} }
struct ChangeNormalizer { static func canonicalClassName(_ value:String)->String{value} }
final class UIApplication { static let shared=UIApplication();var isProtectedDataAvailable=true }
struct PendingChangeCoverage {}
struct ScheduleNotificationSnapshot:Codable,Equatable {
 struct Change:Codable,Hashable{};struct ChangeTarget:Codable,Equatable{};struct ChangeScope{}
 struct Pending:Codable,Equatable { var fingerprint="fictional";var changeTargets:[ChangeTarget]? }
 enum State {case available,unavailable}
 enum ReadError: Error {case invalidStructure, unsupportedFormat}
 struct Availability {
  var available = Set<String>()
  var changes: State { state(for: "changes") }
  func state(for kind:String)->State{available.contains(kind) ? .available : .unavailable}
 }
 var revision=0;var pending=[String:Pending]()
 struct ReadState { var unreadable=[String]() }
 mutating func noteUnreadableUpdates(_ current:ReadState,previous:Self,changesEnabled:Bool,specialsEnabled:Bool){
  precondition(previous.revision<revision)
  for key in current.unreadable where key=="unreadable.changes" ? changesEnabled : specialsEnabled {pending[key]=Pending()}
 }
 static func restoreKnownStructure(at file:URL,with baseline:Self)throws{}
 static func load(from file:URL)throws->Self{preconditionFailure("This permission probe starts with an already loaded baseline")}
 func reconciling(changes:Set<Change>?,specials:[String:String],availability:Availability,today:SchoolDate,classes:Set<String>,changesEnabled:Bool,specialsEnabled:Bool,changeDocument:String?,personalEdit:Bool,scope:ChangeScope?,unresolved:PendingChangeCoverage?,undonePersonalRows:Set<String>)throws->Self{var next=self;next.revision+=1;return next}
 func validTargets(_ targets:[ChangeTarget],in changes:Set<Change>,today:SchoolDate,classes:Set<String>,scope:ChangeScope?)->[ChangeTarget]{targets}
 func undeliveredTargets(_ targets:[ChangeTarget],acceptedRevisions:Set<String>)->[ChangeTarget]{targets}
 mutating func acknowledgeHeldChanges(acceptedRevisions:Set<String>){}
 mutating func removeSpecialSchedule(_ kind:SpecialScheduleKind){pending.removeValue(forKey:kind.rawValue)}
}
@MainActor final class Harness {
 var changesEnabled=true,specialsEnabled=true,permissionMessage:String?
 var status: Status?
 var message: String? { status?.message }
 private var deniedEnableRequest=false,preparing=false
 private var permissionReadSequence=0,lastAppliedPermissionSequence=0
 let center=UNUserNotificationCenter();var generation=UUID(),latestRevision=UUID(),loaded=true
 var baseline:ScheduleNotificationSnapshot?=ScheduleNotificationSnapshot();var failSave=false,saves=0
 var lastSpecialRemoval=[String:UUID](),specialComparisonsToReset=Set<String>()
 var pending:Input?,openedUpdate:ScheduleUpdateNotice?
 var attempted=[String](), removed=[String](), rejected:String?, duringSend:((String)->Void)?
 let root:URL
 init(_ root:URL){self.root=root}
 struct Input {var changeDocument:String? = nil;var personalEdit=false;var revision:UUID;var period=SchoolDataPeriod.current();var changes:Set<ScheduleNotificationSnapshot.Change>?;var unresolvedChanges:PendingChangeCoverage?;var undonePersonalRows:Set<String>=[];var changeScope:()async->ScheduleNotificationSnapshot.ChangeScope? = { nil };var specials=[String:String]();var availability=ScheduleNotificationSnapshot.Availability();var readState=ScheduleNotificationSnapshot.ReadState()}
 func storageFile()throws->URL{root.appendingPathComponent("fictional-baseline.json")}
 func save(_ value:ScheduleNotificationSnapshot,to file:URL)throws{saves+=1;if failSave{throw CocoaError(.fileWriteNoPermission)};baseline=value}
 func send(kind:String,notice:ScheduleNotificationSnapshot.Pending,revision:UUID)async throws{
  attempted.append(kind)
  duringSend?(kind)
  if kind==rejected{throw CocoaError(.fileWriteUnknown)}
 }
 func removeUpdateNotifications(_ ids:[String]){removed += ids}
 var previousPeriodRemoved=true
 func removeNoticesOfPreviousPeriod()async->Bool{previousPeriodRemoved}
 func changeNotice(_ targets:[ScheduleNotificationSnapshot.ChangeTarget])throws->ScheduleNotificationSnapshot.Pending{.init()}
PERMISSION
BRIDGE
OBSERVED
METHODS
 func update(_ available:Set<String> = [],unreadable:[String]=[],scope:@escaping ()async->ScheduleNotificationSnapshot.ChangeScope? = { nil })async{
  await apply(Input(revision:latestRevision,changeScope:scope,availability:.init(available:available),readState:.init(unreadable:unreadable)))
 }
}
@main struct Probe {
 @MainActor static func main()async throws {
  let root=FileManager.default.temporaryDirectory.appendingPathComponent("notification-permission-"+UUID().uuidString)
  try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true);defer{try? FileManager.default.removeItem(at:root)}
  let h=Harness(root), denied="iPhoneの設定で通知を許可してください。"
  await h.checkPermission();precondition(h.permissionMessage==denied || h.message==denied)
  await h.update()
  precondition(h.permissionMessage==denied,"Successful baseline reconciliation must retain the OS denial warning")
  precondition(h.message==nil && h.changesEnabled && h.specialsEnabled && h.saves==1)
  h.failSave=true;await h.update()
  precondition(h.permissionMessage==denied && h.message=="通知の更新確認を保存できませんでした。","Storage failure and denial must remain independently visible")
  h.center.response=UNNotificationSettings(.authorized);await h.checkPermission()
  precondition(h.permissionMessage==nil && h.message != nil,"Authorization recovery must not clear the storage failure")
  h.failSave=false;await h.update();precondition(h.message==nil && h.permissionMessage==nil)
  h.center.response=UNNotificationSettings(.denied);await h.checkPermission();precondition(h.permissionMessage==denied)
  h.center.response=nil
  let original=h.baseline, saves=h.saves, reads=h.center.reads
  let unavailable=Task{await h.update()}
  let deadline=ContinuousClock.now.advanced(by:.seconds(3))
  while h.center.reads==reads{precondition(ContinuousClock.now<deadline);await Task.yield()}
  unavailable.cancel();await unavailable.value
  precondition(h.baseline==original && h.saves==saves && h.permissionMessage==denied)
  h.center.response=UNNotificationSettings(.authorized);await h.update()
  precondition(h.saves==saves+1 && h.baseline?.revision==(original?.revision ?? 0)+1 && h.permissionMessage==nil)
  h.center.response=UNNotificationSettings(.denied);await h.checkPermission();precondition(h.permissionMessage==denied)
  h.changesEnabled=false;h.specialsEnabled=false;let count=h.center.reads
  await h.checkPermission();await h.update()
  precondition(h.permissionMessage==nil && h.center.reads==count,"Both-off must clear permission state without asking the OS")

  let exams=Harness(root)
  exams.center.response=UNNotificationSettings(.authorized)
  exams.baseline?.pending=["exam":.init(),"examReturn":.init()]
  exams.rejected="exam"
  await exams.update(["exam","examReturn"])
  precondition(exams.attempted==["exam","examReturn"] && Set(exams.baseline!.pending.keys)==["exam"])
  precondition(exams.message?.contains("送信できませんでした")==true)
  exams.rejected=nil
  await exams.update(["exam","examReturn"])
  precondition(exams.attempted==["exam","examReturn","exam"] && exams.baseline?.pending.isEmpty==true && exams.message==nil)

  let mixed=Harness(root)
  mixed.center.response=UNNotificationSettings(.authorized)
  mixed.baseline?.pending=["changes":.init(changeTargets:[.init()]),"exam":.init()]
  mixed.duringSend={ [weak mixed] kind in if kind=="changes"{mixed?.changesEnabled=false} }
  await mixed.update(["changes","exam"])
  precondition(mixed.attempted==["changes","exam"] && mixed.removed==["takupoke.changes"])
  precondition(mixed.baseline?.pending.isEmpty==true)

  // A newer input arrives while the names are applied away from the main actor.
  for step in [1,2] {
    let late=Harness(root)
    late.center.response=UNNotificationSettings(.authorized)
    late.baseline?.pending=["changes":.init(changeTargets:[.init()])]
    let before=late.baseline
    var reads=0
    await late.update(["changes"]) {
      reads+=1
      if reads==step { late.latestRevision=UUID() }
      return nil
    }
    precondition(reads==step && late.attempted.isEmpty)
    precondition(late.saves==step-1 && late.baseline?.pending.keys.contains("changes")==true)
    if step==1 { precondition(late.baseline==before,"An older input must not become the baseline") }
  }

  let superseded=Harness(root)
  superseded.center.response=UNNotificationSettings(.authorized)
  superseded.baseline?.pending=["examReturn":.init()]
  superseded.rejected="examReturn"
  superseded.status = .unconfirmedDelivery
  superseded.duringSend={ [weak superseded] _ in superseded?.latestRevision=UUID() }
  await superseded.update(["examReturn"])
  precondition(superseded.status == .unconfirmedDelivery && superseded.baseline?.pending["examReturn"] != nil)

  let removed=Harness(root)
  removed.center.response=UNNotificationSettings(.authorized)
  removed.baseline?.pending=["exam":.init(),"examReturn":.init()]
  removed.duringSend={ [weak removed] kind in if kind=="exam" { removed?.removeSpecialSchedule(.exam) } }
  await removed.update(["exam","examReturn"])
  precondition(removed.attempted==["exam"] && removed.removed==["takupoke.exam","takupoke.unreadable.exam","takupoke.exam"])
  precondition(removed.baseline?.pending["exam"]==nil && removed.baseline?.pending["examReturn"] != nil)

  let unreadable=Harness(root)
  unreadable.center.response=UNNotificationSettings(.authorized)
  unreadable.previousPeriodRemoved=false
  await unreadable.update(["examReturn"],unreadable:["unreadable.changes","unreadable.exam"])
  precondition(unreadable.attempted.isEmpty && unreadable.baseline?.pending.count==2,"Nothing is sent before the old notices are removed")
  unreadable.previousPeriodRemoved=true
  unreadable.specialsEnabled=false
  // The list of delivered notices only prevents a second one.
  unreadable.center.returnsDelivered=false
  await unreadable.update(unreadable:["unreadable.changes"])
  precondition(unreadable.attempted==["unreadable.changes"] && unreadable.baseline?.pending["unreadable.changes"]==nil)
  print("Actual permission/apply: denial survives reconcile, storage failure coexists, authorization recovers independently, and disabled settings do not read the OS.")
 }
}
'''.replace("PERMISSION", permission).replace("BRIDGE", bridge).replace("OBSERVED", observed).replace("METHODS", methods)
        program = program.replace("UPDATE_KIND", block(
            (ROOT / "Takupoke/ScheduleNotificationSnapshot.swift").read_text(encoding="utf-8"),
            "enum Kind: String, CaseIterable, Sendable {"))
        self.run_probe(compiler, program)

    def test_retention_can_retry_private_notification_cleanup_after_unknown_os_reads(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift required to execute production expiry and passive callbacks")
        notifications = (ROOT / "Takupoke/ScheduleNotifications.swift").read_text(encoding="utf-8")
        model = (ROOT / "Takupoke/CountdownModel.swift").read_text(encoding="utf-8")
        bridges = "\n".join(block(notifications, "nonisolated static func " + name) for name in (
            "notificationSettings(", "notificationQuery", "readPending", "readDelivered"))
        program = r'''import Foundation
struct UNNotificationSettings: Sendable {}
struct UNNotificationRequest: Sendable { let identifier: String }
struct UNNotification: Sendable { let request: UNNotificationRequest }
enum CountdownNotice { static let privatePrefix = "fictional.private." }
@MainActor final class UNUserNotificationCenter {
    let all = ["fictional.private.1", "fictional.personal.1", "fictional.school.1", "unrelated"]
    var reads = [0, 0, 0]
    var respondToPending = false, respondToDelivered = false
    var settingsCallback: (@Sendable (UNNotificationSettings) -> Void)?
    var pending: (@Sendable ([UNNotificationRequest]) -> Void)?
    var delivered: (@Sendable ([UNNotification]) -> Void)?
    nonisolated(unsafe) var removed = [String](), removedDelivered = [String]()
    nonisolated func getNotificationSettings(completionHandler: @escaping @Sendable (UNNotificationSettings) -> Void) {
        Task { @MainActor in reads[0] += 1; settingsCallback = completionHandler }
    }
    nonisolated func getPendingNotificationRequests(completionHandler: @escaping @Sendable ([UNNotificationRequest]) -> Void) {
        Task { @MainActor in
            reads[1] += 1
            if respondToPending { completionHandler(all.map(UNNotificationRequest.init)) }
            else { pending = completionHandler }
        }
    }
    nonisolated func getDeliveredNotifications(completionHandler: @escaping @Sendable ([UNNotification]) -> Void) {
        Task { @MainActor in
            reads[2] += 1
            if respondToDelivered { completionHandler(all.map { UNNotification(request:.init(identifier:$0)) }) }
            else { delivered = completionHandler }
        }
    }
    nonisolated func removePendingNotificationRequests(withIdentifiers ids: [String]) { removed += ids }
    nonisolated func removeDeliveredNotifications(withIdentifiers ids: [String]) { removedDelivered += ids }
}
enum ScheduleNotifications {
BRIDGES
}
struct Card { let isPrivate: Bool }
@MainActor final class Harness {
    let center = UNUserNotificationCenter()
    let retentionRemovals = NotificationRemovalOwner()
    let notificationWriter = NotificationWriteOwner()
    var retentionPreservedWrite: (write: NotificationWriteOwner.Active, invalidation: UUID)?
    var privateExpiryWrite: NotificationWriteOwner.Active?
    struct NoticePlan { let revision: UUID }
    var applyingPlan: NoticePlan?
    var interruptedPlan: (plan: NoticePlan, invalidation: UUID)?
    var cards = [Card(isPrivate:true),Card(isPrivate:false)]
    var dayCards = (automatic:[Card(isPrivate:true),Card(isPrivate:false)],fixed:[Card]())
    var notificationCards: [Int:Card]? = [0:Card(isPrivate:true),1:Card(isPrivate:false)]
EXPIRY_STATE
    var revision = UUID()
    var request: NoticePlan? = .init(revision: UUID())
    var worker: NotificationWork?
    func begin() {
        worker = NotificationWork { [self] in
            let settings = await ScheduleNotifications.notificationSettings(from:center)
            precondition(!Task.isCancelled && settings != nil)
            worker = nil
        }
    }
EXPIRY
RETENTION_INVALIDATE
}
@main struct Probe {
    @MainActor static func waitUntil(_ condition: () -> Bool) async {
        let deadline = ContinuousClock.now.advanced(by:.seconds(3))
        while !condition() { precondition(ContinuousClock.now < deadline); await Task.yield() }
    }
    @MainActor static func main() async {
        let h = Harness(), center = h.center
        h.begin()
        await waitUntil { center.reads[0] == 1 }
        let cancelled = Task { await h.expirePrivateNotices() }
        await waitUntil { h.request == nil }
        precondition(h.worker?.task.isCancelled == false && center.pending == nil)
        center.settingsCallback?(UNNotificationSettings())
        await waitUntil { center.pending != nil }
        cancelled.cancel()
        let first = await cancelled.value
        precondition(!first && h.worker == nil && h.request == nil)
        precondition(h.cards.map(\.isPrivate) == [false] && h.dayCards.automatic.map(\.isPrivate) == [false] && h.notificationCards?.keys.sorted() == [1])
        precondition(h.loadedClassProgress == nil && h.legacyProgressTarget == nil && h.automaticProgress == nil)
        precondition(center.removed.isEmpty && center.removedDelivered.isEmpty)
        center.pending?(center.all.map(UNNotificationRequest.init))

        center.respondToPending = true
        let pendingMissing = Harness()
        pendingMissing.center.respondToDelivered = true
        async let inverse = pendingMissing.expirePrivateNotices()
        let second = await h.expirePrivateNotices()
        precondition(!second && center.reads == [1,2,1] && center.delivered != nil)
        precondition(center.removed == ["fictional.private.1"] && center.removedDelivered.isEmpty)
        center.delivered?(center.all.map { UNNotification(request:.init(identifier:$0)) })
        let pendingWasKnown = await inverse
        precondition(!pendingWasKnown && pendingMissing.center.reads == [0,1,1])
        precondition(pendingMissing.center.removed.isEmpty && pendingMissing.center.removedDelivered == ["fictional.private.1"])

        center.respondToDelivered = true
        let complete = await h.expirePrivateNotices()
        precondition(complete && center.reads == [1,3,2])
        precondition(center.removed == ["fictional.private.1", "fictional.private.1"])
        precondition(center.removedDelivered == ["fictional.private.1"])
    }
}
'''.replace("BRIDGES", bridges).replace("EXPIRY_STATE", COUNTDOWN_EXPIRY_STATE).replace(
            "EXPIRY", block(model, "func hidePrivateCards(") + "\n" + block(model, "func expirePrivateNotices(")).replace(
            "RETENTION_INVALIDATE", block(model, "private func invalidatePrivateNotificationPlan(") + "\n" +
            block(model, "private func planBeforeInterruption(")) + "\n@MainActor\n" + block(
            notifications, "final class NotificationWork {")
        program += "\n@MainActor\n" + block(notifications, "final class NotificationRemovalOwner {")
        program += "\n@MainActor\n" + block(notifications, "final class NotificationWriteOwner {")
        self.run_probe(compiler, program)

    def test_retention_notification_removal_keeps_the_main_actor_and_preserves_ownership(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift required to execute the production removal owner")
        notifications = (ROOT / "Takupoke/ScheduleNotifications.swift").read_text(encoding="utf-8")
        program = r'''import Foundation
final class Gate: @unchecked Sendable {
    let release = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var calls = 0
    var count: Int { lock.withLock { calls } }
    func blockedRemoval() {
        lock.withLock { calls += 1 }
        precondition(release.wait(timeout: .now() + 4) == .success)
    }
    func removal() { lock.withLock { calls += 1 } }
}
@main struct Probe {
    @MainActor static func main() async {
        let owner = NotificationRemovalOwner(), gate = Gate()
        let pending = Task { await owner.run(.pending, identifiers: ["b", "a"], timeout: .milliseconds(200)) {
            gate.blockedRemoval()
        } }
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        while gate.count == 0 {
            precondition(ContinuousClock.now < deadline)
            await Task.yield()
        }
        let first = await pending.value
        precondition(!first && gate.count == 1, "The main actor can observe the deadline while iOS is still blocked")
        let same = await owner.run(.pending, identifiers: ["a", "b"], timeout: .milliseconds(20)) { gate.removal() }
        let different = await owner.run(.delivered, identifiers: ["c"], timeout: .milliseconds(20)) { gate.removal() }
        precondition(!same && !different && gate.count == 1, "Recovery must not issue a second operation while one is blocked")
        let cancelled = Task { await owner.run(.pending, identifiers: ["a", "b"]) { gate.removal() } }
        cancelled.cancel()
        let cancelledResult = await cancelled.value
        precondition(!cancelledResult && gate.count == 1)
        let blocked = await owner.waitForCompletion(timeout: .milliseconds(20))
        precondition(!blocked && gate.count == 1, "Restoration and reservation must wait for the old removal")
        gate.release.signal()
        let settled = await owner.run(.pending, identifiers: ["a", "b"]) { gate.removal() }
        precondition(settled && gate.count == 1, "The original operation finished; no second removal is necessary")
        let canContinue = await owner.waitForCompletion()
        precondition(canContinue)
        let next = await owner.run(.delivered, identifiers: ["c"]) { gate.removal() }
        precondition(next && gate.count == 2)

        let prior = Task { await owner.run(.pending, identifiers: ["old"], timeout: .milliseconds(200)) {
            gate.blockedRemoval()
        } }
        let queuedDeadline = ContinuousClock.now.advanced(by: .seconds(2))
        while gate.count == 2 {
            precondition(ContinuousClock.now < queuedDeadline)
            await Task.yield()
        }
        let withdrawal = Task { await owner.run(.all, identifiers: ["late"], timeout: nil) { gate.removal() } }
        let priorResult = await prior.value
        precondition(!priorResult && gate.count == 3)
        let stillBlocked = await owner.waitForCompletion(timeout: .milliseconds(20))
        precondition(!stillBlocked && gate.count == 3)
        gate.release.signal()
        let withdrawn = await withdrawal.value
        precondition(withdrawn && gate.count == 4, "The late withdrawal must run even after the earlier caller timed out")
    }
}
'''
        for name in ("NotificationWork", "NotificationRemovalOwner"):
            program += "\n@MainActor\n" + block(notifications, f"final class {name} {{")
        self.run_probe(compiler, program)

    def test_retention_does_not_wait_indefinitely_or_clean_up_before_a_notification_write_finishes(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift required to execute the notification worker's cancellation and expiry")
        notifications = (ROOT / "Takupoke/ScheduleNotifications.swift").read_text(encoding="utf-8")
        countdown = (ROOT / "Takupoke/CountdownModel.swift").read_text(encoding="utf-8")
        program = r'''import Foundation
struct Request { let identifier: String; var request: Self { self } }
struct Card { let isPrivate: Bool }
enum CountdownNotice { static let privatePrefix = "fictional.private." }
final class Center: @unchecked Sendable {
    var commit: CheckedContinuation<Void, Never>?
    var saved = ["fictional.personal", "fictional.school", "unrelated"]
    var pendingReads = 0
    var removedPending = [String](), removedDelivered = [String]()
    @MainActor func write(_ identifier: String) async {
        await withCheckedContinuation { commit = $0 }
        saved.append(identifier)
    }
    @MainActor func finishWrite() { let continuation = commit; commit = nil; continuation?.resume() }
    func removePendingNotificationRequests(withIdentifiers ids: [String]) {
        removedPending += ids
        saved.removeAll { ids.contains($0) }
    }
    func removeDeliveredNotifications(withIdentifiers ids: [String]) { removedDelivered += ids }
}
@MainActor final class ScheduleNotifications {
    static let updateIdentifiers = ["fictional.changes", "fictional.exam", "fictional.examReturn"]
    let center = Center()
    let retentionRemovals = NotificationRemovalOwner()
    var generation = UUID()
    var pending: Int? = 1, baseline: Int? = 1
    var preparedChanges: Int? = 1, preparedVisibility: Int? = 1
    var loaded = true
    var reconcileTask: NotificationWork?
    func start() {
        reconcileTask = NotificationWork {
            await self.center.write("fictional.exam")
            self.reconcileTask = nil
        }
    }
    static func readPending(from center: Center) async -> [Request]? {
        center.pendingReads += 1
        return center.saved.map(Request.init)
    }
    static func readDelivered(from center: Center) async -> [Request]? { center.saved.map(Request.init) }
STOP_UPDATES
RESET_UPDATES
    var remembersRemoval: Bool { UserDefaults.standard.bool(forKey: Self.previousPeriodKey) }
    func removeBeforeNextNotice() async -> Bool { await removeNoticesOfPreviousPeriod() }
}
@MainActor final class Countdown {
    let center = Center()
    let retentionRemovals = NotificationRemovalOwner()
    let notificationWriter = NotificationWriteOwner()
    var retentionPreservedWrite: (write: NotificationWriteOwner.Active, invalidation: UUID)?
    var privateExpiryWrite: NotificationWriteOwner.Active?
    struct NoticePlan { let revision: UUID }
    var applyingPlan: NoticePlan?
    var interruptedPlan: (plan: NoticePlan, invalidation: UUID)?
    var cards = [Card(isPrivate:true),Card(isPrivate:false)]
    var dayCards = (automatic:[Card(isPrivate:true),Card(isPrivate:false)],fixed:[Card]())
    var notificationCards: [Int:Card]? = [0:Card(isPrivate:true),1:Card(isPrivate:false)]
EXPIRY_STATE
    var revision = UUID(), request: NoticePlan? = .init(revision: UUID())
    var worker: NotificationWork?
    func start(_ identifier: String) {
        worker = NotificationWork {
            await self.center.write(identifier)
            self.worker = nil
        }
    }
EXPIRE
RETENTION_INVALIDATE
}
@main struct Probe {
    @MainActor static func main() async {
        let countdown = Countdown(), publicCountdown = Countdown(), updates = ScheduleNotifications()
        publicCountdown.legacyProgressTarget = .init(isPrivate: false)
        publicCountdown.automaticProgress = .init(key: .init(isPrivate: false))
        countdown.start("fictional.private.countdown")
        publicCountdown.start("fictional.new.public.countdown")
        updates.start()
        while countdown.center.commit == nil || publicCountdown.center.commit == nil || updates.center.commit == nil {
            await Task.yield()
        }
        async let privateExpiry = countdown.expirePrivateNotices()
        async let publicExpiry = publicCountdown.expirePrivateNotices()
        async let updateExpiry = updates.resetForRetention()
        let (removedPrivate, removedPublic, _) = await (privateExpiry, publicExpiry, updateExpiry)
        precondition(!removedPrivate && !removedPublic && updates.remembersRemoval, "the removal is still to be done")
        precondition(countdown.worker?.task.isCancelled == false && publicCountdown.worker?.task.isCancelled == false)
        precondition(updates.reconcileTask?.task.isCancelled == true)
        precondition(countdown.center.pendingReads == 0 && !updates.loaded && updates.baseline == nil,
                     "The comparison of the earlier period must not be used while iOS does not answer")
        precondition(countdown.request == nil && updates.pending == nil && countdown.cards.map(\.isPrivate) == [false])
        precondition(countdown.loadedClassProgress == nil && countdown.legacyProgressTarget == nil && countdown.automaticProgress == nil)
        precondition(publicCountdown.loadedClassProgress == nil && publicCountdown.legacyProgressTarget?.isPrivate == false)
        precondition(publicCountdown.automaticProgress?.key.isPrivate == false)
        precondition(countdown.center.removedPending.isEmpty && updates.center.removedPending.isEmpty)

        let retry = Task { await countdown.expirePrivateNotices() }
        retry.cancel()
        let cancelled = await retry.value
        precondition(!cancelled && countdown.worker != nil)

        let oldCountdown = countdown.worker, oldPublicCountdown = publicCountdown.worker, oldUpdates = updates.reconcileTask
        countdown.center.finishWrite(); publicCountdown.center.finishWrite(); updates.center.finishWrite()
        await oldCountdown?.value; await oldPublicCountdown?.value; await oldUpdates?.value
        precondition(countdown.center.saved.contains("fictional.private.countdown"))
        precondition(updates.center.saved.contains("fictional.exam"))
        let retriedPrivate = await countdown.expirePrivateNotices()
        let retriedPublic = await publicCountdown.expirePrivateNotices()
        let retriedUpdates = await updates.removeBeforeNextNotice()
        precondition(!updates.remembersRemoval)
        precondition(retriedPrivate && retriedPublic && retriedUpdates)
        precondition(countdown.center.removedPending == ["fictional.private.countdown"])
        precondition(updates.center.removedPending == ScheduleNotifications.updateIdentifiers)
        precondition(!updates.loaded && updates.baseline == nil)
        precondition(countdown.center.saved == ["fictional.personal", "fictional.school", "unrelated"])
        precondition(publicCountdown.center.saved == countdown.center.saved + ["fictional.new.public.countdown"])
        precondition(publicCountdown.center.removedPending.isEmpty && publicCountdown.center.removedDelivered.isEmpty)
        precondition(updates.center.saved == countdown.center.saved)
        print("Verified notification-write timeout, ownership retention, cancellation, and late completion cleanup.")
    }
}
'''.replace("STOP_UPDATES", block(notifications, "func suspendForUnavailableData("))
        program = program.replace("RESET_UPDATES", block(notifications, "func resetForRetention(") + "\n" +
                                  block(notifications, "private func removeNoticesOfPreviousPeriod(") + "\n" +
                                  next(line for line in notifications.splitlines() if "static let previousPeriodKey" in line))
        program = program.replace("EXPIRY_STATE", COUNTDOWN_EXPIRY_STATE)
        program = program.replace("EXPIRE", block(countdown, "func hidePrivateCards(") + "\n" + block(countdown, "func expirePrivateNotices("))
        program = program.replace("RETENTION_INVALIDATE", block(countdown, "private func invalidatePrivateNotificationPlan(") + "\n" +
                                  block(countdown, "private func planBeforeInterruption("))
        program += "\n@MainActor\n" + block(notifications, "final class NotificationWork {")
        program += "\n@MainActor\n" + block(notifications, "final class NotificationRemovalOwner {")
        program += "\n@MainActor\n" + block(notifications, "final class NotificationWriteOwner {")
        self.run_probe(compiler, program)

    def test_background_refresh_waits_for_countdown_and_cancels_its_owned_plan(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift required to execute the background and countdown worker")
        app = (ROOT / "Takupoke/ApplicationData.swift").read_text(encoding="utf-8")
        model = (ROOT / "Takupoke/CountdownModel.swift").read_text(encoding="utf-8")
        schedule = (ROOT / "Takupoke/ScheduleNotifications.swift").read_text(encoding="utf-8")
        background = app[app.index("    func refreshInBackground() async {"):
                         app.index("    /// The sign-in for the lesson times checks")]
        workers = model[model.index("    func waitForNotificationReconciliation()"):
                        model.index("    private func reconcile(_ plan:")]
        marker = "    private func cancelNotificationReconciliation(_ token: UUID) {\n"
        self.assertEqual(workers.count(marker), 1)
        workers = workers.replace(marker, marker + "        cancellations.append(token)\n")
        wait_operation = "            let finished = await withTaskCancellationHandler {\n"
        self.assertEqual(workers.count(wait_operation), 1)
        workers = workers.replace(wait_operation, "            waitEntries += 1\n" + wait_operation)
        program = r'''import Foundation
@MainActor final class UIApplication {
    enum State { case active, background }
    static let shared = UIApplication()
    var applicationState = State.background
    var isProtectedDataAvailable = true
}
@MainActor enum BackgroundRefresh {
    static var executions = 0
    static func recordExecution() { executions += 1 }
    static var ends: [String] = []
    static func recordExecutionEnd(_ result: String) { ends.append(result) }
}
extension String { static let completed = "completed", cancelled = "cancelled", interrupted = "interrupted", skipped = "skipped" }
@MainActor final class Material {
    let state = 0, records = 0, sources = 0, current = 0, ready = true
    let busy = false
    func setSourceChecksActive(_ active: Bool) {}
    func loadIfNeeded() {}
    func refreshAtStartup() {}
    let generation = UUID()
    func resumeAfterRetention() {}
    func beginLoading() {}
    func waitForLoad() async {}
    func checkAtStartup() {}
    func refresh() async {}
    func check() async {}
    func refreshInBackground() async -> Bool { true }
}
@MainActor final class ScheduleNotices {
    private(set) var finished = false
    var pausesWrite = false
    var pending: Int? = nil
    var reconcileTask: NotificationWork?
    var waiting: CheckedContinuation<Void, Never>?
    func reconcile(state: Int, records: Int, sources: Int, period: App.Period,
                   materialsReady: Bool, specialsReady: Bool, mapping: () -> Int) async {
        pending = 1
        await drainPending()
        finished = true
    }
    private func prepare(_ request: Int) async -> Int? { request }
    private func apply(_ input: Int) async {
        if pausesWrite { await withCheckedContinuation { waiting = $0 } }
    }
    func release() {
        let callback = waiting; waiting = nil
        callback?.resume()
    }
    private func finishDeferredNotificationRemovals() {}
UPDATE_DRAIN
}
@MainActor final class Countdown {
    struct NoticePlan { let revision: UUID }
    var request: NoticePlan?, worker: NotificationWork?
    var applyingPlan: NoticePlan?
    var interruptedPlan: (plan: NoticePlan, invalidation: UUID)?
    var privateExpiryWrite: Int?
    var revision = UUID()
    var waiting: CheckedContinuation<Void, Never>?
    var applied: [UUID] = []
    var cancellations: [UUID] = []
    var waitEntries = 0

    func enqueue() {
        revision = UUID()
        request = NoticePlan(revision: revision)
        startNotificationWorker()
    }
    private func reconcile(_ plan: NoticePlan) async {
        await withCheckedContinuation { waiting = $0 }
        guard !Task.isCancelled, revision == plan.revision else { return }
        applied.append(plan.revision)
    }
    func release() {
        let callback = waiting!
        waiting = nil
        callback.resume()
    }
WORKERS
}
enum MappingModel { static func removeDownloadedNames() {} }
@MainActor final class App {
    let materials = Material(), specialSchedules = Material(), schoolEvents = Material()
    let mappings = Material(), times = Material(), syllabus = Material(), syllabusDepartment = Material(), links = Material(), account = Material()
    let notifications = ScheduleNotices(), countdown = Countdown()
    struct Period: Equatable { static func current() -> Period { Period() } }
    var loadedPeriod: Period? = .current()
    var backgroundRefresh: Task<Bool, Never>?
    var finished = false
    var ready = true, readyForCurrentPeriod = true
    var prepareCalls = 0

    func prepare() async -> Bool { prepareCalls += 1; return true }
    func activatePublicData() async {}
    func setFileMonitoring(_ enabled: Bool) { precondition(enabled == (UIApplication.shared.applicationState == .active)) }
    func refreshDistributedDataInBackground() async {}
    func checkTimes() async {}
    func scheduleNames() {}
    func currentNames() async {}
    func checkNotificationsWhenActive() {}
    var widgetSnapshotUpdate: Task<Void, Never>?
    var widgetSnapshots = 0
    var pausesWidget = false
    var widgetWaiting: [CheckedContinuation<Void, Never>] = []
    func scheduleWidgetSnapshot() {
        widgetSnapshotUpdate = Task {
            if pausesWidget { await withCheckedContinuation { widgetWaiting.append($0) } }
            widgetSnapshots += 1
        }
    }
WIDGET_WAIT
    func updateCountdown() { if UIApplication.shared.applicationState == .background { countdown.enqueue() } }
BACKGROUND
ACTIVATION
    func start() -> Task<Void, Never> {
        Task { await refreshInBackground(); finished = true }
    }
}
@MainActor enum WidgetSnapshotBuilder {
    static var refreshes = 0
    static func refreshPersonalEvents() { refreshes += 1 }
    static func refreshRegisteredCalendars() async {}
}
@main struct Probe {
    @MainActor static func observe(_ condition: () -> Bool) async {
        let deadline = ContinuousClock.now.advanced(by: .seconds(3))
        while !condition() { precondition(ContinuousClock.now < deadline); await Task.yield() }
    }
    @MainActor static func main() async {
        let rejected = App()
        UIApplication.shared.isProtectedDataAvailable = false
        await rejected.refreshInBackground()
        UIApplication.shared.isProtectedDataAvailable = true
        // A locked device records the run and its skip, without preparing anything (#261).
        precondition(BackgroundRefresh.executions == 1 && BackgroundRefresh.ends == [.skipped] && rejected.prepareCalls == 0)
        for cancel in [false, true] {
            let app = App()
            let previousExecutions = BackgroundRefresh.executions
            let task = app.start()
            await observe { app.countdown.waiting != nil && app.notifications.finished }
            precondition(!app.finished && app.backgroundRefresh != nil)
            await app.refreshInBackground()
            precondition(BackgroundRefresh.executions == previousExecutions + 1)
            let token = app.countdown.revision
            if cancel {
                task.cancel()
                await observe { app.countdown.worker?.task.isCancelled == true }
            }
            app.countdown.release()
            await task.value
            precondition(app.finished && app.backgroundRefresh == nil)
            precondition(app.countdown.applied == (cancel ? [] : [token]))
            precondition(BackgroundRefresh.ends.last == (cancel ? .cancelled : .completed))
            // A completed run ends only after its widget snapshot.
            precondition(app.widgetSnapshots == (cancel ? 0 : 1))
            // The calendars are read again first (#264).
            precondition(WidgetSnapshotBuilder.refreshes == 1)
        }
        // A run follows the snapshot that replaced the one it waited for; the end of its time
        // stops only the wait, never the snapshot.
        for expires in [false, true] {
            let app = App()
            app.pausesWidget = true
            let task = app.start()
            await observe { app.countdown.waiting != nil && app.notifications.finished }
            app.countdown.release()
            await observe { app.widgetWaiting.count == 1 }
            if expires {
                task.cancel()
                await task.value
                precondition(app.finished && app.widgetSnapshots == 0)
                precondition(app.widgetSnapshotUpdate?.isCancelled == false)
                app.widgetWaiting[0].resume()
                await observe { app.widgetSnapshots == 1 }
            } else {
                app.scheduleWidgetSnapshot()
                await observe { app.widgetWaiting.count == 2 }
                app.widgetWaiting[0].resume()
                for _ in 0..<200 { await Task.yield() }
                precondition(app.widgetSnapshots == 1 && !app.finished)
                app.widgetWaiting[1].resume()
                await task.value
                precondition(app.widgetSnapshots == 2 && BackgroundRefresh.ends.last == .completed)
            }
        }
        let app = App()
        let task = app.start()
        await observe { app.countdown.waiting != nil && app.notifications.finished }
        app.countdown.enqueue()
        let newest = app.countdown.revision
        task.cancel()
        app.countdown.release()
        await observe { app.countdown.waiting != nil }
        app.countdown.release()
        await task.value
        await observe { app.countdown.applied == [newest] }
        precondition(app.countdown.applied == [newest])

        // Join after the previous operation was cancelled but before its OS
        // callback returns. Its epilogue starts the newer task.
        for newerPlanAfterJoining in [false, true] {
            let countdown = Countdown()
            countdown.enqueue()
            await observe { countdown.waiting != nil }
            countdown.worker!.cancel()
            countdown.enqueue()
            let original = countdown.revision
            var beganWaiting = false
            var endedWaiting = false
            let join = Task {
                beganWaiting = true
                await countdown.waitForNotificationReconciliation()
                endedWaiting = true
            }
            await observe { beganWaiting }
            if newerPlanAfterJoining { countdown.enqueue() }
            let restarted = countdown.revision
            countdown.release()
            await observe { countdown.waiting != nil && countdown.waitEntries == 2 }
            precondition(!endedWaiting)
            if newerPlanAfterJoining {
                join.cancel()
                await observe { !countdown.cancellations.isEmpty }
                precondition(countdown.cancellations == [original] && countdown.worker?.task.isCancelled == false)
            }
            countdown.release()
            await join.value
            await observe { countdown.applied == [restarted] }
            precondition(endedWaiting && countdown.applied == [restarted])
        }
        let overlap = App()
        overlap.notifications.pausesWrite = true
        let background = overlap.start()
        await observe { overlap.countdown.waiting != nil && overlap.notifications.waiting != nil }
        precondition(!overlap.finished && overlap.prepareCalls == 1)
        let countdownWorker = overlap.countdown.worker, updateWorker = overlap.notifications.reconcileTask
        UIApplication.shared.applicationState = .active
        let foreground = Task { await overlap.activate() }
        await observe {
            overlap.prepareCalls == 2 && countdownWorker?.task.isCancelled == true && updateWorker?.task.isCancelled == true
        }
        precondition(overlap.countdown.waiting != nil && overlap.notifications.waiting != nil)
        precondition(overlap.countdown.worker === countdownWorker && overlap.notifications.reconcileTask === updateWorker)
        await foreground.value
        await background.value
        precondition(overlap.finished && overlap.backgroundRefresh == nil && overlap.countdown.applied.isEmpty)
        // Opening the app is not the end of the time iOS gave the run.
        precondition(BackgroundRefresh.ends.last == .interrupted)
        overlap.countdown.release(); overlap.notifications.release()
        await countdownWorker?.value; await updateWorker?.value
        precondition(overlap.countdown.worker == nil && overlap.notifications.reconcileTask == nil)
        print("Verified exact background and foreground methods, both native worker owners and cancellation handlers.")
    }
}
'''.replace("WORKERS", workers).replace("BACKGROUND", background)
        program = program.replace("ACTIVATION", block(app, "func activate() async"))
        program = program.replace("WIDGET_WAIT", block(app, "private func waitForWidgetSnapshot() async"))
        program = program.replace("UPDATE_DRAIN", block(schedule, "private func drainPending()"))
        program += "\n@MainActor\n" + block(schedule, "final class NotificationWork {")
        self.run_probe(compiler, program)
        self.run_probe(compiler, program, swift_version="6")

    def run_probe(self, compiler, program, swift_version="5"):
        with tempfile.TemporaryDirectory(prefix="notification-settings-lifecycle-") as scratch:
            directory = Path(scratch)
            swift = directory / "Probe.swift"
            swift.write_text(program, encoding="utf-8")
            subprocess.run([compiler, "-swift-version", swift_version, "-parse-as-library",
                            "-module-cache-path", str(directory / "modules"), str(swift),
                            "-o", str(directory / "probe")], check=True, timeout=60)
            subprocess.run([str(directory / "probe")], check=True, timeout=15)
