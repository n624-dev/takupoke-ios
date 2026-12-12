import XCTest

extension ApplicationChecks {
    private func performanceLabel(_ name: String, inEditor: Bool = false) -> XCUIElement {
        app.staticTexts["fixture-" + (inEditor ? "editor-" : "") + "perf-" + name]
    }

    @discardableResult
    private func performanceReport(_ name: String, inEditor: Bool = false, timeout: TimeInterval = 30) -> String {
        let element = performanceLabel(name, inEditor: inEditor)
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "Missing performance observation: " + name)
        let value = element.label
        print("TAKUPOKE_PERFORMANCE_VERIFIED \(name) \(value)")
        return value
    }

    func testLargeWorkbookAcceptsInputAndClosesDuringVerification() {
        let review = "内容を確認・修正"
        let group = "学年が空欄の変更"
        tab("設定")
        visible(app.buttons["時間割ファイル"], navigation: "設定").tap()
        screen("時間割ファイル")
        visible(app.buttons["時間割変更の詳細を見る"], navigation: "時間割ファイル").tap()
        screen("時間割変更")
        visible(app.buttons[review], navigation: "時間割変更", searchEarlierRows: true).tap()
        screen(review)
        XCTAssertEqual(performanceReport("workbook-result-original", inEditor: true, timeout: 60),
                       "rows=9000;viable=false;issues=1")
        visible(app.buttons["change-group-year-0-2"], navigation: review).tap()
        screen(group)
        visible(app.buttons["change-editor-row-2"], navigation: group).tap()
        screen("2行目")
        let grade = visible(app.textFields["change-editor-field-0"], navigation: "2行目")
        grade.tap()
        waitForKeyboard()
        grade.typeText("0")
        let obsolete = performanceReport("workbook-obsolete-waiting", inEditor: true)
        XCTAssertTrue(obsolete.hasPrefix("generation="))

        grade.typeText(XCUIKeyboardKey.delete.rawValue + "1\n")
        XCTAssertEqual(performanceReport("workbook-input-during-validation", inEditor: true), obsolete)
        XCTAssertEqual(performanceReport("workbook-obsolete-cancelled", inEditor: true), obsolete)
        XCTAssertEqual(grade.value as? String, "1")
        XCTAssertEqual(performanceReport("workbook-result-latest", inEditor: true, timeout: 60),
                       "rows=9000;viable=true;issues=0")
        XCTAssertFalse(performanceLabel("workbook-result-obsolete", inEditor: true).exists)

        back(to: group)
        back(to: review)
        visible(app.buttons["シート・見出しの設定"], navigation: review).tap()
        let header = visible(app.textFields["fixture-workbook-header-6"], navigation: review)
        header.tap()
        waitForKeyboard()
        header.typeText("9\n")
        XCTAssertTrue((header.value as? String)?.contains("9") == true)
        let closing = performanceReport("workbook-closing-waiting", inEditor: true)
        XCTAssertTrue(closing.hasPrefix("generation="))
        XCTAssertNotEqual(closing, obsolete)
        XCTAssertFalse(app.navigationBars[review].buttons["反映する"].isEnabled)
        tapToolbar("閉じる", bar: review)
        XCTAssertTrue(app.navigationBars[review].waitForNonExistence(timeout: 10))
        screen("時間割変更")
        XCTAssertEqual(performanceReport("workbook-dismiss-during-validation"), closing)
        XCTAssertEqual(performanceReport("workbook-closing-cancelled"), closing)
        XCTAssertFalse(performanceLabel("workbook-closing-expired").exists)
        XCTAssertFalse(performanceLabel("workbook-result-closing").exists)
    }

    func testLargeServiceStatusDecodesWhileMainActorCanLeaveAndReload() {
        tab("設定")
        func openStatus() {
            visible(app.buttons["settings-status"], navigation: "設定").tap()
            screen("ステータス")
        }
        openStatus()
        let first = performanceReport("status-decoded-400", timeout: 60)
        XCTAssertTrue(first.contains("updates=3200;mainThread=false;mainTurnDuringDecode=true;"), first)
        XCTAssertTrue(first.contains(";mainTurnMs=") && !first.contains(";mainTurnMs=-1"), first)
        performanceReport("status-handoff-waiting")
        back(to: "設定")
        performanceReport("status-handoff-cancelled")
        XCTAssertFalse(performanceLabel("status-applied-400").exists)
        XCTAssertFalse(performanceLabel("status-handoff-expired").exists)

        openStatus()
        let next = performanceReport("status-decoded-160", timeout: 60)
        XCTAssertTrue(next.contains("updates=960;mainThread=false;mainTurnDuringDecode=true;"), next)
        XCTAssertTrue(next.contains(";mainTurnMs=") && !next.contains(";mainTurnMs=-1"), next)
        performanceReport("status-applied-160")
        performanceReport("status-stale-result-returned")
        performanceReport("status-cancelled-request-finished")
        XCTAssertFalse(performanceLabel("status-follow-up-expired").exists)
        let api = visible(app.buttons["status-service-9028864"], navigation: "ステータス")
        let healthy = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", "正常稼働"), object: api)
        XCTAssertEqual(XCTWaiter.wait(for: [healthy], timeout: 10), .completed)
        XCTAssertFalse(performanceLabel("status-applied-400").exists)
    }

    func testMappingLookupWeekConstructionAndMemoryForSmallAndNearLimitRules() {
        func requireMeasurement(ruleCount: Int) {
            let loaded = performanceReport("mapping-loaded")
            XCTAssertTrue(loaded.hasPrefix("rules=\(ruleCount);"), loaded)
            XCTAssertFalse(loaded.contains("Bytes=-1"), loaded)
            tab("時間割")
            XCTAssertTrue(app.scrollViews["timetable-week-grid"].waitForExistence(timeout: 30))
            XCTAssertTrue(performanceReport("mapping-grid-prepared").hasPrefix("days="))
            let laidOut = performanceReport("mapping-grid-laid-out")
            XCTAssertFalse(laidOut.contains("Bytes=-1"), laidOut)
            XCTAssertTrue(performanceReport("mapping-lookup", timeout: 75).hasPrefix("resolved=200;batch=40;"))
            let displayed = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "科目、架空科目甲")).firstMatch
            XCTAssertTrue(displayed.waitForExistence(timeout: 30))
        }
        func relaunchForMeasurement() {
            app.terminate()
            app.launchArguments.removeAll { ["--reset-fixture", "--mapping-performance-seed"].contains($0) }
            launchReady()
        }
        // A separate fresh process reads the real saved mapping. The
        // allocator has not already constructed the synthetic dictionary.
        relaunchForMeasurement()
        requireMeasurement(ruleCount: 25)
        app.terminate()
        app.launchArguments += ["--reset-fixture", "--mapping-performance-seed", "--mapping-near-limit"]
        launchReady()
        relaunchForMeasurement()
        requireMeasurement(ruleCount: 9_991)
    }
}
