import XCTest
import UIKit
import CryptoKit

extension ApplicationChecks {
    func testHomeClockSettingChangesAcrossBoundariesUpdateTheActualInProgressLabel() {
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "架空境界確認科目A")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(card.label.contains("授業中"), app.debugDescription)
        let begin = app.buttons["開始境界で設定変更"]
        XCTAssertTrue(begin.isHittable); begin.tap()
        let active = expectation(for: NSPredicate { _, _ in card.exists && card.label.contains("授業中") }, evaluatedWith: card)
        XCTAssertEqual(XCTWaiter.wait(for: [active], timeout: 10), .completed, app.debugDescription)
        let end = app.buttons["終了境界で設定変更"]
        XCTAssertTrue(end.isHittable); end.tap()
        let inactive = expectation(for: NSPredicate { _, _ in card.exists && !card.label.contains("授業中") }, evaluatedWith: card)
        XCTAssertEqual(XCTWaiter.wait(for: [inactive], timeout: 10), .completed, app.debugDescription)
    }
    var weekNoticeDisclosure: XCUIElement {
        app.collectionViews.buttons["timetable-week-notice-disclosure"]
    }

    @discardableResult
    func setWeekNoticeExpanded(_ expanded: Bool) -> XCUIElement {
        let control = visible(weekNoticeDisclosure, navigation: "時間割", searchEarlierRows: true)
        let target = expanded ? "展開済み" : "折りたたみ"
        let initial = expanded ? "折りたたみ" : "展開済み"
        if control.value as? String != target {
            guard control.value as? String == initial, control.isEnabled,
                  control.isHittable, contained(control, in: bodyViewport(navigation: "時間割")) else {
                XCTFail("The native week notice disclosure has no operable control in the expected state")
                return control
            }
            control.tap()
        }
        let state = expectation(for: NSPredicate(format: "value == %@", target), evaluatedWith: control)
        XCTAssertEqual(XCTWaiter.wait(for: [state], timeout: 10), .completed)
        return control
    }

    func testFirstFailedSpecialDocumentsWarnOnHomeAndWeekAndOpenTheirDetails() {
        for title in ["試験時間割", "試験返却時間割"] {
            let warning = title + "の資料を解析できませんでした。正常な解析結果がありません。"
            XCTAssertTrue(app.staticTexts[warning].waitForExistence(timeout: 10), app.debugDescription)
        }
        captureWarningEvidence("home-first-special-parse-failure",
            anchor: visible(app.staticTexts["試験時間割の資料を解析できませんでした。正常な解析結果がありません。"]))
        tab("時間割")
        for title in ["試験時間割", "試験返却時間割"] {
            setWeekNoticeExpanded(true)
            let warning = title + "の資料を解析できませんでした。正常な解析結果がありません。"
            _ = visible(app.staticTexts[warning])
            XCTAssertTrue(app.staticTexts[warning].exists, app.debugDescription)
            let buttons=app.buttons.matching(identifier:title + "の資料を確認")
            let details=visible(buttons.element(boundBy:0))
            guard details.waitForExistence(timeout:5),buttons.count == 1,
                  contained(details,in:bodyViewport()),
                  details.isEnabled,details.isHittable else {
                XCTFail("The material detail button must be fully visible and operable: "+app.debugDescription)
                return
            }
            details.tap()
            screen(title)
            let saved = visible(app.buttons["保存済みのPDFを見る"], navigation: title)
            XCTAssertTrue(saved.exists && saved.isEnabled && saved.isHittable, app.debugDescription)
            XCTAssertTrue(app.navigationBars[title].buttons["解析する"].exists)
            back(to: "時間割")
        }
        app.terminate(); app.launchArguments.removeAll { $0 == "--reset-fixture" }
        launchReady()
        XCTAssertTrue(app.staticTexts["試験時間割の資料を解析できませんでした。正常な解析結果がありません。"].exists)
    }

    private func readyWeekCard(matching matches: @escaping (String) -> Bool) -> CGRect? {
        var current: CGRect?
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard let root = try? self.app.snapshot(), let nodes = self.snapshotNodes(in: root) else { return false }
            let bars = nodes.filter { $0.elementType == .navigationBar }
            let grids = nodes.filter { $0.elementType == .scrollView && $0.identifier == "timetable-week-grid" }
            guard bars.count == 1, bars[0].identifier == "時間割" || bars[0].label == "時間割",
                  grids.count == 1, let cells = self.snapshotNodes(in: grids[0]) else { return false }
            let viewport = ObservedScreenGeometry.bodyViewport(app: root.frame, navigation: bars[0].frame,
                tab: nodes.first(where: { $0.elementType == .tabBar })?.frame,
                keyboards: nodes.filter { $0.elementType == .keyboard }.map(\.frame),
                footers: nodes.filter { $0.elementType == .button && $0.label == "次へ" }.map(\.frame))
                .intersection(grids[0].frame)
            let buttons = cells.filter { $0.elementType == .button }
            guard let observed = buttons.first(where: { matches($0.label) && $0.isEnabled &&
                ObservedScreenGeometry.contains($0.frame, in: viewport, scale: UIScreen.main.scale) }),
                buttons.filter({ $0.label == observed.label }).count == 1 else { return false }
            current = observed.frame
            return true
        }, object: app)
        guard XCTWaiter.wait(for: [ready], timeout: 10) == .completed else { return nil }
        return current
    }

    private func tapWeekCard(_ frame: CGRect) throws {
        // Use the actual visible button's frame from the same AX snapshot.
        // The detail assertions verify that the physical tap reached it.
        let center = CGPoint(x: frame.midX, y: frame.midY)
        print("TAKUPOKE_WEEK_CARD frame=\(frame) center=\(center)")
        try NativeTestContacts.send([.init(start: center, end: center, duration: 0.1, pauseAfterLift: 0)],
                                    named: "Visible timetable lesson card")
    }

    func testMergedCardsFromAllSources() throws {
        tab("時間割")
        let grid = app.scrollViews["timetable-week-grid"]
        let standard = try gridMetrics()
        let days = try XCTUnwrap(standard["days"] as? [String])
        guard days.count == 7 else { return XCTFail("The week must contain the two observed weekend columns") }
        let standardScale = try XCTUnwrap(standard["scale"] as? Double)
        XCTAssertEqual(standardScale, 1)
        let sourceCards = [card(for: "架空科目A"), card(for: "架空試験A"), card(for: "架空返却A"), card(for: "架空月曜変更")]
        _ = visible(sourceCards[0], navigation: "時間割")
        captureWeekEvidence("week-multi-source-standard", showing: sourceCards)
        let enlarged = try selectTypeSize("大")
        XCTAssertGreaterThan(try XCTUnwrap(enlarged["scale"] as? Double), standardScale)
        XCTAssertEqual(enlarged["days"] as? [String], days)
        _ = visible(sourceCards[0], navigation: "時間割")
        captureWeekEvidence("week-multi-source-enlarged", showing: sourceCards, textSize: "extra-extra-extra-large")
        let restored = try selectTypeSize("標準")
        XCTAssertEqual(restored["scale"] as? Double, standardScale)

        for (subject, section) in [("架空科目A", "通常の授業"), ("架空試験A", "試験時間割"),
                                   ("架空返却A", "試験返却時間割"), ("架空変更A", "補講")] {
            let matches = grid.buttons.matching(NSPredicate(format: "label CONTAINS %@", subject))
            let candidate = matches.element(boundBy: 0)
            XCTAssertTrue(candidate.waitForExistence(timeout: 10), app.debugDescription)
            _ = visible(candidate, navigation: "時間割")
            // Several weekdays can have the same subject. The rendered full label
            // includes the real date, class, period range and subject for this card.
            let label = candidate.label
            XCTAssertTrue(label.contains(subject) && label.contains("限から"), label)
            guard let card = readyWeekCard(matching: { $0 == label }) else {
                XCTFail("Merged lesson card has no unique visible hit region: " + app.debugDescription)
                return
            }
            XCTAssertGreaterThan(card.height, 72)
            try tapWeekCard(card)
            let title = subject == "架空変更A" ? "時間割変更" : "授業詳細"
            let detail = app.navigationBars[title]
            XCTAssertTrue(detail.waitForExistence(timeout: 5), app.debugDescription)
            XCTAssertTrue(app.collectionViews.staticTexts[section].exists, app.debugDescription)
            let subjectField = "科目、" + subject
            XCTAssertTrue(visible(app.collectionViews.staticTexts[subjectField], navigation: title).exists)
            dismissLesson(title: title)
            XCTAssertTrue(detail.waitForNonExistence(timeout: 10), app.debugDescription)
            screen("時間割")
        }
        XCTAssertTrue(app.staticTexts["架空行事A"].firstMatch.exists || app.buttons["架空行事A"].exists)

        let monday = grid.descendants(matching: .any)["timetable-day-" + days[0]].firstMatch
        _ = visible(monday, navigation: "時間割", searchEarlierRows: true)
        let viewport = grid.frame.intersection(bodyViewport(navigation: "時間割"))
        let columnWidth = try XCTUnwrap(restored["width"] as? Double)
        // Move past the five weekdays in one contact while staying within the current week.
        let movement = 2 * (CGFloat(columnWidth) + 2) + 16
        guard viewport.width > movement + 60, viewport.height > 120 else {
            return XCTFail("The week grid has no visible horizontal drag region")
        }
        let origin = app.coordinate(withNormalizedOffset: .zero)
        let appFrame = app.frame
        let start = origin.withOffset(CGVector(dx: viewport.maxX - appFrame.minX - 30, dy: viewport.midY - appFrame.minY))
        start.press(forDuration: 0.08, thenDragTo: start.withOffset(CGVector(dx: -movement, dy: 0)),
                    withVelocity: .slow, thenHoldForDuration: 0)
        let saturday = card(for: "架空土曜補講")
        let sunday = grid.descendants(matching: .any)["timetable-day-" + days[6]].firstMatch
        let event = grid.descendants(matching: .any)["timetable-event-架空日曜行事"].firstMatch
        let weekendReady = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let visible = grid.frame.intersection(self.bodyViewport(navigation: "時間割"))
            guard self.contained(saturday, in: visible), self.contained(sunday, in: visible),
                  event.exists, self.usable(event.frame) else { return false }
            // The full-day card centers its title. Require that point onscreen even when the card extends below it.
            return visible.contains(CGPoint(x: event.frame.midX, y: event.frame.midY))
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [weekendReady], timeout: 10), .completed, app.debugDescription)
        XCTAssertTrue(saturday.label.contains("補講"))
        XCTAssertEqual(event.label, "架空日曜行事")
        XCTAssertEqual(try gridMetrics()["days"] as? [String], days)
        captureWeekEvidence("week-weekend-makeup-and-event", showing: [saturday, sunday])
    }
    func testHomeAndTimetableDetailsCloseForSavedUpdatesButRemainDuringBusyWork() {
        func openFirstLesson(_ surface: String) {
            tab(surface)
            let card = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "架空科目")).firstMatch
            XCTAssertTrue(card.waitForExistence(timeout: 10), app.debugDescription)
            for _ in 0..<8 {
                let viewport = contentViewport
                if contained(card, in: viewport) && card.isEnabled && card.isHittable { break }
                let frame = card.exists ? card.frame : CGRect.null
                if let drag = ObservedScreenGeometry.scrollDrag(for: frame, in: viewport) {
                    let origin = app.coordinate(withNormalizedOffset: .zero)
                    let appFrame = app.frame
                    let start = origin.withOffset(CGVector(dx: drag.start.x - appFrame.minX, dy: drag.start.y - appFrame.minY))
                    let end = origin.withOffset(CGVector(dx: drag.end.x - appFrame.minX, dy: drag.end.y - appFrame.minY))
                    start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0)
                } else if usable(frame) && frame.minY < viewport.minY {
                    app.swipeDown()
                } else {
                    app.swipeUp()
                }
            }
            guard contained(card, in: contentViewport), card.isEnabled, card.isHittable else {
                XCTFail("Lesson card has no fully visible hit region: " + app.debugDescription)
                return
            }
            print("SELECTION_CARD surface=\(surface);frame=\(card.frame)")
            // Use the actual visible card, once. Do not rely on the framework's
            // inferred activation point or retry a missing presentation.
            card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            guard app.navigationBars["授業詳細"].waitForExistence(timeout: 10) else {
                print("SELECTION_CARD trace=" + app.staticTexts["fixture-selection-trace"].label)
                recoveryScreenshot("selection-detail-unresolved-" + surface)
                XCTFail("One physical card tap did not open lesson detail: " + app.debugDescription)
                return
            }
        }
        for surface in ["ホーム", "時間割"] {
            // A changed raw source deliberately retains the last good analysis.
            // Start each surface from a fresh, matching source/analysis pair.
            if surface == "時間割" {
                app.terminate()
                launchReady()
            }
            let initial = app.staticTexts["fixture-selection-data"].label
            openFirstLesson(surface)
            app.buttons["架空処理のみ"].tap()
            let busy = app.staticTexts["fixture-selection-busy"]
            let started = expectation(for: NSPredicate(format: "label == %@", "架空処理中"), evaluatedWith: busy)
            wait(for: [started], timeout: 5)
            XCTAssertTrue(app.navigationBars["授業詳細"].exists, app.debugDescription)
            let outcome = app.staticTexts["fixture-selection-busy-outcome"]
            XCTAssertEqual(outcome.label, "released=false;completion=pending")
            app.buttons["架空処理を終了"].tap()
            let finished = expectation(for: NSPredicate(format: "label == %@", "架空待機中"), evaluatedWith: busy)
            let finishedResult = XCTWaiter.wait(for: [finished], timeout: 10)
            if finishedResult != .completed {
                let currentBusy = app.staticTexts["fixture-selection-busy"].label
                let currentOutcome = app.staticTexts["fixture-selection-busy-outcome"].label
                let busyState = ["架空処理中": "running", "架空待機中": "idle"][currentBusy] ?? "unknown"
                let allowedOutcomes = ["none", "pending", "success", "failure"].flatMap { completion in
                    ["false", "true"].map { "released=\($0);completion=\(completion)" }
                }
                let outcomeState = allowedOutcomes.contains(currentOutcome) ? currentOutcome : "unknown"
                let surfaceState = ["ホーム": "home", "時間割": "timetable"][surface] ?? "unknown"
                print("SYNTHETIC_BUSY_RELEASE failed;surface=\(surfaceState);busy=\(busyState);"
                    + "outcome=\(outcomeState)")
            }
            XCTAssertEqual(finishedResult, .completed, "Actual released worker must return to idle")
            let completed = expectation(
                for: NSPredicate(format: "label == %@", "released=true;completion=success"),
                evaluatedWith: outcome)
            wait(for: [completed], timeout: 10)
            XCTAssertEqual(app.staticTexts["fixture-selection-data"].label, initial)
            XCTAssertTrue(app.navigationBars["授業詳細"].exists, app.debugDescription)
            app.buttons["架空正式更新"].tap()
            XCTAssertTrue(app.navigationBars["授業詳細"].waitForNonExistence(timeout: 15), app.debugDescription)
            XCTAssertNotEqual(app.staticTexts["fixture-selection-data"].label, initial, app.debugDescription)
            let adopted = app.staticTexts["fixture-selection-data"].label
            openFirstLesson(surface)
            app.buttons["架空原本更新"].tap()
            XCTAssertTrue(app.navigationBars["授業詳細"].waitForNonExistence(timeout: 15), app.debugDescription)
            XCTAssertNotEqual(app.staticTexts["fixture-selection-data"].label, adopted, app.debugDescription)
            print(
                "SYNTHETIC_SELECTION_UI \(surface): busy-only kept detail; actual formal and source writes closed detail"
            )
        }
    }
    func testHomeTimetableAndWeekCalendar() throws {
        XCTAssertTrue(app.staticTexts["今日の予定"].waitForExistence(timeout: 10))
        tab("時間割")
        guard let first = readyWeekCard(matching: { $0.contains("架空科目A") && $0.contains("限から") }) else {
            XCTFail("The timetable must contain a visible and operable merged lesson: " + app.debugDescription)
            return
        }
        XCTAssertGreaterThan(first.height, 0)
        try tapWeekCard(first)
        XCTAssertTrue(app.staticTexts["架空教員A"].firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        dismissLesson()
        let calendars = app.buttons.matching(identifier:"timetable-week-calendar").matching(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "月", "日から")
        )
        // A background calendar can exist before the detail sheet has closed.
        // Keep the original five-second budget and require the current visible,
        // unique native control before one physical contact; never retry it.
        var readyCalendar:XCUIElement?,ambiguousCalendar=false
        let calendarReady = XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in
            // One AX tree proves existence, uniqueness, geometry and enabled
            // state together; live getter chains can outlive their native nodes.
            guard let root = try? self.app.snapshot(), let nodes = self.snapshotNodes(in: root) else { return false }
            guard !nodes.contains(where:{ $0.elementType == .navigationBar &&
                ($0.identifier == "授業詳細" || $0.label == "授業詳細") }),
                let navigation=nodes.first(where:{ $0.elementType == .navigationBar }) else { return false }
            let viewport=ObservedScreenGeometry.bodyViewport(app:root.frame,navigation:navigation.frame,
                tab:nodes.first(where:{ $0.elementType == .tabBar })?.frame,
                keyboards:nodes.filter { $0.elementType == .keyboard }.map(\.frame),
                footers:nodes.filter { $0.elementType == .button && $0.label == "次へ" }.map(\.frame))
            let current=nodes.filter { $0.elementType == .button &&
                $0.identifier == "timetable-week-calendar" && $0.label.contains("月") && $0.label.contains("日から") }
            if current.count>1 { ambiguousCalendar=true;return true }
            guard current.count==1 else { return false }
            let observed=current[0],frame=observed.frame
            guard observed.isEnabled,self.usable(frame),self.usable(viewport),
                ObservedScreenGeometry.contains(frame,in:viewport,scale:UIScreen.main.scale) else { return false }
            // Hittability still comes from the current real control before one
            // physical contact; the snapshot cannot fabricate an operable target.
            let button=calendars.element(boundBy:0)
            guard button.isHittable else { return false }
            readyCalendar=button
            return true
        },object:app)
        guard XCTWaiter.wait(for:[calendarReady],timeout:5) == .completed,
              !ambiguousCalendar,let calendar=readyCalendar else {
            recoveryScreenshot("calendar-not-ready-after-lesson-dismissal")
            XCTFail("Detail must close and expose one usable calendar within five seconds: " + app.debugDescription)
            return
        }
        calendar.coordinate(withNormalizedOffset:CGVector(dx:0.5,dy:0.5)).tap()
        XCTAssertTrue(app.buttons["この週へ移動"].waitForExistence(timeout: 5))
        tapToolbar("キャンセル", bar: "週を選ぶ")
        XCTAssertFalse(app.buttons["この週へ移動"].exists)
        if app.buttons["翌週"].exists {
            let calendar = app.buttons["timetable-week-calendar"]
            let initial = calendar.label
            tap("翌週")
            let next = calendar.label
            XCTAssertNotEqual(initial, next)
            XCTAssertTrue(app.buttons["前週"].exists)
            let grid = app.scrollViews["timetable-week-grid"]
            let region = grid.frame.intersection(bodyViewport(navigation: "時間割"))
            XCTAssertGreaterThan(region.width, 230)
            XCTAssertGreaterThan(region.height, 30)
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let start = origin.withOffset(CGVector(dx: region.minX + 35, dy: region.minY + 20))
            start.press(forDuration: 0.08, thenDragTo: start.withOffset(CGVector(dx: 28, dy: 0)))
            XCTAssertEqual(calendar.label, next)
            start.press(forDuration: 0.08, thenDragTo: start.withOffset(CGVector(dx: 195, dy: 0)))
            let moved = expectation(for: NSPredicate(format: "label == %@", initial), evaluatedWith: calendar)
            XCTAssertEqual(XCTWaiter.wait(for: [moved], timeout: 8), .completed)
            let returning = grid.frame.intersection(bodyViewport(navigation: "時間割"))
            XCTAssertGreaterThan(returning.width, 230)
            XCTAssertGreaterThan(returning.height, 30)
            let right = origin.withOffset(CGVector(dx: returning.maxX - 35, dy: returning.minY + 20))
            right.press(forDuration: 0.08, thenDragTo: right.withOffset(CGVector(dx: -195, dy: 0)))
            let movedForward = expectation(for: NSPredicate(format: "label == %@", next), evaluatedWith: calendar)
            XCTAssertEqual(XCTWaiter.wait(for: [movedForward], timeout: 8), .completed)
            tap("前週")
            XCTAssertEqual(calendar.label, initial)
            tap("翌週")
            tap("前週")
            XCTAssertEqual(calendar.label, initial)
        }
    }

    func testChangedRoomInHomeWeekAndList() {
        func readDetail(from button: XCUIElement) {
            let target = visible(button)
            XCTAssertTrue(target.isEnabled && target.isHittable)
            target.tap()
            screen("時間割変更")
            let pair = app.collectionViews.descendants(matching: .any).matching(identifier: "change-detail-room").element
            XCTAssertTrue(visible(pair, navigation: "時間割変更").exists)
            XCTAssertEqual(pair.label, "教室、変更前、架空教室A、変更後、架空移動先B")
            XCTAssertEqual(pair.value as? String, "変更前は通常時間割から補完")
            XCTAssertTrue(visible(app.collectionViews.staticTexts["変更理由、架空の室内点検"], navigation: "時間割変更").exists)
            XCTAssertTrue(visible(app.collectionViews.staticTexts["この変更の更新日時、2032/04/02 08:05"], navigation: "時間割変更").exists)
            dismissLesson(title: "時間割変更")
            XCTAssertTrue(app.navigationBars["時間割変更"].waitForNonExistence(timeout: 10))
        }
        let destination = NSPredicate(format: "label CONTAINS %@", "架空移動先B")
        readDetail(from: app.collectionViews.buttons.matching(destination).element)
        tab("時間割")
        readDetail(from: app.scrollViews["timetable-week-grid"].buttons.matching(destination).element)
        let summary = NSPredicate(format: "label CONTAINS %@", "教室変更　架空教室A → 架空移動先B")
        readDetail(from: app.collectionViews.buttons.matching(summary).element)
    }

    func gridMetrics(requiringTextFrames: Bool = false, allowScrolling: Bool = true) throws -> [String: Any] {
        let probe = app.staticTexts["fixture-grid-metrics"]
        if allowScrolling {
            for _ in 0..<8 {
                if probe.exists { break }
                app.swipeUp()
            }
        }
        XCTAssertTrue(probe.waitForExistence(timeout: 10), app.debugDescription)
        if requiringTextFrames {
            var resolved: [String: Any]?
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                guard let json = probe.value as? String,
                      let value = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any],
                      let cards = value["cards"] as? [[String: Any]], !cards.isEmpty,
                      cards.allSatisfy({ $0["frame"] != nil && $0["textFrame"] != nil }) else { return false }
                resolved = value
                return true
            }, object: app)
            XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed, app.debugDescription)
            return try XCTUnwrap(resolved)
        }
        let json = try XCTUnwrap(probe.value as? String)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any])
    }

    private func selectTypeSize(_ title: String) throws -> [String: Any] {
        app.buttons["fixture-type-size"].tap()
        app.buttons[title].tap()
        return try gridMetrics()
    }

    func testTimetableDynamicTypeScalesAndRestoresStandardLayout() throws {
        tab("時間割")
        let standard = try gridMetrics()
        func number(_ key: String, in value: [String: Any]) throws -> Double {
            try XCTUnwrap(value[key] as? Double)
        }
        func assertLayout(_ metrics: [String: Any]) throws {
            let scale = try number("scale", in: metrics)
            let width = try number("width", in: metrics)
            let baseWidth = try number("baseWidth", in: metrics)
            XCTAssertGreaterThanOrEqual(scale, 1)
            XCTAssertEqual(width, baseWidth * scale, accuracy: 0.1)
            XCTAssertEqual(
                baseWidth * 5 + (try number("basePeriodWidth", in: metrics)) + 12,
                try number("viewport", in: metrics), accuracy: 0.1)
            for (key, base) in [
                ("subjectFont", 11.0), ("metadataFont", 9.0), ("eventFont", 14.0), ("periodFont", 15.0),
            ] {
                XCTAssertEqual(try number(key, in: metrics), base * scale, accuracy: 0.01)
            }
            let heights = try XCTUnwrap(metrics["heights"] as? [Double])
            XCTAssertEqual(heights.count, 8)
            XCTAssertTrue(heights.allSatisfy { $0 >= 72 * scale })
            let cards = try XCTUnwrap(metrics["cards"] as? [[String: Any]])
            XCTAssertTrue(cards.contains { ($0["cancellation"] as? Bool) == true })
            let cancellations = cards.filter { ($0["cancellation"] as? Bool) == true }
            XCTAssertTrue(cancellations.contains { ($0["start"] as? Int) == ($0["end"] as? Int) })
            for card in cancellations {
                XCTAssertGreaterThan(try number("timeFont", in: card), 0,
                    "Known cancellation clocks require a visible time row at every text size")
            }
            XCTAssertEqual(
                Set(cards.compactMap { $0["source"] as? String }),
                Set(["normal", "change", "exam", "examReturn"]))
            for card in cards {
                let frame = try XCTUnwrap(card["frame"] as? [String: Double])
                XCTAssertEqual(try XCTUnwrap(frame["width"]), width, accuracy: 1)
                XCTAssertEqual(try XCTUnwrap(frame["height"]), try number("height", in: card), accuracy: 1)
                XCTAssertGreaterThanOrEqual(
                    try XCTUnwrap(frame["height"]), try number("required", in: card) - 1)
            }
            for source in ["normal", "change", "exam", "examReturn"] {
                XCTAssertTrue(
                    cards.contains {
                        ($0["source"] as? String) == source
                            && ($0["end"] as? Int ?? 0) > ($0["start"] as? Int ?? 0)
                    })
            }
            for day in Set(cards.compactMap { $0["day"] as? String }) {
                let entries = cards.filter { ($0["day"] as? String) == day }
                for (i, first) in entries.enumerated() {
                    for second in entries.dropFirst(i + 1)
                    where (first["lane"] as? Int) == (second["lane"] as? Int) {
                        let a = try XCTUnwrap(first["start"] as? Int)...(try XCTUnwrap(first["end"] as? Int))
                        let b =
                            try XCTUnwrap(second["start"] as? Int)...(try XCTUnwrap(second["end"] as? Int))
                        XCTAssertFalse(a.overlaps(b))
                        let firstFrame = try XCTUnwrap(first["frame"] as? [String: Double])
                        let secondFrame = try XCTUnwrap(second["frame"] as? [String: Double])
                        let upper = a.lowerBound < b.lowerBound ? firstFrame : secondFrame
                        let lower = a.lowerBound < b.lowerBound ? secondFrame : firstFrame
                        XCTAssertLessThanOrEqual(
                            try XCTUnwrap(upper["y"]) + (try XCTUnwrap(upper["height"])),
                            (try XCTUnwrap(lower["y"])) - 1)
                    }
                }
            }
        }
        try assertLayout(standard)
        XCTAssertEqual(try number("scale", in: standard), 1)
        let small = try selectTypeSize("小")
        try assertLayout(small)
        for key in [
            "width", "baseWidth", "subjectFont", "metadataFont", "eventFont", "periodFont", "periodWidth",
        ] {
            XCTAssertEqual(try number(key, in: small), try number(key, in: standard), accuracy: 0.1)
        }
        var previous = standard
        for title in ["大", "最大"] {
            let enlarged = try selectTypeSize(title)
            try assertLayout(enlarged)
            XCTAssertGreaterThan(try number("scale", in: enlarged), try number("scale", in: previous))
            XCTAssertEqual(
                try number("baseWidth", in: enlarged), try number("baseWidth", in: standard), accuracy: 0.1)
            let oldTimes = try XCTUnwrap(previous["cards"] as? [[String: Any]]).compactMap {
                $0["timeFont"] as? Double
            }.filter { $0 > 0 }
            let newTimes = try XCTUnwrap(enlarged["cards"] as? [[String: Any]]).compactMap {
                $0["timeFont"] as? Double
            }.filter { $0 > 0 }
            XCTAssertEqual(oldTimes.count, newTimes.count)
            for (old, new) in zip(oldTimes, newTimes) { XCTAssertGreaterThan(new, old) }
            // Read actual rendered card bounds as well as the layout metrics.
            let first = app.buttons.matching(
                NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "架空科目A", "月")
            ).firstMatch
            XCTAssertTrue(first.exists)
            XCTAssertEqual(first.frame.width, try number("width", in: enlarged), accuracy: 1)
            previous = enlarged
        }
        let restored = try selectTypeSize("標準")
        try assertLayout(restored)
        for key in ["width", "baseWidth", "subjectFont", "metadataFont", "periodWidth"] {
            XCTAssertEqual(try number(key, in: restored), try number(key, in: standard), accuracy: 0.1)
        }
        XCTAssertEqual(
            try XCTUnwrap(restored["heights"] as? [Double]), try XCTUnwrap(standard["heights"] as? [Double]))
    }

    func testTimetableUsesSystemTextSize() throws {
        tab("時間割")
        let dateButton = app.buttons["timetable-week-calendar"]
        _ = visible(dateButton, navigation: "時間割")
        // At a term boundary take the only available direction once to test the full three-button row.
        let labels = ["前週", "翌週"]
        let initial = try XCTUnwrap(snapshotNodes(in: app.snapshot()))
        let initialDirections = initial.filter { $0.elementType == .button && labels.contains($0.label) }
        if initialDirections.count == 1 { tap(initialDirections[0].label) }
        let root = try app.snapshot()
        let nodes = try XCTUnwrap(snapshotNodes(in: root))
        let calendars = nodes.filter { $0.elementType == .button && $0.identifier == "timetable-week-calendar" }
        XCTAssertEqual(calendars.count, 1)
        let calendar = try XCTUnwrap(calendars.first)
        let adjacent = nodes.filter { $0.elementType == .button && labels.contains($0.label) }
        XCTAssertEqual(adjacent.map(\.label).sorted(), labels.sorted())
        for control in [calendar] + adjacent {
            XCTAssertGreaterThan(control.frame.width, 0)
            XCTAssertGreaterThanOrEqual(control.frame.minX, root.frame.minX)
            XCTAssertLessThanOrEqual(control.frame.maxX, root.frame.maxX)
        }
        let metrics = try gridMetrics()
        let scale = try XCTUnwrap(metrics["scale"] as? Double)
        let category = try XCTUnwrap(metrics["systemSize"] as? String)
        XCTAssertEqual(
            category, try XCTUnwrap(metrics["expectedSystemSize"] as? String),
            "The requested Simulator OS setting must actually reach the app")
        for button in adjacent {
            if category == UIContentSizeCategory.accessibilityExtraExtraExtraLarge.rawValue {
                XCTAssertLessThanOrEqual(calendar.frame.maxY, button.frame.minY + 1)
            } else if category == UIContentSizeCategory.extraSmall.rawValue {
                XCTAssertEqual(calendar.frame.midY, button.frame.midY, accuracy: 2)
                XCTAssertLessThanOrEqual(calendar.frame.height, button.frame.height + 4)
            }
        }
        let standardOrSmaller = [UIContentSizeCategory.extraSmall, .small, .medium, .large].map(\.rawValue)
        if standardOrSmaller.contains(category) {
            XCTAssertEqual(scale, 1)
        } else {
            XCTAssertGreaterThan(scale, 1, category)
        }
        XCTAssertEqual(try XCTUnwrap(metrics["subjectFont"] as? Double), 11 * scale, accuracy: 0.01)
        XCTAssertEqual(
            try XCTUnwrap(metrics["width"] as? Double),
            (try XCTUnwrap(metrics["baseWidth"] as? Double)) * scale, accuracy: 0.1)
        print("System text size: \(category); timetable scale: \(scale)")
    }

    func testTimetableCommonClocksAndEventOnlyWeekScale() throws {
        for eventsOnly in [false, true] {
            if eventsOnly {
                app.terminate()
                app.launchArguments = [
                    "--reset-fixture", "--grid-probe", "--normal-only", "--events-only",
                    "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP",
                ]
                launchReady()
            }
            tab("時間割")
            var capturedSuppressedEvent = false
            for title in ["標準", "最大", "標準"] {
                let metrics = try selectTypeSize(title)
                let scale = try XCTUnwrap(metrics["scale"] as? Double)
                let heights = try XCTUnwrap(metrics["heights"] as? [Double])
                XCTAssertEqual(metrics["eventsOnly"] as? Bool, eventsOnly)
                let days = try XCTUnwrap(metrics["days"] as? [String])
                let headers = days.map { app.descendants(matching: .any)["timetable-day-" + $0].firstMatch }
                XCTAssertTrue(headers.allSatisfy(\.exists))
                // Combined accessibility elements report their text bounds.
                // Measure the actual outer view, including its aligned frame.
                let frames = try XCTUnwrap(metrics["headerFrames"] as? [String: [String: Double]])
                XCTAssertEqual(Set(frames.keys), Set(days))
                let headerHeight = try XCTUnwrap(frames[days[0]]?["height"])
                XCTAssertGreaterThan(headerHeight, 0)
                for day in days {
                    XCTAssertEqual(try XCTUnwrap(frames[day]?["height"]), headerHeight, accuracy: 1)
                }
                if eventsOnly {
                    XCTAssertEqual((metrics["cards"] as? [[String: Any]])?.count, 0)
                    let event = app.descendants(matching: .any)["timetable-event-架空行事A"].firstMatch
                    XCTAssertTrue(event.exists)
                    if title == "標準", !capturedSuppressedEvent {
                        captureWarningEvidence("week-event-normal-suppressed",
                                               anchor: visible(event, navigation: "時間割"))
                        capturedSuppressedEvent = true
                    }
                    let sizes = try XCTUnwrap(metrics["eventSizes"] as? [String: [String: Double]])
                    XCTAssertEqual(try XCTUnwrap(sizes["架空行事A"]?["height"]), 72 * scale, accuracy: 1)
                    XCTAssertEqual(
                        try XCTUnwrap(sizes["架空行事A"]?["width"]), try XCTUnwrap(metrics["width"] as? Double),
                        accuracy: 1)
                    let grid = app.scrollViews["timetable-week-grid"]
                    XCTAssertTrue(grid.exists)
                    XCTAssertEqual(
                        try XCTUnwrap(frames[days[0]]?["x"]),
                        (try XCTUnwrap(metrics["periodWidth"] as? Double)) + 2, accuracy: 1,
                        "\(title), scale \(scale), day frames \(frames), grid \(grid.frame)")
                } else {
                    XCTAssertEqual((metrics["commonClocks"] as? [String])?.count, 8)
                    XCTAssertGreaterThanOrEqual(
                        try XCTUnwrap(metrics["periodWidth"] as? Double),
                        try XCTUnwrap(metrics["basePeriodWidth"] as? Double))
                    XCTAssertTrue(heights.allSatisfy { $0 >= 72 * scale })
                    if title == "最大" {
                        let day = try XCTUnwrap(days.first)
                        func leadingHeaderX(_ value: [String: Any]) throws -> Double {
                            let headers = try XCTUnwrap(value["headerFrames"] as? [String: [String: Double]])
                            return try XCTUnwrap(headers[day]?["x"])
                        }
                        let calendar = visible(app.buttons["timetable-week-calendar"], navigation: "時間割",
                                               searchEarlierRows: true)
                        let originalWeek = calendar.label
                        let next = app.buttons["翌週"].exists
                        XCTAssertTrue(next || app.buttons["前週"].exists)
                        // Start the vertical drag on a list label instead of the segmented control above the grid.
                        let scrollLabels = app.collectionViews.staticTexts.matching(NSPredicate(format:"label IN %@",
                            ["週の時間割", "時間割変更の選択した資料はまだ反映されていません。正常な解析結果がありません。"]))
                        _ = visible(headers[0], navigation: "時間割", scrollLabels: scrollLabels,
                                    allowPartiallyVisibleScrollLabels: true)
                        let aligned = try gridMetrics()
                        XCTAssertEqual(aligned["days"] as? [String], days)
                        let grid = app.scrollViews["timetable-week-grid"]
                        let gridFrame = grid.frame
                        let viewport = bodyViewport(navigation: "時間割")
                        let region = gridFrame.intersection(viewport)
                        guard region.width > 230, region.height > 30 else {
                            XCTFail("Wide week grid has no drag region: grid=\(gridFrame);viewport=\(viewport);intersection=\(region)")
                            return
                        }
                        let originalX = try leadingHeaderX(aligned)
                        let start = app.coordinate(withNormalizedOffset: .zero)
                            .withOffset(CGVector(dx: region.maxX - 35, dy: region.midY))
                        start.press(forDuration: 0.08, thenDragTo: start.withOffset(CGVector(dx: -165, dy: 0)))
                        let scrolled = try gridMetrics()
                        XCTAssertEqual(scrolled["days"] as? [String], days)
                        XCTAssertLessThan(try leadingHeaderX(scrolled), originalX - 30)
                        XCTAssertEqual(visible(calendar, navigation: "時間割", searchEarlierRows: true).label, originalWeek)
                        XCTAssertLessThan(try leadingHeaderX(gridMetrics()), originalX - 30,
                                          "Revealing the week controls must not already reset the current scroll")
                        tap(next ? "翌週" : "前週", searchEarlierRows: true)
                        XCTAssertNotEqual(calendar.label, originalWeek)
                        tap(next ? "前週" : "翌週", searchEarlierRows: true)
                        XCTAssertEqual(calendar.label, originalWeek)
                        XCTAssertEqual(try leadingHeaderX(gridMetrics()), originalX, accuracy: 1,
                                       "Returning to a wide week must reopen at the leading edge")
                    }
                }
            }
            if eventsOnly {
                let calendar = app.buttons["timetable-week-calendar"]
                let shortWeek = calendar.label
                let grid = app.scrollViews["timetable-week-grid"]
                let shortHeight = visible(grid, navigation: "時間割").frame.height
                let towardNext = app.buttons["翌週"].exists
                XCTAssertTrue(towardNext || app.buttons["前週"].exists)
                func pull(next: Bool) throws {
                    let gridFrame = grid.frame
                    let viewport = bodyViewport(navigation: "時間割")
                    let visible = gridFrame.intersection(viewport)
                    guard visible.width > 230, visible.height > 30 else {
                        print("UI_WEEK_DRAG grid=\(gridFrame);viewport=\(viewport);intersection=\(visible)")
                        throw NSError(domain: "Week grid is outside the viewport", code: 1)
                    }
                    let x = next ? visible.maxX - 30 : visible.minX + 30
                    let start = app.coordinate(withNormalizedOffset: .zero)
                        .withOffset(CGVector(dx: x, dy: visible.midY))
                    start.press(forDuration: 0.08,
                                thenDragTo: start.withOffset(CGVector(dx: next ? -195 : 195, dy: 0)))
                }
                try pull(next: towardNext)
                let moved = expectation(for: NSPredicate(format: "label != %@", shortWeek), evaluatedWith: calendar)
                XCTAssertEqual(XCTWaiter.wait(for: [moved], timeout: 8), .completed)
                XCTAssertEqual(try gridMetrics()["eventsOnly"] as? Bool, false)
                XCTAssertGreaterThan(grid.frame.height, shortHeight)
                try pull(next: !towardNext)
                let returned = expectation(for: NSPredicate(format: "label == %@", shortWeek), evaluatedWith: calendar)
                XCTAssertEqual(XCTWaiter.wait(for: [returned], timeout: 8), .completed)
                XCTAssertEqual(try gridMetrics()["eventsOnly"] as? Bool, true)
                XCTAssertEqual(grid.frame.height, shortHeight, accuracy: 1)
            }
        }
    }
    #if TAKUPOKE_VOICEOVER_AUTOMATION
        @MainActor func testVoiceOverReadsTimetableCard() async throws {
            guard #available(iOS 27.0, *) else { throw XCTSkip("VoiceOver automation requires iOS 27") }
            tab("時間割")
            let service = XCUIDevice.shared.voiceOverService
            try service.enable()
            defer { try? service.disable() }
            print("UI_VOICEOVER phase=enabled;value=\(service.isEnabled ? 1 : 0)")
            let navigation = app.navigationBars["時間割"]
            let headings = navigation.staticTexts.matching(identifier: "時間割")
            guard headings.count == 1 else {
                XCTFail("VoiceOver needs one visible timetable heading")
                return
            }
            let heading = headings.element(boundBy: 0)
            let headingFrame = heading.frame
            let navigationFrame = navigation.frame
            let pageFrame = app.frame
            guard usable(headingFrame), usable(navigationFrame), usable(pageFrame),
                navigationFrame.contains(headingFrame), pageFrame.contains(headingFrame), heading.isHittable
            else {
                XCTFail("VoiceOver heading has no visible physical hit region")
                return
            }
            heading.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1)
            print("UI_VOICEOVER phase=heading-touched")
            let deadline = Date().addingTimeInterval(45)
            var speechAvailable = false
            while Date() < deadline && !speechAvailable {
                do {
                    _ = try service.currentSpeech()
                    speechAvailable = Date() <= deadline
                } catch {
                    let failure = error as NSError
                    guard failure.domain == XCUIVoiceOverService.Error.errorDomain,
                        failure.code == XCUIVoiceOverService.Error.noSpeech.rawValue
                    else { throw error }
                }
                if !speechAvailable && Date() < deadline {
                    try await Task.sleep(for: .milliseconds(100))
                }
            }
            print("UI_VOICEOVER phase=speech-observed;value=\(speechAvailable ? 1 : 0)")
            var utterances: [String] = []
            for move in 0..<60 {
                print("UI_VOICEOVER phase=move-start;index=\(move)")
                let output = try service.moveForward()
                print("UI_VOICEOVER phase=move-complete;index=\(move)")
                utterances.append(output.utterance)
                if output.utterance.contains("架空科目甲") { break }
            }
            for name in ["架空科目甲", "架空教員甲", "架空教室甲"] {
                XCTAssertTrue(utterances.contains { $0.contains(name) }, utterances.joined(separator: " | "))
            }
        }

    #else
        func testVoiceOverReadsTimetableCard() throws {
            throw XCTSkip("VoiceOver automation requires Xcode 27 and iOS 27")
        }
    #endif
}

