import XCTest
import UIKit

extension ApplicationChecks {
    func testNativeLocalizedBackgroundUpdateDeliversOneAndMultipleChanges() {
        tab(ui("設定", "Settings"))
        openNotificationSettings()
        enableChangeNotifications(thumbDragDuration: noticeSwitchDragDuration)

        let title = ui("時間割変更があります", "Timetable Changes")
        let bodies = [
            ui("1件の時間割変更を確認してください。", "Check 1 timetable change."),
            ui("2件の時間割変更を確認してください。", "Check 2 timetable changes."),
        ]
        for (index, body) in bodies.enumerated() {
            let ordinal = index + 1
            let arm = app.buttons["fixture-localized-notice-arm"]
            waitForHittable(arm, timeout: 15)
            arm.tap()
            assertNoticeObservation("fixture-localized-notice-state", equals: "armed=\(ordinal)")
            XCUIDevice.shared.press(.home)
            let system = showNativeNotificationCenter(homeAlreadySent: true)
            let delivered = observeNativeNotification(title: title, body: body, in: system, timeout: 40)
            saveWarningEvidence("localized-background-notification-\(ordinal)", screenshot: delivered.image, label: delivered.label)
            app.activate()
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15))
            assertNoticeObservation("fixture-localized-background-proof",
                equals: "step=\(ordinal);background=true;executed=true;fresh=1;revision=true")
            assertNoticeObservation("fixture-localized-notice-title", equals: title)
            assertNoticeObservation("fixture-localized-notice-body", equals: body)
        }
    }

    func testNativeSettingsLanguageChangeDeliversExistingCountdownOnce() {
        tab(ui("設定", "Settings"))
        openNotificationSettings()
        enableChangeNotifications(thumbDragDuration: noticeSwitchDragDuration)
        // The app stays running so it can open its own iOS Settings page; the switch ends it.
        ensureJapaneseIsAPreferredSystemLanguage()
        selectSystemAppLanguage("English")
        app.launchArguments = ["--schedule-localized-countdown", "--observe-localized-countdown"]
        launchReady(waitForReadyMarker: false)
        confirmSwitchedNativeLocale(in: app, language: "en")
        let title = "架空の原文行事「夜間観測」"
        let observation = "fixture-localized-countdown-proof"
        let read = app.buttons["fixture-localized-countdown-read"]
        waitForHittable(read, timeout: 15)
        read.tap()
        assertNoticeObservation(observation, equals: "pending=1;delivered=0;id=true;planned=true;metadata=true;on-time=false")
        assertNoticeObservation("fixture-localized-notice-title", equals: title)
        let fireText = app.staticTexts["fixture-localized-countdown-fire"].label
        guard let fireEpoch = TimeInterval(fireText) else {
            XCTFail("The fictional fire date was never recorded")
            return
        }
        let fire = Date(timeIntervalSince1970: fireEpoch)
        let hideDiagnostics = app.buttons["fixture-localized-countdown-hide"]
        waitForHittable(hideDiagnostics, timeout: 15)
        hideDiagnostics.tap()
        XCTAssertTrue(app.staticTexts[observation].waitForNonExistence(timeout: 10))
        let countdown = visible(app.buttons["countdown-all"], navigation: "Takupoke")
        countdown.tap()
        screen("Countdown")
        let cards = app.buttons.matching(identifier: "countdown-list-card")
        let pendingCard = cards.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@",
                                                     title, "1 notification scheduled")).firstMatch
        XCTAssertTrue(pendingCard.waitForExistence(timeout: 15), app.debugDescription)
        captureWarningEvidence("localized-countdown-pending-english", anchor: visible(pendingCard, navigation: "Countdown"))

        // The app reserves catalog keys and iOS chooses the delivery language
        // (docs/notifications-background.md). With the app stopped, the iOS 27 Simulator kept the
        // English system language after the per-app switch to Japanese (probes 49539550514,
        // 49539572052 and 49539592402, 2026-12-15 user decision). Either catalog body proves one
        // on-time delivery of the existing request; two bodies would be a duplicate.
        selectSystemAppLanguage("Japanese")
        XCTAssertLessThan(Date(), fire, "Switch the per-app language while the native request is pending")
        XCTAssertEqual(app.state, .notRunning, "Leave the app stopped as iOS resolves the alert at delivery")
        let system = showNativeNotificationCenter()
        let bodies = ["カウントダウンを確認してください。", "Check the countdown."]
        let delivered = observeNativeNotification(title: title, anyOf: bodies, in: system,
            timeout: max(1, fire.timeIntervalSinceNow + 60))
        XCTAssertEqual(app.state, .notRunning)

        app.launchArguments = ["--observe-localized-countdown"]
        launchReady(waitForReadyMarker: false)
        confirmSwitchedNativeLocale(in: app, language: "ja")
        waitForHittable(read, timeout: 15)
        read.tap()
        assertNoticeObservation(observation, equals: "pending=0;delivered=1;id=true;planned=false;metadata=true;on-time=true")
        assertNoticeObservation("fixture-localized-notice-title", equals: title)
        assertNoticeObservation("fixture-localized-notice-body", anyOf: bodies)
        saveWarningEvidence("localized-countdown-delivered-japanese", screenshot: delivered.image, label: delivered.label)
    }

    private func assertNoticeObservation(_ id: String, equals value: String) {
        assertNoticeObservation(id, anyOf: [value])
    }

    private func assertNoticeObservation(_ id: String, anyOf values: [String]) {
        let element = app.staticTexts[id]
        let observed = expectation(for: NSPredicate(format: "exists == true AND label IN %@", values), evaluatedWith: element)
        XCTAssertEqual(XCTWaiter.wait(for: [observed], timeout: 30), .completed, "Unexpected observation for \(id): \(element.label)")
    }

    private var noticeSwitchDragDuration: TimeInterval? {
        if #available(iOS 27, *) { return nil }
        return 0.33
    }

    private func waitForHittable(_ button: XCUIElement, timeout: TimeInterval) {
        let active = expectation(for: NSPredicate(format: "exists == true AND hittable == true"), evaluatedWith: button)
        XCTAssertEqual(XCTWaiter.wait(for: [active], timeout: timeout), .completed)
        XCTAssertTrue(contained(button, in: app.frame))
    }

    private func showNativeNotificationCenter(homeAlreadySent: Bool = false) -> XCUIApplication {
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        if !homeAlreadySent && system.state != .runningForeground { XCUIDevice.shared.press(.home) }
        XCTAssertTrue(system.wait(for: .runningForeground, timeout: 15))
        XCTAssertTrue(usable(system.frame))
        let start = system.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.005))
        let end = system.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.68))
        start.press(forDuration: 0.1, thenDragTo: end)
        return system
    }

    private func observeNativeNotification(title: String, body: String, in system: XCUIApplication,
                                           timeout: TimeInterval) -> (image: XCUIScreenshot, label: String) {
        observeNativeNotification(title: title, anyOf: [body], in: system, timeout: timeout)
    }

    /// Exactly one notification with the title and exactly one of the candidate bodies.
    private func observeNativeNotification(title: String, anyOf candidates: [String], in system: XCUIApplication,
                                           timeout: TimeInterval) -> (image: XCUIScreenshot, label: String) {
        // A banner can disappear between separate queries; judge count and geometry
        // from one system snapshot so its removal fails the predicate, not the test.
        var captured: XCUIScreenshot?
        var shown: String?
        let visible = expectation(for: NSPredicate { _, _ in
            guard let root = try? system.snapshot(), let nodes = self.snapshotNodes(in: root) else { return false }
            let texts = nodes.filter { $0.elementType == .staticText }
            let titles = texts.filter { $0.label == title }, bodies = texts.filter { candidates.contains($0.label) }
            guard titles.count == 1 && bodies.count == 1 && [titles[0].frame, bodies[0].frame].allSatisfy({
                self.usable($0) && self.usable(root.frame)
                    && ObservedScreenGeometry.contains($0, in: root.frame, scale: UIScreen.main.scale)
            }) else { return false }
            captured = XCUIScreen.main.screenshot()
            shown = bodies[0].label
            return true
        }, evaluatedWith: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [visible], timeout: timeout), .completed,
            "The expected native notification was not uniquely visible: " + system.debugDescription)
        return (captured ?? XCUIScreen.main.screenshot(), [title, shown ?? candidates[0]].joined(separator: "\n"))
    }
}
