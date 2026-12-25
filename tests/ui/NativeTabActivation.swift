import XCTest
import UIKit

extension SimulatorIdentityTestCase {
    /// The native tab bars in one AX snapshot. A regular-width window (iPad, the iPhone Duo inner display,
    /// #252) shows the tabs at the top, which XCUITest reports as a plain container whose children are
    /// only buttons, one per tab, each holding one button with the same label; `top` is then true and the
    /// tab controls are the container's direct children.
    func nativeTabBars(in nodes: [any XCUIElementSnapshot]) -> (bars: [any XCUIElementSnapshot], top: Bool) {
        let bars = nodes.filter { $0.elementType == .tabBar && ObservedScreenGeometry.usable($0.frame) }
        if !bars.isEmpty { return (bars, false) }
        let topBars = nodes.filter { node in
            guard node.elementType == .other, ObservedScreenGeometry.usable(node.frame) else { return false }
            let children = node.children
            return children.count >= 3 && children.allSatisfy { tab in
                tab.elementType == .button && tab.children.count == 1 &&
                    tab.children[0].elementType == .button && tab.children[0].label == tab.label
            }
        }
        if !topBars.isEmpty || !usesElementTaps { return (topBars, true) }
        // The iPhone Duo (iOS 27.3) shows the tabs as a vertical strip at the edge: a plain
        // container whose children are only buttons, each holding just its icon.
        let strips = nodes.filter { node in
            guard node.elementType == .other, ObservedScreenGeometry.usable(node.frame), node.frame.height > node.frame.width else { return false }
            return node.children.count >= 3 && node.children.allSatisfy {
                $0.elementType == .button && $0.children.count == 1 && $0.children[0].elementType == .image
            }
        }
        return (strips, true)
    }

    /// Synthesized contacts do not reach the iPhone Duo's inner display (50945157893); XCTest's own element
    /// taps do. Only the iPhone Duo checks use them.
    var usesElementTaps: Bool { name.contains("testDuo") }

    /// The tab on the opened iPhone Duo; `pressNativeTabIcon` has already observed it as the one enabled target.
    private func pressTabElement(_ title: String, at observed: CGPoint, in app: XCUIApplication) -> Bool {
        let matches = app.buttons.matching(NSPredicate(format: "label == %@", title)).allElementsBoundByIndex
            .filter { $0.frame.contains(observed) }
        guard matches.count == 1, let tab = matches.first, tab.isHittable else {
            XCTFail("The tab cannot be tapped: \(title)")
            return false
        }
        tab.tap()
        return true
    }

    /// The tab controls of `bar`: the tab bar's buttons, or the top tab bar's direct children.
    func nativeTabControls(in bar: any XCUIElementSnapshot, top: Bool) -> [any XCUIElementSnapshot]? {
        top ? bar.children : snapshotNodes(in: bar)
    }

