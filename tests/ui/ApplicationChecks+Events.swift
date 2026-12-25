import XCTest
import UIKit

extension ApplicationChecks {
    func tapSchoolEventsInSettings() {
        let matches = app.collectionViews.buttons.matching(identifier: "settings-school-events")
        let settings = ui("設定", "Settings")
        let entry = visible(matches.firstMatch, navigation: settings, searchEarlierRows: true)
        guard entry.waitForExistence(timeout: 5), matches.count == 1,
              contained(entry, in: bodyViewport(navigation: settings)), entry.isEnabled, entry.isHittable
        else {
            XCTFail("Settings must expose one operable School Events link: " + app.debugDescription)
            return
        }
        entry.tap()
    }

    func testAuxiliaryReadFailuresKeepLessonsAndWarnUntilFilesRecover() {
        let warnings = [
            ui("試験・返却資料を確認できないため、通常の時間割を表示しています。", "Unable to verify the Exam and Exam Return documents, so the Regular Timetable is shown."),
            ui("学校行事を確認できないため、通常の時間割を表示しています。", "Unable to verify School Events, so the Regular Timetable is shown."),
        ]
        func lesson() -> XCUIElement {
            visible(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "架空科目A")).firstMatch)
        }
        func checkFailureWarnings() {
            for warning in warnings {
                let row = visible(app.staticTexts[warning])
                XCTAssertTrue(row.waitForExistence(timeout: 10), app.debugDescription)
            }
            XCTAssertFalse(app.staticTexts[ui("学校行事は未取得です。", "School Events have not been downloaded.")].exists, app.debugDescription)
        }
        func retry(_ title: String, warning: String) {
            let button = visible(app.buttons[title])
            guard button.waitForExistence(timeout: 5), contained(button, in: bodyViewport()),
                button.isEnabled, button.isHittable else {
                XCTFail("The real reload action must be operable: " + app.debugDescription)
                return
            }
            button.tap()
            XCTAssertTrue(app.staticTexts[warning].waitForExistence(timeout: 10), app.debugDescription)
        }
        checkFailureWarnings()
        captureWarningEvidence("home-auxiliary-special-load-failed", anchor: app.staticTexts[warnings[0]])
        captureWarningEvidence("home-auxiliary-events-load-failed", anchor: app.staticTexts[warnings[1]])
        retry(ui("試験・返却資料を再読み込み", "Reload Exam and Exam Return Documents"), warning: warnings[0])
        retry(ui("学校行事を再読み込み", "Reload School Events"), warning: warnings[1])
        let card = lesson()
        guard contained(card, in: bodyViewport()), card.isEnabled, card.isHittable else {
            XCTFail("Loaded Home lesson must remain usable: " + app.debugDescription)
            return
        }
        card.tap()
        screen(ui("授業詳細", "Lesson Details"))
        XCTAssertTrue(app.staticTexts["架空科目A"].exists, app.debugDescription)
        dismissLesson(title: ui("授業詳細", "Lesson Details"))
        XCTAssertTrue(app.navigationBars[ui("授業詳細", "Lesson Details")].waitForNonExistence(timeout: 10), app.debugDescription)
        screen(ui("たくポケ", "Takupoke"))
        tab(ui("時間割", "Timetable"))
        setWeekNoticeExpanded(true)
        checkFailureWarnings()
        captureWarningEvidence("week-auxiliary-special-load-failed", anchor: visible(app.staticTexts[warnings[0]], searchEarlierRows: true))
        captureWarningEvidence("week-auxiliary-events-load-failed", anchor: visible(app.staticTexts[warnings[1]]))
        XCTAssertTrue(lesson().exists, app.debugDescription)
        tab(ui("設定", "Settings"))
        tap(ui("時間割ファイル", "Timetable Files"))
        screen(ui("時間割ファイル", "Timetable Files"))
        let failedFiles = visible(app.buttons[ui("保存情報を再読み込み", "Reload Saved Information")].firstMatch)
        XCTAssertTrue(failedFiles.isEnabled && failedFiles.isHittable, app.debugDescription)
        captureWarningEvidence("files-exam-database-unreadable", anchor: failedFiles)
        app.terminate()
        app.launchArguments.removeAll { $0 == "--reset-fixture" || $0 == "--auxiliary-store-failures" }
        launchReady()
        // Only the owned obstructions were restored; use the original stores.
        for warning in warnings { XCTAssertFalse(app.staticTexts[warning].exists, app.debugDescription) }
        let recoveredLesson = lesson()
        XCTAssertTrue(recoveredLesson.exists, app.debugDescription)
        captureWarningEvidence("home-auxiliary-load-recovered", anchor: recoveredLesson)
        tab(ui("時間割", "Timetable"))
        if app.collectionViews.buttons.matching(identifier: "timetable-week-notice-disclosure").count != 0 {
            setWeekNoticeExpanded(true)
        }
        for warning in warnings { XCTAssertFalse(app.staticTexts[warning].exists, app.debugDescription) }
        XCTAssertTrue(lesson().exists, app.debugDescription)
    }

    func testEventCacheCorruptionKeepsHealthyYearAndAllowsExplicitRepair() {
        let warningText = ui(
            "2033年度の保存済み学校行事を読み取れません。正常な年度の結果は表示しています。該当年度を再取得してください。端末内の結果は削除していません。",
            "Unable to read the saved School Events for 2033. Events from readable years are still displayed. Download the affected years again. The results on this device are still saved.")
        let events = ui("学校行事", "School Events")
        let invalidYearText = ui("西暦1900〜9998の学校年度を入力してください。", "Enter a school year from 1900 through 9998.")
        let repairRequiredText = ui("再取得が必要", "Download Again")
        let warning = app.staticTexts.matching(NSPredicate(format: "label == %@", warningText)).firstMatch
        func selectYear(_ digits: String, replacing: Bool, dismissKeyboardFrom label: String) {
            let field = app.textFields[ui("学校年度（空欄なら現在の学校年度）", "School Year (Blank for Current School Year)")]
            for _ in 0..<6 {
                if field.exists && field.isHittable
                    && field.frame.minY >= app.navigationBars[events].frame.maxY
                {
                    break
                }
                app.swipeDown()
            }
            XCTAssertTrue(field.exists && field.isHittable, app.debugDescription)
            let keyboard = app.keyboards.firstMatch
            tapForKeyboard { field.tap() }
            field.typeText(
                (replacing ? String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4) : "") + digits)
            let entered = expectation(
                for: NSPredicate { _, _ in
                    field.exists && field.value as? String == digits
                }, evaluatedWith: field)
            let enteredResult = XCTWaiter.wait(for: [entered], timeout: 10)
            if enteredResult != .completed {
                let current = app.textFields[ui("学校年度（空欄なら現在の学校年度）", "School Year (Blank for Current School Year)")]
                let present = current.exists
                let value = present ? current.value as? String : nil
                let digits = value.flatMap { value in
                    value.utf8.count <= 16 && value.utf8.allSatisfy { (48...57).contains($0) }
                        ? value : nil
                }
                let keyboardCount = app.keyboards.allElementsBoundByIndex.count
                print("SYNTHETIC_YEAR_INPUT failed;present=\(present);digits=\(digits ?? "unavailable");"
                    + "keyboards=\(keyboardCount)")
            }
            XCTAssertEqual(enteredResult, .completed, "Actual school-year input must match all four digits")
            XCTAssertEqual(field.value as? String, digits, app.debugDescription)
            if keyboard.exists {
                let anchor = app.collectionViews.staticTexts[label]
                guard anchor.waitForExistence(timeout: 5),
                      contained(anchor, in: bodyViewport(navigation: events, requiresKeyboard: true)),
                      anchor.isHittable else {
                    XCTFail("School Events must expose a visible List label for the keyboard dismissal drag: "
                            + app.debugDescription)
                    return
                }
                let keyboardFrame = keyboard.frame
                let window = app.frame
                let endY = min(keyboardFrame.maxY, window.maxY) - 1
                let distance = endY - anchor.frame.midY
                guard usable(keyboardFrame), usable(window), distance >= keyboardFrame.height else {
                    XCTFail("School Events must have room for a downward keyboard dismissal drag: "
                            + app.debugDescription)
                    return
                }
                // The List uses interactive dismissal. Start on its visible
                // label and drag the number pad down toward the screen edge.
                let start = anchor.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                let end = start.withOffset(CGVector(dx: 0, dy: distance))
                start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0)
            }
            XCTAssertTrue(keyboard.waitForNonExistence(timeout: 10), app.debugDescription)
        }
        func openSavedEvent(_ year: Int, title: String) {
            let format = ui("label ENDSWITH %@", "label BEGINSWITH %@")
            let prefix = ui("年度の学校行事の詳細を見る", "View School Events Details for ")
            let detail = app.buttons.matching(NSPredicate(format: format, prefix)).firstMatch
            XCTAssertTrue(detail.waitForExistence(timeout: 10), app.debugDescription)
            XCTAssertEqual(
                detail.label,
                ui("\(year)年度の学校行事の詳細を見る", "View School Events Details for \(year)"),
                app.debugDescription)
            tap(detail.label)
            let event = app.staticTexts[title]
            XCTAssertTrue(event.waitForExistence(timeout: 10), app.debugDescription)
            let period = ui("年度の期間、\(year)年4月1日〜\(year + 1)年3月31日",
                            "School Year Range, Apr 1, \(year) – Mar 31, \(year + 1)")
            let periodLabel = app.collectionViews.staticTexts["events-school-year-range"]
            XCTAssertEqual(visible(periodLabel, searchEarlierRows: true).label, period, app.debugDescription)
            if title == "架空行事更新2033", !app.launchArguments.contains("--events-cache-probe") {
                captureWarningEvidence("events-year-cache-recovered", anchor: visible(event))
            }
            back(to: events)
        }
        tab(ui("設定", "Settings"))
        tapSchoolEventsInSettings()
        screen(events)
        selectYear("1899", replacing: false, dismissKeyboardFrom: invalidYearText)
        let invalidYear = app.staticTexts[invalidYearText]
        let invalidYearRow = visible(invalidYear, navigation: events)
        XCTAssertTrue(invalidYearRow.exists, app.debugDescription)
        XCTAssertFalse(app.buttons[ui("学校行事の更新を確認", "Check School Events for Updates")].exists, app.debugDescription)
        captureWarningEvidence("events-invalid-year", anchor: invalidYearRow)
        selectYear("2032", replacing: true, dismissKeyboardFrom: ui("更新状況、取得済み", "Update Status, Downloaded"))
        _ = visible(warning)
        XCTAssertTrue(app.buttons[ui("学校行事の更新を確認", "Check School Events for Updates")].isEnabled, app.debugDescription)
        recoveryScreenshot("ios-events-cache-warning")
        captureWarningEvidence("events-year-cache-corrupt", anchor: warning)
        openSavedEvent(2032, title: "架空正常行事2032")
        tap(ui("学校行事の更新を確認", "Check School Events for Updates"))
        let healthyUpdated = expectation(
            for: NSPredicate { _, _ in
                self.app.buttons[self.ui("学校行事の更新を確認", "Check School Events for Updates")].isEnabled && warning.exists
            }, evaluatedWith: app)
        wait(for: [healthyUpdated], timeout: 20)
        openSavedEvent(2032, title: "架空行事更新2032")
        XCTAssertTrue(warning.exists, app.debugDescription)
        selectYear("2033", replacing: true, dismissKeyboardFrom: repairRequiredText)
        _ = heading(repairRequiredText)
        XCTAssertTrue(app.buttons[ui("学校行事を再取得", "Download School Events Again")].isEnabled, app.debugDescription)
        tap(ui("学校行事を再取得", "Download School Events Again"))
        XCTAssertTrue(warning.waitForNonExistence(timeout: 20), app.debugDescription)
        openSavedEvent(2033, title: "架空行事更新2033")
        app.terminate()
        app.launchArguments = ["--events-cache-probe"] + NativeUILanguage.launchArguments
        launchReady()
        tab(ui("設定", "Settings"))
        tapSchoolEventsInSettings()
        screen(events)
        XCTAssertFalse(warning.exists, app.debugDescription)
        XCTAssertFalse(app.staticTexts[repairRequiredText].exists, app.debugDescription)
        openSavedEvent(2033, title: "架空行事更新2033")
        print(
            "SYNTHETIC_EVENTS_CACHE_UI healthy visible/fetch enabled; other-year fetch kept warning; actual same-year repair and process restart cleared warning"
        )
    }
    func testEventAvailabilityUsesCurrentDayAndAllSevenWeekDates() {
        let notice = "学校行事は未取得です。"
        let noClasses = "授業はありません。"
        func relaunch(_ arguments: [String]) {
            app.terminate()
            app.launchArguments =
                [
                    "--reset-fixture", "--events-year-coverage", "--normal-only",
                    "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP",
                ] + arguments
            launchReady()
        }
        func home(hasNotice: Bool, hasLesson: Bool, saysNoClasses: Bool) {
            tab("ホーム")
            let viewport = bodyViewport(navigation: "たくポケ")
            let headingQuery = app.collectionViews.staticTexts.matching(identifier: "今日の予定")
            let headings = headingQuery.allElementsBoundByAccessibilityElement
            XCTAssertLessThanOrEqual(headings.count, 1, "Require one current Home section heading")
            let headingFrame = headings.first?.frame ?? .null
            if !ObservedScreenGeometry.contains(headingFrame, in: viewport, scale: UIScreen.main.scale) {
                _ = visible(headingQuery.element(boundBy: 0), navigation: "たくポケ")
            }
            XCTAssertTrue(app.staticTexts["3月31日（木）"].exists, app.debugDescription)
            assertPresence(notice, expected: hasNotice)
            assertPresence(noClasses, expected: saysNoClasses)
            let lesson = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "架空年度確認科目A"))
                .firstMatch
            if hasLesson {
                XCTAssertTrue(lesson.waitForExistence(timeout: 10), app.debugDescription)
                XCTAssertTrue(lesson.isHittable, app.debugDescription)
            } else {
                let actual = app.buttons.matching(NSPredicate(
                    format: "label CONTAINS %@", "架空年度確認科目A")).allElementsBoundByIndex
                XCTAssertTrue(actual.isEmpty, app.debugDescription)
            }
        }
        func boundaryWeek(hasNotice: Bool) {
            tab("時間割")
            XCTAssertTrue(app.buttons["3月28日から4月3日"].waitForExistence(timeout: 10), app.debugDescription)
            if hasNotice || app.collectionViews.buttons.matching(identifier: "timetable-week-notice-disclosure").count != 0 {
                setWeekNoticeExpanded(true)
            }
            assertPresence(notice, expected: hasNotice)
        }
        func assertPresence(_ label: String, expected: Bool) {
            // Resolve actual matches once. An absent firstMatch.exists query
            // can stall iOS27 AX; an empty observation still means absent.
            let actual = app.staticTexts.matching(NSPredicate(
                format: "label == %@", label)).allElementsBoundByIndex
            XCTAssertEqual(!actual.isEmpty, expected, app.debugDescription)
        }
        // The only saved year is 2031; current 2032 lessons stay usable.
        home(hasNotice: true, hasLesson: true, saysNoClasses: false)
        boundaryWeek(hasNotice: true)
        relaunch(["--events-year-no-lessons"])
        home(hasNotice: true, hasLesson: false, saysNoClasses: false)
        // A valid 2032 payload contains one other day, not March 31.
        relaunch(["--events-year-current", "--events-year-no-lessons"])
        home(hasNotice: false, hasLesson: false, saysNoClasses: true)
        relaunch(["--events-year-current"])
        home(hasNotice: false, hasLesson: true, saysNoClasses: false)
        boundaryWeek(hasNotice: true)  // April 1–3 still need school year 2033.
        relaunch(["--events-year-both"])
        home(hasNotice: false, hasLesson: true, saysNoClasses: false)
        boundaryWeek(hasNotice: false)
        print(
            "SYNTHETIC_EVENTS_YEAR_UI past-only cache kept missing notice and usable lessons; no false no-classes; other-day yearly coverage; March28-April3 week required both school years"
        )
    }
}