extension ApplicationChecks {
    private func weekRect(_ record: [String: Double]?) throws -> CGRect {
        let value = try XCTUnwrap(record)
        return CGRect(x: try XCTUnwrap(value["x"]), y: try XCTUnwrap(value["y"]),
                      width: try XCTUnwrap(value["width"]), height: try XCTUnwrap(value["height"]))
    }

    private func card(for subject: String) -> XCUIElement {
        app.scrollViews["timetable-week-grid"].buttons
            .matching(NSPredicate(format: "label CONTAINS %@", subject)).element(boundBy: 0)
    }

    private func captureWeekEvidence(_ id: String, showing items: [XCUIElement], textSize: String? = nil) {
        let grid = app.scrollViews["timetable-week-grid"]
        let viewport = bodyViewport(navigation: "時間割").intersection(grid.frame)
        guard let anchor = items.first, items.allSatisfy({ contained($0, in: viewport) }) else {
            return XCTFail("The current week viewport does not contain every card for " + id)
        }
        captureWarningEvidence(id, anchor: anchor, viewport: viewport, textSize: textSize)
    }

    private func captureWeekNoticeEvidence(_ id: String, anchor: XCUIElement, textSize: String? = nil) {
        captureWarningEvidence(id, anchor: anchor, viewport: bodyViewport(navigation: "時間割"), textSize: textSize)
        saveWarningEvidence(id + "-crop", screenshot: anchor.screenshot(), textSize: textSize)
    }

