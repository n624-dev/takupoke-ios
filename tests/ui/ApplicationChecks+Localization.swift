import XCTest
import UIKit

extension ApplicationChecks {
    func testNativeLocalizedTabRoutesKeepSchoolData() {
        let links = ui("一覧", "Links")
        let timetable = ui("時間割", "Timetable")
        captureLocalizedScreen("localized-home", title: ui("たくポケ", "Takupoke"))

        tab(links)
        let schoolLink = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "架空リンクA")).firstMatch
        XCTAssertTrue(schoolLink.waitForExistence(timeout: 10), app.debugDescription)
        captureLocalizedScreen("localized-links", title: links)
        let hidden = ui("非表示のリンク", "Hidden Links")
        tapToolbar(hidden, bar: links)
        captureLocalizedScreen("localized-hidden-links", title: hidden)
        back(to: links)

        tab(timetable)
        captureLocalizedScreen("localized-timetable", title: timetable)
        let changes = ui("時間割変更一覧", "Timetable Changes")
        let changesList = visible(app.staticTexts[changes], navigation: timetable)
        captureWarningEvidence("localized-timetable-changes", anchor: changesList)
    }

    func testNativeLocalizedDataSettingsRoutes() {
        let settings = ui("設定", "Settings")
        let files = ui("時間割ファイル", "Timetable Files")
        let status = ui("ステータス", "Status")
        tab(settings)
        captureLocalizedScreen("localized-settings", title: settings)
        visible(app.buttons["settings-status"], navigation: settings).tap()
        captureLocalizedScreen("localized-status", title: status)
        back(to: settings)
        enterLocalizedSettings(files, capture: "localized-files")
        for (key, japanese, english) in [
            ("regular", "通常時間割", "Regular Timetable"),
            ("changes", "時間割変更", "Timetable Changes"),
            ("exam", "試験時間割", "Exam Timetable"),
            ("return", "試験返却時間割", "Exam Return Timetable"),
        ] {
            tap(ui("\(japanese)の詳細を見る", "View \(english) Details"))
            captureLocalizedScreen("localized-files-" + key, title: ui(japanese, english))
            back(to: files)
        }
        back(to: settings)
        enterLocalizedSettings(ui("学校行事", "School Events"), capture: "localized-school-events")
        back(to: settings)
        let account = ui("リンク・名称・授業時刻", "Links, Name Data, and Lesson Times")
        enterLocalizedSettings(account, capture: "localized-account-data")
        for (key, title) in [("links", ui("リンク一覧", "Links")), ("names", ui("名称データ", "Name Data")),
                             ("times", ui("授業時刻", "Lesson Times"))] {
            enterLocalizedSettings(title, capture: "localized-account-data-" + key)
            back(to: account)
        }
        back(to: settings)
        enterLocalizedSettings(ui("カウントダウン", "Countdown"), capture: "localized-countdown")
    }

    func testNativeLocalizedSupportAndSetupRoutes() {
        let settings = ui("設定", "Settings")
        tab(settings)
        enterLocalizedSettings(ui("端末内AIモデル", "On-Device AI Models"), capture: "localized-ai-models")
        back(to: settings)
        enterLocalizedSettings(ui("通知", "Notifications"), capture: "localized-notification-settings")
        back(to: settings)
        tap(ui("初期設定", "Setup"))
        let pages = [("data", ui("データを取得", "Download Data")), ("files", ui("時間割ファイル", "Timetable Files")),
                     ("class", ui("クラス", "Class")), ("notifications", ui("通知", "Notifications"))]
        for (index, page) in pages.enumerated() {
            captureLocalizedScreen("localized-setup-" + page.0, title: page.1)
            if index < pages.count - 1 { tapSetupNext(from: page.1) }
        }
        tapToolbar(ui("あとで設定", "Set Up Later"), bar: pages[3].1)
        screen(settings)
        enterLocalizedSettings(ui("使い方", "Help"), capture: "localized-help")
        back(to: settings)
        let about = ui("このアプリについて", "About")
        enterLocalizedSettings(about, capture: "localized-about")
        for (key, title) in [("terms", ui("利用規約", "Terms of Use")), ("privacy", ui("プライバシーポリシー", "Privacy Policy")),
                             ("licenses", ui("オープンソースライセンス", "Open Source Licenses"))] {
            enterLocalizedSettings(title, capture: "localized-about-" + key)
            back(to: about)
        }
    }

    func testNativeUnsupportedLanguageFallsBackToJapanese() {
        XCTAssertEqual(NativeUILanguage.language, "fr")
        XCTAssertTrue(app.tabBars.buttons["ホーム"].exists)
        XCTAssertFalse(app.tabBars.buttons["Home"].exists)
        captureLocalizedScreen("localized-unsupported-language", title: "たくポケ")
    }

    func testNativePseudolanguageExpandsRealTabLabels() {
        let home = app.tabBars.buttons.matching(NSPredicate(format: "label MATCHES %@", ".*Home.*Home.*")).firstMatch
        XCTAssertTrue(home.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(home.isHittable, app.debugDescription)
        XCTAssertTrue(contained(home, in: app.frame))
        captureWarningEvidence("localized-pseudolanguage", anchor: home, viewport: app.frame)
    }

    func testNativeSettingsLanguageChangeKeepsSavedClass() {
        // Every launch after this point leaves language and region selection to
        // iOS Settings. Keep this test's synthetic stores across the changes.
        app.launchArguments.removeAll()
        let preferences = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        func selectLanguage(_ name: String) {
            preferences.terminate()
            preferences.launch()
            let apps = preferences.cells.containing(.staticText, identifier: "Apps").firstMatch
            for _ in 0..<6 where !apps.isHittable { preferences.swipeUp() }
            XCTAssertTrue(apps.isHittable, preferences.debugDescription)
            apps.tap()
            let search = preferences.searchFields.firstMatch
            XCTAssertTrue(search.waitForExistence(timeout: 10), preferences.debugDescription)
            search.tap()
            search.typeText("Takupoke")
            let entry = preferences.cells.containing(.staticText, identifier: "Takupoke").firstMatch
            XCTAssertTrue(entry.waitForExistence(timeout: 10), preferences.debugDescription)
            entry.tap()
            let language = preferences.cells.containing(.staticText, identifier: "Language").firstMatch
            XCTAssertTrue(language.waitForExistence(timeout: 10), preferences.debugDescription)
            language.tap()
            let choice = preferences.staticTexts.matching(NSPredicate(format: "label == %@ OR label == %@",
                name, name == "Japanese" ? "日本語" : name)).firstMatch
            for _ in 0..<4 where !choice.isHittable { preferences.swipeUp() }
            XCTAssertTrue(choice.isHittable, preferences.debugDescription)
            choice.tap()
            preferences.terminate()
            launchReady(waitForReadyMarker: false)
        }
        selectLanguage("English")
        let english = app.tabBars.buttons["Settings"]
        XCTAssertTrue(english.waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertTrue(pressNativeTabIcon("Settings", in: app, timeout: 45))
        let savedClass = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Class")).firstMatch
        let englishClass = visible(savedClass, navigation: "Settings", allowPartiallyVisibleScrollLabels: true)
        XCTAssertTrue(englishClass.label.contains("3-IT"), app.debugDescription)
        englishClass.tap()
        tap("Class")
        tap("4-IT")
        XCTAssertTrue(app.switches["Also Show Lessons for International Students"].exists, app.debugDescription)

        selectLanguage("Japanese")
        XCTAssertTrue(app.tabBars.buttons["設定"].waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertTrue(pressNativeTabIcon("設定", in: app, timeout: 45))
        let japaneseClass = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "クラス")).firstMatch
        XCTAssertTrue(visible(japaneseClass, navigation: "設定", allowPartiallyVisibleScrollLabels: true)
            .label.contains("4-IT"), app.debugDescription)
        XCTAssertFalse(app.tabBars.buttons["Settings"].exists)
    }

    func testNativeIPadCompatibilityInBothOrientations() {
        let device = XCUIDevice.shared
        defer { device.orientation = .portrait }
        for (name, orientation) in [("portrait", UIDeviceOrientation.portrait), ("landscape", .landscapeLeft)] {
            device.orientation = orientation
            let observed = expectation(for: NSPredicate { _, _ in device.orientation == orientation }, evaluatedWith: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [observed], timeout: 15), .completed)
            let home = app.tabBars.buttons[ui("ホーム", "Home")]
            XCTAssertTrue(home.waitForExistence(timeout: 15))
            XCTAssertTrue(home.isHittable)
            XCTAssertGreaterThan(app.frame.height, app.frame.width, "The distributed iPhone app keeps portrait layout")
            captureWarningEvidence("localized-ipad-" + name, anchor: home, viewport: app.frame, systemScreen: true)
        }
    }

    private func enterLocalizedSettings(_ title: String, capture: String) {
        tap(title)
        captureLocalizedScreen(capture, title: title)
    }

    private func captureLocalizedScreen(_ checkpoint: String, title: String) {
        let bar = app.navigationBars[title]
        XCTAssertTrue(bar.waitForExistence(timeout: 20), app.debugDescription)
        captureWarningEvidence(checkpoint, anchor: bar, viewport: app.frame)
    }
}
