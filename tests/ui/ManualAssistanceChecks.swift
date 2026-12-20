import XCTest
import UIKit

final class ManualAssistanceChecks:SimulatorIdentityTestCase {
    var app:XCUIApplication!
    var completedManualEdits = 0
    // AX snapshots on a loaded simulator can take longer than five seconds.
    // Keep every native state assertion, allowing bounded time to observe it.
    let nativeStateTimeout:TimeInterval=45
    override func setUp() { continueAfterFailure=false;app=XCUIApplication() }
    override func tearDown() {
        // A grouped job (2026-12-20) runs several cases in one test run. A case may end with the
        // fixture still running; end it here so the next case starts from a terminated process.
        if let app, app.state != .notRunning {
            print("TAKUPOKE-MANUAL-TERMINATE after-case")
            app.terminate()
        }
        super.tearDown()
    }
    func terminateCurrentFixture()->Bool {
        // Refresh the current process state after a sheet transition rather
        // than sending termination through a retained process observation.
        guard app.wait(for:.runningForeground,timeout:nativeStateTimeout) else {
            XCTFail("The current manual fixture must still be foreground before termination")
            return false
        }
        print("TAKUPOKE-MANUAL-TERMINATE foreground-confirmed;once")
        app.terminate()
        return true
    }
    func launch(_ flags:[String]=[]) {
        completedManualEdits = 0
        app.launchArguments=["--reset-fixture","--manual-ui","--fixture-input-trace","--fixture-year-input-trace","--manual-integral-rails"] + NativeUILanguage.launchArguments + flags
        guard launchApplicationOnce() else { return }
        guard pressNativeTabIcon(ui("設定", "Settings"), in: app, timeout: nativeStateTimeout) else { return }
        guard waitForSelectedNativeTab(ui("設定", "Settings"), in: app, timeout: nativeStateTimeout) else {
            XCTFail("The Settings tab must be selected after one tap");return
        }
        let files=app.collectionViews["manual-settings-list"].buttons[ui("時間割ファイル", "Timetable Files")]
        let fileButton=visible(files,buttonLabel:ui("時間割ファイル", "Timetable Files"),ownerID:"manual-settings-list",barTitle:ui("設定", "Settings"))
        // The list cancelled a long synthesized contact. Briefly press the
        // same current, fully visible button once.
        fileButton.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.5)).press(forDuration:0.05)
        tap(ui("通常時間割の詳細を見る", "View Regular Timetable Details"),ownerID:"manual-materials-list",barTitle:ui("時間割ファイル", "Timetable Files"))
        tap(ui("端末内で復旧する", "Recover on This Device"),ownerID:"manual-analysis-list",barTitle:ui("通常時間割", "Regular Timetable"))
        tap(ui("端末内で復旧を開始", "Start On-Device Recovery"))
    }
    func launchApplicationOnce()->Bool {
        // Observe the same cold-launch preconditions as the application suite.
        // Never prelaunch the target or retry a failed target launch.
        guard app.wait(for:.notRunning,timeout:nativeStateTimeout) else {
            XCTFail("Previous manual fixture process did not terminate")
            return false
        }
        let deadline=Date().addingTimeInterval(nativeStateTimeout)
        let system=XCUIApplication(bundleIdentifier:"com.apple.springboard")
        let needsHome=system.state != .runningForeground
        print("TAKUPOKE-MANUAL-LAUNCH home-if-needed;sent=\(needsHome ? 1:0);target-not-prelaunched")
        if needsHome { XCUIDevice.shared.press(.home) }
        var observedFrame=CGRect.null
        var observedState = -1
        let ready=expectation(for:NSPredicate { _,_ in
            guard Date() <= deadline else { return false }
            let state=system.state
            observedState=Int(state.rawValue)
            guard state == .runningForeground else { return false }
            observedFrame=system.frame
            return ManualScrollNavigation.usable(observedFrame) && Date() <= deadline
        },evaluatedWith:system)
        let remaining=deadline.timeIntervalSinceNow
        guard remaining > 0,XCTWaiter.wait(for:[ready],timeout:remaining) == .completed,
              Date() <= deadline else {
            print("TAKUPOKE-MANUAL-LAUNCH failed;state=\(observedState);frame=\(observedFrame)")
            XCTFail("System UI did not respond before this cold manual fixture launch")
            return false
        }
        print("TAKUPOKE-MANUAL-LAUNCH ready;state=\(observedState);frame=\(observedFrame)")
        app.launch()
        confirmNativeLocale(in: app)
        return true
    }
}
