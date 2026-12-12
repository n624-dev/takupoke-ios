import XCTest
import UIKit
import CryptoKit

extension ApplicationChecks {
    func testCountdownDeleteWriteFailureKeepsDetailAndCanRetry() {
        let home = ui("たくポケ", "Takupoke"), detail = ui("予定の詳細", "Event Details")
        let cards = app.buttons.matching(identifier: "countdown-home-card")
        let target = cards.matching(NSPredicate(format: "label CONTAINS %@", "架空の削除対象")).firstMatch
        let other = cards.matching(NSPredicate(format: "label CONTAINS %@", "架空の別の予定")).firstMatch
        let warning = app.staticTexts[ui("予定を削除できませんでした。前の設定を保持しています。", "Unable to delete the event. Your previous settings were kept.")]

        func confirmDeletion(capture: Bool = false) -> Bool {
            let row = visible(app.buttons["countdown-delete"], navigation: detail)
            guard row.isEnabled && row.isHittable else {
                XCTFail("Delete row was not tappable. " + app.debugDescription)
                return false
            }
            row.tap()
            let confirmation = app.buttons.matching(NSPredicate(format: "label == %@ AND identifier != %@",
                ui("削除", "Delete"), "countdown-delete"))
            var observed: XCUIElement?
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                let buttons = confirmation.allElementsBoundByAccessibilityElement
                guard buttons.count == 1, let button = buttons.first, button.isEnabled, button.isHittable else { return false }
                observed = button
                return true
            }, object: app)
            guard XCTWaiter.wait(for: [ready], timeout: 10) == .completed, let observed else {
                XCTFail("Delete confirmation was not uniquely tappable. " + app.debugDescription)
                return false
            }
            if capture {
                let title = app.staticTexts[ui("この予定を削除しますか？", "Delete This Event?")]
                XCTAssertTrue(title.waitForExistence(timeout: 10), app.debugDescription)
                captureWarningEvidence("countdown-delete-confirmation", anchor: title, viewport: app.frame)
            }
            observed.tap()
            return true
        }

        screen(home)
        let selected = visible(target, navigation: home)
        XCTAssertTrue(selected.isEnabled && selected.isHittable, app.debugDescription)
        selected.tap()
        screen(detail)
        guard confirmDeletion(capture: true) else { return }
        XCTAssertTrue(warning.waitForExistence(timeout: 10), app.debugDescription)
        screen(detail)
        captureWarningEvidence("countdown-delete-write-failed", anchor: visible(warning, navigation: detail,
            searchEarlierRows: true))

        guard confirmDeletion() else { return }
        XCTAssertTrue(app.navigationBars[detail].waitForNonExistence(timeout: 10), app.debugDescription)
        screen(home)
        XCTAssertTrue(visible(other, navigation: home).exists)
        XCTAssertFalse(target.exists, app.debugDescription)
        captureWarningEvidence("countdown-delete-recovered", anchor: other)

        app.launchArguments.removeAll { $0 == "--reset-fixture" || $0 == "--countdown-delete-write-failure" }
        launchReady()
        screen(home)
        let management = visible(app.buttons["countdown-all"], navigation: home)
        XCTAssertTrue(management.isEnabled && management.isHittable, app.debugDescription)
        management.tap()
        screen(ui("カウントダウン", "Countdown"))
        let saved = app.buttons.matching(identifier: "countdown-list-card")
        XCTAssertEqual(saved.count, 1, app.debugDescription)
        let remaining = saved.matching(NSPredicate(format: "label CONTAINS %@", "架空の別の予定")).firstMatch
        XCTAssertTrue(remaining.exists)
        captureWarningEvidence("countdown-delete-recovered-after-relaunch", anchor: visible(remaining, navigation: ui("カウントダウン", "Countdown")))
    }

    func testCountdownNotificationRouteOpensCurrentDetailAndMissingTargetList() {
        let missingMessage = ui("通知の対象は変更または削除されています。現在の予定を表示しています。", "This notification’s event changed or was deleted. Showing current events.")
        let countdown = ui("カウントダウン", "Countdown")
        let management = app.navigationBars[countdown]
        let closeManagement = management.buttons[ui("閉じる", "Close")]
        func managementViewport() -> CGRect {
            guard closeManagement.exists, closeManagement.isHittable else { return .null }
            let bar = management.frame
            let window = ObservedScreenGeometry.windowFrame(containing: bar, app: app.frame,
                windows: app.windows.allElementsBoundByAccessibilityElement.map(\.frame), scale: UIScreen.main.scale)
            // The notice sits in the modal's bottom safe-area inset. The
            // presenting screen's tab bar does not cover the modal.
            return ObservedScreenGeometry.bodyViewport(app: window, navigation: bar, tab: nil,
                                                        keyboards: [], footers: [])
        }
        tab(ui("設定", "Settings"))
        tap(countdown)
        screen(countdown)
        XCTAssertTrue(app.staticTexts["架空の通知予定"].waitForExistence(timeout:10),app.debugDescription)
        tab(ui("ホーム", "Home"))
        let existing = app.buttons["fixture-countdown-route-existing"], missing = app.buttons["fixture-countdown-route-missing"]
        XCTAssertTrue(existing.waitForExistence(timeout:10))
        XCTAssertTrue(existing.isHittable)
        existing.tap()
        let detail = app.navigationBars[ui("予定の詳細", "Event Details")]
        guard detail.waitForExistence(timeout:10) else {
            XCTFail("Countdown destination did not open. Application state: \(app.state).\n\(app.debugDescription)")
            return
        }
        let close = detail.buttons[ui("閉じる", "Close")]
        XCTAssertTrue(app.staticTexts[ui("開始日", "Start Date")].waitForExistence(timeout:10),app.debugDescription)
        XCTAssertTrue(app.staticTexts["架空の通知予定"].exists)
        XCTAssertTrue(close.isHittable)
        close.tap()
        XCTAssertTrue(close.waitForNonExistence(timeout:10))
        screen(ui("たくポケ", "Takupoke"))

        XCTAssertTrue(missing.waitForExistence(timeout:10))
        XCTAssertTrue(missing.isHittable)
        missing.tap()
        let missingNotice = app.staticTexts[missingMessage]
        XCTAssertTrue(missingNotice.waitForExistence(timeout:10),app.debugDescription)
        captureWarningEvidence("countdown-notification-target-missing", anchor: missingNotice,
                               viewport: managementViewport())
        XCTAssertTrue(management.exists)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format:"identifier == %@ AND label CONTAINS %@",
            "countdown-list-card","架空の通知予定")).firstMatch.exists)
        XCTAssertTrue(closeManagement.isHittable)
        closeManagement.tap()
        XCTAssertTrue(closeManagement.waitForNonExistence(timeout:10))
        screen(ui("たくポケ", "Takupoke"))
        XCTAssertEqual(app.state,.runningForeground)

        app.launchArguments.removeAll { $0 == "--reset-fixture" }
        app.launchArguments.append("--countdown-notification-route-unreadable")
        launchReady()
        screen(ui("たくポケ", "Takupoke"))
        XCTAssertTrue(existing.waitForExistence(timeout:10) && existing.isHittable, app.debugDescription)
        existing.tap()
        screen(ui("カウントダウン", "Countdown"))
        let warning = ui("保存したカウントダウンを読み込めません。端末内の登録は保持しています。", "Unable to load saved countdowns. Your countdowns are still on this device.")
        XCTAssertTrue(app.staticTexts[warning].waitForExistence(timeout:10), app.debugDescription)
        XCTAssertTrue(app.buttons[ui("読み込みを再試行", "Retry Loading")].exists, app.debugDescription)
        XCTAssertFalse(app.staticTexts[missingMessage].exists, app.debugDescription)
        captureWarningEvidence("countdown-notification-storage-unreadable", anchor: app.staticTexts[warning],
                               viewport: managementViewport())
        XCTAssertTrue(closeManagement.isHittable, app.debugDescription)
        closeManagement.tap()
        XCTAssertTrue(closeManagement.waitForNonExistence(timeout:10), app.debugDescription)
        screen(ui("たくポケ", "Takupoke"))
    }

    func testSchoolCountdownReservesBothLaterPeriodsWhileCurrentPeriodIsDisplayed() {
        let settings = ui("カウントダウン", "Countdown"), editor = ui("試験の自動表示", "Exam Countdown")
        tab(ui("設定", "Settings"))
        tap(settings)
        screen(settings)
        let automatic = visible(app.buttons["countdown-automatic"], navigation: settings)
        XCTAssertTrue(automatic.isHittable, app.debugDescription)
        automatic.tap()
        screen(editor)
        let control = visible(app.switches[ui("通知を予約", "Schedule Notifications")], navigation: editor)
        XCTAssertEqual(control.value as? String, "0")
        tapNativeSwitch(control, navigation: editor, thumbDragDuration:0.33)
        let active = expectation(for: NSPredicate(format: "value == '1'"), evaluatedWith: control)
        XCTAssertEqual(XCTWaiter.wait(for: [active], timeout: 15), .completed, app.debugDescription)
        tapToolbar("countdown-save", bar: editor)

        let allowed = NSPredicate(format: "label BEGINSWITH[c] %@ OR label == %@ OR label == %@ OR label == %@",
                                  "Allow", "許可", "許可する", "通知を許可")
        let status = app.staticTexts["fixture-countdown-reservation-status"]
        var allowedOnce = false
        let ready = expectation(for: NSPredicate { _, _ in
            if !allowedOnce, let button = self.permissionAllowButton(allowed) {
                allowedOnce = true
                button.tap()
                return false
            }
            return status.exists && status.label == self.ui("これからの通知日時はありません。", "There are no upcoming notification times.")
        }, evaluatedWith: app)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 45), .completed, app.debugDescription)
        screen(settings)
        let cards = app.buttons.matching(identifier: "countdown-list-card")
        let current = cards.matching(NSPredicate(format: "label CONTAINS %@", "架空の試験期間A")).firstMatch
        XCTAssertTrue(current.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertEqual(cards.count, 1, app.debugDescription)

        let verify = app.buttons["学校全体の予約を照合"]
        XCTAssertTrue(verify.waitForExistence(timeout: 10) && verify.isHittable, app.debugDescription)
        verify.tap()
        let observed = app.staticTexts["fixture-school-countdown-pending"]
        let reserved = expectation(for: NSPredicate(format: "label == %@", "実予約4件／日時と対象true"), evaluatedWith: observed)
        XCTAssertEqual(XCTWaiter.wait(for: [reserved], timeout: 15), .completed, app.debugDescription)
    }

    func testCountdownCorruptStorageAllowsConfirmedRecoveryAndNewRegistration() {
        let management = ui("カウントダウン", "Countdown")
        let warning = ui("保存したカウントダウンを読み込めません。端末内の登録は保持しています。", "Unable to load saved countdowns. Your countdowns are still on this device.")
        let added = app.buttons["countdown-add"]
        func tapDialog(_ button: XCUIElement) {
            let ready = XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in
                button.exists && button.isEnabled && button.isHittable
            },object:nil)
            guard XCTWaiter.wait(for:[ready],timeout:10) == .completed else {
                XCTFail("Dialog button never became tappable: \(button)\n\(app.debugDescription)")
                return
            }
            button.tap()
        }
        func openCountdown() {
            tab(ui("設定", "Settings"))
            tap(management)
            screen(management)
        }

        openCountdown()
        XCTAssertTrue(app.staticTexts[warning].waitForExistence(timeout:10), app.debugDescription)
        XCTAssertTrue(added.exists)
        XCTAssertFalse(added.isEnabled)
        XCTAssertFalse(app.buttons["countdown-automatic"].exists)
        captureWarningEvidence("countdown-storage-corrupt", anchor: app.staticTexts[warning])
        tap(ui("読み込みを再試行", "Retry Loading"))
        XCTAssertTrue(app.staticTexts[warning].exists)
        XCTAssertFalse(added.isEnabled)

        let stopNoticesTitle = ui("予約済み通知を取り消す", "Cancel Scheduled Notifications")
        let stopNotices = visible(app.buttons[stopNoticesTitle], navigation: management,
                                  matchingSnapshot: { $0.elementType == .button && $0.label == stopNoticesTitle })
        XCTAssertTrue(stopNotices.isHittable)
        stopNotices.tap()
        let stop = app.buttons[ui("通知を取り消す", "Cancel Notifications")]
        XCTAssertTrue(stop.waitForExistence(timeout: 10), app.debugDescription)
        let stopTitle = app.staticTexts[ui("予約済み通知を取り消しますか？", "Cancel Scheduled Notifications?")]
        XCTAssertTrue(stopTitle.exists, app.debugDescription)
        XCTAssertTrue(app.staticTexts[ui("カウントダウンの予約済み通知を取り消します。元のファイルは保持します。", "Scheduled countdown notifications will be canceled. The original file will be kept.")].exists,
                      app.debugDescription)
        captureWarningEvidence("countdown-storage-stop-notices-confirmation", anchor: stopTitle, viewport: app.frame)
        tapDialog(stop)
        let stopped = app.staticTexts[ui("予約済みのカウントダウン通知を取り消しました。元のファイルは保持しています。", "Scheduled Countdown notifications were canceled. The original file was kept.")]
        XCTAssertTrue(stopped.waitForExistence(timeout:10), app.debugDescription)
        XCTAssertFalse(added.isEnabled)
        captureWarningEvidence("countdown-storage-notices-stopped", anchor: stopped)
        tap(ui("読み込みを再試行", "Retry Loading"))
        XCTAssertTrue(app.staticTexts[warning].waitForExistence(timeout:10), app.debugDescription)
        tap(ui("元のファイルを保全して初期化", "Keep Original File and Reset"))
        let confirmation = app.alerts[ui("カウントダウンを初期化しますか？", "Reset Countdown?")]
        XCTAssertTrue(confirmation.waitForExistence(timeout:10),app.debugDescription)
        let resetText = ui("元のファイルを端末内に保全し、空の一覧から再開します。予約済みのカウントダウン通知を確認し、確認できた予約を取り消します。",
                           "The original file is kept on this device and you start with an empty list. Scheduled countdown notifications are checked, and any that can be confirmed are canceled.")
        let resetMessage = confirmation.staticTexts.matching(NSPredicate(format: "label == %@", resetText)).element
        XCTAssertTrue(resetMessage.exists && confirmation.buttons[ui("初期化", "Reset")].exists, app.debugDescription)
        captureWarningEvidence("countdown-storage-reset-confirmation", anchor: resetMessage, viewport: app.frame)
        tapDialog(confirmation.buttons[ui("キャンセル", "Cancel")])
        XCTAssertTrue(app.staticTexts[warning].exists)
        XCTAssertFalse(added.isEnabled)
        tap(ui("元のファイルを保全して初期化", "Keep Original File and Reset"))
        XCTAssertTrue(confirmation.waitForExistence(timeout:10),app.debugDescription)
        tapDialog(confirmation.buttons[ui("初期化", "Reset")])
        let completed = app.staticTexts[ui("元のファイルを保全して、カウントダウンを初期化しました。", "Countdowns were reset and the original file was preserved.")]
        XCTAssertTrue(completed.waitForExistence(timeout:10), app.debugDescription)
        XCTAssertTrue(added.isEnabled)
        captureWarningEvidence("countdown-storage-reset-completed", anchor: completed)

        tapToolbar("countdown-add",bar:management)
        tapDialog(app.buttons[ui("自分で入力", "Enter Manually")])
        let name = app.textFields["countdown-name"]
        XCTAssertTrue(name.waitForExistence(timeout:10), app.debugDescription)
        name.tap()
        waitForKeyboard()
        name.typeText("Fictional Recovery")
        // typeText can return before the app has applied every key; wait for the exact value.
        let typed = expectation(for: NSPredicate(format: "value == %@", "Fictional Recovery"), evaluatedWith: name)
        XCTAssertEqual(XCTWaiter.wait(for: [typed], timeout: 10), .completed)
        XCTAssertEqual(name.value as? String,"Fictional Recovery")
        tapToolbar("countdown-save",bar:ui("カウントダウンを設定", "Set Up Countdown"))
        XCTAssertTrue(app.staticTexts["Fictional Recovery"].waitForExistence(timeout:10), app.debugDescription)

        app.terminate()
        app.launchArguments.removeAll { $0 == "--reset-fixture" || $0 == "--countdown-storage-corrupt" }
        launchReady()
        openCountdown()
        XCTAssertTrue(app.staticTexts["Fictional Recovery"].waitForExistence(timeout:10), app.debugDescription)
        XCTAssertFalse(app.staticTexts[warning].exists)
        captureWarningEvidence("countdown-storage-recovered", anchor: app.staticTexts["Fictional Recovery"])
    }

    func nativeNotificationPermissionAlerts(in system: XCUIApplication) -> XCUIElementQuery {
        // The SpringBoard prompt can use the device's app display name
        // independently of the application's currently selected language.
        system.alerts.matching(NSPredicate(
            format: "(label CONTAINS %@ OR label CONTAINS %@) AND (label CONTAINS[c] %@ OR label CONTAINS %@)",
            "Takupoke", "たくポケ", "notification", "通知"))
    }

    private func permissionAllowButton(_ allowPredicate: NSPredicate) -> XCUIElement? {
        // Resolve the actual system surface afresh; never retain an element
        // belonging to a previous permission alert or accessibility server.
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let current = nativeNotificationPermissionAlerts(in: system).allElementsBoundByIndex
        guard current.count == 1 else { return nil }
        let allow = current[0].buttons.matching(allowPredicate).allElementsBoundByIndex
        guard allow.count == 1 else { return nil }
        let button = allow[0]
        guard usable(button.frame), current[0].frame.contains(button.frame),
            button.isEnabled, button.isHittable else { return nil }
        return button
    }
    func openNotificationSettings() {
        let row = visible(app.buttons[ui("通知", "Notifications")].firstMatch, navigation: ui("設定", "Settings"))
        XCTAssertTrue(row.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(row.isEnabled, app.debugDescription)
        let bounds = row.frame
        XCTAssertTrue(
            bounds.width > 0 && bounds.height > 0 && bounds.minY >= app.navigationBars.firstMatch.frame.maxY
                && bounds.maxY <= app.tabBars.firstMatch.frame.minY, app.debugDescription)
        // iOS 27 can report a fully visible SwiftUI navigation row as
        // non-hittable. Exercise its actual visible label, then require navigation.
        let label = row.staticTexts[ui("通知", "Notifications")]
        guard label.exists, usable(label.frame), bounds.contains(label.frame) else {
            XCTFail("Notification navigation row has no visible label")
            return
        }
        print("NOTIFICATION_ROW row=\(bounds);label=\(label.frame);method=native-label-brief-contact;duration=0.1")
        // N48/U75: keep one contact at the observed label center, bound to
        // its native element, as with the existing tab and switch controls.
        label.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1)
        screen(ui("通知", "Notifications"))
    }
    func enableChangeNotifications(thumbDragDuration: TimeInterval? = nil) {
        screen(ui("通知", "Notifications"))
        let toggle = app.switches[ui("時間割変更", "Timetable Changes")]
        _ = visible(toggle)
        let touch = app.buttons["fixture-notification-permission-touch"]
        XCTAssertTrue(touch.waitForExistence(timeout: 45), app.debugDescription)
        let touchFrame = touch.frame
        guard usable(touchFrame), contentViewport.contains(touchFrame),
            [ui("時間割変更", "Timetable Changes"), ui("試験・返却", "Exams and Exam Returns")].allSatisfy({ !touchFrame.intersects(app.switches[$0].frame) })
        else {
            XCTFail("Permission monitor trigger overlaps a real notification control")
            return
        }
        let probe = app.staticTexts["fixture-notification-permission-state"]
        let ready = expectation(for: NSPredicate(
            format: "label CONTAINS %@ AND NOT (label CONTAINS %@) AND label ENDSWITH %@",
            ";authorization=", ";authorization=pending", ";application=0"), evaluatedWith: probe)
        guard XCTWaiter.wait(for: [ready], timeout: 45) == .completed else {
            print("NOTIFICATION_READINESS unresolved=\(probe.label)")
            recoveryScreenshot("notification-readiness-unresolved", systemScreen: true)
            XCTFail("Notification check did not complete or explicitly skip its unnecessary OS read")
            return
        }
        let predicate = NSPredicate(
            format: "label BEGINSWITH[c] %@ OR label == %@ OR label == %@ OR label == %@", "Allow", "許可",
            "許可する", "通知を許可")
        print(
            "NOTIFICATION_SWITCH before row=\(toggle.frame) value=\(String(describing: toggle.value)) state=\(probe.label)"
        )
        // Native geometry and the observed 0/1 state determine the single contact.
        // Keep diagnostic image requests on failure paths, away from activation.
        let authorization = probe.label.components(separatedBy: ";authorization=").last?
            .components(separatedBy: ";").first
        guard let authorization,
            ["0", "1", "2", "3", "4", "notRequested"].contains(authorization),
            authorization != "notRequested" || probe.label.contains(
                "changes=false;saved=false;specials=false;savedSpecials=false;")
        else {
            XCTFail("Require an actual OS status or the observed disabled branch without an OS read")
            return
        }
        tapNativeSwitch(toggle, thumbDragDuration: thumbDragDuration)
        print("NOTIFICATION_SWITCH activated state=\(probe.label)")
        let deadline = Date().addingTimeInterval(45)
        var permissionHandled = false
        // Observe the current system surface and tap its actual Allow once.
        // Routing through another app button consumed the common deadline.
        let enabled = expectation(for: NSPredicate { _, _ in
            guard Date() <= deadline else { return false }
            let state = probe.label
            if state.hasPrefix("requesting=false;changes=true;saved=true;") {
                return (toggle.value as? String) == "1" && Date() <= deadline
            }
            if !permissionHandled, state.hasPrefix("requesting=true;"),
                let allow = self.permissionAllowButton(predicate), Date() <= deadline {
                permissionHandled = true
                print("NOTIFICATION_ALLOW frame=\(allow.frame)")
                allow.tap()
            }
            return false
        }, evaluatedWith: app)
        let didEnable = XCTWaiter.wait(for: [enabled], timeout: max(0, deadline.timeIntervalSinceNow)) == .completed
        guard didEnable else {
            print(
                "NOTIFICATION_SWITCH unresolved value=\(String(describing: toggle.value)) enabled=\(toggle.isEnabled) tree=\(app.debugDescription)"
            )
            recoveryScreenshot("notification-switch-unresolved")
            recoveryScreenshot("notification-system-unresolved", systemScreen: true)
            XCTFail("Native notification switch activation did not complete permission and enablement")
            return
        }
        print("NOTIFICATION_SWITCH after value=\(String(describing: toggle.value)) state=\(probe.label)")
        XCTAssertTrue(probe.label.contains("changes=true;saved=true"), probe.label)
        if touch.exists { touch.tap() }  // Close only the QA overlay after real enablement.
        XCTAssertTrue(touch.waitForNonExistence(timeout: 10), app.debugDescription)
    }
    func testNotificationControlsAndAppearance() {
        @discardableResult
        func checkAppearanceSetting(_ title: String, displays value: String) -> XCUIElement {
            let buttons = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title))
            let row = visible(buttons.firstMatch, navigation: ui("設定", "Settings"))
            XCTAssertTrue(row.exists && row.label.contains(value), app.debugDescription)
            return row
        }

        tab(ui("設定", "Settings"))
        openNotificationSettings()
        XCTAssertTrue(app.switches[ui("時間割変更", "Timetable Changes")].waitForExistence(timeout: 5))
        XCTAssertTrue(app.switches[ui("試験・返却", "Exams and Exam Returns")].exists)
        // N183-CI24: a static contact reached iOS 26 without changing the switch.
        let thumbDragDuration: TimeInterval? = if #available(iOS 27, *) { nil } else { 0.33 }
        enableChangeNotifications(thumbDragDuration: thumbDragDuration)
        let specialToggle = app.switches[ui("試験・返却", "Exams and Exam Returns")]
        tapNativeSwitch(specialToggle, thumbDragDuration: thumbDragDuration)
        let enabled = expectation(for: NSPredicate(format: "value == '1'"), evaluatedWith: specialToggle)
        guard XCTWaiter.wait(for: [enabled], timeout: 10) == .completed else {
            let probe = app.staticTexts["fixture-notification-permission-state"]
            print("NOTIFICATION_SPECIAL unresolved value=\(String(describing: specialToggle.value)) state=\(probe.label)")
            recoveryScreenshot("notification-special-unresolved")
            recoveryScreenshot("notification-special-system-unresolved", systemScreen: true)
            XCTFail("Special notification switch did not become enabled within 10 seconds: " + app.debugDescription)
            return
        }
        captureWarningEvidence("schedule-notification-settings-enabled", anchor: specialToggle)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let color = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", ui("メインカラー", "Main Color"))).firstMatch
        XCTAssertTrue(color.exists, app.debugDescription)
        XCTAssertTrue(
            app.buttons.matching(
                NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", ui("メインカラー", "Main Color"), ui("デフォルト", "Default"))
            ).firstMatch.exists)
        XCTAssertEqual(app.staticTexts["fixture-stored-color"].label, "未設定")
        color.tap()
        for name in [ui("デフォルト", "Default"), ui("青", "Blue"), ui("緑", "Green"), ui("黄色", "Yellow"), ui("オレンジ", "Orange"), ui("赤", "Red"), ui("ピンク", "Pink"), ui("紫", "Purple")] {
            XCTAssertTrue(app.buttons[name].exists, app.debugDescription)
        }
        captureWarningEvidence("localized-main-color-menu", anchor: app.buttons[ui("緑", "Green")], viewport: app.frame)
        tap(ui("緑", "Green"))
        XCTAssertTrue(
            app.buttons.matching(
                NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", ui("メインカラー", "Main Color"), ui("緑", "Green"))
            ).firstMatch.exists)
        tap(ui("リンクの開き方", "Open Links In"))
        let browser = app.buttons[ui("デフォルトのブラウザ", "Default Browser")]
        XCTAssertTrue(browser.waitForExistence(timeout: 10) && browser.isEnabled && browser.isHittable, app.debugDescription)
        XCTAssertTrue(app.buttons[ui("アプリ内で開く", "Open in App")].exists, app.debugDescription)
        captureWarningEvidence("localized-link-opening-menu", anchor: browser, viewport: app.frame)
        tap(ui("デフォルトのブラウザ", "Default Browser"))
        app.terminate()
        app.launchArguments = ["--theme-probe"] + NativeUILanguage.launchArguments
        launchReady()
        XCTAssertTrue(app.tabBars.buttons[ui("設定", "Settings")].waitForExistence(timeout: 30))
        tab(ui("設定", "Settings"))
        let savedColor = checkAppearanceSetting(ui("メインカラー", "Main Color"), displays: ui("緑", "Green"))
        captureWarningEvidence("localized-main-color-saved", anchor: savedColor)
        let savedBrowser = checkAppearanceSetting(ui("リンクの開き方", "Open Links In"), displays: ui("デフォルトのブラウザ", "Default Browser"))
        captureWarningEvidence("localized-link-opening-saved", anchor: savedBrowser)
        XCTAssertEqual(app.staticTexts["fixture-stored-color"].label, "green")
        tap(ui("メインカラー", "Main Color"), searchEarlierRows: true)
        app.buttons[ui("デフォルト", "Default")].tap()
        let cleared = expectation(
            for: NSPredicate(format: "label == %@", "未設定"),
            evaluatedWith: app.staticTexts["fixture-stored-color"])
        wait(for: [cleared], timeout: 10)
        app.terminate()
        launchReady()
        tab(ui("設定", "Settings"))
        checkAppearanceSetting(ui("メインカラー", "Main Color"), displays: ui("デフォルト", "Default"))
        XCTAssertEqual(app.staticTexts["fixture-stored-color"].label, "未設定")
        tap(ui("メインカラー", "Main Color"))
        tap(ui("青", "Blue"))
        let blueSaved = expectation(
            for: NSPredicate(format: "label == %@", "blue"),
            evaluatedWith: app.staticTexts["fixture-stored-color"])
        guard XCTWaiter.wait(for: [blueSaved], timeout: 10) == .completed else {
            recoveryScreenshot("blue-before-relaunch-unresolved")
            XCTFail("Blue selection did not reach the actual saved preference before relaunch: " + app.debugDescription)
            return
        }
        print("APPEARANCE_BLUE saved-before-relaunch=blue")
        app.terminate()
        launchReady()
        tab(ui("設定", "Settings"))
        checkAppearanceSetting(ui("メインカラー", "Main Color"), displays: ui("青", "Blue"))
        XCTAssertEqual(app.staticTexts["fixture-stored-color"].label, "blue")
    }
    func testChangedDataProducesOneLocalNotification() {
        tab(ui("設定", "Settings"))
        openNotificationSettings()
        enableChangeNotifications()
        app.terminate()
        app.launchArguments = [
            "--updated-changes", "--notification-probe",
        ] + NativeUILanguage.launchArguments
        launchReady()
        let result = app.staticTexts["fixture-notification-result"]
        XCTAssertTrue(result.waitForExistence(timeout: 30))
        let received = expectation(
            for: NSPredicate(format: "label == %@", ui("1件の時間割変更を確認してください。", "Check 1 timetable change.")), evaluatedWith: result)
        wait(for: [received], timeout: 30)
        XCTAssertEqual(app.staticTexts["fixture-notification-title"].label,
                       ui("時間割変更があります", "Timetable Changes"))
        XCTAssertEqual(
            app.staticTexts["fixture-notification-delivery-proof"].label,
            "delivered=1;fresh=1;revision=true",
            "Require one actual new delivery carrying its source revision")
    }
}