    func testSharedTimetableRectanglesFollowVisibleOverlap() throws {
        tab("時間割")
        let initial = try gridMetrics(requiringTextFrames: true)
        let days = try XCTUnwrap(initial["days"] as? [String])
        XCTAssertEqual(days.count, 5)
        let monday = days[0], tuesday = days[1], friday = days[4]
        let baseWidth = try XCTUnwrap(initial["width"] as? Double)
        let headers = try XCTUnwrap(initial["headerFrames"] as? [String: [String: Double]])
        let mondayHeader = try weekRect(headers[monday])
        let tuesdayHeader = try weekRect(headers[tuesday])
        XCTAssertEqual(mondayHeader.width, 3 * baseWidth + 4, accuracy: 1)
        XCTAssertEqual(tuesdayHeader.width, baseWidth, accuracy: 1)
        XCTAssertEqual(tuesdayHeader.minX, mondayHeader.maxX + 2, accuracy: 1)

        let cards = try XCTUnwrap(initial["cards"] as? [[String: Any]])
        func observedCard(_ subject: String) throws -> CGRect {
            let entries = cards.filter { ($0["subject"] as? String) == subject }
            XCTAssertEqual(entries.count, 1, subject)
            let entry = try XCTUnwrap(entries.first)
            let frame = try weekRect(entry["frame"] as? [String: Double])
            let text = try weekRect(entry["textFrame"] as? [String: Double])
            XCTAssertTrue(ObservedScreenGeometry.contains(text, in: frame.insetBy(dx: 2, dy: 2), scale: UIScreen.main.scale),
                          "Lesson text is outside the rendered card: \(subject)")
            XCTAssertGreaterThanOrEqual(frame.height, try XCTUnwrap(entry["required"] as? Double) - 1, subject)
            return frame
        }
        for subject in ["架空単独科目A", "留学生向け架空単独科目G"] {
            let sole = try observedCard(subject)
            XCTAssertEqual(sole.minX, mondayHeader.minX, accuracy: 1)
            XCTAssertEqual(sole.width, mondayHeader.width, accuracy: 1)
        }
        let general = try observedCard("架空重複科目B")
        let shortInternational = "留架空C"
        let longInternational = "留学生向け架空重複科目D"
        let paired = try observedCard(shortInternational)
        let third = try observedCard(longInternational)
        for frame in [general, paired, third] {
            XCTAssertEqual(frame.width, baseWidth, accuracy: 1)
        }
        XCTAssertTrue(ObservedScreenGeometry.meetsMinimum(general.height, minimum: 146),
                      "A two-period card requires 146 points, measured \(general.height)")
        XCTAssertEqual(general.height, paired.height, accuracy: 1)
        XCTAssertEqual(general.minY, paired.minY, accuracy: 1)
        XCTAssertGreaterThan(third.minY, general.minY)
        XCTAssertEqual(third.maxY, general.maxY, accuracy: 1)
        XCTAssertLessThan(general.maxX, min(paired.minX, third.minX))
        XCTAssertFalse(paired.intersects(third))
        let e = try observedCard("架空均等科目E")
        let f = try observedCard("留学生向け架空均等科目F")
        XCTAssertEqual(e.width, f.width, accuracy: 1)
        XCTAssertEqual(f.minX - e.maxX, 2, accuracy: 1)
        XCTAssertEqual(e.width + f.width + 2, mondayHeader.width, accuracy: 1)
        let h = try observedCard("架空所属科目H")
        let i = try observedCard("架空所属科目I")
        XCTAssertEqual(h.width, tuesdayHeader.width, accuracy: 1)
        XCTAssertEqual(i.width, tuesdayHeader.width, accuracy: 1)
        XCTAssertEqual(h.minX, i.minX, accuracy: 1)
        XCTAssertEqual(i.minY - h.maxY, 2, accuracy: 1)
        let emptyRows = try XCTUnwrap(initial["empties"] as? [[String: Any]]).filter { ($0["day"] as? String) == monday }
        XCTAssertEqual(emptyRows.compactMap { $0["period"] as? Int }, [7, 8])
        for entry in emptyRows {
            let empty = try weekRect(entry["frame"] as? [String: Double])
            XCTAssertEqual(empty.minX, mondayHeader.minX, accuracy: 1)
            XCTAssertEqual(empty.width, mondayHeader.width, accuracy: 1)
        }

        let overlap = visible(card(for: "架空重複科目B"), navigation: "時間割")
        let shortCard = card(for: shortInternational)
        let longCard = card(for: longInternational)
        XCTAssertTrue(shortCard.label.contains("科目、\(shortInternational)、"))
        XCTAssertTrue(longCard.label.contains("科目、\(longInternational)、"))
        captureWeekEvidence("week-rectangles-overlap", showing: [overlap, shortCard, longCard])
        let balanced = visible(card(for: "架空均等科目E"), navigation: "時間割")
        captureWarningEvidence("week-rectangles-balanced", anchor: balanced)

        let settings = app.buttons["timetable-class-selection"]
        let selection = visible(settings, navigation: "時間割", searchEarlierRows: true)
        XCTAssertTrue(selection.isEnabled && selection.isHittable)
        selection.tap()
        screen("クラス")
        let international = visible(app.switches["留学生向けの授業も表示"], navigation: "クラス")
        XCTAssertEqual(international.value as? String, "1")
        XCTAssertTrue(international.isEnabled && international.isHittable)
        tapNativeSwitch(international, navigation: "クラス", thumbDragDuration: 0.33)
        let switched = expectation(for: NSPredicate(format: "value == %@", "0"), evaluatedWith: international)
        XCTAssertEqual(XCTWaiter.wait(for: [switched], timeout: 10), .completed)
        back(to: "時間割")

        let hidden = try gridMetrics()
        let compactHeaders = try XCTUnwrap(hidden["headerFrames"] as? [String: [String: Double]])
        let gridWidth = try XCTUnwrap(hidden["viewport"] as? Double)
        for day in days {
            XCTAssertEqual(try weekRect(compactHeaders[day]).width, baseWidth, accuracy: 1)
        }
        XCTAssertEqual(try weekRect(compactHeaders[friday]).maxX + 2, gridWidth, accuracy: 1)
        let visibleCards = try XCTUnwrap(hidden["cards"] as? [[String: Any]])
        XCTAssertFalse(visibleCards.contains { ($0["subject"] as? String)?.hasPrefix("留") == true })
        let compactLesson = visible(card(for: "架空重複科目B"), navigation: "時間割")
        captureWarningEvidence("week-rectangles-collapsed", anchor: compactLesson)

        let ordinaryMode = visible(app.buttons["通常"], navigation: "時間割", searchEarlierRows: true)
        XCTAssertTrue(ordinaryMode.isEnabled && ordinaryMode.isHittable)
        ordinaryMode.tap()
        let ordinary = try gridMetrics(requiringTextFrames: true)
        let ordinaryCards = try XCTUnwrap(ordinary["cards"] as? [[String: Any]])
        XCTAssertEqual(Set(ordinaryCards.filter { ($0["day"] as? String) == friday }.compactMap { $0["subject"] as? String }),
                       ["架空変更前科目J", "架空変更前科目K"])
        let ordinaryHeaders = try XCTUnwrap(ordinary["headerFrames"] as? [String: [String: Double]])
        XCTAssertEqual(try weekRect(ordinaryHeaders[friday]).width, 2 * baseWidth + 2, accuracy: 1)
        let changedMode = visible(app.buttons["変更込み"], navigation: "時間割", searchEarlierRows: true)
        XCTAssertTrue(changedMode.isEnabled && changedMode.isHittable)
        changedMode.tap()
        let common = visible(card(for: "架空共通変更L"), navigation: "時間割")
        XCTAssertTrue(common.label.contains("1-1・1-IT"))
        guard let commonFrame = readyWeekCard(matching: { $0.contains("架空共通変更L") }) else {
            XCTFail("The shared change has no unique visible card")
            return
        }
        try tapWeekCard(commonFrame)
        screen("時間割変更")
        let affiliation = visible(app.buttons["1-ITの適用内容"], navigation: "時間割変更")
        captureWarningEvidence("week-shared-change-detail", anchor: affiliation)
        XCTAssertTrue(affiliation.isEnabled && affiliation.isHittable)
        affiliation.tap()
        let source = app.collectionViews.staticTexts
            .matching(NSPredicate(format: "label CONTAINS %@", "架空変更前科目K")).element(boundBy: 0)
        XCTAssertTrue(visible(source, navigation: "時間割変更").exists, app.debugDescription)
    }

