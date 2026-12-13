import Dispatch
import Foundation
import ObjectiveC
import os
import UIKit

private final class FixtureCITraceOutput: @unchecked Sendable {
    static let shared = FixtureCITraceOutput()
    private let logger = Logger(subsystem: "jp.n624.takupoke.ci", category: "simulator")
    private let queue = DispatchQueue(label: "jp.n624.takupoke.ci.output", qos: .userInitiated)
    private var sequence: UInt64 = 0

    func emit(_ fields: String) {
        let pid = ProcessInfo.processInfo.processIdentifier
        let time = Date().timeIntervalSince1970
        let uptime = ProcessInfo.processInfo.systemUptime
        // Keep the timestamps at the observation site; serialize logging away
        // from UIKit input and CADisplayLink rendering callbacks.
        queue.async { [self] in
            sequence += 1
            let ordinal = sequence
            logger.notice("CI_SIMULATOR_EVENT pid=\(pid) seq=\(ordinal) time=\(time) uptime=\(uptime) \(fields, privacy: .public)")
        }
    }
}

// Compiled only into the disposable UI fixture applications.
@MainActor
enum FixtureCITrace {
    private static var installed = false
    private static var nextDispatch: UInt64 = 0
    private static var nextTouch: UInt64 = 0
    private static var touches: [ObjectIdentifier: UInt64] = [:]
    private static let notifications: [(Notification.Name, String)] = [
        (UIApplication.didBecomeActiveNotification, "app-active"),
        (UIApplication.willResignActiveNotification, "app-inactive"),
        (UIApplication.didEnterBackgroundNotification, "app-background"),
        (UIApplication.willEnterForegroundNotification, "app-foreground"),
        (UIApplication.willTerminateNotification, "app-terminate"),
        (UIScene.didActivateNotification, "scene-active"),
        (UIScene.willDeactivateNotification, "scene-inactive"),
        (UIScene.didEnterBackgroundNotification, "scene-background"),
        (UIScene.willEnterForegroundNotification, "scene-foreground"),
        (UIWindow.didBecomeKeyNotification, "window-key"),
        (UIWindow.didResignKeyNotification, "window-resigned"),
        (UITextField.textDidBeginEditingNotification, "field-edit-began"),
        (UITextField.textDidChangeNotification, "field-edit-changed"),
        (UITextField.textDidEndEditingNotification, "field-edit-ended"),
        (UITextView.textDidBeginEditingNotification, "text-edit-began"),
        (UITextView.textDidChangeNotification, "text-edit-changed"),
        (UITextView.textDidEndEditingNotification, "text-edit-ended"),
        (UIResponder.keyboardWillShowNotification, "keyboard-will-show"),
        (UIResponder.keyboardDidShowNotification, "keyboard-did-show"),
        (UIResponder.keyboardWillHideNotification, "keyboard-will-hide"),
        (UIResponder.keyboardDidHideNotification, "keyboard-did-hide"),
        (UIResponder.keyboardWillChangeFrameNotification, "keyboard-will-change-frame"),
        (UIResponder.keyboardDidChangeFrameNotification, "keyboard-did-change-frame"),
    ]