extension ApplicationChecks {
    func testCountdownReminderDayUsesSingleLineAndPersistsInBothEditors() {
        let management = ui("カウントダウン", "Countdown"), automatic = ui("試験の自動表示", "Exam Countdown"), personal = ui("カウントダウンを設定", "Set Up Countdown")
        let digits = app.textFields["countdown-reminder-days-0"]
        let label = app.staticTexts["countdown-reminder-label-0"]

        func showField(in editor: String, expected: String, enlarged: Bool = false) {
            let field = visible(digits, navigation: editor)
            XCTAssertEqual(field.label, ui("予定の何日前", "Days before the event"))
            XCTAssertEqual(field.value as? String, expected)
            XCTAssertTrue(field.isHittable)
            let labelFrame = label.frame, fieldFrame = field.frame
            XCTAssertTrue(label.exists && usable(labelFrame) && usable(fieldFrame))
            if enlarged {
                XCTAssertGreaterThan(fieldFrame.midY, labelFrame.maxY)
            } else {
                XCTAssertEqual(fieldFrame.midY, labelFrame.midY, accuracy: 5)
                XCTAssertGreaterThan(fieldFrame.minX, labelFrame.maxX)
            }
            print("UI_COUNTDOWN_DAY enlarged=\(enlarged);labelFrame=\(labelFrame);fieldFrame=\(fieldFrame)")
        }

        func enterDay(_ value: String, replacingDigitCount count: Int) {
            digits.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
            waitForKeyboard()
            digits.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: count) + value)
            let input = expectation(for: NSPredicate { _, _ in
                guard digits.exists, let observed = digits.value as? String else { return false }
                return observed == value
            }, evaluatedWith: digits)
            XCTAssertEqual(XCTWaiter.wait(for: [input], timeout: 10), .completed,
                           "Native editor must contain the complete input before saving")
        }

        func expectInvalidReminder() {
            let save = app.navigationBars.buttons["countdown-save"]
            XCTAssertTrue(save.exists)
            XCTAssertFalse(save.isEnabled, "An unfinished native input must prevent saving a previous numeric value")
        }

        func saveReminderEditor() {
            let save = app.navigationBars.buttons["countdown-save"]
            XCTAssertTrue(save.exists && save.isEnabled && save.isHittable)
            save.tap()
        }

        func changeDay(to value: String, replacingDigitCount count: Int) {
            enterDay(value, replacingDigitCount: count)
            saveReminderEditor()
        }

        func setTextSize(_ size: String) {
            app.buttons["fixture-type-size"].tap()
            app.buttons[size].tap()
        }

        tab(ui("設定", "Settings"))
        tap(management)
        screen(management)
        app.buttons["countdown-automatic"].tap()
        screen(automatic)
        showField(in: automatic, expected: "7")
        recoveryScreenshot("countdown-notification-days-standard")
        enterDay("1", replacingDigitCount: 1)
        expectInvalidReminder()
        let duplicate = visible(app.staticTexts[ui("通知の日数・時刻を確認し、同じ条件は一つにしてください。", "Check the notification days and times and remove duplicate rules.")],
                                navigation: automatic, requiresKeyboard: true)
        captureWarningEvidence("countdown-reminder-duplicates", anchor: duplicate,
                               viewport: bodyViewport(navigation: automatic, requiresKeyboard: true))
        _ = visible(digits, navigation: automatic, searchEarlierRows: true, requiresKeyboard: true)
        enterDay("", replacingDigitCount: 1)
        expectInvalidReminder()
        enterDay("365001", replacingDigitCount: 0)
        expectInvalidReminder()
        changeDay(to: "365000", replacingDigitCount: 6)
        screen(management)
        app.buttons["countdown-automatic"].tap()
        screen(automatic)
        showField(in: automatic, expected: "365,000")
        setTextSize("最大")
        showField(in: automatic, expected: "365,000", enlarged: true)
        recoveryScreenshot("countdown-notification-days-maximum-size")
        setTextSize("標準")
        back(to: management)

        let plan = app.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@",
                                                     "countdown-list-card", "架空の通知日設定")).firstMatch
        visible(plan, navigation: management).tap()
        screen(ui("予定の詳細", "Event Details"))
        tap(ui("編集", "Edit"))
        screen(personal)
        setTextSize("アクセシビリティ・大")
        showField(in: personal, expected: "7", enlarged: true)
        recoveryScreenshot("countdown-notification-days-accessibility")
        enterDay("", replacingDigitCount: 1)
        expectInvalidReminder()
        changeDay(to: "0", replacingDigitCount: 0)
        screen(ui("予定の詳細", "Event Details"))
        tap(ui("編集", "Edit"))
        screen(personal)
        showField(in: personal, expected: "0", enlarged: true)

        setTextSize("標準")
        showField(in: personal, expected: "0")
        enterDay("2", replacingDigitCount: 1)
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 10))
        let remove = visible(app.buttons["countdown-delete-reminder-0"], navigation: personal, requiresKeyboard: true,
                             matchingSnapshot: { $0.elementType == .button && $0.identifier == "countdown-delete-reminder-0" })
        XCTAssertTrue(remove.isHittable)
        remove.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 10))
        showField(in: personal, expected: "1")
        saveReminderEditor()
        screen(ui("予定の詳細", "Event Details"))
        tap(ui("編集", "Edit"))
        screen(personal)
        showField(in: personal, expected: "1")
    }

    func testScheduledCountdownReservationsUseNativeCenterAndCancelOnlyTheirOwnAfterRelaunch() {
        func openPlan() {
            tab(ui("設定", "Settings"))
            tap(ui("カウントダウン", "Countdown"))
            let row = visible(app.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@",
                "countdown-list-card", "架空の通知予定")).firstMatch)
            XCTAssertTrue(row.exists && row.isHittable, app.debugDescription)
            row.tap()
            screen(ui("予定の詳細", "Event Details"))
        }
        func editNotification(_ enabled: Bool) {
            let edit = visible(app.buttons[ui("編集", "Edit")], navigation: ui("予定の詳細", "Event Details"))
            XCTAssertTrue(edit.exists && edit.isEnabled && edit.isHittable, app.debugDescription)
            edit.tap()
            screen(ui("カウントダウンを設定", "Set Up Countdown"))
            let control = visible(app.switches[ui("通知を予約", "Schedule Notifications")], navigation: ui("カウントダウンを設定", "Set Up Countdown"))
            XCTAssertEqual(control.value as? String, enabled ? "0" : "1", app.debugDescription)
            tapNativeSwitch(control, navigation: ui("カウントダウンを設定", "Set Up Countdown"), thumbDragDuration: 0.33)
            let changed = expectation(for: NSPredicate { _, _ in control.value as? String == (enabled ? "1" : "0") },
                                      evaluatedWith: control)
            XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 15), .completed,
                           "The notification switch must reach \(enabled ? "on" : "off") before saving")
            let save = app.buttons["countdown-save"]
            XCTAssertTrue(save.exists && save.isHittable, app.debugDescription)
            save.tap()
        }
        func countReservations(_ count: Int, other: Int = 1, second: Int = 2, requiresPermission: Bool = true) {
            tap("予約を照合")
            let probe = app.staticTexts["fixture-countdown-pending"]
            let prefix = "実予約\(count)件／別登録\(second)件／対照\(other)件"
            let condition = requiresPermission ? NSPredicate(format: "label == %@", prefix + "／許可true")
                : NSPredicate(format: "label BEGINSWITH %@", prefix)
            let matched = expectation(for: condition, evaluatedWith: probe)
            XCTAssertEqual(XCTWaiter.wait(for: [matched], timeout: 15), .completed, app.debugDescription)
        }
        openPlan()
        countReservations(0, other: 0, second: 0, requiresPermission: false)
        editNotification(true)
        let allowPredicate = NSPredicate(format: "label BEGINSWITH[c] %@ OR label == %@ OR label == %@ OR label == %@",
                                         "Allow", "許可", "許可する", "通知を許可")
        var handled = false
        let reserved = app.staticTexts["fixture-countdown-reservation-status"]
        let granted = expectation(for: NSPredicate { _, _ in
            if !handled, let allow = self.permissionAllowButton(allowPredicate) {
                handled = true
                allow.tap()
                return false
            }
            return reserved.exists && reserved.label == self.ui("2件予約済み", "2 notifications scheduled")
        }, evaluatedWith: app)
        XCTAssertEqual(XCTWaiter.wait(for: [granted], timeout: 45), .completed, app.debugDescription)
        let detail = app.staticTexts.matching(NSPredicate(format: "label == %@ AND identifier != %@",
            ui("2件予約済み", "2 notifications scheduled"), "fixture-countdown-reservation-status")).firstMatch
        XCTAssertTrue(visible(detail).exists, app.debugDescription)
        tap("対照通知を予約")
        XCTAssertTrue(app.staticTexts["対照予約を確認できます"].waitForExistence(timeout: 15))
        let control = app.staticTexts["fixture-countdown-control-status"]
        let controlReserved = expectation(for: NSPredicate(format: "label == %@", ui("2件予約済み", "2 notifications scheduled")), evaluatedWith: control)
        XCTAssertEqual(XCTWaiter.wait(for: [controlReserved], timeout: 20), .completed, app.debugDescription)
        countReservations(2)

        app.terminate()
        app.launchArguments.removeAll { $0 == "--reset-fixture" }
        launchReady()
        openPlan()
        let restored = expectation(for: NSPredicate(format: "label == %@", ui("2件予約済み", "2 notifications scheduled")), evaluatedWith: reserved)
        XCTAssertEqual(XCTWaiter.wait(for: [restored], timeout: 20), .completed, app.debugDescription)
        countReservations(2)
        editNotification(false)
        screen(ui("予定の詳細", "Event Details"))
        // Wait for the production reconciliation to drain before observing the
        // OS a second time. The probe performs a fresh real pending-requests read.
        let cleared = expectation(for: NSPredicate(format: "label == %@", "予約報告なし"), evaluatedWith: reserved)
        XCTAssertEqual(XCTWaiter.wait(for: [cleared], timeout: 15), .completed, app.debugDescription)
        countReservations(0)
    }
}