extension ApplicationChecks {
    func testCountdownShowsProgressFromAnnouncementAndRestoresEditedLabel() {
        let label = "Fictional progress"
        let settings = "試験の自動表示"
        let cards = app.buttons.matching(identifier: "countdown-home-card")
        let card = cards.matching(NSPredicate(format: "label CONTAINS %@", "架空の進捗試験")).firstMatch
        tab("ホーム")
        XCTAssertTrue(visible(card, navigation: "たくポケ").exists, app.debugDescription)
        let progress = card.descendants(matching: .any)["countdown-progress"]
        XCTAssertFalse(progress.exists)
        XCTAssertFalse(card.label.contains("設定期間の経過率"), app.debugDescription)

        tab("設定")
        tap("カウントダウン")
        screen("カウントダウン")
        let automatic = visible(app.buttons["countdown-automatic"], navigation: "カウントダウン")
        XCTAssertTrue(automatic.isHittable, app.debugDescription)
        automatic.tap()
        screen(settings)
        let origin = app.descendants(matching: .any)["countdown-origin"]
        XCTAssertTrue(visible(origin, navigation: settings).exists, app.debugDescription)
        XCTAssertTrue((origin.label + (origin.value as? String ?? "")).contains("・自動"), app.debugDescription)
        let field = visible(app.textFields["countdown-progress-label"], navigation: settings)
        XCTAssertTrue(field.isHittable, app.debugDescription)
        let previous = field.value as? String ?? ""
        XCTAssertEqual(previous, "設定期間の経過率")
        tapForKeyboard { field.tap() }
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: previous.count) + label)
        let entered = expectation(
            for: NSPredicate(format: "value == %@", label), evaluatedWith: field)
        guard XCTWaiter.wait(for: [entered], timeout: 10) == .completed else {
            XCTFail("The progress label field must show the complete edited text before saving. \(field.debugDescription)")
            return
        }
        tapToolbar("countdown-save", bar: settings)
        screen("カウントダウン")

        app.terminate()
        app.launchArguments.removeAll { $0 == "--reset-fixture" }
        app.launchArguments.append("--countdown-progress-announced")
        launchReady()
        tab("ホーム")
        XCTAssertTrue(visible(card, navigation: "たくポケ").exists, app.debugDescription)
        XCTAssertTrue(card.label.contains(label) || (progress.exists && progress.label.contains(label)), app.debugDescription)
    }

    func testCountdownRegistersFollowsCalendarAndKeepsSourceWarningsConsistent() throws {
        let warning = ui("学校の元PDFと配信データに差異があるため、配信元の更新待ちです。端末で再取得しても解消しません。", "The school's original PDF differs from the distributed data, so an update from the data provider is pending. Downloading again on this device will not resolve this.")
        func identifying(_ identifier: String, title: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", identifier, title)).firstMatch
        }
        func openCountdown() {
            tab(ui("設定", "Settings"))
            tap(ui("カウントダウン", "Countdown"))
            screen(ui("カウントダウン", "Countdown"))
        }
        func fetchCurrentEvents(initial: Bool) {
            tab(ui("設定", "Settings"))
            tapSchoolEventsInSettings()
            let events = ui("学校行事", "School Events")
            screen(events)
            let action = initial ? ui("学校行事を取得", "Download School Events") : ui("学校行事の更新を確認", "Check School Events for Updates")
            let control = app.collectionViews.buttons.matching(NSPredicate(format: "label == %@", action)).firstMatch
            let match: (any XCUIElementSnapshot) -> Bool = { $0.elementType == .button && $0.label == action }
            _ = visible(control, navigation: events, missingRowScrollFraction: 0.25, matchingSnapshot: match)
            guard let current = observeVisibleTarget(matching: match, navigation: events, requiresKeyboard: false),
                  let button = current.target, button.isEnabled, control.isHittable,
                  ObservedScreenGeometry.contains(button.frame, in: current.viewport, scale: UIScreen.main.scale) else {
                XCTFail("School Events must expose a fully visible and enabled download or update button")
                return
            }
            let point = CGPoint(x: button.frame.midX, y: button.frame.midY)
            do {
                try NativeTestContacts.send([.init(start: point, end: point, duration: 0.1, pauseAfterLift: 0)],
                                            named: "Update school events")
            } catch {
                XCTFail("School Events contact failed: \(error)")
                return
            }
            let confirmed = visible(app.staticTexts[ui("最終確認", "Last Checked")],
                                    navigation: events, searchEarlierRows: true)
            XCTAssertTrue(confirmed.waitForExistence(timeout: 25), app.debugDescription)
        }
        func saveNamed(_ name: String) {
            let input = visible(app.textFields["countdown-name"])
            XCTAssertTrue(input.exists && input.isHittable, app.debugDescription)
            tapForKeyboard { input.tap() }
            input.typeText(name)
            // typeText can return before the app has applied every key; wait for the exact value.
            let typed = expectation(for: NSPredicate(format: "value == %@", name), evaluatedWith: input)
            XCTAssertEqual(XCTWaiter.wait(for: [typed], timeout: 10), .completed,
                           "The name field must show the complete text before saving. \(input.debugDescription)")
            let save = app.buttons["countdown-save"]
            XCTAssertTrue(save.isEnabled && save.isHittable, app.debugDescription)
            save.tap()
        }
        func matchingWarning() -> XCUIElement {
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", warning)).firstMatch
        }
        func verifyExam(named title: String) {
            let secondRange = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", ui("実施区間 2、", "Date Range 2,"))).firstMatch
            XCTAssertTrue(visible(secondRange, navigation: ui("予定の詳細", "Event Details")).exists, app.debugDescription)
            let officialName = app.staticTexts.matching(NSPredicate(format: "label == %@", ui("学校公表の名称、\(title)", "Published School Event Name, \(title)"))).firstMatch
            XCTAssertTrue(visible(officialName, navigation: ui("予定の詳細", "Event Details")).exists, app.debugDescription)
        }

        fetchCurrentEvents(initial: true)
        back(to: ui("設定", "Settings"))
        openCountdown()
        openCountdownAddOption(ui("自分で入力", "Enter Manually"), opens: ui("カウントダウンを設定", "Set Up Countdown"))
        saveNamed("Fictional personal plan")
        screen(ui("カウントダウン", "Countdown"))
        XCTAssertTrue(identifying("countdown-list-card", title: "Fictional personal plan").waitForExistence(timeout: 10), app.debugDescription)
        openCountdownAddOption(ui("学校行事を選ぶ", "Select School Event"), opens: ui("学校行事を選ぶ", "Select School Event"))
        let exam = visible(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "架空の分割試験A")).firstMatch)
        XCTAssertTrue(exam.exists && exam.isHittable, app.debugDescription)
        exam.tap()
        screen(ui("カウントダウンを設定", "Set Up Countdown"))
        saveNamed("Fictional exam alias")
        screen(ui("学校行事を選ぶ", "Select School Event"))
        back(to: ui("カウントダウン", "Countdown"))
        let fixed = visible(identifying("countdown-list-card", title: "Fictional exam alias"))
        XCTAssertTrue(fixed.exists && fixed.isHittable, app.debugDescription)
        fixed.tap()
        screen(ui("予定の詳細", "Event Details"))
        verifyExam(named: "架空の分割試験A")
        // #263: a school event keeps its own actions and no longer offers a copy as a personal event.
        let details = ui("予定の詳細", "Event Details")
        for action in [app.buttons[ui("編集", "Edit")], app.buttons[ui("学校行事を選び直す", "Select School Event Again")],
                       app.buttons["countdown-delete"]] {
            let control = visible(action.firstMatch, navigation: details)
            XCTAssertTrue(control.isEnabled && control.isHittable, app.debugDescription)
        }
        XCTAssertFalse(app.buttons[ui("自分で設定する予定として登録", "Add as a Personal Event")].exists, app.debugDescription)
        tab(ui("ホーム", "Home"))
        XCTAssertFalse(matchingWarning().exists, app.debugDescription)

        app.terminate()
        app.launchArguments.removeAll { $0 == "--reset-fixture" || $0 == "--countdown-source-checking" }
        app.launchArguments += ["--countdown-calendar-update", "--countdown-different-source"]
        launchReady()
        fetchCurrentEvents(initial: false)
        let currentWarning = app.collectionViews.staticTexts.matching(NSPredicate(format: "label == %@", warning)).element
        let current = visible(currentWarning, navigation: ui("学校行事", "School Events"))
        XCTAssertTrue(current.waitForExistence(timeout: 25), app.debugDescription)
        captureWarningEvidence("events-source-publication-waiting", anchor: current)
        let sourceStatus = app.staticTexts[ui("更新状況、更新待ち", "Update Status, Awaiting Update")]
        XCTAssertTrue(visible(sourceStatus, navigation: ui("学校行事", "School Events"), searchEarlierRows: true).exists, app.debugDescription)
        back(to: ui("設定", "Settings"))
        openCountdown()
        let restored = visible(identifying("countdown-list-card", title: "Fictional exam alias"))
        XCTAssertTrue(restored.exists && restored.isHittable, app.debugDescription)
        restored.tap()
        screen(ui("予定の詳細", "Event Details"))
        verifyExam(named: "架空訂正試験B")
        tab(ui("ホーム", "Home"))
        let homeWarning = visible(matchingWarning())
        XCTAssertTrue(homeWarning.exists, app.debugDescription)
        captureWarningEvidence("home-events-source-publication-waiting", anchor: homeWarning)
        tab(ui("時間割", "Timetable"))
        setWeekNoticeExpanded(true)
        let weekWarning = visible(matchingWarning())
        XCTAssertTrue(weekWarning.exists, app.debugDescription)
        captureWarningEvidence("week-events-source-publication-waiting", anchor: weekWarning)
    }
}