    static func install() {
        guard !installed else { return }
        installed = true
        for (name, stage) in notifications {
            _ = NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { _ in
                mark(stage)
            }
        }
        guard let original = class_getInstanceMethod(UIApplication.self, #selector(UIApplication.sendEvent(_:))),
              let observer = class_getInstanceMethod(UIApplication.self, #selector(UIApplication.ciTraceSendEvent(_:))) else {
            mark("event-observer-unavailable")
            return
        }
        method_exchangeImplementations(original, observer)
        mark("event-observer-installed")
        installKeyboardConnectionObserver()
    }

    // iOS 27 Simulators can fail the connection to the out-of-process keyboard; UIKit then ends
    // editing from `-[_UIRemoteKeyboards _queue_failedConnection:]` (2026-12-13 diagnosis). Under
    // first-boot load the same OS keyboard client also ends editing from other `_UIRemoteKeyboards`
    // paths right after showing the keyboard (2026-12-14). Report only those OS keyboard paths to
    // the XCTest runner, so it can tap the same field once more. Editing ended by the app itself is
    // never reported.
    nonisolated static let keyboardConnectionFailed = "jp.n624.takupoke.ci.keyboard-connection-failed"

    private static func installKeyboardConnectionObserver() {
        for (cls, replacement) in [(UITextField.self as AnyClass, #selector(UITextField.ciTraceFieldResignFirstResponder)),
                                   (UITextView.self as AnyClass, #selector(UITextView.ciTraceTextResignFirstResponder))] {
            guard let original = class_getInstanceMethod(cls, #selector(UIResponder.resignFirstResponder)),
                  let observer = class_getInstanceMethod(cls, replacement) else {
                mark("keyboard-connection-observer-unavailable")
                continue
            }
            if class_addMethod(cls, #selector(UIResponder.resignFirstResponder), method_getImplementation(observer),
                               method_getTypeEncoding(observer)) {
                class_replaceMethod(cls, replacement, method_getImplementation(original), method_getTypeEncoding(original))
            } else {
                method_exchangeImplementations(original, observer)
            }
        }
    }

    static func observeResign(_ responder: UIResponder) {
        guard responder.isFirstResponder else { return }
        let symbols = Thread.callStackSymbols
        // Fixed labels only: which path ended editing (app, remote keyboard, failed connection).
        if symbols.contains(where: { $0.contains("_queue_failedConnection") }) {
            mark("keyboard-connection-failed")
        } else if symbols.contains(where: { $0.contains("_UIRemoteKeyboards") }) {
            mark("editing-ended-remote-keyboard")
        } else {
            mark("editing-ended")
            return
        }
        guard let center = CFNotificationCenterGetDarwinNotifyCenter() else { return }
        CFNotificationCenterPostNotification(center, CFNotificationName(keyboardConnectionFailed as CFString), nil, nil, true)
    }

    // Only fixed ASCII stage identifiers are accepted. Never pass labels or values.
    nonisolated static func mark(_ stage: String) {
        guard !stage.isEmpty, stage.utf8.count <= 64,
              stage.utf8.allSatisfy({ (97...122).contains($0) || (48...57).contains($0) || $0 == 45 }) else { return }
        FixtureCITraceOutput.shared.emit("stage=\(stage)")
    }

    static func observe(_ event: UIEvent, deliver: () -> Void) {
        nextDispatch += 1
        let dispatch = nextDispatch
        let output = FixtureCITraceOutput.shared
        if let eventTouches = event.allTouches, !eventTouches.isEmpty {
            for touch in eventTouches {
                let identity = ObjectIdentifier(touch)
                let id: UInt64
                if let known = touches[identity] { id = known }
                else {
                    nextTouch += 1
                    id = nextTouch
                    touches[identity] = id
                }
                let point = touch.location(in: touch.window)
                if point.x.isFinite, point.y.isFinite {
                    let phase = touch.phase.rawValue
                    output.emit("dispatch=\(dispatch) touch=\(id) phase=\(phase) event=\(touch.timestamp) x=\(Double(point.x)) y=\(Double(point.y))")
                }
                if touch.phase == .ended || touch.phase == .cancelled {
                    touches.removeValue(forKey: identity)
                }
            }
        } else if let presses = event as? UIPressesEvent {
            for press in presses.allPresses {
                output.emit("dispatch=\(dispatch) press=\(press.phase.rawValue) event=\(press.timestamp)")
            }
        } else {
            output.emit("dispatch=\(dispatch) event-type=\(event.type.rawValue) event=\(event.timestamp)")
        }
        deliver()
        output.emit("delivered=\(dispatch)")
    }
}

extension UITextField {
    @objc fileprivate dynamic func ciTraceFieldResignFirstResponder() -> Bool {
        FixtureCITrace.observeResign(self)
        return ciTraceFieldResignFirstResponder()
    }
}

extension UITextView {
    @objc fileprivate dynamic func ciTraceTextResignFirstResponder() -> Bool {
        FixtureCITrace.observeResign(self)
        return ciTraceTextResignFirstResponder()
    }
}

extension UIApplication {
    @objc fileprivate dynamic func ciTraceSendEvent(_ event: UIEvent) {
        FixtureCITrace.observe(event) { self.ciTraceSendEvent(event) }
    }
}