    /// Whether the current tabs include `title`, in the bottom or the top tab bar.
    func waitForNativeTab(_ title: String, in app: XCUIApplication, timeout: TimeInterval) -> Bool {
        let shown = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard let root = try? app.snapshot(), let nodes = self.snapshotNodes(in: root) else { return false }
            let (bars, top) = self.nativeTabBars(in: nodes)
            guard bars.count == 1, let controls = self.nativeTabControls(in: bars[0], top: top) else { return false }
            return controls.contains { $0.elementType == .button && $0.label == title && ObservedScreenGeometry.usable($0.frame) }
        }, object: nil)
        return XCTWaiter.wait(for: [shown], timeout: timeout) == .completed
    }

    /// Waits for `condition`, then looks once more after the time is up. On an overloaded runner one screen query
    /// can outlast the whole wait although the screen is already right (51539296693).
    func waitThenLookAgain(timeout: TimeInterval, _ condition: @escaping () -> Bool) -> Bool {
        let reached = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: nil)
        if XCTWaiter.wait(for: [reached], timeout: timeout) == .completed { return true }
        let shown = condition()
        print("TAKUPOKE_UI_LOOK_AGAIN shown=\(shown)")
        return shown
    }

    func waitForSelectedNativeTab(_ title: String, in app: XCUIApplication, timeout: TimeInterval) -> Bool {
        waitThenLookAgain(timeout: timeout) {
            guard let root = try? app.snapshot(),
                  let nodes = self.snapshotNodes(in: root) else { return false }
            let (tabBars, top) = self.nativeTabBars(in: nodes)
            guard tabBars.count == 1, let tabBar = tabBars.first,
                  let controls = self.nativeTabControls(in: tabBar, top: top) else { return false }
            let matches = controls.filter {
                $0.elementType == .button && $0.label == title && ObservedScreenGeometry.usable($0.frame)
            }
            return matches.count == 1 && matches[0].isSelected
        }
    }

    func pressNativeTabIcon(_ title: String, in app: XCUIApplication, timeout: TimeInterval) -> Bool {
        var deadline = ProcessInfo.processInfo.systemUptime + timeout
        var foundBar = false
        let scale = UIScreen.main.scale
        var contact: CGPoint?
        var observation = "app snapshot unavailable"
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard ProcessInfo.processInfo.systemUptime < deadline else { return true }
            guard let root = try? app.snapshot(), let nodes = self.snapshotNodes(in: root) else { return false }
            guard ProcessInfo.processInfo.systemUptime < deadline else { return true }
            let (bars, top) = self.nativeTabBars(in: nodes)
            observation = "native tab bars=\(bars.count);top=\(top)"
            if bars.count > 1 { return true }
            guard let bar = bars.first, let barNodes = self.nativeTabControls(in: bar, top: top) else { return false }
            if !foundBar {
                foundBar = true
                deadline = ProcessInfo.processInfo.systemUptime + timeout
            }
            let buttons = barNodes.filter { $0.elementType == .button && ($0.identifier == title || $0.label == title) }
            observation += "; matching buttons=\(buttons.count)"
            if buttons.count > 1 { return true }
            if top, let button = buttons.first {
                // The top tab bar draws no icon image; its button is the target.
                let appFrame = ObservedScreenGeometry.windowFrame(containing: bar.frame, app: root.frame,
                    windows: nodes.filter { $0.elementType == .window }.map(\.frame), scale: scale)
                guard ObservedScreenGeometry.usable(appFrame), ObservedScreenGeometry.usable(button.frame),
                      ObservedScreenGeometry.contains(bar.frame, in: appFrame, scale: scale),
                      ObservedScreenGeometry.contains(button.frame, in: bar.frame, scale: scale),
                      button.isEnabled, ProcessInfo.processInfo.systemUptime < deadline else { return false }
                let center = CGPoint(x: button.frame.midX, y: button.frame.midY)
                print("NATIVE_TAB title=\(title);top-bar=\(bar.frame);button=\(button.frame);contact=\(center)")
                contact = center
                return true
            }
            guard let button = buttons.first, let descendants = self.snapshotNodes(in: button) else { return false }
            let icons = descendants.filter { $0.elementType == .image }
            observation += "; native images=\(icons.count)"
            if icons.count > 1 { return true }
            guard icons.count == 1 else { return false }
            // The observed icon belongs to the same current, enabled button.
            let icon = icons[0]
            let barFrame = bar.frame, buttonFrame = button.frame, iconFrame = icon.frame
            let appFrame = ObservedScreenGeometry.windowFrame(containing: barFrame, app: root.frame,
                windows: nodes.filter { $0.elementType == .window }.map(\.frame), scale: scale)
            guard ObservedScreenGeometry.usable(appFrame), ObservedScreenGeometry.usable(barFrame),
                  ObservedScreenGeometry.usable(buttonFrame), ObservedScreenGeometry.usable(iconFrame),
                  ObservedScreenGeometry.contains(barFrame, in: appFrame, scale: scale),
                  ObservedScreenGeometry.contains(buttonFrame, in: barFrame, scale: scale),
                  ObservedScreenGeometry.contains(iconFrame, in: buttonFrame, scale: scale),
                  ObservedScreenGeometry.contains(iconFrame, in: barFrame, scale: scale),
                  button.isEnabled, ProcessInfo.processInfo.systemUptime < deadline else { return false }
            let center = CGPoint(x: iconFrame.midX, y: iconFrame.midY)
            print("NATIVE_TAB title=\(title);bar=\(barFrame);button=\(buttonFrame);icon=\(iconFrame);contact=\(center)")
            contact = center
            return true
        }, object: nil)
        guard XCTWaiter.wait(for: [ready], timeout: 2 * timeout) == .completed,
              let contact, app.state == .runningForeground,
              ProcessInfo.processInfo.systemUptime <= deadline else {
            XCTFail("The current tab must have one visible, enabled native target: " + observation)
            return false
        }
        if usesElementTaps { return pressTabElement(title, at: contact, in: app) }
        // Both callers verify the selected tab after this single U63 contact.
        do {
            try NativeTestContacts.send([.init(start: contact, end: contact, duration: 0.1, pauseAfterLift: 0)],
                                        named: "Tab icon")
            return true
        } catch {
            XCTFail("Native tab icon contact failed: \(error)")
            return false
        }
    }
}
