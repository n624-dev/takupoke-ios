"""Compile production input/background methods with Foundation-only UI dependency stubs.

These checks exercise state transitions, not UIKit event delivery or OCR quality.
"""
from pathlib import Path
import os
import re
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]


def block(source, marker):
    start = source.index(marker)
    opening = source.index("{", start)
    depth = 1
    end = opening + 1
    while depth:
        depth += (source[end] == "{") - (source[end] == "}")
        end += 1
    return source[start:end]


class ManualInputLifecycleTests(unittest.TestCase):
    def test_actual_activation_does_not_resume_source_checks_after_backgrounding_during_awaits(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift compiler unavailable; native CI compiles the same methods")
        application = (ROOT / "Takupoke/ApplicationData.swift").read_text(encoding="utf-8")
        content = (ROOT / "Takupoke/ContentView.swift").read_text(encoding="utf-8")
        source = '''import Foundation
@MainActor final class UIApplication {
 enum State { case active, background }
 static let shared=UIApplication(); var applicationState=State.active
 var isProtectedDataAvailable=true
}
@MainActor final class Unit {
 var ready=false, busy=true, active=false, refreshes=0
 var generation = UUID()
 var suspendLoad = false
 var waiting: CheckedContinuation<Void, Never>?
 func resumeAfterRetention() {}
 func beginLoading() {}
 func waitForLoad() async {
  if suspendLoad { await withCheckedContinuation { waiting = $0 } }
  ready = true
 }
 func loadIfNeeded() {} ; func checkAtStartup() {}
 func refreshAtStartup() { precondition(active); refreshes += 1 }
 func setSourceChecksActive(_ value:Bool) { active=value }
 func refresh() async {} ; func check() async {}
}
@MainActor struct SchoolDataPeriod: Equatable {
 let index: Int
 static var clock = 2
 static func current() -> Self { .init(index:clock) }
}
struct Clock { let currentDate=Date(timeIntervalSince1970: 42) }
@MainActor final class Countdown {
 var updatedAt: [Date]=[]
 func update(using app:Application, at date:Date) {
  precondition(app.countdown === self && UIApplication.shared.applicationState == .active)
  updatedAt.append(date)
 }
}
enum MappingModel { static func removeDownloadedNames() {} }
@MainActor final class Application {
 var backgroundRefresh:Task<Void,Never>?, backgroundDuringPrepare=false
 var ready=true
 var loadedPeriod: SchoolDataPeriod? = .current()
 var preparing = false
 var heldWork: CheckedContinuation<Void, Never>?
 let materials=Unit(),specialSchedules=Unit(),schoolEvents=Unit(),mappings=Unit(),times=Unit(),syllabus=Unit(),links=Unit(),account=Unit()
 let countdown=Countdown()
 let homeClock=Clock()
 func prepare() async -> Bool {
  preparing = true
  loadedPeriod = .current(); ready = true
  if backgroundDuringPrepare { UIApplication.shared.applicationState = .background; schoolEvents.setSourceChecksActive(false) }
  return true
 }
 func activatePublicData() async {}
 func scheduleNames() {} ; func checkTimes() async { await times.check() }
 func setFileMonitoring(_ active:Bool) { schoolEvents.setSourceChecksActive(active) }
 var notificationChecks=0, widgetSnapshots=0
 func checkNotificationsWhenActive() { notificationChecks += 1 }
 func scheduleWidgetSnapshot() { precondition(readyForCurrentPeriod); widgetSnapshots += 1 }
''' + block(application, "    func activate() async") + "\n" + block(application, "    func updateCountdown()") + "\n" + block(
            application, "    var readyForCurrentPeriod:") + '''
}
@MainActor struct Content {
 let application: Application
''' + block(content, "    private var dataReady:") + '''
 var showsData: Bool { dataReady }
}
@main struct Probe {
 @MainActor static func main() async {
  for stage in 0...3 {
   UIApplication.shared.applicationState = .active
   let app=Application()
   if stage==1 { app.backgroundDuringPrepare=true }
   if stage==2 {
    app.backgroundRefresh=Task { @MainActor in
     UIApplication.shared.applicationState = .background
     app.schoolEvents.setSourceChecksActive(false)
    }
   }
   if stage==3 { UIApplication.shared.applicationState = .background }
   await app.activate()
   precondition(app.schoolEvents.refreshes == (stage==0 ? 1:0))
   precondition(app.schoolEvents.active == (stage==0))
   precondition(app.countdown.updatedAt == (stage==0 ? [app.homeClock.currentDate] : []))
   // Requests dropped while the screen was closed are repeated once it opens.
   precondition(app.widgetSnapshots == (stage==0 ? 1:0) && (app.notificationChecks > 0) == (stage==0))
  }
  for stop in 0...3 {
   UIApplication.shared.applicationState = .active
   UIApplication.shared.isProtectedDataAvailable = true
   let app = Application(), screen = Content(application: app)
   app.ready = false
   app.times.suspendLoad = true
   let loading = Task { await app.activate() }
   while app.times.waiting == nil { await Task.yield() }
   precondition(!screen.showsData && !app.schoolEvents.active && app.countdown.updatedAt.isEmpty)
   if stop == 1 { app.mappings.generation = UUID() }
   if stop == 2 { UIApplication.shared.isProtectedDataAvailable = false }
   if stop == 3 { UIApplication.shared.applicationState = .background }
   app.times.waiting?.resume()
   await loading.value
   precondition(screen.showsData == (stop == 0 || stop == 3))
   precondition(app.schoolEvents.refreshes == (stop == 0 ? 1 : 0))
   precondition(app.countdown.updatedAt.count == (stop == 0 ? 1 : 0))
  }
  print("Verified activation guards before and during saved data loading.")
  for nextPeriod in [2,3] {
   for crossedBoundary in [false,true] {
    UIApplication.shared.applicationState = .active
    SchoolDataPeriod.clock = crossedBoundary ? nextPeriod - 1 : nextPeriod
    let app = Application(), screen = Content(application:app)
    precondition(app.ready && screen.showsData)
    app.backgroundRefresh = Task { await withCheckedContinuation { app.heldWork = $0 } }
    while app.heldWork == nil { await Task.yield() }
    SchoolDataPeriod.clock = nextPeriod
    precondition(screen.showsData == !crossedBoundary) // check the view even before the async activation
    let foreground = Task { await app.activate() }
    while app.backgroundRefresh?.isCancelled != true { await Task.yield() }
    precondition(!app.preparing && app.ready == !crossedBoundary && screen.showsData == !crossedBoundary)
    precondition(app.updateCountdown() == !crossedBoundary)
    precondition(app.countdown.updatedAt.count == (crossedBoundary ? 0 : 1))
    app.heldWork?.resume(); app.heldWork = nil
    await foreground.value
    precondition(app.preparing && app.loadedPeriod == .current() && screen.showsData)
   }
  }
  print("Verified prior-period data is hidden before a suspended background refresh completes.")
 }
}
'''
        with tempfile.TemporaryDirectory(prefix="events-activation-lifecycle-") as scratch:
            path = Path(scratch)
            (path / "probe.swift").write_text(source, encoding="utf-8")
            subprocess.run([compiler, "-swift-version", "5", "-parse-as-library", "-module-cache-path", str(path / "modules"),
                            str(path / "probe.swift"), "-o", str(path / "probe")], check=True)
            subprocess.run([str(path / "probe")], check=True)

    def test_actual_background_methods_preserve_idle_draft_and_cancel_heavy_work(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift compiler unavailable; native CI compiles the same methods")
        coordinator = (ROOT / "Takupoke/PDFRecoveryCoordinator.swift").read_text(encoding="utf-8")
        application = (ROOT / "Takupoke/ApplicationData.swift").read_text(encoding="utf-8")
        source = '''import Foundation
final class Work { var cancelled=false; func cancel() { cancelled=true } }
final class Monitor { var enabled=false; func setFileMonitoring(_ value:Bool) { enabled=value }; func setSourceChecksActive(_ value:Bool) { enabled=value } }
final class Clock { var running=true; func start() { running=true }; func pause() { running=false } }
final class LocalRecoveryModelManager { static let shared=LocalRecoveryModelManager(); var cancelled=false; func cancel() { cancelled=true } }
enum LocalAIFeaturePolicy {
 static var valid = true
 static func check(_ ticket: Int) throws { if !valid { throw CancellationError() } }
}
struct Preview {
 struct Result { let humanCorrections: [String]? }
 let result: Result
}
enum RecoveryFailure { case selectionChanged, originalRevalidation }
final class Coordinator {
 var task:Work?=Work(), preparationControl:Work?=Work()
 var operation=UUID(), running=true, status=""
 var recoveryWorkers=[String:UUID](), endingRecovery=Set<String>()
 var failureReason:RecoveryFailure? = .originalRevalidation
 var previewNeedsRevalidation = false
 var manualDraft:String?="original-snapshot", manualImages=["field":"original-crop"]
 var manualReview:String?="review",manualContextImages=["field":"actual-cell"]
 var previewRasters=[1:"original-raster"],manualInitialValues=["field":"prior-transcription"]
 var manualInitialAcknowledged=Set<String>()
 var preview:Preview? = Preview(result: .init(humanCorrections: nil))
 var pendingDocument:String?="document", pendingPages:String?="pages", source:String?="source", modelAction:String?="preparing"
 var selectedSourceIsCurrent = true
 var aiTicket = 1
''' + block(coordinator, "    private var hasManualWork: Bool") + "\n" + block(coordinator, "    func suspendForInactivity()") + "\n" + block(coordinator, "    func invalidateManualIfSourceChanged()") + "\n" + block(coordinator, "    func cancel()") + '''
}
final class Application {
 let recovery=Coordinator(), materials=Monitor(), specialSchedules=Monitor(), schoolEvents=Monitor(); var ready=true
 let homeClock=Clock()
''' + block(application, "    func setFileMonitoring(_ foreground: Bool)") + '''
}
let app=Application(), operation=UUID()
app.recovery.operation=operation
let task=app.recovery.task!, preparation=app.recovery.preparationControl!
app.setFileMonitoring(false)
precondition(!app.schoolEvents.enabled)
precondition(!app.homeClock.running)
precondition(app.recovery.manualDraft == "original-snapshot" && app.recovery.manualImages["field"] == "original-crop" && app.recovery.source == "source")
precondition(app.recovery.manualReview == "review" && app.recovery.manualContextImages["field"] == "actual-cell")
precondition(app.recovery.previewRasters[1] == "original-raster" && app.recovery.manualInitialValues["field"] == "prior-transcription")
precondition(task.cancelled && preparation.cancelled && LocalRecoveryModelManager.shared.cancelled && !app.recovery.running && app.recovery.operation != operation)
app.setFileMonitoring(false) // Both scene-phase and background notification can arrive.
app.setFileMonitoring(true)
precondition(app.recovery.manualDraft != nil && app.materials.enabled && app.specialSchedules.enabled && app.schoolEvents.enabled)
precondition(app.homeClock.running)
app.recovery.manualDraft=nil
app.setFileMonitoring(false)
precondition(app.recovery.source == nil && app.recovery.preview == nil)
precondition(app.recovery.previewRasters.isEmpty && app.recovery.manualInitialValues.isEmpty)
let other=Application()
other.recovery.recoveryWorkers["fictional-timetable"] = other.recovery.operation
other.recovery.cancel() // Retention/user cancellation still destroys private draft.
precondition(other.recovery.endingRecovery == ["fictional-timetable"] && other.recovery.recoveryWorkers.count == 1)
precondition(other.recovery.manualDraft == nil && other.recovery.manualImages.isEmpty && other.recovery.manualReview == nil && other.recovery.manualContextImages.isEmpty)
precondition(other.recovery.previewRasters.isEmpty && other.recovery.manualInitialValues.isEmpty)
let corrected=Application()
corrected.recovery.manualDraft=nil
corrected.recovery.manualReview=nil
corrected.recovery.preview = Preview(result: .init(humanCorrections: ["fictional-corrected-value"]))
let previewWorker = corrected.recovery.task!
corrected.setFileMonitoring(false)
corrected.setFileMonitoring(false)
corrected.recovery.invalidateManualIfSourceChanged()
precondition(previewWorker.cancelled && !corrected.recovery.running)
precondition(corrected.recovery.previewNeedsRevalidation)
precondition(corrected.recovery.preview?.result.humanCorrections == ["fictional-corrected-value"])
precondition(corrected.recovery.source == "source" && corrected.recovery.previewRasters[1] == "original-raster")
corrected.recovery.selectedSourceIsCurrent = false
corrected.recovery.invalidateManualIfSourceChanged()
precondition(corrected.recovery.preview == nil && corrected.recovery.source == nil)
precondition(corrected.recovery.failureReason == .selectionChanged)
let disabled = Application()
LocalAIFeaturePolicy.valid = false
disabled.recovery.invalidateManualIfSourceChanged()
precondition(disabled.recovery.manualDraft == nil && disabled.recovery.source == nil)
print("Verified actual background preservation and heavy-work/cancel transitions.")
'''
        # All scratch belongs to this invocation, including its generated executable.
        with tempfile.TemporaryDirectory(prefix="manual-input-lifecycle-") as scratch:
            path = Path(scratch)
            (path / "main.swift").write_text(source, encoding="utf-8")
            subprocess.run([compiler, "-swift-version", "5", "-module-cache-path", str(path / "modules"),
                            str(path / "main.swift"), "-o", str(path / "probe")], check=True)
            subprocess.run([str(path / "probe")], check=True)

    def test_work_that_ignores_cancellation_blocks_a_restart_and_its_late_result_is_dropped(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift compiler unavailable; native CI compiles the same methods")
        coordinator = (ROOT / "Takupoke/PDFRecoveryCoordinator.swift").read_text(encoding="utf-8")
        shared = "\n".join((ROOT / "Takupoke" / name).read_text(encoding="utf-8")
                           for name in ("CancellationLinkedTask.swift", "RecoveryWaitWatch.swift"))
        stored = "\n".join(line for line in coordinator.splitlines()
                           if re.search(r"var (running|endingRecovery|wait|recoveryWorkers)\b|let waits ", line))
        self.assertEqual(len(stored.splitlines()), 5)
        stored = stored.replace("@Published ", "").replace("RecoveryWaitLimits.slowAfter", "2").replace(
            "RecoveryWaitLimits.endingLimit", "2, second: { try await Task.sleep(nanoseconds: 20_000_000) }")
        methods = "\n".join(block(coordinator, start) for start in (
            "    func continueWaiting()", "    func start(_ kind:", "    func cancel()", "    private func recoveryWorkerFinished("))
        source = shared + r'''
func NSLocalizedString(_ key: String, comment: String) -> String { key }
enum RecoveryDocumentKind: Hashable, Sendable { case timetable, exam, `return` }
enum Special { case exam, examReturn }
struct PDFParseError: Error { enum Code { case cancelled, limit, unreadable, ambiguous }; let code: Code }
struct Layout: Sendable {}
struct Raster: Sendable {}
typealias RecoveryRasterGrid = Raster
struct Page: Sendable { enum State: Sendable { case complete, missing }; let page: Int; let state: State; let layout: Layout? }
struct RecoverySelectedSource: Sendable { let url = URL(fileURLWithPath: "/fictional"); let digest = "fictional"; let captured: [Page] = []; let kind: RecoveryDocumentKind }
struct RecoveryOCRAcquisitionDraft: Sendable {}
struct RecoveryPreparedPages: Sendable { let pages: [Layout]; let fromOCR: Set<Int>; let rasters: [Int: Raster]; let nativeCapture: RecoveryOCRAcquisitionDraft? }
final class RecoveryReadCapture: @unchecked Sendable { let pages = [Page(page: 1, state: .missing, layout: nil)] }
enum RecoveryConversion { static func verifyFile(_ source: RecoverySelectedSource, check: () throws -> Void) throws { try check() } }
enum PDFKitReader {
    enum Kind { case timetable }
    static func readCertified(_ url: URL, kind: Kind, capture: RecoveryReadCapture, check: () throws -> Void) throws -> Int { 0 }
    static func readCertifiedSpecial(_ url: URL, capture: RecoveryReadCapture, check: () throws -> Void) throws -> Int { 0 }
}
/// Stands for Vision: a call that neither notices the cancellation nor fails.
final class Vision: @unchecked Sendable {
    static let shared = Vision()
    private let lock = NSLock()
    private var open: Set<Int> = [], count = 0
    var calls: Int { lock.withLock { count } }
    func enter() -> Int { lock.withLock { count += 1; return count } }
    func release(_ call: Int) { lock.withLock { _ = open.insert(call) } }
    func released(_ call: Int) -> Bool { lock.withLock { open.contains(call) } }
}
enum PDFRecoveryRecognition {
    struct Recognized { let page = 1, layout = Layout(), raster = Raster() }
    struct Draft: Sendable {
        let acquisition = RecoveryOCRAcquisitionDraft()
        func capturedLayouts(check: () throws -> Void) throws -> [Recognized] { try check(); return [Recognized()] }
    }
    static func acquire(_ url: URL, only: Set<Int>?, expectedPDFHash: String, check: () throws -> Void) async throws -> Draft {
        let call = Vision.shared.enter()
        await Task.detached { while !Vision.shared.released(call) { try? await Task.sleep(nanoseconds: 2_000_000) } }.value
        return Draft()
    }
}
enum LocalAIFeaturePolicy {
    static let enabled = true
    static func capture() -> Int { 1 }
    static func check(_ ticket: Int) throws {}
}
final class AcquisitionControl: @unchecked Sendable {
    private let lock = NSLock(); private var cancelled = false
    func cancel() { lock.withLock { cancelled = true } }
    func check() throws { if lock.withLock({ cancelled }) { throw CancellationError() } }
}
@MainActor final class ApplicationData {
    @MainActor final class Materials { func recoverySource() async -> RecoverySelectedSource? { .init(kind: .timetable) } }
    @MainActor final class Specials { func recoverySource(_ kind: Special) async -> RecoverySelectedSource? { .init(kind: kind == .exam ? .exam : .return) } }
    static let shared = ApplicationData()
    let materials = Materials(), specialSchedules = Specials()
}
@MainActor final class UIApplication { static let shared = UIApplication(); enum State { case active }; let applicationState = State.active }
enum RecoveryFailure { case sourceNeedsAnalysis, other; init(_ error: Error) { self = .other } }
struct Preview { let source: RecoverySelectedSource }
@MainActor final class Coordinator {
    var previewNeedsRevalidation = false, status = "", failureReason: RecoveryFailure?, modelAction: String?
    var task: Task<Void, Never>?, preparationControl: AcquisitionControl?, operation = UUID(), aiTicket = 1
    var source: RecoverySelectedSource?, preview: Preview?, pendingDocument: String?, pendingPages: RecoveryPreparedPages?
    var previewRasters = [Int: Raster](), manualInitialValues = [String: String](), manualInitialAcknowledged = Set<String>()
    var manualDraft: String?, manualReview: String?, manualImages = [String: String](), manualContextImages = [String: String]()
    var formal = "last good result", built = 0
    init() { waits.publish = { [weak self] in self?.wait = $0 } }
    func check(_ id: UUID) throws { try Task.checkCancellation(); guard operation == id else { throw CancellationError() } }
    func resumeAfterInactivity() {}
    func buildAndRun(_ prepared: RecoveryPreparedPages, source: RecoverySelectedSource, operation: UUID, control: AcquisitionControl) async {
        built += 1; preview = Preview(source: source); running = false
    }
''' + stored + "\n" + methods + r'''
}
@main struct Probe {
    @MainActor static func until(_ what: String, _ condition: @MainActor () -> Bool) async {
        for _ in 0..<2_000 { if condition() { return }; try? await Task.sleep(nanoseconds: 5_000_000) }
        fatalError("Timed out: " + what)
    }
    @MainActor static func main() async {
        let recovery = Coordinator(), vision = Vision.shared
        recovery.start(.exam)
        await until("the first recognition starts") { vision.calls == 1 }
        await until("a long run asks the user") { recovery.wait.takingLong }
        precondition(recovery.running, "Only the user ends a long run")
        recovery.continueWaiting()
        precondition(recovery.running && !recovery.wait.takingLong)

        recovery.cancel()
        let hung = recovery.task
        precondition(!recovery.running && recovery.endingRecovery == [.exam])
        await until("work that does not end is reported") { recovery.wait.notEnding == [.exam] }
        recovery.start(.exam)
        precondition(!recovery.running && vision.calls == 1, "The same document must wait for the old work")

        recovery.start(.return)
        await until("another document can be recovered") { vision.calls == 2 }
        vision.release(2)
        await until("the other recovery finishes") { recovery.preview?.source.kind == .return && !recovery.running }
        precondition(recovery.wait.notEnding == [.exam])

        vision.release(1)
        await hung?.value
        precondition(recovery.built == 1 && recovery.preview?.source.kind == .return && recovery.failureReason == nil,
                     "The late result must not replace anything")
        precondition(recovery.endingRecovery.isEmpty && recovery.wait.notEnding.isEmpty && recovery.formal == "last good result")

        recovery.start(.exam)
        await until("the document can be recovered again") { vision.calls == 3 }
        vision.release(3)
        await until("the new recovery finishes") { recovery.preview?.source.kind == .exam }
        precondition(recovery.built == 2)
        print("Verified that hung recovery work is reported, blocks its own restart and is never adopted.")
    }
}
'''
        with tempfile.TemporaryDirectory(prefix="recovery-ignores-cancel-") as scratch:
            path = Path(scratch)
            (path / "probe.swift").write_text(source, encoding="utf-8")
            subprocess.run([compiler, "-swift-version", "5", "-parse-as-library", "-module-cache-path", str(path / "modules"),
                            str(path / "probe.swift"), "-o", str(path / "probe")], check=True)
            subprocess.run([str(path / "probe")], check=True, timeout=120)

    def test_actual_preview_resume_checks_in_place_file_changes_before_adoption(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift compiler unavailable; native CI compiles the same methods")
        coordinator = (ROOT / "Takupoke/PDFRecoveryCoordinator.swift").read_text(encoding="utf-8")
        linked = (ROOT / "Takupoke/CancellationLinkedTask.swift").read_text(encoding="utf-8")
        methods = "\n".join(block(coordinator, start) for start in (
            "    private var hasManualWork:", "    func suspendForInactivity()", "    func resumeAfterInactivity()",
            "    func invalidateManualIfSourceChanged()", "    func cancel()", "    private func recoveryWorkerFinished(",
        ))
        source = linked + r'''
typealias RecoveryDocumentKind = String
struct Source: Sendable { let url: URL; let bytes: Data; let kind = "fictional-timetable" }
@MainActor final class UIApplication {
    static let shared = UIApplication()
    enum State { case active, inactive }
    var applicationState: State = .active
}
struct Preview: Sendable {
    struct Result: Sendable { let humanCorrections: [String]? }
    let source: Source
    let result = Result(humanCorrections: ["fictional-correction"])
    let id = UUID()
}
enum LocalAIFeaturePolicy { static func check(_ ticket: Int) throws {} }
final class AcquisitionControl: Sendable {
    func check() throws {}
    func cancel() {}
}
enum RecoveryConversion {
    enum Failure: Error { case changed }
    static func verifyFile(_ source: Source, check: () throws -> Void) throws {
        try check()
        guard try Data(contentsOf: source.url) == source.bytes else { throw Failure.changed }
        try check()
    }
}
enum RecoveryFailure { case originalRevalidation, selectionChanged }
@MainActor final class Coordinator {
    var task: Task<Void, Never>?
    var preparationControl: AcquisitionControl?
    var operation = UUID(), running = false, status = "", modelAction: String?
    var recoveryWorkers=[String:UUID](), endingRecovery=Set<String>()
    var previewNeedsRevalidation = false
    var aiTicket = 1, selectedSourceIsCurrent = true
    var preview: Preview?
    var source: Source?
    var manualDraft: String?, manualReview: String?, pendingDocument: String?, pendingPages: String?
    var failureReason: RecoveryFailure?
    var previewRasters = [1: "fictional-raster"]
    var manualImages = [String: String](), manualContextImages = [String: String](), manualInitialValues = [String: String]()
    var manualInitialAcknowledged = Set<String>()
    init(source: Source) { self.source = source; preview = Preview(source: source) }
    func finishedForTest(_ kind: RecoveryDocumentKind, operation: UUID) { recoveryWorkerFinished(kind, operation: operation) }
    func check(_ id: UUID) throws {
        try Task.checkCancellation()
        guard operation == id, selectedSourceIsCurrent else { throw CancellationError() }
    }
''' + methods + r'''
}
@main struct Probe {
    @MainActor static func main() async throws {
        let url = URL(fileURLWithPath: CommandLine.arguments[1])
        let bytes = Data("fictional-original".utf8)
        try bytes.write(to: url)
        let source = Source(url: url, bytes: bytes)

        let unchanged = Coordinator(source: source)
        let previewID = unchanged.preview?.id
        let oldWorker = unchanged.operation
        unchanged.recoveryWorkers[source.kind] = oldWorker
        unchanged.suspendForInactivity()
        precondition(unchanged.previewNeedsRevalidation && !unchanged.running)
        precondition(unchanged.endingRecovery == [source.kind])
        unchanged.resumeAfterInactivity()
        precondition(!unchanged.running && unchanged.preview?.id == previewID)
        unchanged.finishedForTest(source.kind, operation: UUID())
        precondition(!unchanged.running && unchanged.endingRecovery == [source.kind])
        unchanged.finishedForTest(source.kind, operation: oldWorker)
        precondition(unchanged.running && unchanged.previewNeedsRevalidation)
        await unchanged.task?.value
        precondition(!unchanged.running && !unchanged.previewNeedsRevalidation && unchanged.failureReason == nil && unchanged.preview?.id == previewID)
        precondition(unchanged.endingRecovery.isEmpty && unchanged.recoveryWorkers.isEmpty)
        let completedOperation = unchanged.operation
        unchanged.resumeAfterInactivity()
        precondition(unchanged.operation == completedOperation && !unchanged.running)

        let changed = Coordinator(source: source)
        changed.suspendForInactivity()
        try Data("fictional-modified".utf8).write(to: url, options: .atomic)
        precondition(changed.selectedSourceIsCurrent)
        changed.resumeAfterInactivity()
        await changed.task?.value
        precondition(changed.selectedSourceIsCurrent && !changed.running)
        precondition(changed.preview == nil && changed.source == nil && changed.failureReason == .originalRevalidation)
    }
}
'''
        with tempfile.TemporaryDirectory(prefix="manual-preview-resume-") as scratch:
            path = Path(scratch)
            (path / "probe.swift").write_text(source, encoding="utf-8")
            subprocess.run([compiler, "-swift-version", "5", "-parse-as-library", "-module-cache-path", str(path / "modules"),
                            str(path / "probe.swift"), "-o", str(path / "probe")], check=True, timeout=60)
            subprocess.run([str(path / "probe"), str(path / "fictional.pdf")], check=True, timeout=15)

    def test_actual_field_callbacks_reject_replaced_missing_and_reviewed_drafts(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift required for actual binding callback execution")
        view = (ROOT / "Takupoke/PDFRecoveryView.swift").read_text(encoding="utf-8")
        text = block(view.split('TextField("PDFに記載された全文",', 1)[1], "set:")[4:]
        acknowledgement = block(view.split('let acknowledged = manualAcknowledged[field.id] ?? false', 1)[1], "Button ")
        acknowledgement = acknowledgement.removeprefix("Button ")
        assistance = (ROOT / "Takupoke/RecoveryManualAssistance.swift").read_text(encoding="utf-8")
        source = '''import Foundation
struct Draft { let id:String }
struct Field { let id:String;let originalText:String }
final class Coordinator { var manualDraft:Draft?=Draft(id:"first");var manualReview:String? }
''' + block(assistance, "enum RecoveryManualInput") + '''
let coordinator=Coordinator(),draft=Draft(id:"first"),field=Field(id:"subject",originalText:"架空初期入力")
var manualValues=[field.id:field.originalText],manualAcknowledged=[field.id:false]
let changeText:(String)->Void=TEXT_CALLBACK
let changeAcknowledgement:()->Void=ACK_CALLBACK
changeText("架空現画面入力");changeAcknowledgement()
precondition(manualValues[field.id]=="架空現画面入力" && manualAcknowledged[field.id]==true)
changeAcknowledgement()
precondition(manualAcknowledged[field.id]==false)
for current in [Draft(id:"replacement"),nil] {
 coordinator.manualDraft=current
 manualValues[field.id]="架空新しい画面入力";manualAcknowledged[field.id]=false
 changeText("架空古い画面入力");changeAcknowledgement()
 precondition(manualValues[field.id]=="架空新しい画面入力" && manualAcknowledged[field.id]==false)
}
coordinator.manualDraft=draft;coordinator.manualReview="review"
changeText("架空レビュー中入力");changeAcknowledgement()
precondition(manualValues[field.id]=="架空新しい画面入力" && manualAcknowledged[field.id]==false)
coordinator.manualReview=nil
changeAcknowledgement();changeText("架空再開入力")
precondition(manualValues[field.id]=="架空再開入力" && manualAcknowledged[field.id]==false)
print("Verified actual stale/missing/review callback rejection and current callback operation.")
'''.replace("TEXT_CALLBACK", text).replace("ACK_CALLBACK", acknowledgement)
        with tempfile.TemporaryDirectory(prefix="manual-binding-callbacks-") as directory:
            path = Path(directory)
            (path / "main.swift").write_text(source, encoding="utf-8")
            subprocess.run([compiler, "-swift-version", "5", "-module-cache-path", str(path / "modules"),
                            str(path / "main.swift"),
                            "-o", str(path / "probe")], check=True)
            subprocess.run([str(path / "probe")], check=True)

    def test_retention_route_keeps_explicit_draft_cancellation(self):
        application = (ROOT / "Takupoke/ApplicationData.swift").read_text(encoding="utf-8")
        retention = application.split("if installed != period {")[1].split("loadedPeriod = period")[0]
        self.assertIn("await stopPrivateWork(resetNotifications: true)", retention)
        stopping = application.split("private func stopPrivateWork(")[1].split("func recoverRetention()")[0]
        self.assertIn("recovery.cancel()", stopping)

    def test_retention_waits_for_confirmed_notifications_before_advancing_or_resetting_marker(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift required to execute the production retention lifecycle")
        application = (ROOT / "Takupoke/ApplicationData.swift").read_text(encoding="utf-8")
        prepare = block(application, "    func prepare(")
        content = (ROOT / "Takupoke/ContentView.swift").read_text(encoding="utf-8")
        timer = block(content, "        .onReceive(boundaryCheck) {").split(" in", 1)[1].rsplit("}", 1)[0]
        self.assertIn("Timer.publish(every: 30", content)
        self.assertEqual(timer.count("Task { await activate() }"), 1)
        timer = timer.replace("Task { await activate() }", "scheduled = Task { await activate() }")
        original_root = ('try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,\n'
                         '                                                  appropriateFor: nil, create: true)')
        self.assertEqual(prepare.count(original_root), 1)
        program = r'''import Foundation
@MainActor final class UIApplication {
    static let shared = UIApplication()
    var isProtectedDataAvailable = true
}
struct SchoolDataPeriod: Equatable {
    let half: Int
    static func current() -> Self { .init(half:2) }
}
@MainActor struct SchoolDataRetention {
    let root: URL
    enum Failure: Error, Equatable { case invalidMarker, cleanup; case notificationCleanup(recoveringInvalidMarker:Bool) }
    static let privatePaths = ["fictional-private"]
    static var installed: SchoolDataPeriod? = .init(half:1)
    static var corrupt = false, replaced = 0, quarantined = 0
    func installedPeriod() throws -> SchoolDataPeriod? {
        if Self.corrupt { throw Failure.invalidMarker }
        return Self.installed
    }
    func replace(with period: SchoolDataPeriod) throws { Self.replaced += 1; Self.installed = period }
    func finalizeUnverifiedArchive() throws {}
    func saveProofForInstalledPeriod(_ period: SchoolDataPeriod) throws {}
    func restoreInvalidPeriod(_ period: SchoolDataPeriod) throws -> Bool {
        Self.corrupt = false; Self.quarantined += 1; try replace(with: period); return false
    }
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
@MainActor final class Unit {
    var closed = 0, resumed = 0, resets = 0
    func suspend() {}
    func resume() {}
    func allow() {}
    func cancel() {}
    func resumeAfterRetention() { resumed += 1 }
    func closeForRetention() async { closed += 1 }
    func stopForRetention() async { closed += 1 }
    func resetForRetention() { resets += 1 }
}
@MainActor final class UpdateNotifications {
    var response = true
    func suspendForUnavailableData() async -> Bool { response }
    func resetForRetention() async -> Bool { response }
}
@MainActor final class Countdown {
    var response = false
    var includesDelivered = [Bool]()
    func expirePrivateNotices(removeDelivered: Bool) async -> Bool {
        includesDelivered.append(removeDelivered)
        return response
    }
}
@MainActor final class Application {
    let testRoot: URL
    init(root: URL) { testRoot = root }
    let projections = Unit(), textMeasurements = Unit(), homeClock = Unit(), recovery = Unit()
    let notifications = UpdateNotifications(), account = Unit(), materials = Unit(), specialSchedules = Unit()
    let schoolEvents = Unit()
    let mappings = Unit(), links = Unit(), times = Unit(), syllabus = Unit(), countdown = Countdown()
    var ready = true, preparing = false, retentionNotice = false, retentionFailure = false
    var retentionFailureReason: SchoolDataRetention.Failure?
    var recoveredRetention: String?
    var loadedPeriod: SchoolDataPeriod? = .init(half:1)
    func setFileMonitoring(_ enabled: Bool) { precondition(!enabled) }
    enum Phase { case active, background }
    var scenePhase = Phase.active
    func activate() async { _ = await prepare() }
    var scheduled: Task<Void, Never>?
    func boundaryTick() {
TIMER
    }
RECOVERY_ACTION
PREPARE
STOP
}
@main struct Probe {
    @MainActor static func main() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString,isDirectory:true)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer { try? FileManager.default.removeItem(at:root) }
        try Data("fictional".utf8).write(to:root.appendingPathComponent("fictional-private"))
        for (corrupt, countdownResponds, updatesRespond) in [(false,false,true), (true,false,true), (false,true,false), (true,true,false)] {
            SchoolDataRetention.installed = .init(half:1)
            SchoolDataRetention.corrupt = corrupt
            SchoolDataRetention.replaced = 0
            WidgetSnapshotStore.removed = 0
            SchoolDataRetention.quarantined = 0
            let app = Application(root:root)
            app.countdown.response = countdownResponds
            app.notifications.response = updatesRespond
            let blocked = await app.prepare()
            precondition(!blocked && !app.ready && app.loadedPeriod == nil && !app.preparing)
            precondition(app.retentionFailure && app.retentionFailureReason == .notificationCleanup(recoveringInvalidMarker:corrupt))
            precondition(app.canRecoverRetention == corrupt)
            precondition(SchoolDataRetention.corrupt == corrupt)
            precondition(SchoolDataRetention.installed?.half == 1 && SchoolDataRetention.replaced == 0)
            precondition(SchoolDataRetention.quarantined == 0 && app.materials.resumed == 0)
            precondition(app.account.closed == 1 && app.materials.closed == 1 && app.specialSchedules.closed == 1)
            precondition(app.schoolEvents.resets == 1 && app.mappings.resets == 1 && app.syllabus.resets == 1)
            precondition(app.links.resets == 1 && app.times.resets == 1 && app.countdown.includesDelivered == [true])
            app.countdown.response = true
            app.notifications.response = true
            app.scenePhase = .background
            app.boundaryTick()
            precondition(app.scheduled == nil && !app.ready)
            app.scenePhase = .active
            app.boundaryTick()
            precondition(app.scheduled != nil)
            await app.scheduled?.value
            precondition(app.ready && !app.retentionFailure && app.retentionFailureReason == nil)
            precondition(app.loadedPeriod?.half == 2 && app.retentionNotice == !corrupt && !app.preparing)
            precondition((app.recoveredRetention != nil) == corrupt)
            precondition(SchoolDataRetention.replaced == 1 && SchoolDataRetention.quarantined == (corrupt ? 1 : 0))
            // #251: the widgets' snapshot is removed on the switch (again on each retried attempt).
            precondition(WidgetSnapshotStore.removed >= 1)
            precondition(app.countdown.includesDelivered == [true,true])
        }
    }
}
'''.replace("TIMER", timer).replace("RECOVERY_ACTION", block(application, "    var canRecoverRetention:")).replace(
    "PREPARE", prepare.replace(original_root, "testRoot")).replace(
    "STOP", block(application, "    private func stopPrivateWork("))
        with tempfile.TemporaryDirectory(prefix="retention-notice-retry-") as scratch:
            directory = Path(scratch)
            swift = directory / "Probe.swift"
            swift.write_text(program, encoding="utf-8")
            subprocess.run([compiler, "-swift-version", "5", "-parse-as-library",
                            "-module-cache-path", str(directory / "modules"), str(swift),
                            "-o", str(directory / "probe")], check=True, timeout=60)
            subprocess.run([str(directory / "probe")], check=True, timeout=15)


if __name__ == "__main__":
    unittest.main()
