import XCTest
import UIKit

extension ManualAssistanceChecks {
    func editStage(_ stage:String,id:String) {
        // Diagnostics must not add AX queries between verified focus and typing.
        // Use the same monotonic clock as FixtureCITrace, before writing the log.
        let uptime = ProcessInfo.processInfo.systemUptime
        print("TAKUPOKE-MANUAL-EDIT stage=\(stage);id=manual-value-\(id);uptime=\(uptime)")
    }
    func enterBackground()->Bool {
        print("TAKUPOKE-MANUAL-APP-STATE before-home=\(app.state.rawValue)")
        XCUIDevice.shared.press(.home)
        var observedState = -1
        // An app object makes XCTest request its accessibility hierarchy when
        // a predicate is false. Background detection only needs process state.
        let background=XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in
            let state=self.app.state
            if observedState != Int(state.rawValue) {
                observedState = Int(state.rawValue)
                print("TAKUPOKE-MANUAL-APP-STATE during-home=\(observedState)")
            }
            return state == .runningBackground || state == .runningBackgroundSuspended
        },object:nil)
        guard XCTWaiter.wait(for:[background],timeout:nativeStateTimeout) == .completed else {
            XCTFail("Home must put the existing process in background before activation; observed=\(observedState)")
            return false
        }
        print("TAKUPOKE-MANUAL-APP-STATE background-observed=\(app.state.rawValue)")
        guard app.state != .notRunning else {
            XCTFail("Background must preserve the existing process; no relaunch")
            return false
        }
        return true
    }
}