    func testTimetableWeekWarningsStackAboveACompactHeaderAndClearAfterSavedRecovery() throws {
        tab("時間割")
        let grid = app.scrollViews["timetable-week-grid"]
        let summary = weekNoticeDisclosure
        let multiple = "時間割の警告 3件"
        let collapsed = expectation(for: NSPredicate(format: "label == %@ AND value == %@", multiple, "折りたたみ"),
                                    evaluatedWith: summary)
        XCTAssertEqual(XCTWaiter.wait(for: [collapsed], timeout: 10), .completed)
        let control = try summary.snapshot()
        let initialViewport = bodyViewport(navigation: "時間割")
        XCTAssertTrue(ObservedScreenGeometry.contains(control.frame, in: initialViewport, scale: UIScreen.main.scale))
        XCTAssertLessThanOrEqual(control.frame.height, 52)
        XCTAssertGreaterThanOrEqual(control.frame.height, 44)
        // Require the real contents of a single-period lesson below the collapsed row without scrolling.
        let subject = "架空一限"
        let firstLesson = grid.buttons.matching(NSPredicate(format: "label CONTAINS %@", "科目、\(subject)、"))
        XCTAssertTrue(firstLesson.element(boundBy: 0).waitForExistence(timeout: 10))
        XCTAssertEqual(firstLesson.count, 1)
        let initial = try gridMetrics(requiringTextFrames: true, allowScrolling: false)
        let days = try XCTUnwrap(initial["days"] as? [String])
        XCTAssertEqual(days.count, 5)
        let cards = try XCTUnwrap(initial["cards"] as? [[String: Any]])
        let matching = cards.filter { $0["subject"] as? String == subject }
        XCTAssertEqual(matching.count, 1)
        let lesson = try XCTUnwrap(matching.first)
        XCTAssertEqual(lesson["source"] as? String, "normal")
        XCTAssertEqual(lesson["day"] as? String, days[1])
        XCTAssertEqual(lesson["start"] as? Int, 1)
        XCTAssertEqual(lesson["end"] as? Int, 1)
        let renderedCard = try weekRect(lesson["frame"] as? [String: Double])
        let renderedContent = try weekRect(lesson["textFrame"] as? [String: Double])
        let nativeCard = try firstLesson.element.snapshot()
        XCTAssertTrue(nativeCard.isEnabled)
        let initialGridViewport = initialViewport.intersection(grid.frame)
        XCTAssertGreaterThanOrEqual(nativeCard.frame.minY, control.frame.maxY)
        XCTAssertTrue(ObservedScreenGeometry.containsCardContent(renderedContent, measuredCard: renderedCard,
            nativeCard: nativeCard.frame, in: initialGridViewport, scale: UIScreen.main.scale),
            "The standard lesson's rendered contents must be visible below the collapsed warning before scrolling")
        captureWeekNoticeEvidence("week-warning-collapsed", anchor: summary)
        let morning = days[0], wednesday = days[2], thursday = days[3]
        let examText = "試験時間割の資料を解析できませんでした。正常な解析結果がありません。"
        let returnText = "試験返却時間割の資料を解析できませんでした。正常な解析結果がありません。"
        let overrideText = "曜日振替を確定できません。曜日振替を反映していません。"
        let halfHeader = try weekRect((initial["headerFrames"] as? [String: [String: Double]])?[morning])
        func monthDay(_ iso: String) throws -> String {
            let parts = iso.split(separator: "-")
            return "\(try XCTUnwrap(Int(parts[1])))月\(try XCTUnwrap(Int(parts[2])))日"
        }
        let examScopeText = try "\(monthDay(morning))、\(monthDay(wednesday))（1-1）"
        let returnScopeText = try "\(monthDay(wednesday))（1-1）"
        let overrideScopeText = try monthDay(thursday)
        let warningRows = [
            (examText, "week-aggregated-exam-days"),
            (returnText, "week-aggregated-return-days"),
            (overrideText, "week-aggregated-weekday-conflict"),
        ]
        let detailLabels = app.collectionViews.staticTexts.matching(NSPredicate(format: "label IN %@", warningRows.map(\.0)))
        XCTAssertEqual(detailLabels.count, 0)
        setWeekNoticeExpanded(true)
        let overrideDetail = visible(app.collectionViews.staticTexts[overrideText], navigation: "時間割")
        captureWeekNoticeEvidence("week-warning-expanded", anchor: overrideDetail)
        for (text, name) in warningRows {
            let seen = app.collectionViews.staticTexts.matching(NSPredicate(format: "label == %@", text))
            let warning = visible(seen.element(boundBy: 0), navigation: "時間割", searchEarlierRows: true)
            XCTAssertEqual(seen.count, 1)
            XCTAssertGreaterThan(warning.frame.width, halfHeader.width * 2)
            let activeGrid = app.scrollViews["timetable-week-grid"]
            if activeGrid.exists && usable(activeGrid.frame) {
                XCTAssertLessThan(warning.frame.maxY, activeGrid.frame.minY)
            }
            captureWarningEvidence(name, anchor: warning)
        }
        for scope in [examScopeText, returnScopeText, overrideScopeText] {
            let scopeText = visible(app.collectionViews.staticTexts[scope], navigation: "時間割", searchEarlierRows: true)
            XCTAssertTrue(scopeText.exists)
        }
        let missing = try XCTUnwrap(initial["empties"] as? [[String: Any]])
        XCTAssertEqual(missing.filter { ($0["day"] as? String) == morning }.count, 8)
        XCTAssertEqual(missing.filter { ($0["day"] as? String) == wednesday }.count, 8)
        let headers = try XCTUnwrap(initial["headerFrames"] as? [String: [String: Double]])
        XCTAssertLessThan(halfHeader.height, 160)
        XCTAssertEqual(halfHeader.height, try weekRect(headers[wednesday]).height, accuracy: 1)
        let dayHeaderID = "timetable-day-" + morning
        let dayHeader = grid.descendants(matching: .any)[dayHeaderID].firstMatch
        let marked = visible(dayHeader, navigation: "時間割")
        XCTAssertTrue(marked.label.contains("要確認"))
        captureWarningEvidence("week-header-markers", anchor: marked)
        XCTAssertTrue(app.descendants(matching: .any)["timetable-day-" + thursday].firstMatch.label.contains("要確認"))
        let fullLesson = visible(firstLesson.element, navigation: "時間割")
        XCTAssertTrue(contained(fullLesson, in: bodyViewport(navigation: "時間割").intersection(grid.frame)))

        let route = visible(app.collectionViews.buttons["試験時間割の資料を確認"],
                            navigation: "時間割", searchEarlierRows: true)
        XCTAssertTrue(route.isEnabled && route.isHittable)
        route.tap()
        screen("試験時間割")
        let recoveryCode = visible(app.staticTexts["pdf-failure-code"], navigation: "試験時間割")
        XCTAssertEqual(recoveryCode.label, "エラーコード、P12 / R126（1ページ目）")
        XCTAssertTrue(app.navigationBars["試験時間割"].buttons["解析する"].exists)
        captureWarningEvidence("week-warning-material-recovery", anchor: recoveryCode)
        back(to: "時間割")
        XCTAssertEqual(setWeekNoticeExpanded(true).label, multiple)
        setWeekNoticeExpanded(false)
        XCTAssertEqual(detailLabels.count, 0)
        XCTAssertEqual(app.collectionViews.buttons.matching(identifier: "試験時間割の資料を確認").count, 0)

        app.buttons["fixture-type-size"].tap()
        app.buttons["最大"].tap()
        let accessibilitySize = "accessibility-extra-extra-extra-large"
        let largeSummary = visible(summary, navigation: "時間割", searchEarlierRows: true)
        XCTAssertEqual(largeSummary.value as? String, "折りたたみ")
        XCTAssertGreaterThan(largeSummary.frame.height, control.frame.height)
        captureWeekNoticeEvidence("week-warning-collapsed-accessibility", anchor: largeSummary, textSize: accessibilitySize)
        setWeekNoticeExpanded(true)
        let largeDetail = visible(app.collectionViews.staticTexts[overrideText], navigation: "時間割")
        captureWeekNoticeEvidence("week-warning-expanded-accessibility", anchor: largeDetail, textSize: accessibilitySize)
        let enlarged = try gridMetrics()
        let expanded = try weekRect((enlarged["headerFrames"] as? [String: [String: Double]])?[morning])
        XCTAssertLessThan(expanded.height, 160 * (try XCTUnwrap(enlarged["scale"] as? Double)))
        // At this size the visible warning, recovery labels or a date can start the vertical drag.
        let scrollAnchors = app.collectionViews.descendants(matching: .any).matching(NSCompoundPredicate(
            orPredicateWithSubpredicates: [
                NSPredicate(format: "label IN %@", ["週の時間割", examScopeText, returnScopeText, overrideScopeText]
                    + warningRows.map(\.0)),
                NSPredicate(format: "identifier == %@", dayHeaderID),
            ]))
        let largeHeader = visible(dayHeader, navigation: "時間割", scrollLabels: scrollAnchors,
                                  allowPartiallyVisibleScrollLabels: true)
        let viewport = bodyViewport(navigation: "時間割").intersection(grid.frame)
        captureWarningEvidence("week-narrow-header-accessibility", anchor: largeHeader, viewport: viewport,
                               textSize: "accessibility-extra-extra-extra-large")

        app.terminate()
        app.launchArguments.removeAll { $0 == "--reset-fixture" }
        app.launchArguments.append("--week-warning-recovered")
        launchReady()
        tab("時間割")
        let recovered = try gridMetrics(requiringTextFrames: true)
        let recoveredCards = try XCTUnwrap(recovered["cards"] as? [[String: Any]])
        let sameDay = recoveredCards.filter { ($0["day"] as? String) == wednesday }
        XCTAssertEqual(Set(sameDay.compactMap { $0["source"] as? String }), ["exam", "examReturn"])
        XCTAssertEqual(sameDay.count, 2)
        let frames = try sameDay.map { try weekRect($0["frame"] as? [String: Double]) }
        XCTAssertFalse(frames[0].intersects(frames[1]))
        XCTAssertEqual(frames[0].minY, frames[1].minY, accuracy: 1)
        XCTAssertEqual(frames[0].width, frames[1].width, accuracy: 1)
        XCTAssertEqual(recovered["scale"] as? Double, 1)
        let single = setWeekNoticeExpanded(false)
        XCTAssertEqual(single.label, "曜日振替は未反映")
        captureWeekNoticeEvidence("week-warning-recovered-single", anchor: single)
        setWeekNoticeExpanded(true)
        XCTAssertTrue(visible(app.collectionViews.staticTexts[overrideText], navigation: "時間割").exists)
        XCTAssertFalse(app.collectionViews.staticTexts[examText].exists)
        XCTAssertFalse(app.collectionViews.staticTexts[returnText].exists)
        setWeekNoticeExpanded(false)
        let clearHeader = visible(dayHeader, navigation: "時間割")
        XCTAssertFalse(clearHeader.label.contains("要確認"))
        let confirmedEmpty = app.descendants(matching: .any)["timetable-empty-\(morning)-1"].firstMatch
        let row = visible(confirmedEmpty, navigation: "時間割")
        XCTAssertEqual(row.label, "—")
        captureWarningEvidence("week-confirmed-special-empty", anchor: row)
        XCTAssertTrue(app.descendants(matching: .any)["timetable-day-" + thursday].firstMatch.label.contains("要確認"))
        let exams = [card(for: "架空確認済み試験"), card(for: "架空確認済み返却")]
        _ = visible(exams[0], navigation: "時間割")
        captureWeekEvidence("week-overlapping-exam-and-return", showing: exams)

        setWeekNoticeExpanded(true)
        tap("翌週", searchEarlierRows: true)
        let following = try gridMetrics()
        let followingDays = try XCTUnwrap(following["days"] as? [String])
        XCTAssertEqual(followingDays.count, 5)
        XCTAssertNotEqual(followingDays.first, days.first)
        XCTAssertEqual(app.collectionViews.buttons.matching(identifier: "timetable-week-notice-disclosure").count, 0)
        let nextHeader = grid.descendants(matching: .any)["timetable-day-" + (try XCTUnwrap(followingDays.first))].firstMatch
        XCTAssertFalse(visible(nextHeader, navigation: "時間割").label.contains("要確認"))
        captureWarningEvidence("week-warning-free", anchor: nextHeader)
        tap("前週", searchEarlierRows: true)
        let returned = visible(summary, navigation: "時間割", searchEarlierRows: true)
        XCTAssertEqual(returned.label, "曜日振替は未反映")
        XCTAssertEqual(returned.value as? String, "折りたたみ")
    }

