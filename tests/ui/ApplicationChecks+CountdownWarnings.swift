import XCTest
import UIKit

extension ApplicationChecks {
    private var countdownManagement: String { ui("カウントダウン", "Countdown") }
    private var countdownEditor: String { ui("カウントダウンを設定", "Set Up Countdown") }
    private var countdownAutomaticEditor: String { ui("試験の自動表示", "Automatically Show Exams") }
    private var scheduleSwitchDragDuration: TimeInterval? {
        if #available(iOS 27, *) { return nil }
        return 0.33
    }

    private func openCountdownManagement() {
        tab(ui("設定", "Settings"))
        tap(countdownManagement)
        screen(countdownManagement)
    }

    private func openCountdownAutomaticEditor() {
        let automatic = visible(app.buttons["countdown-automatic"], navigation: countdownManagement)
        XCTAssertTrue(automatic.isEnabled && automatic.isHittable, app.debugDescription)
        automatic.tap()
        screen(countdownAutomaticEditor)
    }

    private func openCountdownPlan(_ title: String) {
        let plans = app.buttons.matching(identifier: "countdown-list-card")
        let row = visible(plans.matching(NSPredicate(format: "label CONTAINS %@", title)).firstMatch,
                          navigation: countdownManagement)
        XCTAssertTrue(row.isEnabled && row.isHittable, app.debugDescription)
        row.tap()
        screen(ui("予定の詳細", "Event Details"))
    }

    private func openCountdownPlanEditor(_ title: String) {
        openCountdownPlan(title)
        tap(ui("編集", "Edit"))
        screen(countdownEditor)
    }

    private func setWarningTestSwitch(_ title: String, enabled: Bool, page: String,
                                      thumbDragDuration: TimeInterval? = 0.33) {
        let row = visible(app.switches[title], navigation: page)
        XCTAssertEqual(row.value as? String, enabled ? "0" : "1")
        tapNativeSwitch(row, navigation: page, thumbDragDuration: thumbDragDuration)
        let state = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", enabled ? "1" : "0"), object: row)
        XCTAssertEqual(XCTWaiter.wait(for: [state], timeout: 15), .completed, app.debugDescription)
    }

    private func captureCountdownWarning(_ route: String, _ title: String, page: String, earlier: Bool = false) {
        let row = visible(app.staticTexts[title], navigation: page, searchEarlierRows: earlier)
        XCTAssertEqual(row.label, title)
        captureWarningEvidence(route, anchor: row, viewport: bodyViewport(navigation: page))
    }

