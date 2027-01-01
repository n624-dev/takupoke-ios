import XCTest
import UIKit
import CryptoKit

    /// The browser's close button is round. XCTest can choose the corner of its frame, which lies outside it (52294245138).
    func tapBrowserClose(_ close: XCUIElement) {
        close.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }

extension ApplicationChecks {
    func back(to title: String) {
        let old = app.navigationBars.firstMatch
        let oldTitle = old.label
        old.buttons.element(boundBy: 0).tap()
        if oldTitle != title {
            XCTAssertTrue(app.navigationBars[oldTitle].waitForNonExistence(timeout: 10), app.debugDescription)
        }
        screen(title)
    }
    func tab(_ title: String) {
        guard pressNativeTabIcon(title, in: app, timeout: 45) else { return }
        requireSelectedTab(title)
    }
    /// Opens the links in the Learning tab. They stay open there while another tab is shown.
    func openLinks() {
        let learning = ui("学習", "Learning"), links = ui("リンク", "Links")
        guard pressNativeTabIcon(learning, in: app, timeout: 45) else { return }
        guard waitForSelectedNativeTab(learning, in: app, timeout: 45) else {
            XCTFail("Native tab tap did not select the Learning tab: " + app.debugDescription)
            return
        }
        if !app.navigationBars[links].waitForExistence(timeout: 2) {
            visible(app.buttons["learning-links"], navigation: learning).tap()
        }
        screen(links)
    }
    func requireSelectedTab(_ title: String) {
        let destination = title == ui("ホーム", "Home") ? ui("たくポケ", "Takupoke") : title
        guard waitForSelectedNativeTab(title, in: app, timeout: 45) else {
            recoveryScreenshot("tab-selection-unresolved-" + title)
            XCTFail("Native tab tap did not select its current control: " + app.debugDescription)
            return
        }
        let opened = waitThenLookAgain(timeout: 10) {
            guard let root = try? self.app.snapshot(), let nodes = self.snapshotNodes(in: root) else { return false }
            let bars = nodes.filter { $0.elementType == .navigationBar && ($0.identifier == destination || $0.label == destination) }
            return bars.count == 1 && self.usable(bars[0].frame)
        }
        guard opened else {
            recoveryScreenshot("tab-navigation-unresolved-" + title)
            XCTFail("The selected tab did not open its current navigation screen: \(destination)")
            return
        }
    }
    func tap(_ title: String, searchEarlierRows: Bool = false) {
        let e = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).element(boundBy: 0)
        for _ in 0..<6 {
            let viewport = bodyViewport()
            guard usable(viewport) else { continue }
            if contained(e, in: viewport) && e.isHittable { break }
            let above = e.exists && usable(e.frame) && e.frame.minY < viewport.minY
            // A virtualized preceding row keeps its known search direction;
            // a real partial frame takes precedence over that initial hint.
            if above || (!e.exists && searchEarlierRows) { app.swipeDown() } else { app.swipeUp() }
        }
        XCTAssertTrue(e.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(contained(e, in: bodyViewport()), app.debugDescription)
        XCTAssertTrue(e.isHittable, app.debugDescription)
        e.tap()
    }
    func tapToolbar(_ title: String, bar: String) {
        let navigation = app.navigationBars[bar]
        guard navigation.waitForExistence(timeout: 10) else {
            XCTFail("Toolbar navigation bar did not appear: " + bar)
            return
        }
        let controls = navigation.buttons.matching(NSPredicate(format: "label == %@ OR identifier == %@", title, title))
        let deadline = ProcessInfo.processInfo.systemUptime + 10
        let scale = UIScreen.main.scale
        var observed: XCUIElement?
        var observation = "no matching control observation"
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard ProcessInfo.processInfo.systemUptime < deadline else { return false }
            let buttons = controls.allElementsBoundByAccessibilityElement
            observation = "matching native buttons=\(buttons.count)"
            if buttons.count > 1 { return true }
            guard let button = buttons.first, ProcessInfo.processInfo.systemUptime < deadline,
                let snapshot = try? button.snapshot(),
                snapshot.elementType == .button, (snapshot.label == title || snapshot.identifier == title),
                ProcessInfo.processInfo.systemUptime < deadline
            else { return false }
            let barFrame = navigation.frame
            let frame = snapshot.frame
            observation += ";bar=\(barFrame);button=\(frame);enabled=\(snapshot.isEnabled)"
            guard self.usable(frame), self.usable(barFrame),
                ObservedScreenGeometry.contains(frame, in: barFrame, scale: scale), snapshot.isEnabled,
                ProcessInfo.processInfo.systemUptime < deadline, button.isHittable,
                ProcessInfo.processInfo.systemUptime <= deadline
            else { return false }
            observed = button
            return true
        }, object: nil)
        guard XCTWaiter.wait(for: [ready], timeout: 10) == .completed, let button = observed else {
            XCTFail("Toolbar control has no visible hit region on \(bar): \(title);\(observation)")
            return
        }
        print("NATIVE_TOOLBAR bar=\(bar);title=\(title);\(observation)")
        button.tap()
    }
    /// The button that leaves a setup page; the last page has 「はじめる」 instead of 「次へ」.
    var setupFooterButton: NSPredicate {
        NSPredicate(format: "label IN %@", [ui("次へ", "Next"), ui("はじめる", "Get Started")])
    }
    func tapSetupNext(from title: String) {
        let navigation = app.navigationBars[title]
        let buttons = app.buttons.matching(setupFooterButton)
        guard navigation.waitForExistence(timeout: 45), buttons.count == 1 else {
            XCTFail("Setup must expose one next button on its current page")
            return
        }
        let button = buttons.element(boundBy: 0)
        let frame = button.frame
        let page = app.frame
        let bar = navigation.frame
        // The safe-area footer is outside the scrolling body. A tab bar from
        // the presenting Settings page must not clip this sheet's hit region.
        guard usable(frame), usable(page), usable(bar), page.contains(frame), frame.minY >= bar.maxY,
            button.isEnabled, button.isHittable
        else {
            XCTFail("Setup footer has no visible native hit region: " + app.debugDescription)
            return
        }
        print("SETUP_FOOTER page=\(title);button=\(frame)")
        button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
    }
    func heading(_ title: String) -> XCUIElement {
        visible(app.staticTexts[title].firstMatch)
    }
    func materialSection(_ title: String, on page: String, preserveNearbySections: Bool = false) -> XCUIElement {
        let identifiers = [
            ui("状態", "Status"): "material-state-section", ui("操作", "Actions"): "material-actions-section",
            ui("ファイル情報", "File Information"): "material-file-section",
            ui("解析結果", "Analysis Results"): "material-analysis-section",
        ]
        let matches = app.staticTexts.matching(identifier: identifiers[title]!)
        let header = matches.element(boundBy: 0)
        _ = visible(header, navigation: page, missingRowScrollFraction: preserveNearbySections ? 0.25 : nil)
        // A List can omit an offscreen header from AX until it is scrolled in.
        XCTAssertEqual(matches.count, 1, "Require the actual section header, not its row label")
        XCTAssertEqual(header.label, title)
        return header
    }
    func usable(_ frame: CGRect) -> Bool {
        ObservedScreenGeometry.usable(frame)
    }
    /// The first software keyboard of a fresh iOS 27 Simulator appeared 12-23 s after the field
    /// began editing (48941234764; later ones about 1-2 s, iOS 26 about 4 s). Tap, then wait for that
    /// keyboard before typing so XCTest does not type before the tapped field holds focus.
    /// iOS 27 Simulators can also fail the connection to the keyboard and end editing from UIKit
    /// (`_UIRemoteKeyboards _queue_failedConnection:`, 49090537886 and 2 more), or from another
    /// `_UIRemoteKeyboards` path right after showing it (49121500269 and 3 more). Only when the fixture
    /// reports one of those OS keyboard paths is the same field tapped once more (2026-12-13 and
    /// 2026-12-14 user decisions).
    func tapForKeyboard(in application: XCUIApplication? = nil, timeout: TimeInterval = 40,
                        file: StaticString = #filePath, line: UInt = #line, _ tap: () -> Void) {
        guard let target: XCUIApplication = application ?? app else {
            XCTFail("No application is available for the keyboard check", file: file, line: line)
            return
        }
        KeyboardConnectionFailures.observe()
        for attempt in 1...2 {
            let failures = KeyboardConnectionFailures.count
            tap()
            let shown = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                if KeyboardConnectionFailures.count != failures { return true }
                guard let root = try? target.snapshot(), let nodes = self.snapshotNodes(in: root) else { return false }
                let keyboards = nodes.filter { $0.elementType == .keyboard }
                return keyboards.count == 1 && self.usable(keyboards[0].frame)
            }, object: nil)
            let result = XCTWaiter.wait(for: [shown], timeout: timeout)
            guard KeyboardConnectionFailures.count == failures else {
                print("TAKUPOKE_KEYBOARD_CONNECTION_FAILED attempt=\(attempt)")
                if attempt == 1 { continue }
                XCTFail("The OS keyboard ended editing again after one more tap", file: file, line: line)
                return
            }
            XCTAssertEqual(result, .completed, "The software keyboard did not appear for the tapped field",
                           file: file, line: line)
            return
        }
    }
    var contentViewport: CGRect {
        contentViewport(navigation: nil)
    }
    private func observedKeyboardFrames() -> [CGRect] {
        let keyboards = app.keyboards.allElementsBoundByAccessibilityElement
        XCTAssertLessThanOrEqual(keyboards.count, 1, "Keyboard geometry must be unique")
        if keyboards.isEmpty { return [] }
        guard keyboards.count == 1 else { return [.null] }
        let frame = keyboards[0].frame
        if !usable(frame) { print("UI_VIEWPORT keyboard-frame-unavailable") }
        return [frame]
    }
    func contentViewport(navigation: String?, requiresKeyboard: Bool = false) -> CGRect {
        let bar = navigation.map { app.navigationBars[$0] } ?? app.navigationBars.firstMatch
        let navigationFrame = bar.frame
        let frame = ObservedScreenGeometry.windowFrame(containing: navigationFrame, app: app.frame,
            windows: app.windows.allElementsBoundByAccessibilityElement.map(\.frame), scale: UIScreen.main.scale)
        let tab = app.tabBars.firstMatch
        let tabFrame = tab.exists ? tab.frame : nil
        return ObservedScreenGeometry.bodyViewport(app: frame, navigation: navigationFrame, tab: tabFrame,
                                                   keyboards: observedKeyboardFrames(), footers: [],
                                                   requiresKeyboard: requiresKeyboard)
    }
    /// Print the observed inputs of the body viewport when it cannot be resolved (iPadOS 27.2
    /// windowed iPhone apps, 48018339785). Frames only; no labels or values.
    func printViewportInputs(_ reason: String) {
        guard let root = try? app.snapshot(), let nodes = snapshotNodes(in: root) else {
            print("TAKUPOKE_VIEWPORT_INPUTS reason=\(reason) snapshot=unavailable")
            return
        }
        func frames(_ type: XCUIElement.ElementType) -> String {
            nodes.filter { $0.elementType == type }.map { "\($0.frame)" }.joined(separator: " ")
        }
        print("TAKUPOKE_VIEWPORT_INPUTS reason=\(reason) app=\(root.frame) windows=[\(frames(.window))] "
              + "navigationBars=[\(frames(.navigationBar))] tabBars=[\(frames(.tabBar))] "
              + "keyboards=[\(frames(.keyboard))] screen=\(UIScreen.main.bounds)")
    }
    func contained(_ element: XCUIElement, in viewport: CGRect) -> Bool {
        guard element.exists else { return false }
        let frame = element.frame
        return usable(frame) && usable(viewport)
            && ObservedScreenGeometry.contains(frame, in: viewport, scale: UIScreen.main.scale)
    }
    func bodyViewport(navigation: String? = nil, requiresKeyboard: Bool = false) -> CGRect {
        let frame = contentViewport(navigation: navigation, requiresKeyboard: requiresKeyboard)
        guard usable(frame) else { return .null }
        // These helpers search scrolling content. The separate tapSetupNext
        // observes and operates the footer without using the body viewport.
        return ObservedScreenGeometry.excludingFooter(observedSetupFooterFrame(), from: frame)
    }
    private func observedSetupFooterFrame() -> CGRect? {
        let footers = app.buttons.matching(setupFooterButton)
            .allElementsBoundByIndex
        XCTAssertLessThanOrEqual(footers.count, 1, "Setup footer geometry must be unique")
        guard !footers.isEmpty else { return nil }
        guard footers.count == 1 else { return .null }
        let frame = footers[0].frame
        // A visible footer obscures the body even when it cannot be tapped.
        // Query interactive hittability only when actually operating a control.
        return usable(frame) ? frame : .null
    }
    func observeVisibleTarget(matching: (any XCUIElementSnapshot) -> Bool,
                              navigation: String?, requiresKeyboard: Bool, includingFooter: Bool = true)
        -> (app: CGRect, viewport: CGRect, target: (any XCUIElementSnapshot)?)? {
        guard let root = try? app.snapshot(), let nodes = snapshotNodes(in: root) else { return nil }
        let bars = nodes.filter { node in
            node.elementType == .navigationBar && (navigation.map { node.identifier == $0 || node.label == $0 } ?? true)
        }
        guard let bar = bars.first, navigation == nil || bars.count == 1 else { return nil }
        let targets = nodes.filter(matching)
        let footers = [ui("次へ", "Next"), ui("はじめる", "Get Started")]
        guard targets.count <= 1 else {
            XCTFail("Expected one matching control in the current accessibility hierarchy")
            return nil
        }
        let window = ObservedScreenGeometry.windowFrame(containing: bar.frame, app: root.frame,
            windows: nodes.filter { $0.elementType == .window }.map(\.frame), scale: UIScreen.main.scale)
        let viewport = ObservedScreenGeometry.bodyViewport(
            app: window, navigation: bar.frame, tab: nodes.first { $0.elementType == .tabBar }?.frame,
            keyboards: nodes.filter { $0.elementType == .keyboard }.map(\.frame),
            footers: includingFooter ? nodes.filter { $0.elementType == .button && footers.contains($0.label) }.map(\.frame) : [],
            requiresKeyboard: requiresKeyboard
        )
        return (root.frame, viewport, targets.first)
    }
    func visible(_ e: XCUIElement, navigation: String? = nil, searchEarlierRows: Bool = false,
                 scrollLabels: XCUIElementQuery? = nil, allowPartiallyVisibleScrollLabels: Bool = false,
                 shortenedScrollLabel: String? = nil,
                 requiresKeyboard: Bool = false, missingRowScrollFraction: CGFloat? = nil,
                 matchingSnapshot: ((any XCUIElementSnapshot) -> Bool)? = nil) -> XCUIElement {
        typealias Observation = (app: CGRect?, viewport: CGRect, target: CGRect?)
        func observe() -> Observation {
            if let matchingSnapshot {
                // A lazy List may omit the target entirely. Treat its absence as
                // a search state without resolving a missing XCUIElement.
                guard let observed = observeVisibleTarget(matching: matchingSnapshot, navigation: navigation,
                                                          requiresKeyboard: requiresKeyboard) else {
                    return (nil, .null, CGRect.null)
                }
                return (observed.app, observed.viewport, observed.target?.frame ?? .null)
            }
            return (nil, bodyViewport(navigation: navigation, requiresKeyboard: requiresKeyboard), nil)
        }
        func isContained(_ observation: Observation) -> Bool {
            if let frame = observation.target {
                return ObservedScreenGeometry.contains(frame, in: observation.viewport, scale: UIScreen.main.scale)
            }
            return contained(e, in: observation.viewport)
        }
        for _ in 0..<6 {
            let initial = observe()
            if isContained(initial) { return e }
            // Do not drag against a navigation transition or a returning
            // scroll bounce. Strict full containment still decides success.
            let deadline = ProcessInfo.processInfo.systemUptime + 2
            let settled = XCTNSPredicateExpectation(
                predicate: NSPredicate { _, _ in
                    guard matchingSnapshot == nil || ProcessInfo.processInfo.systemUptime < deadline else { return false }
                    let contained = isContained(observe())
                    return contained && (matchingSnapshot == nil || ProcessInfo.processInfo.systemUptime <= deadline)
                }, object: matchingSnapshot == nil ? app : nil)
            if XCTWaiter.wait(for: [settled], timeout: 2) == .completed { return e }
            let observed = observe()
            if matchingSnapshot != nil && isContained(observed) { continue }
            let current = observed.viewport
            guard usable(current) else {
                print("UI_VISIBLE unresolved-viewport;navigation=\(navigation ?? "current")")
                continue
            }
            let frame = observed.target ?? (e.exists ? e.frame : .null)
            print("UI_VISIBLE frame=\(frame);viewport=\(current);navigation=\(navigation ?? "current")")
            if let fraction = missingRowScrollFraction, !usable(frame) {
                // A lazy List can omit an offscreen row. Keep successive
                // viewports overlapping until its frame can guide the drag.
                let appFrame = observed.app ?? app.frame
                let origin = app.coordinate(withNormalizedOffset: .zero)
                let start = origin.withOffset(CGVector(dx: current.midX - appFrame.minX, dy: current.midY - appFrame.minY))
                let distance = current.height * fraction
                let end = start.withOffset(CGVector(dx: 0, dy: searchEarlierRows ? distance : -distance))
                start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0)
                continue
            }
            var boundedDrag = ObservedScreenGeometry.scrollDrag(for: frame, in: current)
            if matchingSnapshot != nil && boundedDrag == nil {
                // Even when the target is virtualized, start and end in the
                // currently observed content above the keyboard or footer.
                let earlier = usable(frame) ? frame.minY < current.minY : searchEarlierRows
                let offset = (earlier ? 1 : -1) * current.height / 4
                let start = CGPoint(x: current.midX, y: current.midY)
                boundedDrag = (start, CGPoint(x: start.x, y: start.y + offset))
            }
            if let drag = boundedDrag {
                var points = drag
                if let scrollLabels {
                    // The center of the viewport can be an input or a control.
                    // Start on a visible list label with room for the same vertical drag.
                    let offset = drag.end.y - drag.start.y
                    var anchoredDrag: (start: CGPoint, end: CGPoint)?
                    var shorterDrag: (start: CGPoint, end: CGPoint)?
                    for label in scrollLabels.allElementsBoundByAccessibilityElement {
                        let bounds = label.frame
                        if allowPartiallyVisibleScrollLabels,
                           let start = ObservedScreenGeometry.visibleScrollStart(for: bounds, in: current, offset: offset),
                           label.isHittable {
                            anchoredDrag = (start, CGPoint(x: start.x, y: start.y + offset))
                            break
                        }
                        let center = CGPoint(x: bounds.midX, y: bounds.midY)
                        let end = CGPoint(x: center.x, y: center.y + offset)
                        if ObservedScreenGeometry.contains(bounds, in: current, scale: UIScreen.main.scale),
                           current.contains(end), label.isHittable {
                            anchoredDrag = (center, end)
                            break
                        }
                        // A target showing only a sliver at the bottom cannot start a drag either (51232952386).
                        if let shortenedScrollLabel, frame.minY >= current.minY, frame.maxY > current.maxY,
                           !ObservedScreenGeometry.contains(bounds, in: current, scale: UIScreen.main.scale),
                           label.elementType == .staticText, label.label == shortenedScrollLabel,
                           let candidate = ObservedScreenGeometry.shortenedUpwardScrollDrag(from: bounds, in: current, offset: offset),
                           label.isHittable {
                            shorterDrag = candidate
                        }
                    }
                    guard let selected = anchoredDrag ?? shorterDrag else {
                        XCTFail("No visible list label with room for the vertical drag")
                        return e
                    }
                    points = selected
                    print("UI_VISIBLE anchor-start=\(points.start);anchor-end=\(points.end)")
                }
                let origin = app.coordinate(withNormalizedOffset: .zero)
                let appFrame = observed.app ?? app.frame
                let start = origin.withOffset(CGVector(dx: points.start.x - appFrame.minX, dy: points.start.y - appFrame.minY))
                let end = origin.withOffset(CGVector(dx: points.end.x - appFrame.minX, dy: points.end.y - appFrame.minY))
                start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0)
            } else if (usable(frame) && frame.minY < current.minY) || (!usable(frame) && searchEarlierRows) {
                app.swipeDown()
            } else { app.swipeUp() }
        }
        let final = observe()
        let frame = final.target ?? (e.exists ? e.frame : .null)
        print(
            "UI_VISIBLE final-frame=\(frame);viewport=\(final.viewport);navigation=\(navigation ?? "current")"
        )
        if !isContained(final) { printViewportInputs("visible") }
        XCTAssertTrue(isContained(final), matchingSnapshot == nil
            ? "Element remains outside the visible content: " + app.debugDescription
            : "Element remains outside the observed visible content")
        return e
    }
    func tapNativeSwitch(_ row: XCUIElement, navigation: String? = nil, dragThumb: Bool = false,
                         thumbDragDuration: TimeInterval? = nil,
                         matchingSnapshot: ((any XCUIElementSnapshot) -> Bool)? = nil) {
        _ = visible(row, navigation: navigation, matchingSnapshot: matchingSnapshot)
        // Observe the surrounding layout before retaining a native identity.
        // Revalidate every safety condition inside the original native deadline.
        var captured: (control: XCUIElement, outer: CGRect, frame: CGRect, state: String, rowState: String)?
        var ambiguous = false
        let deadline = ProcessInfo.processInfo.systemUptime + 45
        func withinSwitchDeadline() -> Bool {
            matchingSnapshot == nil || ProcessInfo.processInfo.systemUptime <= deadline
        }
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let outer: CGRect, rowState: String
            if let matchingSnapshot {
                guard withinSwitchDeadline(),
                      let screen = self.observeVisibleTarget(matching: matchingSnapshot, navigation: navigation,
                                                             requiresKeyboard: false, includingFooter: false),
                      let target = screen.target,
                      self.usable(screen.app), self.usable(target.frame), screen.app.contains(target.frame),
                      screen.viewport.contains(target.frame), target.isEnabled,
                      let value = target.value as? String, ["0", "1"].contains(value),
                      withinSwitchDeadline(), row.isHittable else { return false }
                outer = target.frame
                rowState = value
            } else {
                let page = self.app.frame
                outer = row.frame
                guard self.usable(page), self.usable(outer), page.contains(outer),
                      self.contentViewport(navigation: navigation).contains(outer),
                      row.isEnabled, row.isHittable,
                      let value = row.value as? String, ["0", "1"].contains(value) else { return false }
                rowState = value
            }
            guard withinSwitchDeadline() else { return false }
            let current = row.descendants(matching: .switch).allElementsBoundByAccessibilityElement
            if current.count > 1 { ambiguous = true; return true }
            // Read this exact child's geometry, state and availability in one AX
            // snapshot. Keep hittability live on the same element used for input.
            guard withinSwitchDeadline(), let control = current.first, let observed = try? control.snapshot(),
                  observed.elementType == .switch else { return false }
            let frame = observed.frame
            guard withinSwitchDeadline(), self.usable(frame), outer.contains(frame), observed.isEnabled,
                  let state = observed.value as? String, ["0", "1"].contains(state),
                  rowState == state, control.isHittable else { return false }
            guard withinSwitchDeadline() else { return false }
            captured = (control, outer, frame, state, rowState)
            return true
        }, object: matchingSnapshot == nil ? app : nil)
        let outcome = XCTWaiter.wait(for: [ready], timeout: 45)
        guard outcome == .completed, !ambiguous, let proof = captured else {
            XCTFail("The row must expose one operable, fully visible native switch with matching state within 45 seconds")
            return
        }
        let control = proof.control, outer = proof.outer, frame = proof.frame
        let state = proof.state, rowState = proof.rowState
        let point = CGPoint(x: frame.minX + frame.width * (state == "0" ? 0.25 : 0.75), y: frame.midY)
        let gesture = thumbDragDuration.map { "timed-thumb-drag-\($0)" }
            ?? (dragThumb ? "thumb-drag" : "short-contact-50ms")
        print(
            "NATIVE_SWITCH row=\(outer);control=\(frame);observedPoint=\(point);rowState=\(rowState);controlState=\(state);target=native-element;method=\(gesture)"
        )
        if let thumbDragDuration {
            // Preserve the observed switch and move its thumb once at explicit times.
            let stop = CGPoint(x: frame.minX + frame.width * (state == "0" ? 0.75 : 0.25), y: frame.midY)
            do {
                try NativeTestContacts.send([.init(start: point, end: stop, duration: thumbDragDuration, pauseAfterLift: 0)],
                                            named: "Native switch thumb drag")
            } catch {
                XCTFail("Native switch thumb drag failed: \(error)")
            }
            return
        }
        if dragThumb {
            // Move the observed thumb once across this switch. The native pan
            // recognizer can commit even when the simulator coalesces touch times.
            let start = control.coordinate(withNormalizedOffset: CGVector(dx: state == "0" ? 0.25 : 0.75, dy: 0.5))
            let finish = control.coordinate(withNormalizedOffset: CGVector(dx: state == "0" ? 0.75 : 0.25, dy: 0.5))
            start.press(forDuration: 0.05, thenDragTo: finish, withVelocity: .slow, thenHoldForDuration: 0)
            return
        }
        // N239: the normal tap delivered only 5.58ms after relaunch, while
        // successful contacts took 73-85ms. Request one short 50ms contact;
        // do not restore N212's cancelled 100ms hold or resend input.
        // The caller must still verify actual UI and saved values within 45 seconds.
        control.coordinate(withNormalizedOffset: CGVector(
            dx: state == "0" ? 0.25 : 0.75, dy: 0.5)).press(forDuration: 0.05)
    }
}

/// Counts the fixture's report of editing ended by the OS keyboard (Darwin notification, no payload).
enum KeyboardConnectionFailures {
    nonisolated(unsafe) private static var observed = 0
    private static let lock = NSLock()
    nonisolated(unsafe) private static var installed = false
    private final class Token {}
    private static let token = Token()

    static var count: Int { lock.withLock { observed } }

    static func observe() {
        let install = lock.withLock { () -> Bool in
            guard !installed else { return false }
            installed = true
            return true
        }
        guard install, let center = CFNotificationCenterGetDarwinNotifyCenter() else { return }
        CFNotificationCenterAddObserver(center, Unmanaged.passUnretained(token).toOpaque(), { _, _, _, _, _ in
            KeyboardConnectionFailures.lock.withLock { KeyboardConnectionFailures.observed += 1 }
        }, "jp.n624.takupoke.ci.keyboard-connection-failed" as CFString, nil, .deliverImmediately)
    }
}
