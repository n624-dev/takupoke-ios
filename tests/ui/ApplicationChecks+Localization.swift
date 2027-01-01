import XCTest
import UIKit

extension ApplicationChecks {
    func testNativeLocalizedTabRoutesKeepSchoolData() {
        let links = ui("リンク", "Links")
        let timetable = ui("時間割", "Timetable")
        captureLocalizedScreen("localized-home", title: ui("たくポケ", "Takupoke"))
        if NativeUILanguage.language == "en" {
            let date = app.staticTexts.matching(NSPredicate(
                format: "label MATCHES %@", #"(Mon|Tue|Wed|Thu|Fri|Sat|Sun), [A-Z][a-z]{2} [0-9]{1,2}"#))
            XCTAssertEqual(date.count, 1)
        }

        let learning = ui("学習", "Learning")
        tab(learning)
        captureLocalizedScreen("localized-learning", title: learning)
        openLinks()
        let schoolLink = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "架空リンクA")).firstMatch
        XCTAssertTrue(schoolLink.waitForExistence(timeout: 10), app.debugDescription)
        captureLocalizedScreen("localized-links", title: links)
        let hidden = ui("非表示のリンク", "Hidden Links")
        tapToolbar(hidden, bar: links)
        captureLocalizedScreen("localized-hidden-links", title: hidden)
        back(to: links)

        tab(timetable)
        captureLocalizedScreen("localized-timetable", title: timetable)
        let lesson = app.scrollViews["timetable-week-grid"].buttons.matching(
            NSPredicate(format: "label CONTAINS %@", "架空科目A")).firstMatch
        XCTAssertTrue(lesson.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(lesson.label.contains(ui("科目", "Subject")), app.debugDescription)

        let calendar = visible(app.buttons.matching(identifier: "timetable-week-calendar").firstMatch, navigation: timetable)
        XCTAssertTrue(calendar.isEnabled && calendar.isHittable, app.debugDescription)
        if NativeUILanguage.language == "en" {
            verifyEnglishWeekArrows()
        }
        calendar.tap()
        let weekPicker = ui("週を選ぶ", "Select Week")
        let confirmWeek = app.navigationBars[weekPicker].buttons[ui("この週へ移動", "Go to Selected Week")]
        XCTAssertTrue(confirmWeek.waitForExistence(timeout: 5) && confirmWeek.isEnabled && confirmWeek.isHittable)
        captureLocalizedScreen("localized-week-picker", title: weekPicker)
        tapToolbar(ui("キャンセル", "Cancel"), bar: weekPicker)
        XCTAssertTrue(app.navigationBars[weekPicker].waitForNonExistence(timeout: 15), app.debugDescription)
        let changes = ui("時間割変更一覧", "Timetable Changes")
        let changesList = visible(app.staticTexts[changes], navigation: timetable)
        captureWarningEvidence("localized-timetable-changes", anchor: changesList)
        let target = ui("対象クラス", "Target Classes")
        let filter = visible(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", target)).firstMatch,
                             navigation: timetable)
        XCTAssertTrue(filter.isEnabled && filter.isHittable, app.debugDescription)
        filter.tap()
        let classFilter = ui("変更一覧のクラス", "Classes for Changes")
        screen(classFilter)
        let apply = app.navigationBars[classFilter].buttons[ui("適用", "Apply")]
        XCTAssertTrue(apply.waitForExistence(timeout: 10) && apply.isEnabled, app.debugDescription)
        captureWarningEvidence("localized-timetable-target-classes", anchor: apply, viewport: app.frame)
    }

    private func verifyEnglishWeekArrows() {
        guard let root = try? app.snapshot(), let nodes = snapshotNodes(in: root),
              let date = nodes.first(where: { $0.elementType == .button &&
                  $0.identifier == "timetable-week-calendar" }) else {
            XCTFail("The English week selector must expose its real calendar button")
            return
        }
        let previous = nodes.filter { $0.elementType == .button && $0.label == "Previous Week" }
        let next = nodes.filter { $0.elementType == .button && $0.label == "Next Week" }
        XCTAssertFalse(previous.isEmpty && next.isEmpty, "Expected at least one available week arrow")
        for arrows in [previous, next] {
            XCTAssertLessThanOrEqual(arrows.count, 1)
            for arrow in arrows {
                XCTAssertTrue(arrow.isEnabled)
                XCTAssertGreaterThanOrEqual(arrow.frame.width, 44)
                XCTAssertGreaterThanOrEqual(arrow.frame.height, 44)
                XCTAssertEqual(arrow.frame.midY, date.frame.midY, accuracy: 1)
            }
        }
        if let arrow = previous.first { XCTAssertLessThanOrEqual(arrow.frame.maxX, date.frame.minX) }
        if let arrow = next.first { XCTAssertGreaterThanOrEqual(arrow.frame.minX, date.frame.maxX) }
    }

    func testNativeLocalizedDataSettingsRoutes() throws {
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
        let events = ui("学校行事", "School Events")
        enterLocalizedSettings(events, capture: "localized-school-events")
        let detailLabel = ui("年度の学校行事の詳細を見る", "View School Events Details for ")
        let detailFormat = ui("label ENDSWITH %@", "label BEGINSWITH %@")
        let eventsDetail = visible(app.buttons.matching(NSPredicate(format: detailFormat, detailLabel)).firstMatch,
                                   navigation: events)
        XCTAssertTrue(eventsDetail.isEnabled && eventsDetail.isHittable, app.debugDescription)
        eventsDetail.tap()
        let savedEvent = visible(app.staticTexts["架空行事A"], navigation: events)
        captureWarningEvidence("localized-school-events-detail", anchor: savedEvent)
        back(to: events)
        XCTAssertTrue(savedEvent.waitForNonExistence(timeout: 10), app.debugDescription)
        back(to: settings)
        let account = ui("リンク・シラバス・授業時刻", "Data & Updates")
        tap(ui("リンク・シラバス・授業時刻", "Links, Syllabus, and Lesson Times"))
        captureLocalizedScreen("localized-account-data", title: account)
        for (key, title) in [("links", ui("リンク一覧", "Links")), ("syllabus", ui("シラバス", "Syllabus")),
                             ("times", ui("授業時刻", "Lesson Times"))] {
            let detail = try localizedListButton(title, on: account, includesStatus: true)
            detail.tap()
            captureLocalizedScreen("localized-account-data-" + key, title: title)
            back(to: account)
        }
        back(to: settings)
        let countdown = ui("カウントダウン", "Countdown")
        enterLocalizedSettings(countdown, capture: "localized-countdown")
        visible(app.buttons["countdown-automatic"], navigation: countdown).tap()
        let automatic = ui("試験の自動表示", "Exam Countdown")
        screen(automatic)
        let toggle = app.collectionViews.switches[ui("自動表示を有効にする", "Automatic Countdown")]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5) && toggle.isEnabled && toggle.isHittable)
        if NativeUILanguage.language == "en" {
            XCTAssertFalse(app.collectionViews.staticTexts["Automatically Show Exams"].exists)
        }
        captureLocalizedScreen("localized-countdown-automatic", title: automatic)
        back(to: countdown)
        let editor = ui("カウントダウンを設定", "Set Up Countdown")
        openCountdownAddOption(ui("自分で入力", "Enter Manually"), opens: editor)
        captureLocalizedScreen("localized-countdown-editor", title: editor)
    }

    func testNativeLocalizedClassAndDepartmentSettings() throws {
        let settings = ui("設定", "Settings")
        let classTitle = ui("クラス", "Class")
        tab(settings)
        let classRow = visible(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", classTitle)).firstMatch,
                               navigation: settings)
        XCTAssertTrue(classRow.isEnabled && classRow.isHittable && classRow.label.contains("3-IT"), app.debugDescription)
        classRow.tap()
        screen(classTitle)
        let international = visible(app.switches[ui("留学生向けの授業も表示", "Also Show Lessons for International Students")],
                                    navigation: classTitle)
        XCTAssertTrue(international.isEnabled)
        captureWarningEvidence("localized-class-settings", anchor: international)
        back(to: settings)

        let department = ui("シラバスの学科", "Syllabus Department")
        let syllabus = visible(app.buttons["syllabus-department"], navigation: settings)
        XCTAssertTrue(syllabus.isEnabled && syllabus.isHittable, app.debugDescription)
        syllabus.tap()
        screen(department)
        let noDepartment = ui("学科を選択しない", "No Department Selected")
        let choice = try localizedListButton(noDepartment, on: department, searchEarlierRows: true)
        let schoolDepartment = NSPredicate(format: "label == %@", "通信ネットワーク工学科（2026年度以降入学者）")
        XCTAssertEqual(app.collectionViews.buttons.matching(schoolDepartment).count, 1, app.debugDescription)
        captureWarningEvidence("localized-syllabus-department", anchor: choice)
    }

    func testNativeLocalizedSupportAndSetupRoutes() {
        let settings = ui("設定", "Settings")
        tab(settings)
        enterLocalizedSettings(ui("端末内AIモデル", "On-Device AI Models"), capture: "localized-ai-models")
        back(to: settings)
        enterLocalizedSettings(ui("通知", "Notifications"), capture: "localized-notification-settings")
        back(to: settings)
        tap(ui("初期設定", "Setup"))
        let pages = [("data", ui("データを取得", "Download Data")), ("onedrive", ui("OneDriveの準備", "Set Up OneDrive")),
                     ("files", ui("時間割ファイル", "Timetable Files")), ("class", ui("クラス", "Class")),
                     ("notifications", ui("通知", "Notifications")), ("events", ui("学校行事", "School Events"))]
        for (index, page) in pages.enumerated() {
            captureLocalizedScreen("localized-setup-" + page.0, title: page.1)
            if index < pages.count - 1 { tapSetupNext(from: page.1) }
        }
        tapToolbar(ui("あとで設定", "Set Up Later"), bar: pages[pages.count - 1].1)
        screen(settings)
        let help = ui("使い方", "Help")
        enterLocalizedSettings(help, capture: "localized-help")
        for (key, title) in [("start", ui("はじめに", "Getting Started")), ("timetable", ui("時間割を見る", "View Timetable")),
                             ("links", ui("リンクを使う", "Using Links")), ("updates", ui("更新と通知", "Updates and Notifications")),
                             ("troubleshooting", ui("困ったとき", "Troubleshooting"))] {
            enterLocalizedSettings(title, capture: "localized-help-" + key)
            back(to: help)
        }
        back(to: settings)
        let about = ui("このアプリについて", "About")
        enterLocalizedSettings(about, capture: "localized-about")
        for (key, title) in [("terms", ui("利用規約", "Terms of Use")), ("privacy", ui("プライバシーポリシー", "Privacy Policy")),
                             ("licenses", ui("オープンソースライセンス", "Open Source Licenses"))] {
            enterLocalizedSettings(title, capture: "localized-about-" + key)
            if key == "licenses" {
                for (licenseKey, name) in [("zipfoundation", "ZIPFoundation"), ("schedule-csv", "denpa-schedule-csv"),
                                           ("grdb", "GRDB.swift")] {
                    tap(name)
                    screen(name)
                    let text = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Copyright")).firstMatch
                    XCTAssertTrue(text.waitForExistence(timeout: 10), app.debugDescription)
                    captureLocalizedScreen("localized-license-" + licenseKey, title: name)
                    back(to: title)
                }
            }
            back(to: about)
        }
    }

    func testNativeUnsupportedLanguageFallsBackToJapanese() {
        XCTAssertEqual(NativeUILanguage.language, "fr")
        XCTAssertTrue(app.tabBars.buttons["ホーム"].exists)
        XCTAssertFalse(app.tabBars.buttons["Home"].exists)
        let pattern = #"\A[0-9]{1,2}月[0-9]{1,2}日（[月火水木金土日]）\z"#
        let dateIsVisible = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard let root = try? self.app.snapshot(), self.usable(root.frame),
                  let nodes = self.snapshotNodes(in: root) else { return false }
            let lists = nodes.filter { $0.elementType == .collectionView && self.usable($0.frame) }
            guard lists.count == 1, let home = lists.first,
                  let rows = self.snapshotNodes(in: home) else { return false }
            let dates = rows.filter {
                $0.elementType == .staticText && $0.label.range(of: pattern, options: .regularExpression) != nil
            }
            guard dates.count == 1, let date = dates.first else { return false }
            return self.usable(date.frame) && root.frame.contains(date.frame) && home.frame.contains(date.frame)
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [dateIsVisible], timeout: 10), .completed, app.debugDescription)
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
        ensureJapaneseIsAPreferredSystemLanguage()
        selectSystemAppLanguage("English")
        launchReady(waitForReadyMarker: false)
        confirmSwitchedNativeLocale(in: app, language: "en")
        let english = app.tabBars.buttons["Settings"]
        XCTAssertTrue(english.waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertTrue(pressNativeTabIcon("Settings", in: app, timeout: 45))
        let savedClass = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Class")).firstMatch
        let englishClass = visible(savedClass, navigation: "Settings", allowPartiallyVisibleScrollLabels: true)
        XCTAssertTrue(englishClass.label.contains("3-IT"), app.debugDescription)
        captureWarningEvidence("localized-settings-switched-english", anchor: englishClass)
        englishClass.tap()
        tap("Class")
        tap("4-IT")
        XCTAssertTrue(app.switches["Also Show Lessons for International Students"].exists, app.debugDescription)

        selectSystemAppLanguage("Japanese")
        launchReady(waitForReadyMarker: false)
        confirmSwitchedNativeLocale(in: app, language: "ja")
        XCTAssertTrue(app.tabBars.buttons["設定"].waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertTrue(pressNativeTabIcon("設定", in: app, timeout: 45))
        let japaneseClass = visible(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "クラス")).firstMatch,
                                    navigation: "設定", allowPartiallyVisibleScrollLabels: true)
        XCTAssertTrue(japaneseClass.label.contains("4-IT"), app.debugDescription)
        captureWarningEvidence("localized-settings-switched-japanese", anchor: japaneseClass)
        XCTAssertFalse(app.tabBars.buttons["Settings"].exists)
    }

    func testNativeIPadInBothOrientations() {
        let device = XCUIDevice.shared
        defer { device.orientation = .portrait }
        for (name, orientation) in [("portrait", UIDeviceOrientation.portrait), ("landscape", .landscapeLeft)] {
            device.orientation = orientation
            let observed = expectation(for: NSPredicate { _, _ in device.orientation == orientation }, evaluatedWith: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [observed], timeout: 15), .completed)
            // #252: the native iPad tabs are at the top, not in a tab bar (NativeTabActivation.swift).
            XCTAssertTrue(waitForNativeTab(ui("ホーム", "Home"), in: app, timeout: 15), app.debugDescription)
            let home = app.buttons[ui("ホーム", "Home")].firstMatch
            XCTAssertTrue(home.isHittable, app.debugDescription)
            let raster = XCUIScreen.main.screenshot().image.cgImage
            let displayWidth = CGFloat(raster?.width ?? 0) / UIScreen.main.scale
            let content = app.collectionViews.firstMatch
            XCTAssertGreaterThan(displayWidth, 700, "Require an actual iPad display")
            XCTAssertTrue(content.exists, app.debugDescription)
            // #252: the native iPad app fills the display and turns with it.
            let rasterLongSide = CGFloat(max(raster?.width ?? 0, raster?.height ?? 0)) / UIScreen.main.scale
            XCTAssertEqual(max(app.frame.width, app.frame.height), rasterLongSide, accuracy: 1, "Require the native iPad window")
            XCTAssertGreaterThan(content.frame.width, 0, app.debugDescription)
            if orientation.isLandscape {
                XCTAssertGreaterThan(app.frame.width, app.frame.height, "Require a landscape app window")
            } else {
                XCTAssertGreaterThan(app.frame.height, app.frame.width, "Require a portrait app window")
            }
            let window = ObservedScreenGeometry.windowFrame(containing: home.frame, app: app.frame,
                windows: app.windows.allElementsBoundByAccessibilityElement.map(\.frame), scale: UIScreen.main.scale)
            captureWarningEvidence("localized-ipad-" + name, anchor: home, viewport: window, systemScreen: true)
        }
    }

    func ensureJapaneseIsAPreferredSystemLanguage() {
        let preferences = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        func setting(_ title: String) -> XCUIElement {
            let row = preferences.staticTexts[title].firstMatch
            for _ in 0..<6 where !row.isHittable { preferences.swipeUp() }
            XCTAssertTrue(row.isHittable, preferences.debugDescription)
            return row
        }
        preferences.launch()
        setting("General").tap()
        XCTAssertTrue(preferences.navigationBars["General"].waitForExistence(timeout: 10), preferences.debugDescription)
        setting("Language & Region").tap()
        let languages = preferences.navigationBars["Language & Region"]
        XCTAssertTrue(languages.waitForExistence(timeout: 10), preferences.debugDescription)
        let japaneseLabel = NSPredicate(format: "label == %@ OR label == %@", "Japanese", "日本語")
        let preferredJapanese = preferences.cells.matching(japaneseLabel)
        XCTAssertEqual(preferredJapanese.count, 1, preferences.debugDescription)
        XCTAssertEqual(preferences.cells["en-US"].value as? String, "iPhone Language", preferences.debugDescription)
        preferences.terminate()
    }

    func selectSystemAppLanguage(_ name: String) {
        let preferences = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        // On a Simulator that became ready one or two minutes ago, Settings leaves the Apps list empty, and a
        // relaunch did not help in six of six runs; tools/test-app-ui.sh therefore waits before these cases.
        for launch in 1...2 {
            preferences.launch()
            let apps = preferences.cells.containing(.staticText, identifier: "Apps").firstMatch
            for _ in 0..<6 where !apps.isHittable { preferences.swipeUp() }
            XCTAssertTrue(apps.isHittable, preferences.debugDescription)
            apps.tap()
            // Wait for the Apps page itself; the previous list stays on screen during the push animation.
            XCTAssertTrue(preferences.navigationBars["Apps"].waitForExistence(timeout: 10), preferences.debugDescription)
            let listed = preferences.navigationBars["Apps"].exists
                && preferences.collectionViews.firstMatch.cells.firstMatch.waitForExistence(timeout: 20)
            if listed || launch == 2 { break }
            print("TAKUPOKE_SETTINGS_APPS_EMPTY relaunch=1")
            preferences.terminate()
        }
        // Scroll the alphabetical Apps list instead of searching. The Settings search field's
        // keyboard did not appear on loaded iOS 27 runners (release 49168143989, both language cases),
        // and Settings runs outside the fixture, so the fixture cannot report that OS path.
        let entry = preferences.cells.containing(.staticText, identifier: "Takupoke").firstMatch
        for _ in 0..<20 where !(entry.exists && entry.isHittable) { preferences.swipeUp() }
        XCTAssertTrue(entry.isHittable, preferences.debugDescription)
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
    }

    private func enterLocalizedSettings(_ title: String, capture: String) {
        tap(title)
        captureLocalizedScreen(capture, title: title)
    }

    private func localizedListButton(_ title: String, on page: String, includesStatus: Bool = false,
                                     searchEarlierRows: Bool = false) throws -> XCUIElement {
        // Acquisition rows combine their localized name and status into the navigation button's label.
        let label = includesStatus ? "\(title), " : title
        let predicate = NSPredicate(format: includesStatus ? "label BEGINSWITH %@" : "label == %@", label)
        let buttons = app.collectionViews.buttons.matching(predicate)
        let row = visible(buttons.firstMatch, navigation: page, searchEarlierRows: searchEarlierRows,
            matchingSnapshot: { node in
                node.elementType == .button && (includesStatus ? node.label.hasPrefix(label) : node.label == label)
            })
        let operable = row.waitForExistence(timeout: 5) && buttons.count == 1
            && contained(row, in: bodyViewport(navigation: page)) && row.isEnabled && row.isHittable
        return try XCTUnwrap(operable ? row : nil, "Expected one fully visible \(title) list button on \(page): " + app.debugDescription)
    }

    private func captureLocalizedScreen(_ checkpoint: String, title: String) {
        let bar = app.navigationBars[title]
        XCTAssertTrue(bar.waitForExistence(timeout: 20), app.debugDescription)
        captureWarningEvidence(checkpoint, anchor: bar, viewport: app.frame)
    }
}