extension ApplicationChecks {
    func openCountdownAddOption(_ mode: String, opens destination: String) {
        let menu = app.buttons["countdown-add"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(menu.isEnabled && menu.isHittable, app.debugDescription)
        menu.tap()
        var selected: CGRect?
        var ambiguous = false
        let available = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard let root = try? self.app.snapshot(), let nodes = self.snapshotNodes(in: root),
                  self.usable(root.frame) else { return false }
            let choices = nodes.filter { $0.elementType == .button && $0.label == mode }
            if choices.count > 1 { ambiguous = true; return true }
            guard let choice = choices.first, choice.isEnabled, self.usable(choice.frame),
                  root.frame.contains(choice.frame) else { return false }
            selected = choice.frame
            return true
        }, object: nil)
        guard XCTWaiter.wait(for: [available], timeout: 5) == .completed, !ambiguous, let selected,
              app.state == .runningForeground else {
            XCTFail("The countdown menu must expose one enabled action for \(mode)")
            return
        }
        print("UI_COUNTDOWN_MENU label=\(mode) frame=\(selected)")
        // The popup's synthesized accessibility activation point can be invalid.
        // Deliver one physical contact to its observed frame and require its actual destination.
        let point = CGPoint(x: selected.midX, y: selected.midY)
        do {
            try NativeTestContacts.send([.init(start: point, end: point, duration: 0.1, pauseAfterLift: 0)],
                                        named: "Countdown menu action")
        } catch {
            XCTFail("Countdown menu contact failed: \(error)")
            return
        }
        screen(destination)
    }
}