    func testCountdownEditorWarningsMatchNativeInputsAndFailedWrite() {
        openCountdownManagement()
        openCountdownPlanEditor("架空の日付編集")
        setWarningTestSwitch(ui("終了日を設定", "Set End Date"), enabled: true, page: countdownEditor)

        let datePicker = app.datePickers["countdown-start-date"]
        let dateButton = app.buttons["countdown-start-date"]
        let start = visible(datePicker.exists ? datePicker : dateButton, navigation: countdownEditor, searchEarlierRows: true)
        XCTAssertTrue(start.isEnabled && start.isHittable, app.debugDescription)
        start.tap()
        let days = app.buttons.matching(NSPredicate(format: "label == %@ OR label == %@ OR label CONTAINS %@",
                                                    "16", ui("16日", "16"), ui("5月16日", "May 16")))
        var day: XCUIElement?
        let calendarReady = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let current = days.allElementsBoundByAccessibilityElement.filter {
                self.contained($0, in: self.app.frame) && $0.isEnabled && $0.isHittable
            }
            guard current.count == 1 else { return false }
            day = current[0]
            return true
        }, object: app)
        guard XCTWaiter.wait(for: [calendarReady], timeout: 10) == .completed, let day else {
            XCTFail("The native calendar did not expose May 16. " + app.debugDescription)
            return
        }
        day.tap()
        if day.exists && day.isHittable {
            // A compact UIKit date preset can leave its calendar popover open.
            let bar = app.navigationBars[countdownEditor]
            XCTAssertTrue(contained(bar, in: app.frame))
            bar.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        let save = app.navigationBars[countdownEditor].buttons["countdown-save"]
        XCTAssertFalse(save.isEnabled, "An end before the start must prevent saving")
        captureCountdownWarning("countdown-input-end-before-start", ui("終了日は開始日以降にしてください。", "Set the end date on or after the start date."), page: countdownEditor)
        setWarningTestSwitch(ui("終了日を設定", "Set End Date"), enabled: false, page: countdownEditor)
        XCTAssertFalse(app.staticTexts[ui("終了日は開始日以降にしてください。", "Set the end date on or after the start date.")].exists)
        tapToolbar("countdown-save", bar: countdownEditor)
        captureCountdownWarning("countdown-registration-write-failed", ui("カウントダウンを保存できません。前の設定を保持しています。", "Unable to save the countdown. Your previous settings were kept."),
                                page: countdownEditor)
        screen(countdownEditor)

        app.launchArguments.removeAll { ["--reset-fixture", "--countdown-editor-warnings"].contains($0) }
        app.launchArguments.append("--countdown-warning-relaunch")
        launchReady()
        openCountdownManagement()
        openCountdownPlan("架空の日付編集")
        XCTAssertTrue(app.staticTexts[ui("2040-05-15", "May 15, 2040")].firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(app.staticTexts[ui("2040-05-16", "May 16, 2040")].exists, app.debugDescription)
        back(to: countdownManagement)

        openCountdownPlanEditor("架空の進捗編集")
        // The editor initially chooses today's date when progress is enabled.
        // This saved plan began two days ago, so the actual control creates an invalid origin.
        setWarningTestSwitch(ui("進捗を表示", "Show Progress"), enabled: true, page: countdownEditor,
                             thumbDragDuration: scheduleSwitchDragDuration)
        captureCountdownWarning("countdown-input-progress-origin-invalid", ui("進捗の起点日は、開始日より前に設定してください。", "Set the progress start date before the event start date."),
                                page: countdownEditor)
        setWarningTestSwitch(ui("進捗を表示", "Show Progress"), enabled: false, page: countdownEditor,
                             thumbDragDuration: scheduleSwitchDragDuration)
        XCTAssertFalse(app.staticTexts[ui("進捗の起点日は、開始日より前に設定してください。", "Set the progress start date before the event start date.")].exists)
        setWarningTestSwitch(ui("通知を予約", "Schedule Notifications"), enabled: true, page: countdownEditor)
        tapToolbar("countdown-save", bar: countdownEditor)
        screen(ui("予定の詳細", "Event Details"))
        back(to: countdownManagement)
        captureCountdownWarning("countdown-permission-check-failed", ui("通知の許可を確認できません。端末の通知設定を確認してください。", "Unable to verify notification permission. Check your device’s notification settings."),
                                page: countdownManagement, earlier: true)
    }

    func testCountdownRecoveryFailuresKeepOriginalStorage() {
        openCountdownManagement()
        let add = app.navigationBars[countdownManagement].buttons["countdown-add"]
        XCTAssertFalse(add.isEnabled)
        tap(ui("予約済み通知を取り消す", "Cancel Scheduled Notifications"))
        let stop = app.buttons[ui("通知を取り消す", "Cancel Notifications")]
        XCTAssertTrue(stop.waitForExistence(timeout: 10) && stop.isEnabled && stop.isHittable, app.debugDescription)
        stop.tap()
        captureCountdownWarning("countdown-stop-notices-failed", ui("予約済みのカウントダウン通知を確認できません。もう一度お試しください。", "Unable to check scheduled Countdown notifications. Please retry."),
                                page: countdownManagement, earlier: true)
        XCTAssertFalse(add.isEnabled)
        tap(ui("元のファイルを保全して初期化", "Keep Original File and Reset"))
        let confirmation = app.alerts[ui("カウントダウンを初期化しますか？", "Reset Countdown?")]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 10))
        let reset = confirmation.buttons[ui("初期化", "Reset")]
        XCTAssertTrue(reset.waitForExistence(timeout: 10) && reset.isEnabled && reset.isHittable, app.debugDescription)
        reset.tap()
        captureCountdownWarning("countdown-reset-failed", ui("初期化できませんでした。元のファイルを保持しています。", "Unable to reset countdowns. The original file was kept."),
                                page: countdownManagement, earlier: true)
        XCTAssertFalse(add.isEnabled)
        tap(ui("読み込みを再試行", "Retry Loading"))
        XCTAssertTrue(app.staticTexts[ui("保存したカウントダウンを読み込めません。端末内の登録は保持しています。", "Unable to load saved countdowns. Your countdowns are still on this device.")]
            .waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(add.isEnabled)
    }

    func testCountdownLegacyMigrationFailurePreservesSavedOrigin() {
        openCountdownManagement()
        captureCountdownWarning("countdown-migration-failed", ui("カウントダウンを移行できません。前の設定を保持しています。", "Unable to migrate countdowns. Your previous settings were kept."),
                                page: countdownManagement)
        XCTAssertTrue(app.buttons["countdown-automatic"].exists)
        app.launchArguments.removeAll { ["--reset-fixture", "--countdown-migration-warning"].contains($0) }
        app.launchArguments.append("--countdown-warning-relaunch")
        launchReady()
        openCountdownManagement()
        openCountdownAutomaticEditor()
        let preserved = visible(app.staticTexts[ui("以前の起点日（未紐付け）", "Previous Start Date (Unlinked)")], navigation: countdownAutomaticEditor)
        XCTAssertTrue(preserved.exists)
    }

    func testCountdownSourceFetchAndOriginWarnings() {
        openCountdownManagement()
        openCountdownAutomaticEditor()
        captureCountdownWarning("countdown-source-required-year-unavailable",
                                ui("必要な年度の学校行事を確認できませんでした。学校行事の設定から再試行できます。", "Unable to check school events for the required years. Retry from School Events settings."),
                                page: countdownAutomaticEditor)
        tap(ui("起点日を設定", "Set Start Date"))
        XCTAssertTrue(app.buttons[ui("起点日の変更を取り消す", "Undo Start Date Change")].waitForExistence(timeout: 10), app.debugDescription)
        setWarningTestSwitch(ui("自動表示を有効にする", "Enable Automatic Display"), enabled: false, page: countdownAutomaticEditor)
        captureCountdownWarning("countdown-target-changed",
                                ui("対象の試験が変わりました。起点日を選び直してください。他の編集中の設定は保持しています。", "The target exam changed. Select the start date again. Your other edits were kept."),
                                page: countdownAutomaticEditor)
        tapToolbar(ui("キャンセル", "Cancel"), bar: countdownAutomaticEditor)
        screen(countdownManagement)

        let picker = ui("学校行事を選ぶ", "Select School Event")
        openCountdownAddOption(picker, opens: picker)
        tap(ui("この年度の学校行事を取得", "Download School Events for This Year"))
        captureCountdownWarning("countdown-source-fetch-failed",
                                ui("学校行事を取得できませんでした。通信状態を確認して再試行してください。保存済みの結果は保持しています。",
                                   "Unable to download School Events. Check your connection and retry. The saved results are still available."),
                                page: picker)
        let retry = app.buttons[ui("この年度の学校行事を取得", "Download School Events for This Year")]
        XCTAssertTrue(retry.exists && retry.isEnabled, app.debugDescription)
    }

    func testCountdownClassOriginReadFailure() {
        openCountdownManagement()
        openCountdownAutomaticEditor()
        captureCountdownWarning("countdown-origin-unreadable", ui("保存した起点日を読み込めないため、確認できる試験情報から自動で計算しています。", "Unable to load the saved start date. The date was calculated from the available exam information."),
                                page: countdownAutomaticEditor)
        XCTAssertFalse(app.buttons[ui("この試験だけ起点日を変更", "Change Start Date for This Exam")].exists, app.debugDescription)
        XCTAssertFalse(app.buttons[ui("起点日を設定", "Set Start Date")].exists, app.debugDescription)
    }

    func testNotificationWarningAfterAuthorizationErrors() {
        tab(ui("設定", "Settings"))
        openNotificationSettings()
        let toggle = visible(app.switches[ui("時間割変更", "Timetable Changes")], navigation: ui("通知", "Notifications"))
        XCTAssertEqual(toggle.value as? String, "0")
        tapNativeSwitch(toggle, navigation: ui("通知", "Notifications"), thumbDragDuration: scheduleSwitchDragDuration)
        captureCountdownWarning("schedule-notification-permission-check-failed", ui("通知の許可を確認できませんでした。", "Unable to verify notification permission."), page: ui("通知", "Notifications"))
        XCTAssertEqual(toggle.value as? String, "0")
        XCTAssertTrue(app.buttons[ui("iPhoneの設定を開く", "Open iOS Settings")].exists)

        app.launchArguments.removeAll { $0 == "--notification-authorization-failure" }
        app.launchArguments.append("--notification-permission-probe")
        launchReady()
        tab(ui("設定", "Settings"))
        openNotificationSettings()
        enableChangeNotifications(thumbDragDuration: scheduleSwitchDragDuration)
        app.launchArguments.removeAll { ["--reset-fixture", "--notification-permission-probe"].contains($0) }
        app.launchArguments += ["--updated-changes", "--schedule-notification-registration-failure"]
        launchReady()
        tab(ui("設定", "Settings"))
        openNotificationSettings()
        captureCountdownWarning("schedule-notification-registration-failed", ui("更新通知を送信できませんでした。次の更新確認で再試行します。", "Unable to send an update notification. The app will retry the next time it checks for updates."),
                                page: ui("通知", "Notifications"))
        XCTAssertEqual(app.switches[ui("時間割変更", "Timetable Changes")].value as? String, "1", app.debugDescription)
    }

    func testNotificationPermissionPromptAndDenial() {
        tab(ui("設定", "Settings"))
        openNotificationSettings()
        let toggle = visible(app.switches[ui("時間割変更", "Timetable Changes")], navigation: ui("通知", "Notifications"))
        XCTAssertEqual(toggle.value as? String, "0")
        tapNativeSwitch(toggle, navigation: ui("通知", "Notifications"), thumbDragDuration: scheduleSwitchDragDuration)
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let alert = nativeNotificationPermissionAlerts(in: system).element
        guard alert.waitForExistence(timeout: 45) else {
            XCTFail("Require the actual system prompt on a fresh owned simulator")
            return
        }
        let deny = alert.buttons.matching(NSPredicate(format: "label IN %@",
            ["許可しない", "Don’t Allow", "Don't Allow"])).element
        guard deny.waitForExistence(timeout: 10), contained(deny, in: alert.frame),
              deny.isEnabled, deny.isHittable else {
            XCTFail("Require a visible, operable system denial button: " + system.debugDescription)
            return
        }
        captureWarningEvidence("schedule-notification-system-prompt", anchor: alert, viewport: system.frame, systemScreen: true)
        deny.tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 10), system.debugDescription)
        captureCountdownWarning("schedule-notification-settings-denied", ui("iPhoneの設定で通知を許可してください。", "Allow notifications in iOS Settings."), page: ui("通知", "Notifications"))
        XCTAssertEqual(toggle.value as? String, "0", app.debugDescription)
        let settings = visible(app.buttons[ui("iPhoneの設定を開く", "Open iOS Settings")], navigation: ui("通知", "Notifications"))
        XCTAssertTrue(settings.isEnabled && settings.isHittable, app.debugDescription)
    }
}
