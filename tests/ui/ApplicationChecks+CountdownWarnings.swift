import XCTest
import UIKit

extension ApplicationChecks {
    private var countdownManagement: String { "カウントダウン" }
    private var countdownEditor: String { "カウントダウンを設定" }
    private var countdownAutomaticEditor: String { "試験の自動表示" }
    private var scheduleSwitchDragDuration: TimeInterval? {
        if #available(iOS 27, *) { return nil }
        return 0.33
    }

    private func openCountdownManagement() {
        tab("設定")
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
        screen("予定の詳細")
    }

    private func openCountdownPlanEditor(_ title: String) {
        openCountdownPlan(title)
        tap("編集")
        screen(countdownEditor)
    }

    private func setWarningTestSwitch(_ title: String, enabled: Bool, page: String) {
        let row = visible(app.switches[title], navigation: page)
        XCTAssertEqual(row.value as? String, enabled ? "0" : "1")
        tapNativeSwitch(row, navigation: page, thumbDragDuration: 0.33)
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
        setWarningTestSwitch("終了日を設定", enabled: true, page: countdownEditor)

        let datePicker = app.datePickers["countdown-start-date"]
        let dateButton = app.buttons["countdown-start-date"]
        let start = visible(datePicker.exists ? datePicker : dateButton, navigation: countdownEditor, searchEarlierRows: true)
        XCTAssertTrue(start.isEnabled && start.isHittable, app.debugDescription)
        start.tap()
        let days = app.buttons.matching(NSPredicate(format: "label == %@ OR label == %@ OR label CONTAINS %@",
                                                    "16", "16日", "5月16日"))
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
        captureCountdownWarning("countdown-input-end-before-start", "終了日は開始日以降にしてください。", page: countdownEditor)
        setWarningTestSwitch("終了日を設定", enabled: false, page: countdownEditor)
        XCTAssertFalse(app.staticTexts["終了日は開始日以降にしてください。"].exists)
        tapToolbar("countdown-save", bar: countdownEditor)
        captureCountdownWarning("countdown-registration-write-failed", "カウントダウンを保存できません。前の設定を保持しています。",
                                page: countdownEditor)
        screen(countdownEditor)

        app.launchArguments.removeAll { ["--reset-fixture", "--countdown-editor-warnings"].contains($0) }
        app.launchArguments.append("--countdown-warning-relaunch")
        launchReady()
        openCountdownManagement()
        openCountdownPlan("架空の日付編集")
        XCTAssertTrue(app.staticTexts["2040-05-15"].firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(app.staticTexts["2040-05-16"].exists, app.debugDescription)
        back(to: countdownManagement)

        openCountdownPlanEditor("架空の進捗編集")
        // The editor initially chooses today's date when progress is enabled.
        // This saved plan began two days ago, so the actual control creates an invalid origin.
        setWarningTestSwitch("進捗を表示", enabled: true, page: countdownEditor)
        captureCountdownWarning("countdown-input-progress-origin-invalid", "進捗の起点日は、開始日より前に設定してください。",
                                page: countdownEditor)
        setWarningTestSwitch("進捗を表示", enabled: false, page: countdownEditor)
        XCTAssertFalse(app.staticTexts["進捗の起点日は、開始日より前に設定してください。"].exists)
        setWarningTestSwitch("通知を予約", enabled: true, page: countdownEditor)
        tapToolbar("countdown-save", bar: countdownEditor)
        screen("予定の詳細")
        back(to: countdownManagement)
        captureCountdownWarning("countdown-permission-check-failed", "通知の許可を確認できません。端末の通知設定を確認してください。",
                                page: countdownManagement, earlier: true)
    }

    func testCountdownRecoveryFailuresKeepOriginalStorage() {
        openCountdownManagement()
        let add = app.navigationBars[countdownManagement].buttons["countdown-add"]
        XCTAssertFalse(add.isEnabled)
        tap("予約済み通知を取り消す")
        let stop = app.buttons["通知を取り消す"]
        XCTAssertTrue(stop.waitForExistence(timeout: 10) && stop.isEnabled && stop.isHittable, app.debugDescription)
        stop.tap()
        captureCountdownWarning("countdown-stop-notices-failed", "予約済みのカウントダウン通知を確認できません。もう一度お試しください。",
                                page: countdownManagement, earlier: true)
        XCTAssertFalse(add.isEnabled)
        tap("元のファイルを保全して初期化")
        let confirmation = app.alerts["カウントダウンを初期化しますか？"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 10))
        let reset = confirmation.buttons["初期化"]
        XCTAssertTrue(reset.waitForExistence(timeout: 10) && reset.isEnabled && reset.isHittable, app.debugDescription)
        reset.tap()
        captureCountdownWarning("countdown-reset-failed", "初期化できませんでした。元のファイルを保持しています。",
                                page: countdownManagement, earlier: true)
        XCTAssertFalse(add.isEnabled)
        tap("読み込みを再試行")
        XCTAssertTrue(app.staticTexts["保存したカウントダウンを読み込めません。端末内の登録は保持しています。"]
            .waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(add.isEnabled)
    }

    func testCountdownLegacyMigrationFailurePreservesSavedOrigin() {
        openCountdownManagement()
        captureCountdownWarning("countdown-migration-failed", "カウントダウンを移行できません。前の設定を保持しています。",
                                page: countdownManagement)
        XCTAssertTrue(app.buttons["countdown-automatic"].exists)
        app.launchArguments.removeAll { ["--reset-fixture", "--countdown-migration-warning"].contains($0) }
        app.launchArguments.append("--countdown-warning-relaunch")
        launchReady()
        openCountdownManagement()
        openCountdownAutomaticEditor()
        let preserved = visible(app.staticTexts["以前の起点日（未紐付け）"], navigation: countdownAutomaticEditor)
        XCTAssertTrue(preserved.exists)
    }

    func testCountdownSourceFetchAndOriginWarnings() {
        openCountdownManagement()
        openCountdownAutomaticEditor()
        captureCountdownWarning("countdown-source-required-year-unavailable",
                                "必要な年度の学校行事を確認できませんでした。学校行事の設定から再試行できます。",
                                page: countdownAutomaticEditor)
        tap("起点日を設定")
        XCTAssertTrue(app.buttons["起点日の変更を取り消す"].waitForExistence(timeout: 10), app.debugDescription)
        setWarningTestSwitch("自動表示を有効にする", enabled: false, page: countdownAutomaticEditor)
        captureCountdownWarning("countdown-target-changed",
                                "対象の試験が変わりました。起点日を選び直してください。他の編集中の設定は保持しています。",
                                page: countdownAutomaticEditor)
        tapToolbar("キャンセル", bar: countdownAutomaticEditor)
        screen(countdownManagement)

        tapToolbar("countdown-add", bar: countdownManagement)
        let school = app.buttons["学校行事を選ぶ"]
        XCTAssertTrue(school.waitForExistence(timeout: 10) && school.isEnabled && school.isHittable, app.debugDescription)
        school.tap()
        let picker = "学校行事を選ぶ"
        screen(picker)
        tap("この年度の学校行事を取得")
        captureCountdownWarning("countdown-source-fetch-failed",
                                "学校行事APIに接続できません。通信状態を確認して再試行してください。保存済みの結果は保持しています。",
                                page: picker)
        let retry = app.buttons["この年度の学校行事を取得"]
        XCTAssertTrue(retry.exists && retry.isEnabled, app.debugDescription)
    }

    func testCountdownClassOriginReadFailure() {
        openCountdownManagement()
        openCountdownAutomaticEditor()
        captureCountdownWarning("countdown-origin-unreadable", "保存した起点日を読み込めないため、確認できる試験情報から自動で計算しています。",
                                page: countdownAutomaticEditor)
        XCTAssertFalse(app.buttons["この試験だけ起点日を変更"].exists, app.debugDescription)
        XCTAssertFalse(app.buttons["起点日を設定"].exists, app.debugDescription)
    }

    func testNotificationWarningAfterAuthorizationErrors() {
        tab("設定")
        openNotificationSettings()
        let toggle = visible(app.switches["時間割変更"], navigation: "通知")
        XCTAssertEqual(toggle.value as? String, "0")
        tapNativeSwitch(toggle, navigation: "通知", thumbDragDuration: scheduleSwitchDragDuration)
        captureCountdownWarning("schedule-notification-permission-check-failed", "通知の許可を確認できませんでした。", page: "通知")
        XCTAssertEqual(toggle.value as? String, "0")
        XCTAssertTrue(app.buttons["iPhoneの設定を開く"].exists)

        app.launchArguments.removeAll { $0 == "--notification-authorization-failure" }
        app.launchArguments.append("--notification-permission-probe")
        launchReady()
        tab("設定")
        openNotificationSettings()
        enableChangeNotifications(thumbDragDuration: scheduleSwitchDragDuration)
        app.launchArguments.removeAll { ["--reset-fixture", "--notification-permission-probe"].contains($0) }
        app.launchArguments += ["--updated-changes", "--schedule-notification-registration-failure"]
        launchReady()
        tab("設定")
        openNotificationSettings()
        captureCountdownWarning("schedule-notification-registration-failed", "更新通知を送信できませんでした。次の更新確認で再試行します。",
                                page: "通知")
        XCTAssertEqual(app.switches["時間割変更"].value as? String, "1", app.debugDescription)
    }

    func testNotificationPermissionPromptAndDenial() {
        tab("設定")
        openNotificationSettings()
        let toggle = visible(app.switches["時間割変更"], navigation: "通知")
        XCTAssertEqual(toggle.value as? String, "0")
        tapNativeSwitch(toggle, navigation: "通知", thumbDragDuration: scheduleSwitchDragDuration)
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let alert = system.alerts.matching(NSPredicate(format:
            "label CONTAINS %@ AND (label CONTAINS[c] %@ OR label CONTAINS %@)", app.label, "notification", "通知")).firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 45), "Require the actual system prompt on a fresh owned simulator")
        let deny = alert.buttons.matching(NSPredicate(format: "label == %@ OR label IN %@",
            "許可しない", ["Don’t Allow", "Don't Allow"])).firstMatch
        XCTAssertTrue(deny.waitForExistence(timeout: 10) && deny.isEnabled && deny.isHittable, system.debugDescription)
        captureWarningEvidence("schedule-notification-system-prompt", anchor: alert, viewport: system.frame, systemScreen: true)
        deny.tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 10), system.debugDescription)
        captureCountdownWarning("schedule-notification-settings-denied", "iPhoneの設定で通知を許可してください。", page: "通知")
        XCTAssertEqual(toggle.value as? String, "0", app.debugDescription)
        let settings = visible(app.buttons["iPhoneの設定を開く"], navigation: "通知")
        XCTAssertTrue(settings.isEnabled && settings.isHittable, app.debugDescription)
    }
}