    private func observeCompactWeekWarningGeometry(in snapshot: (any XCUIElementSnapshot)?,
                                                   capturedDuring uptime: ClosedRange<TimeInterval>,
                                                   initialFrame: CGRect) -> Bool {
        guard let collection = snapshot, let nodes = snapshotNodes(in: collection) else {
            print(#"TAKUPOKE_WEEK_WARNING_GEOMETRY {"axCellStatus":"unavailable","uiKitCellStatus":"unavailable","liveSnapshot":false}"#)
            return false
        }
        func values(_ frame: CGRect) -> [String: Double] {
            ["x": Double(frame.minX), "y": Double(frame.minY), "width": Double(frame.width), "height": Double(frame.height)]
        }
        func frame(_ values: [String: Double]?) -> CGRect? {
            guard let x = values?["x"], let y = values?["y"], let width = values?["width"], let height = values?["height"],
                  [x, y, width, height].allSatisfy(\.isFinite), width > 0, height > 0 else { return nil }
            return CGRect(x: x, y: y, width: width, height: height)
        }
        func center(_ frame: CGRect) -> CGPoint { CGPoint(x: frame.midX, y: frame.midY) }
        let identifier = "timetable-week-notice-disclosure"
        let buttons = nodes.filter { $0.elementType == .button && $0.identifier == identifier }
        let cells = nodes.filter { $0.elementType == .cell && $0.frame.intersects(collection.frame) }
        let warningCells = cells.filter { cell in
            snapshotNodes(in: cell)?.contains { $0.elementType == .button && $0.identifier == identifier } == true
        }
        let probes = nodes.filter { $0.identifier == "fixture-week-warning-snapshot" }
        let rendered = (probes.count == 1 ? probes.first?.value as? String : nil).flatMap { json in
            (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any]
        }
        let sampleTime = rendered?["uptime"] as? Double
        let liveSample = sampleTime.map { uptime.contains($0) } ?? false
        let swiftUI = rendered?["swiftUI"] as? [String: [String: Double]] ?? [:]
        let uiKit = rendered?["uiKitLists"] as? [[[String: Double]]] ?? []
        let pixel = 1 / UIScreen.main.scale
        let label = frame(swiftUI["label"])
        let button = frame(swiftUI["button"])
        let displayMode = frame(swiftUI["displayMode"])
        func containsWarning(_ cell: CGRect) -> Bool {
            guard let label, let button else { return false }
            let tolerance = cell.insetBy(dx: -pixel, dy: -pixel)
            return tolerance.contains(label) && tolerance.contains(center(button)) && tolerance.contains(center(initialFrame))
        }
        let axMatches = warningCells.map(\.frame).filter(containsWarning)
        let uiKitMatches = uiKit.flatMap { list -> [CGRect] in
            guard let displayMode else { return [] }
            let rows = list.compactMap { frame($0) }
            return zip(rows, rows.dropFirst()).compactMap { previous, cell in
                guard previous.contains(center(displayMode)), previous.maxY <= cell.minY + pixel,
                      containsWarning(cell) else { return nil }
                return cell
            }
        }
        func status(observed: Int, matched: Int) -> String {
            if observed == 0 { return "unavailable" }
            if matched > 1 { return "ambiguous" }
            return matched == 1 ? "matched" : "no-match"
        }
        let axStatus = status(observed: warningCells.count, matched: axMatches.count)
        let uiKitStatus = status(observed: uiKit.count, matched: uiKitMatches.count)
        let agreement: String
        if axStatus == "matched", uiKitStatus == "matched", let ax = axMatches.first, let ui = uiKitMatches.first {
            let edgeDifferences = [ax.minX - ui.minX, ax.maxX - ui.maxX, ax.minY - ui.minY, ax.maxY - ui.maxY]
            agreement = edgeDifferences.allSatisfy { abs($0) <= pixel } ? "same-cell" : "mismatch"
        } else {
            agreement = "unavailable"
        }
        let result: [String: Any] = [
            "checkedButton": values(initialFrame), "axButtons": buttons.map { values($0.frame) },
            "axCellsContainingWarning": warningCells.map { values($0.frame) },
            "axVisibleCells": cells.map { values($0.frame) }, "axList": values(collection.frame),
            "swiftUI": swiftUI, "uiKitVisibleLists": uiKit, "pixelScale": Double(UIScreen.main.scale),
            "axCellStatus": axStatus, "uiKitCellStatus": uiKitStatus, "cellAgreement": agreement,
            "axMatchedCells": axMatches.map(values), "uiKitMatchedCells": uiKitMatches.map(values),
            "snapshotProbeCount": probes.count, "liveSnapshot": liveSample,
            "snapshotStarted": uptime.lowerBound, "snapshotFinished": uptime.upperBound, "sampleTime": sampleTime as Any? ?? NSNull(),
        ]
        if let data = try? JSONSerialization.data(withJSONObject: result, options: [.sortedKeys]) {
            print("TAKUPOKE_WEEK_WARNING_GEOMETRY " + String(decoding: data, as: UTF8.self))
        }
        let identifiedCell = agreement == "same-cell"
            || (axStatus == "matched" && uiKitStatus == "unavailable")
            || (uiKitStatus == "matched" && axStatus == "unavailable")
        return liveSample && buttons.count == 1 && buttons.first?.frame == initialFrame && identifiedCell
            && ["label", "button", "displayMode", "weekControls"].allSatisfy { frame(swiftUI[$0]) != nil }
    }

    private func observeCompactWeekWarningSeparators(in screenshot: XCUIScreenshot, screen: CGRect,
                                                     around frame: CGRect) -> Bool {
        func unavailable(_ reason: String) -> Bool {
            print("TAKUPOKE_WEEK_WARNING_SEPARATOR status=unavailable stage=\(reason)")
            return false
        }
        guard let image = screenshot.image.cgImage, screen.width > 0, screen.height > 0 else {
            return unavailable("image")
        }
        let scaleX = CGFloat(image.width) / screen.width
        let scaleY = CGFloat(image.height) / screen.height
        let x = Int(((frame.minX + frame.width * 0.55 - screen.minX) * scaleX).rounded())
        let width = Int((frame.width * 0.25 * scaleX).rounded())
        guard x >= 0, width >= 4, x + width <= image.width else { return unavailable("horizontal-band") }
        let radius = Int((4 * scaleY).rounded(.up))
        var edges: [Double] = []
        for (boundary, edge) in [("top", frame.minY), ("bottom", frame.maxY)] {
            let center = Int(((edge - screen.minY) * scaleY).rounded())
            guard center >= radius, center + radius < image.height else { return unavailable(boundary + "-vertical-band") }
            let scan = (center - radius)...(center + radius)
            var profiles: [(left: Double, right: Double)] = []
            for y in scan {
                let region = CGRect(x: x, y: y, width: width, height: 1)
                guard let crop = image.cropping(to: region),
                      let pixels = try? sRGBPixels(UIImage(cgImage: crop)).bytes,
                      pixels.count == width * 4 else { return unavailable(boundary + "-pixels") }
                func intensity(_ columns: Range<Int>) -> Double {
                    let sum = columns.reduce(0) { total, column in
                        let offset = column * 4
                        return total + Int(pixels[offset]) + Int(pixels[offset + 1]) + Int(pixels[offset + 2])
                    }
                    return Double(sum) / Double(columns.count * 3)
                }
                let split = width / 2
                profiles.append((intensity(0..<split), intensity(split..<width)))
            }
            let background = profiles.prefix(2) + profiles.suffix(2)
            let leftBackground = background.map(\.left).sorted()[1...2].reduce(0, +) / 2
            let rightBackground = background.map(\.right).sorted()[1...2].reduce(0, +) / 2
            let contrasts = profiles.map { profile -> (left: Double, right: Double) in
                (profile.left - leftBackground, profile.right - rightBackground)
            }
            let leftRows = zip(scan, contrasts).compactMap { y, change in abs(change.left) >= 5 ? y : nil }
            let rightRows = zip(scan, contrasts).compactMap { y, change in abs(change.right) >= 5 ? y : nil }
            let sameDirection = contrasts.filter { abs($0.left) >= 5 }.allSatisfy { $0.left.sign == $0.right.sign }
            let record = zip(scan, profiles).map { y, p in
                "\(y):\(Int(p.left.rounded())),\(Int(p.right.rounded()))"
            }.joined(separator: " ")
            let heading = "TAKUPOKE_WEEK_WARNING_SEPARATOR edge=\(boundary) scaleY=\(scaleY) x=\(x) sampleWidth=\(width)"
            guard leftRows == rightRows, sameDirection, let first = leftRows.first, let last = leftRows.last,
                  first > scan.lowerBound, last < scan.upperBound, leftRows.count == last - first + 1 else {
                let status = leftRows.isEmpty && rightRows.isEmpty ? "not-detected" : "ambiguous"
                print(heading + " status=\(status) " + record)
                continue
            }
            print(heading + " status=detected pixelRows=\(first)...\(last) strokePixels=\(last - first + 1) " + record)
            edges.append((Double(first) + Double(last)) / 2)
        }
        guard edges.count == 2, edges[1] > edges[0] else { return false }
        print("TAKUPOKE_WEEK_WARNING_SEPARATOR_DISTANCE pixels=\(edges[1] - edges[0]) points=\((edges[1] - edges[0]) / scaleY)")
        return true
    }

    func testCompactWeekWarningPreview() throws {
        tab("時間割")
        let summary = weekNoticeDisclosure
        let collapsed = expectation(for: NSPredicate(format: "label == %@ AND value == %@", "時間割の警告 3件", "折りたたみ"),
                                    evaluatedWith: summary)
        XCTAssertEqual(XCTWaiter.wait(for: [collapsed], timeout: 10), .completed)

        let list = app.collectionViews
        let examMessage = "試験時間割の資料を解析できませんでした。正常な解析結果がありません。"
        let examRoute = "試験時間割の資料を確認"
        let exam = list.staticTexts[examMessage]
        let route = list.buttons[examRoute]
        let warningMessages: Set<String> = [
            examMessage,
            "試験返却時間割の資料を解析できませんでした。正常な解析結果がありません。",
            "曜日振替を確定できません。曜日振替を反映していません。",
        ]
        let warningRoutes: Set<String> = [examRoute, "試験返却時間割の資料を確認", "曜日振替の学校行事を確認"]
        // Check the observed labels in Swift so a failed AX regex query cannot look like hidden details.
        let scopePattern = #"^[0-9]+月[0-9]+日(?:（[^）]+）)?(?:、[0-9]+月[0-9]+日(?:（[^）]+）)?)*$"#
        let collapsedNodes = try XCTUnwrap(snapshotNodes(in: list.element.snapshot()))
        let leakedDetails = collapsedNodes.filter { node in
            if node.elementType == .button { return warningRoutes.contains(node.label) }
            return node.elementType == .staticText &&
                (warningMessages.contains(node.label) || node.label.range(of: scopePattern, options: .regularExpression) != nil)
        }
        XCTAssertEqual(leakedDetails.map(\.label), [], "The collapsed summary must hide every warning's details")

        let grid = app.scrollViews["timetable-week-grid"]
        let subject = "架空一限"
        let lessons = grid.buttons.matching(NSPredicate(format: "label CONTAINS %@", "科目、\(subject)、"))
        XCTAssertTrue(lessons.element(boundBy: 0).waitForExistence(timeout: 10))
        XCTAssertEqual(lessons.count, 1)
        let metrics = try gridMetrics(requiringTextFrames: true, allowScrolling: false)
        let days = try XCTUnwrap(metrics["days"] as? [String])
        XCTAssertEqual(days.count, 5)
        let tuesday = days[1]
        func monthDay(_ iso: String) throws -> String {
            let parts = iso.split(separator: "-")
            XCTAssertEqual(parts.count, 3)
            return "\(try XCTUnwrap(Int(parts[1])))月\(try XCTUnwrap(Int(parts[2])))日"
        }
        let monday = try monthDay(days[0])
        let wednesday = try monthDay(days[2])
        let scopeText = "\(monday)、\(wednesday)（1-1）"
        let scope = list.staticTexts[scopeText]
        let cards = try XCTUnwrap(metrics["cards"] as? [[String: Any]])
        let matching = cards.filter { $0["subject"] as? String == subject }
        XCTAssertEqual(matching.count, 1)
        let lesson = try XCTUnwrap(matching.first)
        XCTAssertEqual(lesson["day"] as? String, tuesday)
        XCTAssertEqual(lesson["source"] as? String, "normal")
        XCTAssertEqual(lesson["start"] as? Int, 1)
        XCTAssertEqual(lesson["end"] as? Int, 1)
        let renderedCard = try weekRect(lesson["frame"] as? [String: Double])
        let renderedContent = try weekRect(lesson["textFrame"] as? [String: Double])
        let nativeCard = try lessons.element.snapshot()
        let viewport = bodyViewport(navigation: "時間割")
        let gridViewport = viewport.intersection(grid.frame)
        let calendar = list.buttons["timetable-week-calendar"]
        let calendarLabel = calendar.label
        let summaryFrame = summary.frame
        XCTAssertTrue(contained(calendar, in: viewport))
        XCTAssertTrue(calendarLabel.hasPrefix(monday + "から"))
        XCTAssertLessThanOrEqual(calendar.frame.maxY, summaryFrame.minY)
        do {
            let original = continueAfterFailure
            continueAfterFailure = true
            defer { continueAfterFailure = original }
            XCTAssertGreaterThanOrEqual(summaryFrame.height, 44)
            XCTAssertLessThanOrEqual(summaryFrame.height, 52)
        }
        let header = grid.descendants(matching: .any)["timetable-day-" + tuesday].firstMatch
        XCTAssertTrue(contained(header, in: gridViewport))
        XCTAssertLessThanOrEqual(summaryFrame.maxY, header.frame.minY)
        XCTAssertTrue(ObservedScreenGeometry.containsCardContent(renderedContent, measuredCard: renderedCard,
            nativeCard: nativeCard.frame, in: gridViewport, scale: UIScreen.main.scale),
            "The initial capture must also show the rendered one-period lesson content")
        // Sample AX and pixels from the collapsed screen before the tap. The requests are sequential,
        // and the pixel profiles cover nearby bands around the AX edges.
        let collapsedAppFrame = app.frame
        let collapsedScreenshot = captureWarningEvidence("week-warning-preview-collapsed", anchor: summary, viewport: viewport)
        let snapshotStarted = ProcessInfo.processInfo.systemUptime
        let diagnosticSnapshot = try? list.element.snapshot()
        let snapshotUptime = snapshotStarted...ProcessInfo.processInfo.systemUptime

        XCTAssertTrue(summary.isEnabled && summary.isHittable)
        summary.tap()
        let expanded = expectation(for: NSPredicate(format: "value == %@", "展開済み"), evaluatedWith: summary)
        XCTAssertEqual(XCTWaiter.wait(for: [expanded], timeout: 10), .completed)
        XCTAssertEqual(calendar.label, calendarLabel)
        XCTAssertTrue(exam.waitForExistence(timeout: 10))
        XCTAssertTrue(scope.waitForExistence(timeout: 10), "The expanded exam notice must show \(scopeText)")
        XCTAssertTrue(route.waitForExistence(timeout: 10), "The expanded exam notice must offer its material link")
        let examDetails = list.staticTexts.matching(NSPredicate(format: "label IN %@", [examMessage, scopeText]))
        _ = visible(route, navigation: "時間割", scrollLabels: examDetails, allowPartiallyVisibleScrollLabels: true)
        let expandedViewport = bodyViewport(navigation: "時間割")
        XCTAssertEqual(summary.value as? String, "展開済み")
        XCTAssertTrue(contained(summary, in: expandedViewport))
        XCTAssertTrue(contained(exam, in: expandedViewport))
        XCTAssertTrue(contained(scope, in: expandedViewport))
        XCTAssertEqual(scope.label, scopeText)
        XCTAssertLessThanOrEqual(exam.frame.maxY, scope.frame.minY)
        XCTAssertLessThanOrEqual(scope.frame.maxY, route.frame.minY)
        XCTAssertTrue(route.isEnabled && route.isHittable)
        captureWarningEvidence("week-warning-preview-expanded", anchor: route, viewport: expandedViewport)
        let geometryObserved = observeCompactWeekWarningGeometry(in: diagnosticSnapshot, capturedDuring: snapshotUptime,
                                                                 initialFrame: summaryFrame)
        let separatorPixelsObserved = collapsedScreenshot.map {
            observeCompactWeekWarningSeparators(in: $0, screen: collapsedAppFrame, around: summaryFrame)
        } ?? false
        XCTAssertTrue(geometryObserved, "The compact preview must capture the SwiftUI, AX and native list geometry")
        XCTAssertTrue(separatorPixelsObserved, "The collapsed screenshot must expose the separator pixel profiles")
    }
}
