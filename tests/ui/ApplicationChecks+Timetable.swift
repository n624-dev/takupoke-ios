import XCTest
import UIKit
import CryptoKit

extension ApplicationChecks {
    func testHomeClockSettingChangesAcrossBoundariesUpdateTheActualInProgressLabel() {
        let inProgress = ui("授業中", "Lesson in Progress")
        let card = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "架空境界確認科目A")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(card.label.contains(inProgress), app.debugDescription)
        let begin = app.buttons["開始境界で設定変更"]
        XCTAssertTrue(begin.isHittable); begin.tap()
        let active = expectation(for: NSPredicate { _, _ in card.exists && card.label.contains(inProgress) }, evaluatedWith: card)
        XCTAssertEqual(XCTWaiter.wait(for: [active], timeout: 10), .completed, app.debugDescription)
        let end = app.buttons["終了境界で設定変更"]
        XCTAssertTrue(end.isHittable); end.tap()
        let inactive = expectation(for: NSPredicate { _, _ in card.exists && !card.label.contains(inProgress) }, evaluatedWith: card)
        XCTAssertEqual(XCTWaiter.wait(for: [inactive], timeout: 10), .completed, app.debugDescription)
    }
    var weekNoticeDisclosure: XCUIElement {
        app.collectionViews.buttons["timetable-week-notice-disclosure"]
    }

    @discardableResult
    func setWeekNoticeExpanded(_ expanded: Bool) -> XCUIElement {
        let timetable = ui("時間割", "Timetable")
        let control = visible(weekNoticeDisclosure, navigation: timetable, searchEarlierRows: true)
        let expandedValue = ui("展開済み", "Expanded")
        let collapsedValue = ui("折りたたみ", "Collapsed")
        let target = expanded ? expandedValue : collapsedValue
        let initial = expanded ? collapsedValue : expandedValue
        if control.value as? String != target {
            guard control.value as? String == initial, control.isEnabled,
                  control.isHittable, contained(control, in: bodyViewport(navigation: timetable)) else {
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
        for title in [ui("試験時間割", "Exam Timetable"), ui("試験返却時間割", "Exam Return Timetable")] {
            let warning = ui("\(title)の資料を解析できませんでした。正常な解析結果がありません。",
                             "Unable to analyze the document for \(title). No successful analysis result is available.")
            XCTAssertTrue(app.staticTexts[warning].waitForExistence(timeout: 10), app.debugDescription)
        }
        captureWarningEvidence("home-first-special-parse-failure",
            anchor: visible(app.staticTexts[ui("試験時間割の資料を解析できませんでした。正常な解析結果がありません。", "Unable to analyze the document for Exam Timetable. No successful analysis result is available.")]))
        tab(ui("時間割", "Timetable"))
        for title in [ui("試験時間割", "Exam Timetable"), ui("試験返却時間割", "Exam Return Timetable")] {
            setWeekNoticeExpanded(true)
            let warning = ui("\(title)の資料を解析できませんでした。正常な解析結果がありません。",
                             "Unable to analyze the document for \(title). No successful analysis result is available.")
            _ = visible(app.staticTexts[warning])
            XCTAssertTrue(app.staticTexts[warning].exists, app.debugDescription)
            let buttons=app.buttons.matching(identifier: ui("\(title)の資料を確認", "Check \(title) Document"))
            let details=visible(buttons.element(boundBy:0))
            guard details.waitForExistence(timeout:5),buttons.count == 1,
                  contained(details,in:bodyViewport()),
                  details.isEnabled,details.isHittable else {
                XCTFail("The material detail button must be fully visible and operable: "+app.debugDescription)
                return
            }
            details.tap()
            screen(title)
            let saved = visible(app.buttons[ui("保存済みのPDFを見る", "View Saved PDF")], navigation: title)
            XCTAssertTrue(saved.exists && saved.isEnabled && saved.isHittable, app.debugDescription)
            XCTAssertTrue(app.navigationBars[title].buttons[ui("解析する", "Analyze")].exists)
            back(to: ui("時間割", "Timetable"))
        }
        app.terminate(); app.launchArguments.removeAll { $0 == "--reset-fixture" }
        launchReady()
        XCTAssertTrue(app.staticTexts[ui("試験時間割の資料を解析できませんでした。正常な解析結果がありません。", "Unable to analyze the document for Exam Timetable. No successful analysis result is available.")].exists)
    }

    private func readyWeekCard(matching matches: @escaping (String) -> Bool) -> CGRect? {
        let timetable = ui("時間割", "Timetable")
        let next = ui("次へ", "Next")
        var current: CGRect?
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard let root = try? self.app.snapshot(), let nodes = self.snapshotNodes(in: root) else { return false }
            let bars = nodes.filter { $0.elementType == .navigationBar }
            let grids = nodes.filter { $0.elementType == .scrollView && $0.identifier == "timetable-week-grid" }
            // #252: a regular-width window adds the side pane's bar entirely after the timetable's.
            // Any other bar (an open sheet) still makes the week unavailable.
            guard let main = bars.first(where: { $0.identifier == timetable || $0.label == timetable }),
                  bars.allSatisfy({ $0.frame == main.frame || $0.frame.minX >= main.frame.maxX - 1 }),
                  grids.count == 1, let cells = self.snapshotNodes(in: grids[0]) else { return false }
            // As `windowFrame`, from this same snapshot.
            let window = self.usesElementTaps ? nodes.first(where: { $0.elementType == .window })?.frame ?? root.frame : root.frame
            let viewport = ObservedScreenGeometry.bodyViewport(app: window, navigation: main.frame,
                tab: nodes.first(where: { $0.elementType == .tabBar })?.frame,
                keyboards: nodes.filter { $0.elementType == .keyboard }.map(\.frame),
                footers: nodes.filter { $0.elementType == .button && $0.label == next }.map(\.frame))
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
        if usesElementTaps {
            let cards = app.scrollViews["timetable-week-grid"].buttons.allElementsBoundByIndex.filter { $0.frame == frame }
            XCTAssertEqual(cards.count, 1, "One card at the observed frame: " + app.debugDescription)
            cards.first?.tap()
            return
        }
        try NativeTestContacts.send([.init(start: center, end: center, duration: 0.1, pauseAfterLift: 0)],
                                    named: "Visible timetable lesson card")
    }

    func testMergedCardsFromAllSources() throws {
        tab(ui("時間割", "Timetable"))
        let grid = app.scrollViews["timetable-week-grid"]
        let standard = try gridMetrics()
        let days = try XCTUnwrap(standard["days"] as? [String])
        guard days.count == 7 else { return XCTFail("The week must contain the two observed weekend columns") }
        let standardScale = try XCTUnwrap(standard["scale"] as? Double)
        XCTAssertEqual(standardScale, 1)
        let sourceCards = [card(for: "架空科目A"), card(for: "架空試験A"), card(for: "架空返却A"), card(for: "架空月曜変更")]
        _ = visible(sourceCards[0], navigation: ui("時間割", "Timetable"))
        captureWeekEvidence("week-multi-source-standard", showing: sourceCards, scrollVertically: true)
        let enlarged = try selectTypeSize("大")
        XCTAssertGreaterThan(try XCTUnwrap(enlarged["scale"] as? Double), standardScale)
        XCTAssertEqual(enlarged["days"] as? [String], days)
        _ = visible(sourceCards[0], navigation: ui("時間割", "Timetable"))
        captureWeekEvidence("week-multi-source-enlarged", showing: sourceCards,
                            textSize: "extra-extra-extra-large", scrollVertically: true, scrollHorizontally: true)
        XCTAssertEqual(try gridMetrics()["days"] as? [String], days)
        let restored = try selectTypeSize("標準")
        XCTAssertEqual(restored["scale"] as? Double, standardScale)

        for (subject, section) in [("架空科目A", ui("通常の授業", "Regular Lesson")), ("架空試験A", ui("試験時間割", "Exam Timetable")),
                                   ("架空返却A", ui("試験返却時間割", "Exam Return Timetable")), ("架空変更A", ui("補講", "Make-up"))] {
            let matches = grid.buttons.matching(NSPredicate(format: "label CONTAINS %@", subject))
            let candidate = matches.element(boundBy: 0)
            XCTAssertTrue(candidate.waitForExistence(timeout: 10), app.debugDescription)
            // Restoring the text size can preserve horizontal scroll from the enlarged capture.
            guard revealWeekItems([candidate], checkpoint: "merged-lesson-detail",
                                  scrollVertically: true, scrollHorizontally: true) != nil else { return }
            // Several weekdays can have the same subject. The rendered full label
            // includes the real date, class, period range and subject for this card.
            let label = candidate.label
            XCTAssertTrue(label.contains(subject) && label.contains(ui("限から", "Periods ")), label)
            guard let card = readyWeekCard(matching: { $0 == label }) else {
                XCTFail("Merged lesson card has no unique visible hit region: " + app.debugDescription)
                return
            }
            XCTAssertGreaterThan(card.height, 72)
            try tapWeekCard(card)
            let title = subject == "架空変更A" ? ui("時間割変更", "Timetable Changes") : ui("授業詳細", "Lesson Details")
            let detail = app.navigationBars[title]
            XCTAssertTrue(detail.waitForExistence(timeout: 5), app.debugDescription)
            XCTAssertTrue(app.collectionViews.staticTexts[section].exists, app.debugDescription)
            let subjectField = ui("科目、", "Subject, ") + subject
            XCTAssertTrue(visible(app.collectionViews.staticTexts[subjectField], navigation: title).exists)
            dismissLesson(title: title)
            XCTAssertTrue(detail.waitForNonExistence(timeout: 10), app.debugDescription)
            screen(ui("時間割", "Timetable"))
        }
        XCTAssertTrue(app.staticTexts["架空行事A"].firstMatch.exists || app.buttons["架空行事A"].exists)

        let monday = grid.descendants(matching: .any)["timetable-day-" + days[0]].firstMatch
        _ = visible(monday, navigation: ui("時間割", "Timetable"), searchEarlierRows: true)
        let viewport = grid.frame.intersection(bodyViewport(navigation: ui("時間割", "Timetable")))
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
        let sundayID = "timetable-day-" + days[6]
        var weekend: (saturday: String, event: String)?
        let weekendReady = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard let observation = self.observeVisibleTarget(matching: {
                $0.elementType == .scrollView && $0.identifier == "timetable-week-grid"
            }, navigation: self.ui("時間割", "Timetable"), requiresKeyboard: false),
                let measuredGrid = observation.target, let nodes = self.snapshotNodes(in: measuredGrid) else { return false }
            let visible = observation.viewport.intersection(measuredGrid.frame)
            let saturdayCards = nodes.filter { $0.elementType == .button && $0.label.contains("架空土曜補講") }
            let sundayHeadings = nodes.filter { $0.identifier == sundayID }
            let sundayEvents = nodes.filter { $0.identifier == "timetable-event-架空日曜行事" }
            guard saturdayCards.count == 1, sundayHeadings.count == 1, sundayEvents.count == 1,
                  let saturday = saturdayCards.first, let sunday = sundayHeadings.first, let event = sundayEvents.first,
                  ObservedScreenGeometry.contains(saturday.frame, in: visible, scale: UIScreen.main.scale),
                  ObservedScreenGeometry.contains(sunday.frame, in: visible, scale: UIScreen.main.scale),
                  self.usable(event.frame) else { return false }
            // The full-day card centers its title. Require that point onscreen even when the card extends below it.
            guard visible.contains(CGPoint(x: event.frame.midX, y: event.frame.midY)) else { return false }
            weekend = (saturday.label, event.label)
            return true
        }, object: app)
        XCTAssertEqual(XCTWaiter.wait(for: [weekendReady], timeout: 10), .completed, app.debugDescription)
        let observedWeekend = try XCTUnwrap(weekend)
        XCTAssertTrue(observedWeekend.saturday.contains(ui("補講", "Make-up")))
        XCTAssertEqual(observedWeekend.event, "架空日曜行事")
        XCTAssertEqual(app.state, .runningForeground)
        saveWarningEvidence("week-weekend-makeup-and-event", screenshot: app.screenshot(), label: observedWeekend.saturday)
        XCTAssertEqual(try gridMetrics(allowScrolling: false)["days"] as? [String], days)
    }
    /// Under heavy load one query can miss an element that is still on the screen, so a miss is asked again
    /// at once, without waiting: a browser or lesson that closed must not get the time to be presented again.
    /// For the browser, the caller also counts the page requests: one presentation makes exactly one
    /// (all five openings in the logs of 51789628060).
    /// Every miss starts the watch again, so a success always covers the full time without a miss.
    func staysOpen(_ element: XCUIElement, seconds: TimeInterval) -> Bool {
        for _ in 0..<3 {
            guard element.waitForNonExistence(timeout: seconds) else { return true }
            let returned = element.exists
            print("TAKUPOKE_STAYS_OPEN missed one query; found again=\(returned)")
            guard returned else { return false }
        }
        return false
    }
    /// #253: the browser once closed at once together with the lesson's sheet.
    func testLessonSyllabusStaysOpenAndReturnsToTheLesson() throws {
        let lessonDetails = ui("授業詳細", "Lesson Details")
        // The week grid has lessons on every day of the week; Home has none on a weekend.
        tab(ui("時間割", "Timetable"))
        let card = visible(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "架空科目")).firstMatch)
        card.tap()
        screen(lessonDetails)
        // No subject of the saved syllabus matches, so the subject list of the public site opens.
        _ = visible(app.staticTexts[ui("この授業に当てはまる科目が見つからないため、学科の科目一覧を開きます。",
                                       "No subject matches this lesson, so the department's subject list opens instead.")],
                    navigation: lessonDetails)
        // The last row can lie beside the tab bar, which the lesson's sheet covers. The snapshot leaves that bar out.
        let open = visible(app.buttons["syllabus-open"], navigation: lessonDetails, searchEarlierRows: true,
                           matchingSnapshot: { $0.elementType == .button && $0.identifier == "syllabus-open" })
        XCTAssertTrue(open.waitForExistence(timeout: 10) && open.isHittable, app.debugDescription)
        // In 0.1.638 the first opening closed by itself, and closing a later one also closed the lesson.
        for attempt in 1...2 {
            let requests = try XCTUnwrap(browserFixture).pageRequests
            open.tap()
            let page = app.staticTexts[LoopbackBrowserFixture.pageText]
            XCTAssertTrue(page.waitForExistence(timeout: 30), "Opening \(attempt): " + app.debugDescription)
            XCTAssertTrue(staysOpen(page, seconds: 5), "The browser closed by itself on opening \(attempt): " + app.debugDescription)
            XCTAssertEqual(browserFixture?.pageRequests, requests + 1, "The browser was presented again on opening \(attempt)")
            let close = app.buttons["Close"]
            guard close.waitForExistence(timeout: 10), close.isHittable else {
                XCTFail("The browser has no usable close control: " + app.debugDescription)
                return
            }
            tapBrowserClose(close)
            XCTAssertTrue(page.waitForNonExistence(timeout: 10))
            screen(lessonDetails)
            // A second dismissal would take the lesson away only after the browser's own animation.
            XCTAssertTrue(staysOpen(open, seconds: 3), "Closing the browser also closed the lesson on opening \(attempt): " + app.debugDescription)
            guard open.isHittable else {
                XCTFail("The lesson is not usable after closing the browser: " + app.debugDescription)
                return
            }
        }
    }
    /// The entries of the Learning tab are two buttons of the same size, side by side, or one below the other at
    /// the accessibility text sizes.
    private func requireSeparateLearningButtons(_ first: XCUIElement, withoutScrolling: Bool = true) {
        let links = app.buttons["learning-links"]
        XCTAssertTrue(links.exists && first.exists, app.debugDescription)
        if withoutScrolling { XCTAssertTrue(links.isHittable && first.isHittable, app.debugDescription) }
        let left = first.frame, right = links.frame
        XCTAssertFalse(left.insetBy(dx: 1, dy: 1).intersects(right), "\(left) \(right)")
        XCTAssertEqual(left.width, right.width, accuracy: 1)
        if UIScreen.main.traitCollection.preferredContentSizeCategory.isAccessibilityCategory {
            XCTAssertGreaterThanOrEqual(right.minY, left.maxY - 1)
        } else {
            XCTAssertGreaterThanOrEqual(right.minX, left.maxX - 1)
            XCTAssertEqual(left.minY, right.minY, accuracy: 1)
            XCTAssertEqual(left.height, right.height, accuracy: 1)
        }
    }

    /// The first text below a changed item is the note, so it is missing neither there nor under another item.
    /// `count` is the number of changed items on the page.
    private func requireNote(under item: String, on title: String, count: Int) {
        let text = ui("原文から一部を変更しています。「高専Webシラバスで開く」から原文を読めます。",
                      "Parts of the original text were changed. Read the original with “Open in KOSEN Web Syllabus.”")
        _ = visible(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", item)).firstMatch, navigation: title)
        for _ in 0..<5 {
            guard let root = try? app.snapshot() else { continue }
            let lists = (snapshotNodes(in: root) ?? []).filter { $0.elementType == .collectionView }
            let pages = lists.map { list in
                (snapshotNodes(in: list) ?? []).filter {
                    [.staticText, .textView, .button].contains($0.elementType) && !$0.label.isEmpty && usable($0.frame)
                }
            }
            guard let texts = pages.last(where: { $0.contains { $0.label.contains(item) } }),
                  let bottom = texts.filter({ $0.label.contains(item) }).map({ $0.frame.maxY }).max() else {
                XCTFail("\(item) is not on the page: " + app.debugDescription)
                return
            }
            XCTAssertLessThanOrEqual(texts.filter { $0.identifier == "syllabus-altered" }.count, count, "Only under the changed items")
            if let below = texts.filter({ $0.frame.minY >= bottom - 1 }).min(by: { $0.frame.minY < $1.frame.minY }) {
                XCTAssertEqual(below.identifier, "syllabus-altered", "Below \(item): \(below.label)")
                XCTAssertEqual(below.label, text)
                return
            }
            // The list has not built the row below yet.
            let body = bodyViewport(navigation: title), window = app.frame
            guard usable(body) else { continue }
            let start = app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: body.midX - window.minX, dy: body.midY - window.minY))
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -body.height * 0.2)),
                        withVelocity: .slow, thenHoldForDuration: 0)
        }
        XCTFail("Nothing stands below \(item): " + app.debugDescription)
    }

    /// While the API answers 404 the tab is the links alone, as wide as the page, and nothing else is offered.
    private func requireOnlyTheLinks() {
        let learning = ui("学習", "Learning")
        tab(learning)
        let links = app.buttons["learning-links"]
        XCTAssertTrue(links.waitForExistence(timeout: 15) && links.isHittable, app.debugDescription)
        // The answer arrives while the tab is open.
        let other = app.buttons.matching(NSPredicate(format: "identifier IN %@", ["learning-syllabus", "learning-class"])).firstMatch
        XCTAssertFalse(other.waitForExistence(timeout: 8), app.debugDescription)
        XCTAssertGreaterThan(links.frame.width, app.frame.width * 0.8)
    }

    /// Without a class, and without a syllabus to show, the tab does not ask for the class.
    func testLearningTabDoesNotAskForTheClassWithoutADistributedSyllabus() {
        requireOnlyTheLinks()
    }

    /// The class is known, but its syllabus is not distributed.
    func testWithoutADistributedSyllabusOnlyTheLinksAndThePlainLessonRemain() {
        requireOnlyTheLinks()
        captureWarningEvidence("learning-links-only", anchor: app.buttons["learning-links"])
        tab(ui("時間割", "Timetable"))
        visible(app.scrollViews["timetable-week-grid"].buttons.matching(NSPredicate(format: "label CONTAINS %@", "架空科目A")).firstMatch).tap()
        screen(ui("授業詳細", "Lesson Details"))
        // The section would be the last one of the list.
        let open = app.buttons["syllabus-open"]
        XCTAssertFalse(open.waitForExistence(timeout: 5), app.debugDescription)
        for _ in 0..<3 {
            app.swipeUp()
            XCTAssertFalse(open.exists, app.debugDescription)
        }
        screen(ui("授業詳細", "Lesson Details"))
    }

    /// The syllabus, one subject with its pages, the search over subjects and links, and the same page from a lesson.
    func testLearningTabShowsTheSyllabusAndSearchesSubjectsAndLinks() {
        let learning = ui("学習", "Learning"), syllabus = ui("シラバス", "Syllabus"), details = ui("科目詳細", "Subject Details")
        func subject(_ name: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        }
        func openPage(_ identifier: String, _ title: String, showing text: String, altered item: String, capture: String) {
            visible(app.buttons[identifier], navigation: details).tap()
            screen(title)
            let shown = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
            captureWarningEvidence(capture, anchor: visible(shown, navigation: title))
            if identifier == "syllabus-evaluation" {
                // The percent sign of the English heading is shown as it is.
                _ = visible(app.staticTexts[ui("割合", "Evaluation Method and Weight (%)")], navigation: title, searchEarlierRows: true)
                // Both lines of a value are shown, not only announced.
                func cell(_ text: String) -> XCUIElement {
                    visible(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch, navigation: title)
                }
                let oneLine = cell("80").frame.height
                XCTAssertGreaterThan(cell("架空の二行目").frame.height, oneLine * 1.5)
            }
            requireNote(under: item, on: title, count: 1)
            back(to: details)
        }

        tab(learning)
        let entry = app.buttons["learning-syllabus"]
        XCTAssertTrue(entry.waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertFalse(app.buttons["learning-class"].exists)
        requireSeparateLearningButtons(entry)
        captureWarningEvidence("learning-syllabus-ready", anchor: entry)
        // Each button opens its own page and nothing else.
        app.buttons["learning-links"].tap()
        screen(ui("リンク", "Links"))
        back(to: learning)

        // Only the grade of the class, 3_IT, until the user switches.
        entry.tap()
        screen(syllabus)
        XCTAssertTrue(subject("架空科目A").waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(subject("架空二年科目").exists)
        captureWarningEvidence("syllabus-own-grade", anchor: subject("架空科目A"))
        let grades = app.segmentedControls["syllabus-grade"]
        XCTAssertTrue(grades.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertEqual(grades.buttons.count, 2, "Only the grades in the data")
        grades.buttons[ui("2年", "Year 2")].tap()
        XCTAssertTrue(subject("架空二年科目").waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(subject("架空科目A").exists)
        back(to: learning)
        entry.tap()
        screen(syllabus)
        XCTAssertTrue(subject("架空科目A").waitForExistence(timeout: 10), "Opening the page again returns to the class's grade")
        requireNote(under: "架空一般", on: syllabus, count: 1)

        visible(subject("架空科目A"), navigation: syllabus, searchEarlierRows: true).tap()
        screen(details)
        let name = app.staticTexts["syllabus-subject-name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10) && name.label == "架空科目A", app.debugDescription)
        // The fixture leaves the weekly hours blank.
        XCTAssertFalse(app.staticTexts[ui("週時間数", "Classes per Week")].exists)
        captureWarningEvidence("syllabus-subject", anchor: name)
        requireNote(under: "架空教員A", on: details, count: 2)
        requireNote(under: "架空の概要です。", on: details, count: 2)
        openPage("syllabus-plan", ui("授業計画", "Course Plan"), showing: "架空の内容1", altered: "架空の内容8", capture: "syllabus-plan")
        openPage("syllabus-evaluation", ui("評価", "Evaluation"), showing: "架空の評価", altered: "架空の目標", capture: "syllabus-evaluation")
        openPage("syllabus-method", ui("進め方・注意点", "Methods and Notes"), showing: "架空の進め方", altered: "架空の注意点です。", capture: "syllabus-method")
        XCTAssertTrue(visible(app.buttons["syllabus-web"], navigation: details).isHittable, app.debugDescription)
        _ = visible(app.staticTexts["syllabus-year"], navigation: details)
        back(to: syllabus)
        back(to: learning)

        // Both kinds of results, from every grade, and the plain sentence when there is none.
        func search(_ text: String) {
            let field = app.searchFields.firstMatch
            XCTAssertTrue(field.waitForExistence(timeout: 10), app.debugDescription)
            tapForKeyboard { field.tap() }
            field.typeText(text)
        }
        search("F")
        XCTAssertTrue(subject("架空科目F").waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "架空リンクF")).firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(app.buttons["learning-links"].exists)
        captureWarningEvidence("learning-search-results", anchor: subject("架空科目F"), viewport: app.frame)
        search("ZZZZ")
        let none = app.staticTexts[ui("見つかりませんでした。", "No results found.")]
        XCTAssertTrue(none.waitForExistence(timeout: 15), app.debugDescription)
        captureWarningEvidence("learning-search-empty", anchor: none, viewport: app.frame)
        // The keyboard covers the tab bar until the search is submitted.
        app.searchFields.firstMatch.typeText("\n")
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 10), app.debugDescription)

        tab(ui("時間割", "Timetable"))
        let lessonDetails = ui("授業詳細", "Lesson Details")
        visible(app.scrollViews["timetable-week-grid"].buttons.matching(NSPredicate(format: "label CONTAINS %@", "架空科目A")).firstMatch).tap()
        screen(lessonDetails)
        let open = visible(app.buttons["syllabus-open"], navigation: lessonDetails,
                           matchingSnapshot: { $0.elementType == .button && $0.identifier == "syllabus-open" })
        open.tap()
        screen(details)
        XCTAssertEqual(name.label, "架空科目A")
        back(to: lessonDetails)
    }

    /// Only the syllabus the app shows cannot be obtained: Settings and the status check both say so.
    func testAFailedSyllabusIsShownInSettingsAndByTheStatusCheck() {
        let settings = ui("設定", "Settings"), status = ui("ステータス", "Status")
        tab(settings)
        let data = visible(app.buttons.matching(NSPredicate(
            format: "label BEGINSWITH %@", ui("リンク・シラバス・授業時刻", "Links, Syllabus, and Lesson Times"))).firstMatch, navigation: settings)
        captureWarningEvidence("settings-syllabus-failed", anchor: data)
        visible(app.buttons["settings-status"], navigation: settings, searchEarlierRows: true).tap()
        screen(status)
        visible(app.buttons["status-check"], navigation: status).tap()
        let result = app.descendants(matching: .any)["status-check-result"].firstMatch
        let finished = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", ui("に完了", "Finished at")), object: result)
        XCTAssertEqual(XCTWaiter.wait(for: [finished], timeout: 90), .completed, app.debugDescription)
        XCTAssertTrue(result.label.contains(ui("シラバスの更新状況を確認できませんでした。", "Unable to check Syllabus for updates.")), result.label)
        captureWarningEvidence("status-check-syllabus-failed", anchor: visible(result, navigation: status))
        // The symbol beside the title announces the state.
        let row = visible(app.buttons["status-syllabus"], navigation: status)
        XCTAssertTrue(row.label.contains(ui("要確認", "Needs Attention")), row.label)
    }

    /// Without a class the syllabus row is replaced by the class, which explains what a first-year class still lacks.
    func testLearningTabAsksForTheClassUntilTheDepartmentIsKnown() {
        let learning = ui("学習", "Learning"), classTitle = ui("クラス", "Class")
        let note = ui("追加クラスで学科を選んでください", "Choose your department as the additional class")
        func choose(_ row: String, _ value: String) {
            let picker = visible(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", row)).firstMatch, navigation: classTitle)
            picker.tap()
            let option = app.buttons[value].firstMatch
            XCTAssertTrue(option.waitForExistence(timeout: 10) && option.isHittable, app.debugDescription)
            option.tap()
            let shown = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", value, value), object: picker)
            XCTAssertEqual(XCTWaiter.wait(for: [shown], timeout: 10), .completed, app.debugDescription)
        }

        tab(learning)
        let row = app.buttons["learning-class"]
        XCTAssertTrue(row.waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertTrue(row.label.contains(ui("未選択", "Not Selected")), row.label)
        XCTAssertFalse(row.label.contains(note) || app.staticTexts[note].exists)
        XCTAssertFalse(app.buttons["learning-syllabus"].exists)
        requireSeparateLearningButtons(row)
        captureWarningEvidence("learning-class-missing", anchor: row)

        row.tap()
        screen(classTitle)
        choose(classTitle, "1-2")
        back(to: learning)
        let explained = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            row.exists && (row.label.contains(note) || self.app.staticTexts[note].exists)
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [explained], timeout: 15), .completed, app.debugDescription)
        requireSeparateLearningButtons(row)
        captureWarningEvidence("learning-class-needs-department", anchor: row)

        row.tap()
        screen(classTitle)
        choose(ui("追加クラス", "Additional Class"), "1-IT")
        // The row that led here is gone by now; the page stays until the user leaves it.
        XCTAssertTrue(staysOpen(app.navigationBars[classTitle], seconds: 3), app.debugDescription)
        back(to: learning)
        XCTAssertTrue(app.buttons["learning-syllabus"].waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertFalse(row.exists)
    }
    func testHomeAndTimetableDetailsCloseForSavedUpdatesButRemainDuringBusyWork() {
        let home = ui("ホーム", "Home")
        let timetable = ui("時間割", "Timetable")
        let lessonDetails = ui("授業詳細", "Lesson Details")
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
            guard app.navigationBars[lessonDetails].waitForExistence(timeout: 10) else {
                print("SELECTION_CARD trace=" + app.staticTexts["fixture-selection-trace"].label)
                recoveryScreenshot("selection-detail-unresolved-" + surface)
                XCTFail("One physical card tap did not open lesson detail: " + app.debugDescription)
                return
            }
        }
        for (surface, surfaceState) in [(home, "home"), (timetable, "timetable")] {
            // A changed raw source deliberately retains the last good analysis.
            // Start each surface from a fresh, matching source/analysis pair.
            if surface == timetable {
                app.terminate()
                launchReady()
            }
            let initial = app.staticTexts["fixture-selection-data"].label
            openFirstLesson(surface)
            app.buttons["架空処理のみ"].tap()
            let busy = app.staticTexts["fixture-selection-busy"]
            let started = expectation(for: NSPredicate(format: "label == %@", "架空処理中"), evaluatedWith: busy)
            wait(for: [started], timeout: 5)
            XCTAssertTrue(app.navigationBars[lessonDetails].exists, app.debugDescription)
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
                print("SYNTHETIC_BUSY_RELEASE failed;surface=\(surfaceState);busy=\(busyState);"
                    + "outcome=\(outcomeState)")
            }
            XCTAssertEqual(finishedResult, .completed, "Actual released worker must return to idle")
            let completed = expectation(
                for: NSPredicate(format: "label == %@", "released=true;completion=success"),
                evaluatedWith: outcome)
            wait(for: [completed], timeout: 10)
            XCTAssertEqual(app.staticTexts["fixture-selection-data"].label, initial)
            XCTAssertTrue(app.navigationBars[lessonDetails].exists, app.debugDescription)
            app.buttons["架空正式更新"].tap()
            XCTAssertTrue(app.navigationBars[lessonDetails].waitForNonExistence(timeout: 15), app.debugDescription)
            XCTAssertNotEqual(app.staticTexts["fixture-selection-data"].label, initial, app.debugDescription)
            let adopted = app.staticTexts["fixture-selection-data"].label
            openFirstLesson(surface)
            app.buttons["架空原本更新"].tap()
            XCTAssertTrue(app.navigationBars[lessonDetails].waitForNonExistence(timeout: 15), app.debugDescription)
            XCTAssertNotEqual(app.staticTexts["fixture-selection-data"].label, adopted, app.debugDescription)
            print(
                "SYNTHETIC_SELECTION_UI \(surface): busy-only kept detail; actual formal and source writes closed detail"
            )
        }
    }
    func testHomeTimetableAndWeekCalendar() throws {
        let timetable = ui("時間割", "Timetable")
        let lessonDetails = ui("授業詳細", "Lesson Details")
        let next = ui("次へ", "Next")
        let previousWeek = ui("前週", "Previous Week")
        let nextWeek = ui("翌週", "Next Week")
        let mergedPeriod = ui("限から", "Periods ")
        XCTAssertTrue(app.staticTexts[ui("今日の予定", "Today’s Timetable")].waitForExistence(timeout: 10))
        tab(timetable)
        guard let first = readyWeekCard(matching: { $0.contains("架空科目A") && $0.contains(mergedPeriod) }) else {
            XCTFail("The timetable must contain a visible and operable merged lesson: " + app.debugDescription)
            return
        }
        XCTAssertGreaterThan(first.height, 0)
        try tapWeekCard(first)
        XCTAssertTrue(app.staticTexts["架空教員A"].firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        dismissLesson(title: lessonDetails)
        let range = ui(#"\d{1,2}月\d{1,2}日から\d{1,2}月\d{1,2}日"#,
                       #"[A-Z][a-z]{2} \d{1,2} through [A-Z][a-z]{2} \d{1,2}"#)
        let calendars = app.buttons.matching(identifier: "timetable-week-calendar")
            .matching(NSPredicate(format: "label MATCHES %@", range))
        // A background calendar can exist before the detail sheet has closed.
        // Keep the original five-second budget and require the current visible,
        // unique native control before one physical contact; never retry it.
        var readyCalendar:XCUIElement?,ambiguousCalendar=false
        let calendarReady = XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in
            // One AX tree proves existence, uniqueness, geometry and enabled
            // state together; live getter chains can outlive their native nodes.
            guard let root = try? self.app.snapshot(), let nodes = self.snapshotNodes(in: root) else { return false }
            guard !nodes.contains(where:{ $0.elementType == .navigationBar &&
                ($0.identifier == lessonDetails || $0.label == lessonDetails) }),
                let navigation=nodes.first(where:{ $0.elementType == .navigationBar }) else { return false }
            let viewport=ObservedScreenGeometry.bodyViewport(app:root.frame,navigation:navigation.frame,
                tab:nodes.first(where:{ $0.elementType == .tabBar })?.frame,
                keyboards:nodes.filter { $0.elementType == .keyboard }.map(\.frame),
                footers:nodes.filter { $0.elementType == .button && $0.label == next }.map(\.frame))
            let current=nodes.filter { $0.elementType == .button &&
                $0.identifier == "timetable-week-calendar" && $0.label.range(of: "^" + range + "$", options: .regularExpression) != nil }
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
        let goToWeek = app.buttons[ui("この週へ移動", "Go to Selected Week")]
        XCTAssertTrue(goToWeek.waitForExistence(timeout: 5))
        tapToolbar(ui("キャンセル", "Cancel"), bar: ui("週を選ぶ", "Select Week"))
        XCTAssertFalse(goToWeek.exists)
        if app.buttons[nextWeek].exists {
            let calendar = app.buttons["timetable-week-calendar"]
            let initial = calendar.label
            tap(nextWeek)
            let next = calendar.label
            XCTAssertNotEqual(initial, next)
            XCTAssertTrue(app.buttons[previousWeek].exists)
            let grid = app.scrollViews["timetable-week-grid"]
            let region = grid.frame.intersection(bodyViewport(navigation: timetable))
            XCTAssertGreaterThan(region.width, 230)
            XCTAssertGreaterThan(region.height, 30)
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let start = origin.withOffset(CGVector(dx: region.minX + 35, dy: region.minY + 20))
            start.press(forDuration: 0.08, thenDragTo: start.withOffset(CGVector(dx: 28, dy: 0)))
            XCTAssertEqual(calendar.label, next)
            start.press(forDuration: 0.08, thenDragTo: start.withOffset(CGVector(dx: 195, dy: 0)))
            let moved = expectation(for: NSPredicate(format: "label == %@", initial), evaluatedWith: calendar)
            XCTAssertEqual(XCTWaiter.wait(for: [moved], timeout: 8), .completed)
            let returning = grid.frame.intersection(bodyViewport(navigation: timetable))
            XCTAssertGreaterThan(returning.width, 230)
            XCTAssertGreaterThan(returning.height, 30)
            let right = origin.withOffset(CGVector(dx: returning.maxX - 35, dy: returning.minY + 20))
            right.press(forDuration: 0.08, thenDragTo: right.withOffset(CGVector(dx: -195, dy: 0)))
            let movedForward = expectation(for: NSPredicate(format: "label == %@", next), evaluatedWith: calendar)
            XCTAssertEqual(XCTWaiter.wait(for: [movedForward], timeout: 8), .completed)
            tap(previousWeek)
            XCTAssertEqual(calendar.label, initial)
            tap(nextWeek)
            tap(previousWeek)
            XCTAssertEqual(calendar.label, initial)
        }
    }

    func testChangedRoomInHomeWeekAndList() {
        let changes = ui("時間割変更", "Timetable Changes")
        func readDetail(from button: XCUIElement) {
            let target = visible(button)
            XCTAssertTrue(target.isEnabled && target.isHittable)
            target.tap()
            screen(changes)
            let pair = app.collectionViews.descendants(matching: .any).matching(identifier: "change-detail-room").element
            XCTAssertTrue(visible(pair, navigation: changes).exists)
            XCTAssertEqual(pair.label, ui("教室、変更前、架空教室A、変更後、架空移動先B", "Room, before, 架空教室A, after, 架空移動先B"))
            XCTAssertEqual(pair.value as? String, ui("変更前は通常時間割から補完", "Original value filled in from Regular Timetable"))
            let reason = ui("変更理由、架空の室内点検", "Reason for Change, 架空の室内点検")
            XCTAssertTrue(visible(app.collectionViews.staticTexts[reason], navigation: changes).exists)
            let updated = ui("この変更の更新日時、2032年4月2日 08:05", "Change Updated At, Apr 2, 2032 at 08:05")
            XCTAssertTrue(visible(app.collectionViews.staticTexts[updated], navigation: changes).exists)
            dismissLesson(title: changes)
            XCTAssertTrue(app.navigationBars[changes].waitForNonExistence(timeout: 10))
        }
        let destination = NSPredicate(format: "label CONTAINS %@", "架空移動先B")
        // The widgets' file holds the same changed lesson, built off the main thread (#251). Its list of
        // changes starts today, and this fixture's change can be earlier in the week.
        let widget = app.staticTexts["fixture-widget-snapshot"]
        let written = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label MATCHES %@", "main=0;built=true;.*lessons=[^;]*架空科目A 架空移動先B.*"),
            object: widget)
        XCTAssertEqual(XCTWaiter.wait(for: [written], timeout: 20), .completed,
                       "Widget snapshot: \(widget.exists ? widget.label : "no label")")
        readDetail(from: app.collectionViews.buttons.matching(destination).element)
        tab(ui("時間割", "Timetable"))
        readDetail(from: app.scrollViews["timetable-week-grid"].buttons.matching(destination).element)
        let summary = NSPredicate(format: "label CONTAINS %@",
            ui("変更　架空科目A", "Changed 架空科目A"))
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

    func timetableMonthDay(_ isoDate: String) throws -> String {
        let components = isoDate.split(separator: "-")
        XCTAssertEqual(components.count, 3, isoDate)
        let month = try XCTUnwrap(components.dropFirst().first.flatMap { Int($0) }, isoDate)
        let day = try XCTUnwrap(components.last.flatMap { Int($0) }, isoDate)
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        let name = try XCTUnwrap(months.indices.contains(month - 1) ? months[month - 1] : nil, isoDate)
        return ui("\(month)月\(day)日", "\(name) \(day)")
    }

    private func selectTypeSize(_ title: String) throws -> [String: Any] {
        app.buttons["fixture-type-size"].tap()
        app.buttons[title].tap()
        return try gridMetrics()
    }

    func testTimetableDynamicTypeScalesAndRestoresStandardLayout() throws {
        tab(ui("時間割", "Timetable"))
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
            let days = try XCTUnwrap(enlarged["days"] as? [String])
            let firstDay = try XCTUnwrap(days.first)
            let day = try timetableMonthDay(firstDay)
            let first = app.scrollViews["timetable-week-grid"].buttons.matching(
                NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", day, "架空科目A")).firstMatch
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
        let timetable = ui("時間割", "Timetable")
        tab(timetable)
        let dateButton = app.buttons["timetable-week-calendar"]
        _ = visible(dateButton, navigation: timetable)
        // At a term boundary take the only available direction once to test the full three-button row.
        let labels = [ui("前週", "Previous Week"), ui("翌週", "Next Week")]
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
                ] + NativeUILanguage.launchArguments
                launchReady()
            }
            tab(ui("時間割", "Timetable"))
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
                                               anchor: visible(event, navigation: ui("時間割", "Timetable")))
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
                        let calendar = visible(app.buttons["timetable-week-calendar"], navigation: ui("時間割", "Timetable"),
                                               searchEarlierRows: true)
                        let originalWeek = calendar.label
                        let next = app.buttons[ui("翌週", "Next Week")].exists
                        XCTAssertTrue(next || app.buttons[ui("前週", "Previous Week")].exists)
                        // Before the day header appears, a clipped section heading may only fit a shorter drag.
                        let weekHeading = ui("週の時間割", "Weekly Timetable")
                        let scrollLabels = app.collectionViews.descendants(matching: .any).matching(NSCompoundPredicate(
                            orPredicateWithSubpredicates: [
                                NSPredicate(format: "elementType == %@ AND label IN %@",
                                    NSNumber(value: XCUIElement.ElementType.staticText.rawValue),
                                    [weekHeading, ui("時間割変更の選択した資料はまだ反映されていません。正常な解析結果がありません。", "The selected document for Timetable Changes has not been applied yet. No successful analysis result is available.")]),
                                NSPredicate(format: "identifier == %@", "timetable-day-" + day),
                            ]))
                        _ = visible(headers[0], navigation: ui("時間割", "Timetable"), scrollLabels: scrollLabels,
                                    allowPartiallyVisibleScrollLabels: true, shortenedScrollLabel: weekHeading)
                        let aligned = try gridMetrics()
                        XCTAssertEqual(aligned["days"] as? [String], days)
                        let grid = app.scrollViews["timetable-week-grid"]
                        let gridFrame = grid.frame
                        let viewport = bodyViewport(navigation: ui("時間割", "Timetable"))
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
                        XCTAssertEqual(visible(calendar, navigation: ui("時間割", "Timetable"), searchEarlierRows: true).label, originalWeek)
                        XCTAssertLessThan(try leadingHeaderX(gridMetrics()), originalX - 30,
                                          "Revealing the week controls must not already reset the current scroll")
                        tap(next ? ui("翌週", "Next Week") : ui("前週", "Previous Week"), searchEarlierRows: true)
                        XCTAssertNotEqual(calendar.label, originalWeek)
                        tap(next ? ui("前週", "Previous Week") : ui("翌週", "Next Week"), searchEarlierRows: true)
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
                let shortHeight = visible(grid, navigation: ui("時間割", "Timetable")).frame.height
                let towardNext = app.buttons[ui("翌週", "Next Week")].exists
                XCTAssertTrue(towardNext || app.buttons[ui("前週", "Previous Week")].exists)
                func pull(next: Bool) throws {
                    let gridFrame = grid.frame
                    let viewport = bodyViewport(navigation: ui("時間割", "Timetable"))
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
            let timetable = ui("時間割", "Timetable")
            tab(timetable)
            let service = XCUIDevice.shared.voiceOverService
            try service.enable()
            defer { try? service.disable() }
            print("UI_VOICEOVER phase=enabled;value=\(service.isEnabled ? 1 : 0)")
            let navigation = app.navigationBars[timetable]
            let headings = navigation.staticTexts.matching(identifier: timetable)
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
            let clock = ContinuousClock()
            func awaitSpeech(until deadline: ContinuousClock.Instant) async throws -> Bool {
                while clock.now < deadline {
                    do {
                        _ = try service.currentSpeech()
                        return clock.now <= deadline
                    } catch {
                        let failure = error as NSError
                        guard failure.domain == XCUIVoiceOverService.Error.errorDomain,
                            failure.code == XCUIVoiceOverService.Error.noSpeech.rawValue
                        else { throw error }
                    }
                    if clock.now < deadline { try await Task.sleep(for: .milliseconds(100)) }
                }
                return false
            }
            let startupDeadline = clock.now + .seconds(45)
            var speechAvailable = try await awaitSpeech(until: startupDeadline)
            if !speechAvailable {
                // 49557103784: the first VoiceOver start after boot spoke nothing for 180 s, while
                // enabling it again spoke within 0.01 s. Restart the OS service once, as a user
                // would toggle VoiceOver, and touch the same visible heading again.
                try service.disable()
                try service.enable()
                print("UI_VOICEOVER phase=restarted;value=\(service.isEnabled ? 1 : 0)")
                guard heading.exists, usable(heading.frame), navigation.frame.contains(heading.frame),
                    pageFrame.contains(heading.frame), heading.isHittable
                else {
                    XCTFail("VoiceOver heading has no visible physical hit region after restarting VoiceOver")
                    return
                }
                heading.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1)
                print("UI_VOICEOVER phase=heading-touched-again")
                speechAvailable = try await awaitSpeech(until: clock.now + .seconds(45))
            }
            print("UI_VOICEOVER phase=speech-observed;value=\(speechAvailable ? 1 : 0)")
            let subject = "架空甲科目A"
            var card = ""
            if speechAvailable {
                var utterances: [String] = []
                for move in 0..<60 {
                    print("UI_VOICEOVER phase=move-start;index=\(move)")
                    let output = try service.moveForward()
                    print("UI_VOICEOVER phase=move-complete;index=\(move)")
                    utterances.append(output.utterance)
                    if output.utterance.contains(subject) { break }
                }
                card = try XCTUnwrap(utterances.first { $0.contains(subject) }, utterances.joined(separator: " | "))
            } else {
                // A VoiceOver user can also focus the card by touching it once.
                // Inspect the actual hit region, then verify speech through VoiceOver.
                let grid = app.scrollViews["timetable-week-grid"]
                let viewport = bodyViewport(navigation: timetable).intersection(grid.frame)
                let matches = grid.buttons.matching(NSPredicate(format: "label CONTAINS %@", subject))
                    .allElementsBoundByAccessibilityElement
                let visibleCards = matches.filter { contained($0, in: viewport) && $0.isEnabled && $0.isHittable }
                guard let visibleCard = visibleCards.first else {
                    XCTFail("VoiceOver needs a visible timetable card for direct focus")
                    return
                }
                visibleCard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1)
            }
            let expected = [subject, "架空教員A 甲", "架空教室甲", ui("科目", "Subject"),
                            ui("時刻", "Time"), ui("教員", "Teacher"), ui("教室", "Room")]
            // The first response can end before the currently focused card finishes speaking.
            // Keep focus on that card and require every field from the native speech service.
            let cardDeadline = clock.now + .seconds(15)
            print("UI_VOICEOVER phase=card-speech;focus=\(speechAvailable ? "navigation" : "direct-touch")")
            var observed = Set([card])
            while clock.now < cardDeadline && !expected.allSatisfy({ card.contains($0) }) {
                do {
                    let current = try service.currentSpeech().utterance
                    if clock.now <= cardDeadline, (!card.isEmpty || current.contains(subject)),
                       observed.insert(current).inserted {
                        card += " | " + current
                    }
                } catch {
                    let failure = error as NSError
                    guard failure.domain == XCUIVoiceOverService.Error.errorDomain,
                          failure.code == XCUIVoiceOverService.Error.noSpeech.rawValue
                    else { throw error }
                }
                if clock.now < cardDeadline && !expected.allSatisfy({ card.contains($0) }) {
                    try await Task.sleep(for: .milliseconds(100))
                }
            }
            for name in expected {
                XCTAssertTrue(card.contains(name), card)
            }

            // #260: VoiceOver reads a day of the service history with its date and state, and a double tap opens it.
            try service.disable()
            tab(ui("設定", "Settings"))
            visible(app.buttons["settings-status"], navigation: ui("設定", "Settings")).tap()
            let status = ui("ステータス", "Status"), api = ui("たくポケAPI", "Takupoke API")
            screen(status)
            visible(app.buttons["status-service-9028864"], navigation: status).tap()
            screen(api)
            let day = visible(app.buttons["status-monitor-day-2032-04-01"], navigation: api)
            let dayLabel = day.label
            XCTAssertTrue(dayLabel.contains(ui("2032年4月1日", "Apr 1, 2032")), dayLabel)
            XCTAssertTrue(dayLabel.contains(ui("監視対象外", "Not Monitored")), dayLabel)
            try service.enable()
            XCTAssertTrue(day.exists && day.isHittable, app.debugDescription)
            day.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1)
            var spoken = Set<String>()
            let dayDeadline = clock.now + .seconds(30)
            while clock.now < dayDeadline && !spoken.contains(where: { $0.contains(dayLabel) }) {
                do { spoken.insert(try service.currentSpeech().utterance) } catch {
                    let failure = error as NSError
                    guard failure.domain == XCUIVoiceOverService.Error.errorDomain,
                          failure.code == XCUIVoiceOverService.Error.noSpeech.rawValue
                    else { throw error }
                }
                try await Task.sleep(for: .milliseconds(100))
            }
            print("UI_VOICEOVER phase=history-day;spoken=\(spoken)")
            XCTAssertTrue(spoken.contains { $0.contains(dayLabel) }, "\(dayLabel): \(spoken)")
            day.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).doubleTap()
            let dayDetail = app.descendants(matching: .any)["status-monitor-day-detail-2032-04-01"].firstMatch
            XCTAssertTrue(dayDetail.waitForExistence(timeout: 10), app.debugDescription)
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

    private func captureWeekEvidence(_ id: String, showing items: [XCUIElement], textSize: String? = nil,
                                     scrollVertically: Bool = false, scrollHorizontally: Bool = false) {
        guard let viewport = revealWeekItems(items, checkpoint: id, scrollVertically: scrollVertically,
                                             scrollHorizontally: scrollHorizontally),
              let anchor = items.first else { return }
        captureWarningEvidence(id, anchor: anchor, viewport: viewport, textSize: textSize)
    }

    private func revealWeekItems(_ items: [XCUIElement], checkpoint: String,
                                 scrollVertically: Bool, scrollHorizontally: Bool) -> CGRect? {
        let grid = app.scrollViews["timetable-week-grid"]
        let timetable = ui("時間割", "Timetable")
        let limit = scrollVertically || scrollHorizontally ? 6 : 0
        for attempt in 0...limit {
            let body = bodyViewport(navigation: timetable)
            let viewport = body.intersection(grid.frame)
            let frames = items.map { $0.exists ? $0.frame : CGRect.null }
            guard !frames.isEmpty, frames.allSatisfy(usable) else {
                XCTFail("The current week did not expose every card for \(checkpoint);frames=\(frames)")
                return nil
            }
            let group = frames.reduce(CGRect.null) { $0.union($1) }
            if ObservedScreenGeometry.contains(group, in: viewport, scale: UIScreen.main.scale) {
                return viewport
            }
            print("UI_WEEK_EVIDENCE checkpoint=\(checkpoint);attempt=\(attempt);viewport=\(viewport);frames=\(frames)")
            let vertical = scrollVertically ? ObservedScreenGeometry.scrollDrag(for: group, in: body) : nil
            let horizontal = scrollHorizontally ? ObservedScreenGeometry.horizontalScrollDrag(for: group, in: viewport) : nil
            guard attempt < limit, let drag = vertical ?? horizontal else {
                XCTFail("The current week viewport does not contain every card for " + checkpoint)
                return nil
            }
            // Use the outer list for vertical movement and the week grid for horizontal movement.
            let frame = app.frame
            let origin = app.coordinate(withNormalizedOffset: .zero)
            let start = origin.withOffset(CGVector(dx: drag.start.x - frame.minX, dy: drag.start.y - frame.minY))
            let end = origin.withOffset(CGVector(dx: drag.end.x - frame.minX, dy: drag.end.y - frame.minY))
            start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0)
        }
        return nil
    }

    private func captureWeekNoticeEvidence(_ id: String, anchor: XCUIElement, cropRow: XCUIElement? = nil,
                                           textSize: String? = nil) {
        let viewport = bodyViewport(navigation: ui("時間割", "Timetable"))
        captureWarningEvidence(id, anchor: anchor, viewport: viewport, textSize: textSize)
        let crop = cropRow ?? anchor
        guard contained(crop, in: viewport) else {
            XCTFail("The native warning crop is not fully visible: " + id)
            return
        }
        saveWarningEvidence(id + "-crop", screenshot: crop.screenshot(),
                            label: observedCaptureLabel(anchor), textSize: textSize)
    }

    func testSharedTimetableRectanglesFollowVisibleOverlap() throws {
        tab(ui("時間割", "Timetable"))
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

        let overlap = visible(card(for: "架空重複科目B"), navigation: ui("時間割", "Timetable"))
        let shortCard = card(for: shortInternational)
        let longCard = card(for: longInternational)
        XCTAssertTrue(shortCard.label.contains(ui("科目、\(shortInternational)、", "Subject, \(shortInternational), ")))
        XCTAssertTrue(longCard.label.contains(ui("科目、\(longInternational)、", "Subject, \(longInternational), ")))
        captureWeekEvidence("week-rectangles-overlap", showing: [overlap, shortCard, longCard])
        let balanced = visible(card(for: "架空均等科目E"), navigation: ui("時間割", "Timetable"))
        captureWarningEvidence("week-rectangles-balanced", anchor: balanced)

        let settings = app.buttons["timetable-class-selection"]
        let selection = visible(settings, navigation: ui("時間割", "Timetable"), searchEarlierRows: true)
        XCTAssertTrue(selection.isEnabled && selection.isHittable)
        selection.tap()
        screen(ui("クラス", "Class"))
        let international = visible(app.switches[ui("留学生向けの授業も表示", "Also Show Lessons for International Students")], navigation: ui("クラス", "Class"))
        XCTAssertEqual(international.value as? String, "1")
        XCTAssertTrue(international.isEnabled && international.isHittable)
        tapNativeSwitch(international, navigation: ui("クラス", "Class"), thumbDragDuration: 0.33)
        let switched = expectation(for: NSPredicate(format: "value == %@", "0"), evaluatedWith: international)
        XCTAssertEqual(XCTWaiter.wait(for: [switched], timeout: 10), .completed)
        back(to: ui("時間割", "Timetable"))

        let hidden = try gridMetrics()
        let compactHeaders = try XCTUnwrap(hidden["headerFrames"] as? [String: [String: Double]])
        let gridWidth = try XCTUnwrap(hidden["viewport"] as? Double)
        for day in days {
            XCTAssertEqual(try weekRect(compactHeaders[day]).width, baseWidth, accuracy: 1)
        }
        XCTAssertEqual(try weekRect(compactHeaders[friday]).maxX + 2, gridWidth, accuracy: 1)
        let visibleCards = try XCTUnwrap(hidden["cards"] as? [[String: Any]])
        XCTAssertFalse(visibleCards.contains { ($0["subject"] as? String)?.hasPrefix("留") == true })
        let compactLesson = visible(card(for: "架空重複科目B"), navigation: ui("時間割", "Timetable"))
        captureWarningEvidence("week-rectangles-collapsed", anchor: compactLesson)

        // #254: the changes are a layer over the regular timetable with its own switch.
        let changesLayer = app.descendants(matching: .any)["timetable-layer-changes"].firstMatch
        let shownLayer = visible(changesLayer, navigation: ui("時間割", "Timetable"), searchEarlierRows: true)
        XCTAssertTrue(shownLayer.isEnabled && shownLayer.isHittable)
        XCTAssertFalse(app.descendants(matching: .any)["timetable-layer-personal"].exists, "The personal layer needs the calendar link")
        shownLayer.tap()
        let ordinary = try gridMetrics(requiringTextFrames: true)
        let ordinaryCards = try XCTUnwrap(ordinary["cards"] as? [[String: Any]])
        XCTAssertEqual(Set(ordinaryCards.filter { ($0["day"] as? String) == friday }.compactMap { $0["subject"] as? String }),
                       ["架空変更前科目J", "架空変更前科目K"])
        let ordinaryHeaders = try XCTUnwrap(ordinary["headerFrames"] as? [String: [String: Double]])
        XCTAssertEqual(try weekRect(ordinaryHeaders[friday]).width, 2 * baseWidth + 2, accuracy: 1)
        let hiddenLayer = visible(changesLayer, navigation: ui("時間割", "Timetable"), searchEarlierRows: true)
        XCTAssertTrue(hiddenLayer.isEnabled && hiddenLayer.isHittable)
        hiddenLayer.tap()
        let common = visible(card(for: "架空共通変更L"), navigation: ui("時間割", "Timetable"))
        XCTAssertTrue(common.label.contains(ui("1-1・1-IT", "1-1, 1-IT")), common.label)
        guard let commonFrame = readyWeekCard(matching: { $0.contains("架空共通変更L") }) else {
            XCTFail("The shared change has no unique visible card")
            return
        }
        try tapWeekCard(commonFrame)
        screen(ui("時間割変更", "Timetable Changes"))
        let affiliation = visible(app.buttons[ui("1-ITの適用内容", "Changes Applied to 1-IT")], navigation: ui("時間割変更", "Timetable Changes"))
        captureWarningEvidence("week-shared-change-detail", anchor: affiliation)
        XCTAssertTrue(affiliation.isEnabled && affiliation.isHittable)
        affiliation.tap()
        let source = app.collectionViews.staticTexts
            .matching(NSPredicate(format: "label CONTAINS %@", "架空変更前科目K")).element(boundBy: 0)
        XCTAssertTrue(visible(source, navigation: ui("時間割変更", "Timetable Changes")).exists, app.debugDescription)
    }

    func testTimetableWeekWarningsStackAboveACompactHeaderAndClearAfterSavedRecovery() throws {
        let timetable = ui("時間割", "Timetable")
        let needsAttention = ui("要確認", "Needs attention")
        tab(timetable)
        let grid = app.scrollViews["timetable-week-grid"]
        let summary = weekNoticeDisclosure
        let multiple = ui("時間割の警告 3件", "3 Timetable Warnings")
        let collapsed = expectation(for: NSPredicate(format: "label == %@ AND value == %@", multiple, ui("折りたたみ", "Collapsed")),
                                    evaluatedWith: summary)
        XCTAssertEqual(XCTWaiter.wait(for: [collapsed], timeout: 10), .completed)
        let list = app.collectionViews
        let nodes = try XCTUnwrap(snapshotNodes(in: list.element.snapshot()))
        func observedButton(_ id: String) throws -> any XCUIElementSnapshot {
            let buttons = nodes.filter { $0.elementType == .button && $0.identifier == id }
            XCTAssertEqual(buttons.count, 1, "Expected one real List button for " + id)
            return try XCTUnwrap(buttons.first)
        }
        let scale = UIScreen.main.scale
        func rowFrame(for button: any XCUIElementSnapshot) throws -> CGRect {
            let rows = nodes.filter { row in
                row.elementType == .cell && ObservedScreenGeometry.contains(button.frame, in: row.frame, scale: scale)
                    && snapshotNodes(in: row)?.contains { $0.elementType == .button && $0.identifier == button.identifier } == true
            }
            XCTAssertEqual(rows.count, 1, "Expected one owning List cell for " + button.identifier)
            return try XCTUnwrap(rows.first).frame
        }
        let control = try observedButton("timetable-week-notice-disclosure")
        let warningRow = try rowFrame(for: control)
        let classRow = try rowFrame(for: observedButton("timetable-class-selection"))
        let initialViewport = bodyViewport(navigation: timetable)
        XCTAssertEqual(control.label, multiple)
        XCTAssertEqual(control.value as? String, ui("折りたたみ", "Collapsed"))
        XCTAssertTrue(ObservedScreenGeometry.contains(control.frame, in: initialViewport, scale: scale))
        XCTAssertGreaterThanOrEqual(control.frame.height, 44)
        XCTAssertTrue(ObservedScreenGeometry.contains(classRow, in: initialViewport, scale: scale))
        // The runner checks the owned device type before building the test target.
        #if TAKUPOKE_TEST_SMALL_SE
        let screenSize = app.frame.size
        let isSmallSE = screenSize == CGSize(width: 375, height: 667) && scale == 2
        XCTAssertTrue(isSmallSE, "The verified iPhone SE must have a 375 × 667 point application frame at 2x, observed \(screenSize) at \(scale)x")
        #else
        let isSmallSE = false
        #endif
        print("WEEK_WARNING_HEIGHT warning=\(warningRow.height);class-selection=\(classRow.height);scale=\(scale);scroll=\(isSmallSE)")
        XCTAssertTrue(ObservedScreenGeometry.rowHeightsMatch(warningRow, reference: classRow, scale: scale),
                      "Warning and class selection row heights must differ by at most one physical pixel")
        let subject = "架空一限"
        let firstLesson = grid.buttons.matching(NSPredicate(format: "label CONTAINS %@", ui("科目、\(subject)、", "Subject, \(subject), ")))
        XCTAssertTrue(firstLesson.element(boundBy: 0).waitForExistence(timeout: 10))
        XCTAssertEqual(firstLesson.count, 1)
        let initial = try gridMetrics(requiringTextFrames: true, allowScrolling: false)
        let days = try XCTUnwrap(initial["days"] as? [String])
        XCTAssertEqual(days.count, 5)
        func lessonFrames(in metrics: [String: Any]) throws -> (card: CGRect, text: CGRect) {
            let cards = try XCTUnwrap(metrics["cards"] as? [[String: Any]])
            let matching = cards.filter { $0["subject"] as? String == subject }
            XCTAssertEqual(matching.count, 1)
            let lesson = try XCTUnwrap(matching.first)
            XCTAssertEqual(lesson["source"] as? String, "normal")
            XCTAssertEqual(lesson["day"] as? String, days[1])
            XCTAssertEqual(lesson["start"] as? Int, 1)
            XCTAssertEqual(lesson["end"] as? Int, 1)
            return (try weekRect(lesson["frame"] as? [String: Double]), try weekRect(lesson["textFrame"] as? [String: Double]))
        }
        let (renderedCard, renderedContent) = try lessonFrames(in: initial)
        let nativeCard = try firstLesson.element.snapshot()
        XCTAssertTrue(nativeCard.isEnabled)
        let initialGridViewport = initialViewport.intersection(grid.frame)
        XCTAssertGreaterThanOrEqual(nativeCard.frame.minY, control.frame.maxY)
        if !isSmallSE {
            XCTAssertTrue(ObservedScreenGeometry.containsCardContent(renderedContent, measuredCard: renderedCard,
                nativeCard: nativeCard.frame, in: initialGridViewport, scale: scale),
                "The standard lesson's rendered contents must be visible below the collapsed warning before scrolling")
        }
        captureWeekNoticeEvidence("week-warning-collapsed", anchor: summary)
        if isSmallSE {
            let scrollLabels = list.descendants(matching: .any).matching(NSPredicate(format: "label == %@ OR identifier == %@",
                ui("週の時間割", "Weekly Timetable"), "timetable-day-" + days[1]))
            let scrollStarted = ProcessInfo.processInfo.systemUptime
            let scrolledLesson = visible(firstLesson.element, navigation: timetable, scrollLabels: scrollLabels,
                                         allowPartiallyVisibleScrollLabels: true)
            let scrollFinished = ProcessInfo.processInfo.systemUptime
            let scrolled = try gridMetrics(requiringTextFrames: true, allowScrolling: false)
            XCTAssertEqual(try XCTUnwrap(scrolled["week"] as? String), try XCTUnwrap(initial["week"] as? String))
            XCTAssertEqual(try XCTUnwrap(scrolled["days"] as? [String]), days)
            XCTAssertEqual(firstLesson.count, 1)
            let scrolledCard = try scrolledLesson.snapshot()
            XCTAssertTrue(scrolledCard.isEnabled)
            XCTAssertLessThan(scrolledCard.frame.minY, nativeCard.frame.minY, "The SE lesson must be reached by vertical scrolling")
            print("WEEK_SE_LESSON_SCROLL started=\(scrollStarted);finished=\(scrollFinished);beforeY=\(nativeCard.frame.minY);afterY=\(scrolledCard.frame.minY)")
            XCTAssertTrue(scrolledCard.label.contains(ui("教員、架空教員A", "Teacher, 架空教員A")))
            XCTAssertTrue(scrolledCard.label.contains(ui("教室、架空教室A", "Room, 架空教室A")))
            let (card, content) = try lessonFrames(in: scrolled)
            let scrolledViewport = bodyViewport(navigation: timetable).intersection(grid.frame)
            XCTAssertTrue(ObservedScreenGeometry.containsCardContent(content, measuredCard: card,
                nativeCard: scrolledCard.frame, in: scrolledViewport, scale: scale),
                "The SE must show all of the Tuesday first-period lesson text after scrolling within the same week")
            #if !TAKUPOKE_TEST_PSEUDOLOCALIZATION && !TAKUPOKE_TEST_FALLBACK
            let runtime = ProcessInfo.processInfo.operatingSystemVersion
            if runtime.majorVersion == 26, runtime.minorVersion == 5, runtime.patchVersion == 0,
               scrolled["systemSize"] as? String == UIContentSizeCategory.large.rawValue,
               scrolled["systemAppearance"] as? Int == UIUserInterfaceStyle.dark.rawValue {
                guard app.state == .runningForeground,
                      ObservedScreenGeometry.contains(scrolledCard.frame, in: scrolledViewport, scale: scale) else {
                    XCTFail("The observed Tuesday first-period lesson is not fully visible for its screenshot")
                    return
                }
                saveWarningEvidence("week-se-tuesday-first-period-after-scroll", screenshot: app.screenshot(), label: scrolledCard.label)
            }
            #endif
        }
        let morning = days[0], wednesday = days[2], thursday = days[3]
        let examText = ui("試験時間割の資料を解析できませんでした。正常な解析結果がありません。", "Unable to analyze the document for Exam Timetable. No successful analysis result is available.")
        let returnText = ui("試験返却時間割の資料を解析できませんでした。正常な解析結果がありません。", "Unable to analyze the document for Exam Return Timetable. No successful analysis result is available.")
        let overrideText = ui("曜日振替を確定できません。曜日振替を反映していません。", "Unable to confirm the weekday substitution. It has not been applied.")
        let halfHeader = try weekRect((initial["headerFrames"] as? [String: [String: Double]])?[morning])
        let examDates = try [morning, wednesday].map(timetableMonthDay)
        let returnDate = try timetableMonthDay(wednesday)
        let examScopeText = ui("\(examDates.joined(separator: "、"))（1-1）",
                               "\(examDates.joined(separator: ", ")) (1-1)")
        let returnScopeText = ui("\(returnDate)（1-1）", "\(returnDate) (1-1)")
        let overrideScopeText = try timetableMonthDay(thursday)
        let warningRows = [
            (examText, "week-aggregated-exam-days"),
            (returnText, "week-aggregated-return-days"),
            (overrideText, "week-aggregated-weekday-conflict"),
        ]
        let warningScrollLabels = NSPredicate(format: "label IN %@",
            [ui("週の時間割", "Weekly Timetable"), examScopeText, returnScopeText, overrideScopeText] + warningRows.map(\.0))
        let warningLabels = list.staticTexts.matching(warningScrollLabels)
        let weekdayRows = list.cells.containing(.staticText, identifier: "timetable-warning-weekday")
        let detailLabels = app.collectionViews.staticTexts.matching(NSPredicate(format: "label IN %@", warningRows.map(\.0)))
        XCTAssertEqual(detailLabels.count, 0)
        setWeekNoticeExpanded(true)
        let overrideRow = visible(weekdayRows.element, navigation: timetable, scrollLabels: warningLabels,
                                  allowPartiallyVisibleScrollLabels: true)
        XCTAssertEqual(weekdayRows.count, 1)
        let overrideDetail = overrideRow.staticTexts[overrideText]
        captureWeekNoticeEvidence("week-warning-expanded", anchor: overrideDetail, cropRow: overrideRow)
        for (text, name) in warningRows {
            let seen = app.collectionViews.staticTexts.matching(NSPredicate(format: "label == %@", text))
            let warning = visible(seen.element(boundBy: 0), navigation: ui("時間割", "Timetable"), searchEarlierRows: true)
            XCTAssertEqual(seen.count, 1)
            XCTAssertGreaterThan(warning.frame.width, halfHeader.width * 2)
            let activeGrid = app.scrollViews["timetable-week-grid"]
            if activeGrid.exists && usable(activeGrid.frame) {
                XCTAssertLessThan(warning.frame.maxY, activeGrid.frame.minY)
            }
            captureWarningEvidence(name, anchor: warning)
        }
        for scope in [examScopeText, returnScopeText, overrideScopeText] {
            let scopeText = visible(app.collectionViews.staticTexts[scope], navigation: ui("時間割", "Timetable"), searchEarlierRows: true)
            XCTAssertTrue(scopeText.exists)
        }
        let missing = try XCTUnwrap(initial["empties"] as? [[String: Any]])
        XCTAssertEqual(missing.filter { ($0["day"] as? String) == morning }.count, 8)
        XCTAssertEqual(missing.filter { ($0["day"] as? String) == wednesday }.count, 8)
        let headers = try XCTUnwrap(initial["headerFrames"] as? [String: [String: Double]])
        XCTAssertLessThan(halfHeader.height, 160)
        XCTAssertEqual(halfHeader.height, try weekRect(headers[wednesday]).height, accuracy: 1)
        let dayHeaderID = "timetable-day-" + morning
        let dayHeader = grid.descendants(matching: .any).matching(identifier: dayHeaderID).element
        let marked = visible(dayHeader, navigation: timetable, missingRowScrollFraction: 0.25,
                             matchingSnapshot: { $0.identifier == dayHeaderID })
        XCTAssertTrue(marked.label.contains(needsAttention), marked.label)
        captureWarningEvidence("week-header-markers", anchor: marked)
        XCTAssertTrue(app.descendants(matching: .any)["timetable-day-" + thursday].firstMatch.label.contains(needsAttention))
        let fullLesson = visible(firstLesson.element, navigation: ui("時間割", "Timetable"))
        XCTAssertTrue(contained(fullLesson, in: bodyViewport(navigation: ui("時間割", "Timetable")).intersection(grid.frame)))

        let route = visible(app.collectionViews.buttons[ui("試験時間割の資料を確認", "Check Exam Timetable Document")],
                            navigation: ui("時間割", "Timetable"), searchEarlierRows: true)
        XCTAssertTrue(route.isEnabled && route.isHittable)
        route.tap()
        screen(ui("試験時間割", "Exam Timetable"))
        let recoveryCode = visible(app.staticTexts["pdf-failure-code"], navigation: ui("試験時間割", "Exam Timetable"))
        XCTAssertEqual(recoveryCode.label, ui("エラーコード、P12 / R126（1ページ目）", "Error Code, P12 / R126 (Page 1)"))
        XCTAssertTrue(app.navigationBars[ui("試験時間割", "Exam Timetable")].buttons[ui("解析する", "Analyze")].exists)
        captureWarningEvidence("week-warning-material-recovery", anchor: recoveryCode)
        back(to: ui("時間割", "Timetable"))
        XCTAssertEqual(setWeekNoticeExpanded(true).label, multiple)
        setWeekNoticeExpanded(false)
        XCTAssertEqual(detailLabels.count, 0)
        XCTAssertEqual(app.collectionViews.buttons.matching(identifier: ui("試験時間割の資料を確認", "Check Exam Timetable Document")).count, 0)

        app.buttons["fixture-type-size"].tap()
        app.buttons["最大"].tap()
        let accessibilitySize = "accessibility-extra-extra-extra-large"
        let classButton = list.buttons["timetable-class-selection"]
        let classRowIsVisible = contained(classButton, in: bodyViewport(navigation: timetable))
        let largeSummary = visible(summary, navigation: timetable, searchEarlierRows: !classRowIsVisible,
                                   missingRowScrollFraction: 0.4)
        XCTAssertEqual(largeSummary.value as? String, ui("折りたたみ", "Collapsed"))
        XCTAssertGreaterThan(largeSummary.frame.height, control.frame.height)
        captureWeekNoticeEvidence("week-warning-collapsed-accessibility", anchor: largeSummary, textSize: accessibilitySize)
        setWeekNoticeExpanded(true)
        // The text can draw beyond its accessibility frame when it wraps around the icon.
        let largeRow = visible(weekdayRows.element, navigation: timetable, scrollLabels: warningLabels,
                              allowPartiallyVisibleScrollLabels: true)
        XCTAssertEqual(weekdayRows.count, 1)
        let largeDetail = largeRow.staticTexts[overrideText]
        captureWeekNoticeEvidence("week-warning-expanded-accessibility", anchor: largeDetail, cropRow: largeRow,
                                  textSize: accessibilitySize)
        let enlarged = try gridMetrics()
        let expanded = try weekRect((enlarged["headerFrames"] as? [String: [String: Double]])?[morning])
        XCTAssertLessThan(expanded.height, 160 * (try XCTUnwrap(enlarged["scale"] as? Double)))
        // At this size the visible warning, recovery labels or a date can start the vertical drag.
        let scrollAnchors = app.collectionViews.descendants(matching: .any).matching(NSCompoundPredicate(
            orPredicateWithSubpredicates: [
                warningScrollLabels,
                NSPredicate(format: "identifier == %@", dayHeaderID),
            ]))
        let largeHeader = visible(dayHeader, navigation: timetable, scrollLabels: scrollAnchors,
                                  allowPartiallyVisibleScrollLabels: true)
        let viewport = bodyViewport(navigation: ui("時間割", "Timetable")).intersection(grid.frame)
        captureWarningEvidence("week-narrow-header-accessibility", anchor: largeHeader, viewport: viewport,
                               textSize: "accessibility-extra-extra-extra-large")

        app.terminate()
        app.launchArguments.removeAll { $0 == "--reset-fixture" }
        app.launchArguments.append("--week-warning-recovered")
        launchReady()
        tab(ui("時間割", "Timetable"))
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
        XCTAssertEqual(single.label, ui("曜日振替は未反映", "Weekday Substitution Not Applied"))
        captureWeekNoticeEvidence("week-warning-recovered-single", anchor: single)
        setWeekNoticeExpanded(true)
        XCTAssertTrue(visible(app.collectionViews.staticTexts[overrideText], navigation: ui("時間割", "Timetable")).exists)
        XCTAssertFalse(app.collectionViews.staticTexts[examText].exists)
        XCTAssertFalse(app.collectionViews.staticTexts[returnText].exists)
        setWeekNoticeExpanded(false)
        let clearHeader = visible(dayHeader, navigation: ui("時間割", "Timetable"))
        XCTAssertFalse(clearHeader.label.localizedCaseInsensitiveContains(needsAttention), clearHeader.label)
        let confirmedEmpty = app.descendants(matching: .any)["timetable-empty-\(morning)-1"].firstMatch
        let row = visible(confirmedEmpty, navigation: ui("時間割", "Timetable"))
        XCTAssertEqual(row.label, "—")
        captureWarningEvidence("week-confirmed-special-empty", anchor: row)
        XCTAssertTrue(app.descendants(matching: .any)["timetable-day-" + thursday].firstMatch.label.contains(needsAttention))
        let exams = [card(for: "架空確認済み試験"), card(for: "架空確認済み返却")]
        _ = visible(exams[0], navigation: ui("時間割", "Timetable"))
        captureWeekEvidence("week-overlapping-exam-and-return", showing: exams)

        setWeekNoticeExpanded(true)
        tap(ui("翌週", "Next Week"), searchEarlierRows: true)
        let following = try gridMetrics()
        let followingDays = try XCTUnwrap(following["days"] as? [String])
        XCTAssertEqual(followingDays.count, 5)
        XCTAssertNotEqual(followingDays.first, days.first)
        XCTAssertEqual(app.collectionViews.buttons.matching(identifier: "timetable-week-notice-disclosure").count, 0)
        let nextHeader = grid.descendants(matching: .any)["timetable-day-" + (try XCTUnwrap(followingDays.first))].firstMatch
        XCTAssertFalse(visible(nextHeader, navigation: timetable).label.localizedCaseInsensitiveContains(needsAttention))
        captureWarningEvidence("week-warning-free", anchor: nextHeader)
        tap(ui("前週", "Previous Week"), searchEarlierRows: true)
        let returned = visible(summary, navigation: ui("時間割", "Timetable"), searchEarlierRows: true)
        XCTAssertEqual(returned.label, ui("曜日振替は未反映", "Weekday Substitution Not Applied"))
        XCTAssertEqual(returned.value as? String, ui("折りたたみ", "Collapsed"))
    }

    /// #252: a native iPad window keeps the changes beside the timetable, opens a lesson in the same
    /// side pane instead of a sheet, and lays the link rows out in columns.
    func testIPadShowsTheTimetableSidePaneAndLinkColumns() throws {
        let raster = XCUIScreen.main.screenshot().image.cgImage
        let displayWidth = CGFloat(raster?.width ?? 0) / UIScreen.main.scale
        XCTAssertGreaterThan(displayWidth, 700, "Require an actual iPad display")
        let rasterLongSide = CGFloat(max(raster?.width ?? 0, raster?.height ?? 0)) / UIScreen.main.scale
        XCTAssertEqual(max(app.frame.width, app.frame.height), rasterLongSide, accuracy: 1,
                       "Require the native iPad window, not the iPhone viewport")
        try requireTimetableSidePane(evidencePrefix: "ipad")

        openLinks()
        let rows = ["A", "B", "C", "D"].map { letter in
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "架空リンク" + letter)).firstMatch
        }
        for row in rows { XCTAssertTrue(row.waitForExistence(timeout: 10), app.debugDescription) }
        // The first two rows share a line and stand side by side.
        XCTAssertEqual(rows[0].frame.midY, rows[1].frame.midY, accuracy: 2, app.debugDescription)
        XCTAssertGreaterThanOrEqual(rows[1].frame.minX, rows[0].frame.maxX - 1, app.debugDescription)
        captureWarningEvidence("ipad-links-columns", anchor: rows[0], viewport: app.frame, systemScreen: true)
    }

    /// #243, #252: an iPad window made narrow has compact width, so the timetable stands alone and a
    /// lesson opens in a sheet, as on iPhone.
    func testIPadWindowMadeNarrowKeepsDetailsInSheets() throws {
        let timetable = ui("時間割", "Timetable"), changes = ui("時間割変更一覧", "Timetable Changes")
        let lessonDetails = ui("授業詳細", "Lesson Details")
        let window = app.windows.firstMatch
        let full = window.frame
        XCTAssertGreaterThan(full.width, 700, "Require the native iPad window before it is resized")
        tab(timetable)
        XCTAssertTrue(app.navigationBars[changes].waitForExistence(timeout: 10), app.debugDescription)

        // iPadOS resizes a window by its bottom trailing corner. The system keeps the size after the test.
        addTeardownBlock { [self] in
            if window.exists, window.frame.width < full.width - 1 {
                dragWindowCorner(of: window, to: CGPoint(x: full.maxX - 2, y: full.maxY - 2))
            }
        }
        dragWindowCorner(of: window, to: CGPoint(x: full.minX + 400, y: full.maxY - 20))
        let narrow = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in window.exists && window.frame.width < 600 }, object: nil)
        guard XCTWaiter.wait(for: [narrow], timeout: 15) == .completed else {
            // The frames and the automatic failure screenshot show whether the windowing mode, the gesture
            // or the coordinates were wrong.
            XCTFail("The window did not become narrow: full=\(full);now=\(window.frame);app=\(app.frame)")
            return
        }
        print("TAKUPOKE_IPAD_WINDOW full=\(full);narrow=\(window.frame)")

        let main = app.navigationBars[timetable]
        XCTAssertTrue(main.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.navigationBars[changes].waitForNonExistence(timeout: 10), "No side pane in compact width: " + app.debugDescription)
        captureWarningEvidence("ipad-narrow-timetable", anchor: main, viewport: window.frame, systemScreen: true)
        let card = app.scrollViews["timetable-week-grid"].buttons
            .matching(NSPredicate(format: "label CONTAINS %@", "架空科目A")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10), app.debugDescription)
        for _ in 0..<4 where !card.isHittable { window.swipeUp() }
        XCTAssertTrue(card.isHittable, app.debugDescription)
        card.tap()
        let detail = app.navigationBars[lessonDetails]
        XCTAssertTrue(detail.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(app.buttons["timetable-side-pane-close"].exists, "The lesson opens in a sheet: " + app.debugDescription)
        captureWarningEvidence("ipad-narrow-timetable-lesson", anchor: detail, viewport: window.frame, systemScreen: true)
    }

    private func dragWindowCorner(of window: XCUIElement, to target: CGPoint) {
        let frame = window.frame
        let origin = XCUIApplication(bundleIdentifier: "com.apple.springboard").coordinate(withNormalizedOffset: .zero)
        let corner = origin.withOffset(CGVector(dx: frame.maxX - 6, dy: frame.maxY - 6))
        corner.press(forDuration: 0.3, thenDragTo: origin.withOffset(CGVector(dx: target.x, dy: target.y)))
    }

    /// #243, #252: the four tabs and the links turn with the phone and keep their rows, title and tabs in the window. Clipped
    /// or cut text is judged from the screenshots. The same check runs on the small dark phone, at the largest
    /// text it checks and at the standard size, and on the largest phone (warning-boundaries, warning-dark-standard-size).
    func testMainTabsStayReadableInPortraitAndLandscape() {
        let device = XCUIDevice.shared
        // Runs after a failure too, so the next check never starts sideways.
        addTeardownBlock { XCUIDevice.shared.orientation = .portrait }
        device.orientation = .portrait
        for (id, name, title) in [("home", ui("ホーム", "Home"), ui("たくポケ", "Takupoke")),
                                  ("learning", ui("学習", "Learning"), ui("学習", "Learning")),
                                  ("links", ui("学習", "Learning"), ui("リンク", "Links")),
                                  ("timetable", ui("時間割", "Timetable"), ui("時間割", "Timetable")),
                                  ("settings", ui("設定", "Settings"), ui("設定", "Settings"))] {
            // Tabs are chosen upright, where the shared tab contact is already checked.
            if id == "links" { openLinks() } else { tab(name) }
            for (suffix, orientation) in [("portrait", UIDeviceOrientation.portrait), ("landscape", .landscapeLeft)] {
                device.orientation = orientation
                guard let layout = settledTabLayout(title: title, sideways: orientation == .landscapeLeft) else {
                    XCTFail("\(id) did not settle in \(suffix): " + app.debugDescription)
                    return
                }
                XCTAssertTrue(waitForNativeTab(name, in: app, timeout: 10), app.debugDescription)
                if id == "learning" {
                    let first = app.buttons.matching(NSPredicate(format: "identifier IN %@", ["learning-syllabus", "learning-class"])).firstMatch
                    XCTAssertTrue(first.waitForExistence(timeout: 15), app.debugDescription)
                    // Sideways, the largest texts need scrolling to the second one.
                    requireSeparateLearningButtons(first, withoutScrolling: orientation == .portrait)
                }
                for row in layout.rows {
                    XCTAssertTrue(row.minX >= layout.window.minX - 1 && row.maxX <= layout.window.maxX + 1,
                                  "\(id) \(suffix) row=\(row) window=\(layout.window)")
                }
                // Sideways, the application screenshot is cut to the upright bounds and loses the right side.
                captureWarningEvidence("main-\(id)-\(suffix)", anchor: app.navigationBars[title], viewport: layout.window,
                                       systemScreen: orientation == .landscapeLeft)
            }
            device.orientation = .portrait
            XCTAssertNotNil(settledTabLayout(title: title, sideways: false), app.debugDescription)
        }
    }

    /// The window and the row frames once two consecutive snapshots agree after a turn.
    private func settledTabLayout(title: String, sideways: Bool) -> (window: CGRect, rows: [CGRect])? {
        var previous: [CGRect] = [], settled: (window: CGRect, rows: [CGRect])?
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard let root = try? self.app.snapshot(), let nodes = self.snapshotNodes(in: root),
                  let window = nodes.first(where: { $0.elementType == .window })?.frame, self.usable(window),
                  (window.width > window.height) == sideways,
                  let bar = nodes.first(where: { $0.elementType == .navigationBar && ($0.identifier == title || $0.label == title) }),
                  let list = nodes.first(where: { $0.elementType == .collectionView }),
                  let listNodes = self.snapshotNodes(in: list) else { previous = []; return false }
            let rows = listNodes.filter { $0.elementType == .cell && self.usable($0.frame) }.map(\.frame)
            let current = [window, bar.frame] + rows
            defer { previous = current }
            guard !rows.isEmpty, current == previous else { return false }
            settled = (window, rows)
            return true
        }, object: nil)
        return XCTWaiter.wait(for: [ready], timeout: 45) == .completed ? settled : nil
    }

    /// #252: the unfolded inner display of iPhone Duo is regular in both directions, so the timetable
    /// keeps the same side pane as iPad. The fold itself is checked in Device Hub, not here.
    /// #254: nothing is read or shown before the link and a calendar are chosen; the timetable and Home
    /// have their own switches, the changes stay a separate layer, and turning the link off removes everything.
    func testPersonalEventsFollowTheLinkTheCalendarsAndEachLayer() throws {
        let settings = ui("設定", "Settings"), personal = ui("個人予定", "Personal Events")
        let timetable = ui("時間割", "Timetable"), homeTab = ui("ホーム", "Home"), home = ui("たくポケ", "Takupoke")
        let calendarA = "personal-calendar-fixture-calendar-a", calendarB = "personal-calendar-fixture-calendar-b"
        let calendarC = "personal-calendar-fixture-calendar-c"
        let grid = app.scrollViews["timetable-week-grid"]
        // Below the date: every event while the layer is off, only the all-day ones while it is on.
        let lines = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "personal-events-2"))
        let boxes = grid.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "personal-event-box-"))
        // The lessons below a box name the overlapping event in their value.
        let marked = grid.buttons.matching(NSPredicate(format: "value CONTAINS %@", "架空面談"))
        let personalLayer = app.descendants(matching: .any)["timetable-layer-personal"].firstMatch
        let changesLayer = app.descendants(matching: .any)["timetable-layer-changes"].firstMatch
        func rows(_ title: String) -> XCUIElementQuery {
            app.descendants(matching: .any).matching(NSPredicate(format: "identifier == %@ AND label CONTAINS %@", "personal-event-row", title))
        }
        /// Runs in the settings page and returns to Settings, which keeps the tab's own title on screen.
        func inPersonalSettings(_ body: () -> Void) {
            tab(settings)
            tap(personal)
            screen(personal)
            body()
            back(to: settings)
        }
        func turn(_ identifier: String, on: Bool) {
            let control = app.switches[identifier].firstMatch
            XCTAssertTrue(control.waitForExistence(timeout: 10), app.debugDescription)
            _ = visible(control, navigation: personal, searchEarlierRows: identifier == "personal-events-enabled")
            XCTAssertEqual(control.value as? String, on ? "0" : "1", identifier)
            // 51980892665: a short contact of the usual 67ms ended on this switch without changing it.
            tapNativeSwitch(control, navigation: personal, thumbDragDuration: 0.33)
            let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", on ? "1" : "0"), object: control)
            XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 10), .completed, app.debugDescription)
        }
        func choose(_ identifier: String, on: Bool) {
            let calendar = app.buttons[identifier].firstMatch
            // The calendars follow the places, so the list may not hold their rows before it scrolls.
            _ = visible(calendar, navigation: personal)
            XCTAssertEqual(calendar.isSelected, !on, identifier)
            calendar.tap()
            let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isSelected == %@", NSNumber(value: on)), object: calendar)
            XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 10), .completed, app.debugDescription)
        }
        /// Chooses from a menu row, which then shows the choice.
        func pick(_ row: String, _ choice: String) {
            tap(row)
            let option = app.buttons[choice].firstMatch
            XCTAssertTrue(option.waitForExistence(timeout: 10) && option.isHittable, app.debugDescription)
            option.tap()
            let shown = XCTNSPredicateExpectation(
                predicate: NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", choice, choice),
                object: app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", row)).firstMatch)
            XCTAssertEqual(XCTWaiter.wait(for: [shown], timeout: 10), .completed, app.debugDescription)
        }
        /// The file that the widgets read, written by the app's own code (FixtureWidgetSnapshot).
        func waitForWidgets(_ pattern: String) {
            let label = app.staticTexts["fixture-widget-snapshot"]
            let written = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label MATCHES %@", pattern), object: label)
            XCTAssertEqual(XCTWaiter.wait(for: [written], timeout: 20), .completed, "Widget snapshot: \(label.exists ? label.label : "no label")")
        }
        func lessonLabels() -> [String] {
            grid.buttons.matching(NSPredicate(format: "NOT identifier BEGINSWITH %@", "personal-event"))
                .allElementsBoundByIndex.map(\.label).sorted()
        }

        // Prepare the week pages before any event exists, so that later events must reach a prepared page.
        tab(timetable)
        XCTAssertTrue(changesLayer.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(personalLayer.exists)
        XCTAssertTrue(grid.waitForExistence(timeout: 10), app.debugDescription)
        inPersonalSettings {
            let places = app.switches["personal-events-timetable"].firstMatch
            XCTAssertFalse(places.exists || app.buttons[calendarA].exists)
            turn("personal-events-enabled", on: true)
            XCTAssertTrue(places.waitForExistence(timeout: 10), app.debugDescription)
            // At the top of the list, the calendars are below the places or not loaded yet.
            let first = app.buttons[calendarA].firstMatch
            XCTAssertTrue(!first.exists || places.frame.maxY <= first.frame.minY, "The places come before the calendars")
            _ = visible(first, navigation: personal)
            XCTAssertTrue(!places.exists || places.frame.maxY <= first.frame.minY, "The places come before the calendars")
        }
        tab(timetable)
        XCTAssertTrue(personalLayer.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertEqual(lines.count + boxes.count, 0, "No calendar is chosen yet")

        inPersonalSettings {
            choose(calendarA, on: true)
            captureWarningEvidence("personal-events-settings", anchor: app.buttons[calendarA].firstMatch)
        }
        tab(timetable)
        XCTAssertTrue(lines.firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        let line = visible(lines.firstMatch, navigation: timetable)
        XCTAssertTrue(line.label.hasSuffix(ui("、2件", ", 2")), line.label)
        let box = boxes.firstMatch
        XCTAssertTrue(box.exists, app.debugDescription)
        XCTAssertEqual(box.label, "架空面談")
        XCTAssertEqual(box.value as? String, ui("09:00〜10:00", "09:00–10:00"))
        XCTAssertTrue(marked.firstMatch.exists, "A lesson over 9:00–10:00 names the overlapping event: " + app.debugDescription)
        XCTAssertLessThan(marked.count, lessonLabels().count, "Lessons at other times stay unmarked")
        XCTAssertFalse(grid.buttons.matching(NSPredicate(format: "value CONTAINS %@", "架空終日")).firstMatch.exists)
        captureWarningEvidence("personal-events-timetable", anchor: line)
        visible(box, navigation: timetable).tap()
        screen(personal)
        XCTAssertTrue(rows("架空終日").firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(rows("架空面談").matching(NSPredicate(format: "label CONTAINS %@", "架空会議室")).firstMatch.exists, app.debugDescription)
        XCTAssertFalse(rows("架空夜の予定").firstMatch.exists, "Calendar B is not chosen")
        app.navigationBars[personal].buttons[ui("閉じる", "Close")].tap()
        XCTAssertTrue(app.navigationBars[personal].waitForNonExistence(timeout: 10), app.debugDescription)

        line.tap()
        screen(personal)
        XCTAssertTrue(rows("架空面談").firstMatch.waitForExistence(timeout: 5), "The lines below the date open the same page")
        app.navigationBars[personal].buttons[ui("閉じる", "Close")].tap()
        XCTAssertTrue(app.navigationBars[personal].waitForNonExistence(timeout: 10), app.debugDescription)

        // Each layer has its own switch; one tap changes only that layer.
        let lessons = lessonLabels()
        let layer = visible(personalLayer, navigation: timetable, searchEarlierRows: true)
        let height = line.frame.height
        layer.tap()
        XCTAssertTrue(boxes.firstMatch.waitForNonExistence(timeout: 10), app.debugDescription)
        XCTAssertGreaterThan(lines.firstMatch.frame.height, height, "The timed event moves below the date")
        XCTAssertFalse(marked.firstMatch.exists, app.debugDescription)
        XCTAssertEqual(lessonLabels(), lessons, "The changes layer must stay as it was")
        layer.tap()
        XCTAssertTrue(boxes.firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(marked.firstMatch.exists, app.debugDescription)

        tab(homeTab)
        screen(home)
        XCTAssertFalse(rows("架空").firstMatch.exists, "Home needs its own switch")
        inPersonalSettings { turn("personal-events-home", on: true) }
        tab(homeTab)
        let meeting = visible(rows("架空面談").firstMatch, navigation: home)
        XCTAssertTrue(meeting.label.contains(ui("09:00〜10:00", "09:00–10:00")), meeting.label)
        // The place can hold the address of a meeting, so only the day's own page shows it.
        XCTAssertFalse(meeting.label.contains("架空会議室"), meeting.label)
        captureWarningEvidence("personal-events-home", anchor: meeting)
        meeting.tap()
        screen(personal)
        let placed = rows("架空面談").matching(NSPredicate(format: "label CONTAINS %@", "架空会議室")).firstMatch
        XCTAssertTrue(placed.waitForExistence(timeout: 10), app.debugDescription)
        app.navigationBars[personal].buttons[ui("閉じる", "Close")].tap()
        XCTAssertTrue(app.navigationBars[personal].waitForNonExistence(timeout: 10), app.debugDescription)

        // #264: the widgets' file has no event before their own switch is on.
        waitForWidgets(".*;personal=;style=none;priority=none")
        let exactStyle = ui("授業とぴったりの予定", "Events Exactly on a Lesson")
        let priority = ui("入りきらない日に残すもの", "Keep When Space Runs Out")
        let priorityRow = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", priority)).firstMatch
        inPersonalSettings {
            turn("personal-events-widgets", on: true)
            pick(priority, ui("授業を優先", "Lessons First"))
            captureWarningEvidence("personal-events-widget-settings", anchor: visible(priorityRow, navigation: personal))
        }
        tab(homeTab)
        waitForWidgets(".*;personal=架空終日,架空面談;style=frame;priority=lessons")

        // Changing the calendar, and then the link, removes the events from the prepared pages too.
        inPersonalSettings {
            choose(calendarA, on: false)
            choose(calendarB, on: true)
        }
        tab(homeTab)
        XCTAssertTrue(visible(rows("架空夜の予定").firstMatch, navigation: home).exists, app.debugDescription)
        XCTAssertFalse(rows("架空面談").firstMatch.exists)
        tab(timetable)
        XCTAssertTrue(boxes.firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        let evening = boxes.matching(NSPredicate(format: "label == %@", "架空夜の予定")).firstMatch
        XCTAssertTrue(evening.exists, app.debugDescription)
        // Events at different times keep the whole width, and each is as high as its time.
        let sameDay = grid.buttons.matching(identifier: evening.identifier)
        let clinic = sameDay.matching(NSPredicate(format: "label == %@", "架空通院")).firstMatch
        let note = sameDay.matching(NSPredicate(format: "label == %@", "架空連絡")).firstMatch
        XCTAssertTrue(clinic.exists && note.exists, app.debugDescription)
        _ = visible(evening, navigation: timetable)
        let frames = [clinic, note, evening].map(\.frame)
        for frame in frames {
            XCTAssertEqual(frame.minX, frames[2].minX, accuracy: 1)
            XCTAssertEqual(frame.width, frames[2].width, accuracy: 1)
        }
        // A button's frame is its touch area, at least 24 pt high around a lower box. The heights of the boxes
        // are checked in PersonalEventsTests, and their drawing in the image below.
        XCTAssertEqual(frames[1].height, 24, accuracy: 1, "Five minutes must stay easy to touch")
        XCTAssertGreaterThanOrEqual(frames[0].height, 23)
        XCTAssertGreaterThan(frames[2].height, frames[0].height, "Ninety minutes are higher than thirty")
        XCTAssertTrue(frames[0].midY < frames[1].midY && frames[1].midY < frames[2].midY, "Boxes must follow their times: \(frames)")
        // From the first lesson's start to the last one's end: a frame, whose button is only the name.
        let training = boxes.matching(NSPredicate(format: "label == %@", "架空実習"))
        XCTAssertEqual(training.count, 1, app.debugDescription)
        XCTAssertLessThan(training.element.frame.height, 30, "An event over exactly several lessons must not cover them")
        captureWarningEvidence("personal-events-evening", anchor: evening)
        XCTAssertFalse(marked.firstMatch.exists, app.debugDescription)
        XCTAssertEqual(lines.count, 0, "An evening event is a box below the lessons, not a line")

        // Events at exactly a lesson's time frame it, and a longer one covers the lessons. Without the layer a thin
        // outline stays, and all-day events keep their boxes; both are only drawn, so the images below show them.
        inPersonalSettings {
            choose(calendarB, on: false)
            choose(calendarC, on: true)
        }
        tab(timetable)
        let framed = boxes.matching(NSPredicate(format: "label == %@", "架空見学")).firstMatch
        XCTAssertTrue(framed.waitForExistence(timeout: 10), app.debugDescription)
        // The names of a frame are stacked; boxes at one time would start together and share the width.
        let names = grid.buttons.matching(identifier: framed.identifier).allElementsBoundByIndex.map { (label: $0.label, frame: $0.frame) }
        XCTAssertEqual(Set(names.map(\.label)), ["架空講習", "架空説明会", "架空見学"], "Every event at one time keeps its name")
        XCTAssertEqual(Set(names.map { $0.frame.midY.rounded() }).count, 3, "The names are stacked: \(names)")
        let courses = boxes.matching(NSPredicate(format: "label == %@", "架空講習")).allElementsBoundByIndex.map(\.frame.height)
        XCTAssertGreaterThan(courses.max() ?? 0, 100, "A longer event is a box over the lessons: \(courses)")
        captureWarningEvidence("personal-events-frame", anchor: visible(framed, navigation: timetable, searchEarlierRows: true))
        // #264: the other style draws the same events as boxes beside each other, also on a prepared page.
        inPersonalSettings { pick(exactStyle, ui("塗りつぶし", "Filled Box")) }
        tab(timetable)
        XCTAssertTrue(framed.waitForExistence(timeout: 10), app.debugDescription)
        let filled = grid.buttons.matching(identifier: framed.identifier).allElementsBoundByIndex.map(\.frame)
        XCTAssertEqual(filled.count, 3, app.debugDescription)
        XCTAssertEqual(Set(filled.map { $0.midY.rounded() }).count, 1, "Boxes at one time start and end together: \(filled)")
        XCTAssertEqual(Set(filled.map { $0.minX.rounded() }).count, 3, "They share the width: \(filled)")
        captureWarningEvidence("personal-events-filled", anchor: visible(framed, navigation: timetable, searchEarlierRows: true))
        inPersonalSettings { pick(exactStyle, ui("枠と名前", "Frame and Name")) }
        tab(timetable)
        XCTAssertTrue(framed.waitForExistence(timeout: 10), app.debugDescription)
        visible(personalLayer, navigation: timetable, searchEarlierRows: true).tap()
        XCTAssertTrue(framed.waitForNonExistence(timeout: 10), app.debugDescription)
        XCTAssertEqual(boxes.count, 0, "An outline takes no touches from its lesson")
        captureWarningEvidence("personal-events-layer-off", anchor: visible(lines.firstMatch, navigation: timetable))
        tab(homeTab)
        XCTAssertTrue(visible(rows("架空講習").firstMatch, navigation: home).exists, app.debugDescription)
        waitForWidgets(".*;personal=[^;]*架空講習[^;]*;style=frame;priority=lessons")
        inPersonalSettings {
            turn("personal-events-enabled", on: false)
            XCTAssertTrue(app.switches["personal-events-timetable"].firstMatch.waitForNonExistence(timeout: 10), app.debugDescription)
            XCTAssertTrue(app.buttons[calendarC].waitForNonExistence(timeout: 10), app.debugDescription)
        }
        tab(timetable)
        XCTAssertFalse(personalLayer.exists)
        XCTAssertEqual(lines.count + boxes.count, 0)
        tab(homeTab)
        XCTAssertTrue(rows("架空").firstMatch.waitForNonExistence(timeout: 10), app.debugDescription)
        waitForWidgets(".*;personal=;style=none;priority=none")
    }

    /// #265: a calendar registered in the app needs neither the link nor the permission for the device's calendars.
    func testACalendarAddedByItsAddressShowsItsEventsWithoutTheLink() throws {
        let settings = ui("設定", "Settings"), personal = ui("個人予定", "Personal Events")
        let timetable = ui("時間割", "Timetable"), addTitle = ui("URLで追加", "Add by URL")
        let details = ui("カレンダーの設定", "Calendar Settings")
        let grid = app.scrollViews["timetable-week-grid"]
        let boxes = grid.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "personal-event-box-"))
        let addButton = app.buttons["registered-calendar-add-address"].firstMatch
        let row = app.buttons["registered-calendar-架空部活動"].firstMatch
        let field = app.textFields["registered-calendar-address"].firstMatch
        let error = app.descendants(matching: .any).matching(identifier: "registered-calendar-error").firstMatch
        func enter(_ address: String) {
            // At the right edge, so that the cursor is behind the whole text.
            tapForKeyboard { field.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).tap() }
            let previous = field.value as? String ?? ""
            if previous.hasPrefix("http") {
                field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: previous.count))
            }
            field.typeText(address)
            // typeText can return before the app has applied every key; wait for the exact value.
            let typed = expectation(for: NSPredicate(format: "value == %@", address), evaluatedWith: field)
            XCTAssertEqual(XCTWaiter.wait(for: [typed], timeout: 10), .completed, field.debugDescription)
            app.navigationBars[addTitle].buttons["registered-calendar-add"].tap()
        }

        tab(settings)
        tap(personal)
        screen(personal)
        XCTAssertFalse(app.switches["personal-events-timetable"].exists, "Nothing can be shown yet")
        visible(addButton, navigation: personal).tap()
        XCTAssertTrue(app.navigationBars[addTitle].waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(field.waitForExistence(timeout: 10), app.debugDescription)
        // An address without encryption is refused before any connection, and what was typed stays.
        enter("http://calendar.invalid/fictional.ics")
        XCTAssertTrue(error.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertEqual(field.value as? String, "http://calendar.invalid/fictional.ics")
        captureWarningEvidence("registered-calendar-address-error", anchor: error)
        enter("https://calendar.invalid/fictional.ics")
        XCTAssertTrue(app.navigationBars[addTitle].waitForNonExistence(timeout: 20), app.debugDescription)
        screen(personal)
        // The calendar has the name that its content gives, and its address is not shown.
        XCTAssertTrue(row.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "fictional.ics")).firstMatch.exists)
        captureWarningEvidence("registered-calendar-settings", anchor: visible(row, navigation: personal))
        XCTAssertTrue(visible(app.switches["personal-events-timetable"].firstMatch, navigation: personal, searchEarlierRows: true).exists)
        XCTAssertEqual(app.switches["personal-events-enabled"].firstMatch.value as? String, "0", "The link stays off")

        back(to: settings)
        tab(timetable)
        let box = boxes.matching(NSPredicate(format: "label == %@", "架空部会")).firstMatch
        XCTAssertTrue(box.waitForExistence(timeout: 20), app.debugDescription)
        captureWarningEvidence("registered-calendar-timetable", anchor: visible(box, navigation: timetable))

        // Without the calendar its events are gone, also from the prepared pages.
        tab(settings)
        tap(personal)
        screen(personal)
        visible(row, navigation: personal).tap()
        XCTAssertTrue(app.navigationBars[details].waitForExistence(timeout: 10), app.debugDescription)
        let remove = visible(app.buttons["registered-calendar-remove"].firstMatch, navigation: details)
        captureWarningEvidence("registered-calendar-details", anchor: remove)
        remove.tap()
        let confirm = app.buttons.matching(NSPredicate(format: "label == %@", ui("削除", "Delete"))).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 10), app.debugDescription)
        confirm.tap()
        XCTAssertTrue(app.navigationBars[details].waitForNonExistence(timeout: 10), app.debugDescription)
        screen(personal)
        XCTAssertTrue(row.waitForNonExistence(timeout: 10), app.debugDescription)
        back(to: settings)
        tab(timetable)
        XCTAssertTrue(boxes.firstMatch.waitForNonExistence(timeout: 10), app.debugDescription)
    }

    /// #259: a lesson after the 8th period adds its rows to the weeks that have one, and only to those.
    func testLateMakeUpLessonsAddPeriodRowsOnlyToTheirWeek() throws {
        let timetable = ui("時間割", "Timetable"), subject = "架空夜間科目"
        let late = NSPredicate(format: "label CONTAINS %@", subject)
        let home = app.collectionViews.buttons.matching(late).firstMatch
        _ = visible(home, navigation: ui("たくポケ", "Takupoke"))
        XCTAssertTrue(home.label.contains(ui("補講", "Make-up")), home.label)
        captureWarningEvidence("home-late-make-up", anchor: home)

        func week(rows: Int) throws -> [String: Any] {
            var metrics: [String: Any] = [:]
            let settled = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                let probe = self.app.staticTexts["fixture-grid-metrics"].firstMatch
                guard probe.exists, let json = probe.value as? String,
                      let value = (try? JSONSerialization.jsonObject(with: Data(json.utf8))) as? [String: Any],
                      let heights = value["heights"] as? [Double] else { return false }
                metrics = value
                return heights.count == rows
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [settled], timeout: 10), .completed,
                           "Expected \(rows) period rows: \(metrics["heights"] ?? "none")")
            return metrics
        }
        func lateCards(_ metrics: [String: Any]) throws -> [[String: Any]] {
            try XCTUnwrap(metrics["cards"] as? [[String: Any]]).filter { ($0["subject"] as? String)?.contains(subject) == true }
        }
        tab(timetable)
        _ = try gridMetrics()
        let cards = try lateCards(week(rows: 10))
        XCTAssertFalse(cards.isEmpty)
        for card in cards {
            XCTAssertEqual(card["start"] as? Int, 9)
            XCTAssertEqual(card["end"] as? Int, 10)
        }
        captureWeekEvidence("week-late-make-up", showing: [card(for: subject)], scrollVertically: true)

        let next = ui("翌週", "Next Week"), previous = ui("前週", "Previous Week")
        let calendar = app.buttons["timetable-week-calendar"]
        _ = visible(calendar, navigation: timetable, searchEarlierRows: true)
        let shown = calendar.label
        // The last week of a school period has no next week.
        let (away, back) = app.buttons[next].exists ? (next, previous) : (previous, next)
        // On a weekend the timetable already shows the next week, so going back shows today's late lesson too.
        var tokyo = Calendar(identifier: .gregorian)
        tokyo.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        let awayHasToday = away == previous && tokyo.isDateInWeekend(Date())
        tap(away)
        XCTAssertNotEqual(calendar.label, shown)
        if awayHasToday {
            XCTAssertFalse(try lateCards(week(rows: 10)).isEmpty)
            let todaysWeek = calendar.label
            tap(away)
            XCTAssertNotEqual(calendar.label, todaysWeek)
        }
        XCTAssertTrue(try lateCards(week(rows: 8)).isEmpty)
        if awayHasToday {
            tap(back)
            XCTAssertFalse(try lateCards(week(rows: 10)).isEmpty)
        }
        tap(back)
        XCTAssertEqual(calendar.label, shown)
        XCTAssertEqual(try lateCards(week(rows: 10)).count, cards.count)
    }

    func testDuoInnerDisplayShowsTheTimetableSidePane() throws {
        // The outer display is compact (about 400 pt wide); the inner one is about 700 pt.
        // setUp opened the hinge; the window, not the angle, proves which display the app uses.
        XCTAssertGreaterThanOrEqual(min(windowFrame.width, windowFrame.height), 600,
            "The iPhone Duo Simulator must run on its inner display: \(windowFrame)")
        try requireTimetableSidePane(evidencePrefix: "duo-inner")
    }

    /// Opens the timetable, requires the change list beside it, then a tapped lesson in the same pane.
    private func requireTimetableSidePane(evidencePrefix: String) throws {
        let timetable = ui("時間割", "Timetable")
        let changes = ui("時間割変更一覧", "Timetable Changes")
        let lessonDetails = ui("授業詳細", "Lesson Details")
        tab(timetable)
        let main = app.navigationBars[timetable]
        let pane = app.navigationBars[changes]
        XCTAssertTrue(main.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(pane.waitForExistence(timeout: 10), "The changes stay beside the timetable: " + app.debugDescription)
        XCTAssertGreaterThanOrEqual(pane.frame.minX, main.frame.maxX - 1, app.debugDescription)
        requireEvenTimetableMargins(beside: main)
        captureWarningEvidence(evidencePrefix + "-timetable-side-pane-changes", anchor: pane, viewport: windowFrame, systemScreen: true)

        let subject = "架空科目A"
        if usesElementTaps {
            // The iPhone Duo's inner display is 669 pt high: the first cards end just below its edge, but
            // their middle is visible and can be tapped. `visible` measures the portrait application frame there.
            let card = app.scrollViews["timetable-week-grid"].buttons
                .matching(NSPredicate(format: "label CONTAINS %@", subject)).firstMatch
            XCTAssertTrue(card.waitForExistence(timeout: 10) && card.isHittable, app.debugDescription)
            card.tap()
        } else {
            let card = try XCTUnwrap(readyWeekCard(matching: { $0.contains(subject) }), app.debugDescription)
            try tapWeekCard(card)
        }
        let detail = app.navigationBars[lessonDetails]
        XCTAssertTrue(detail.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(main.exists, "The lesson opens beside the timetable, not in a sheet: " + app.debugDescription)
        XCTAssertGreaterThanOrEqual(detail.frame.minX, main.frame.maxX - 1, app.debugDescription)
        XCTAssertFalse(pane.exists, "The lesson replaces the change list in the pane: " + app.debugDescription)
        captureWarningEvidence(evidencePrefix + "-timetable-side-pane-lesson", anchor: detail, viewport: windowFrame, systemScreen: true)
        let close = app.buttons["timetable-side-pane-close"]
        XCTAssertTrue(close.waitForExistence(timeout: 5) && close.isHittable, app.debugDescription)
        tapBrowserClose(close)
        XCTAssertTrue(detail.waitForNonExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(pane.waitForExistence(timeout: 10), app.debugDescription)
    }

    /// The timetable must not keep room for tabs that stand beside the pane.
    private func requireEvenTimetableMargins(beside main: XCUIElement) {
        let grid = app.scrollViews["timetable-week-grid"].firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout: 10), app.debugDescription)
        let leading = grid.frame.minX - main.frame.minX, trailing = main.frame.maxX - grid.frame.maxX
        XCTAssertEqual(leading, trailing, accuracy: 4, "timetable=\(grid.frame);bar=\(main.frame)")
    }

    /// Partly open iPhone Duo held like a book: the fold divides the timetable from the pane (#252).
    func testDuoInnerPartlyOpenBookSplitsTheTimetableAtTheFold() throws {
        let (main, pane) = openTimetableOnTheInnerDisplay()
        let flat = pane.frame
        XCTAssertTrue(waitForDuo("landscape window") { self.windowFrame.width > self.windowFrame.height })
        guard setHinge(Self.partlyOpenAngle) else { return }
        XCTAssertTrue(waitForDuo("book posture") {
            let middle = self.windowFrame.midX
            return main.exists && pane.exists && main.frame.maxX <= middle + 1 && pane.frame.minX >= middle - 1
        }, "flat pane=\(flat);main=\(main.frame);pane=\(pane.frame);window=\(windowFrame)")
        requireEvenTimetableMargins(beside: main)
        captureWarningEvidence("duo-inner-timetable-book", anchor: pane, viewport: windowFrame, systemScreen: true)
        guard setHinge(.pi) else { return }
        XCTAssertTrue(waitForDuo("flat again") { pane.exists && abs(pane.frame.minX - flat.minX) <= 1 }, app.debugDescription)
    }

    /// Partly open iPhone Duo standing on a table: the timetable above the fold, the controls and changes below (#252).
    func testDuoInnerPartlyOpenTabletopPutsTheControlsBelowTheFold() throws {
        let (main, pane) = openTimetableOnTheInnerDisplay()
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(waitForDuo("portrait window") { self.windowFrame.height > self.windowFrame.width })
        guard setHinge(Self.partlyOpenAngle) else { return }
        let selection = app.descendants(matching: .any)["timetable-class-selection"].firstMatch
        let calendar = app.buttons["timetable-week-calendar"].firstMatch
        let grid = app.scrollViews["timetable-week-grid"].firstMatch
        XCTAssertTrue(waitForDuo("tabletop posture") {
            let middle = self.windowFrame.midY
            return main.exists && pane.exists && grid.exists && main.frame.maxY <= middle && grid.frame.minY < middle
                && pane.frame.minY >= middle - 1 && selection.exists && selection.frame.minY >= pane.frame.minY
                && calendar.exists && calendar.frame.minY >= pane.frame.minY
        }, "main=\(main.frame);pane=\(pane.frame);window=\(windowFrame);" + app.debugDescription)
        captureWarningEvidence("duo-inner-timetable-tabletop", anchor: pane, viewport: windowFrame, systemScreen: true)
        // The controls work below the fold.
        let next = ui("翌週", "Next Week"), previous = ui("前週", "Previous Week"), shown = calendar.label
        let button = app.buttons[next].exists ? app.buttons[next] : app.buttons[previous]
        XCTAssertTrue(button.exists && button.isHittable, app.debugDescription)
        button.tap()
        XCTAssertTrue(waitForDuo("another week") { calendar.exists && calendar.label != shown }, app.debugDescription)
    }

    /// The closed iPhone Duo: the compact layout with details in sheets, and the tabs standing at the edge (#252).
    func testDuoOuterDisplayKeepsDetailsInSheetsBesideVerticalBars() throws {
        let timetable = ui("時間割", "Timetable"), lessonDetails = ui("授業詳細", "Lesson Details")
        XCTAssertLessThan(min(windowFrame.width, windowFrame.height), 600, "The closed phone uses its outer display: \(windowFrame)")
        tab(timetable)
        let grid = app.scrollViews["timetable-week-grid"].firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(app.navigationBars[ui("時間割変更一覧", "Timetable Changes")].exists, "No side pane in compact width")
        let root = try app.snapshot(), nodes = try XCTUnwrap(snapshotNodes(in: root))
        let bar = try XCTUnwrap(nativeTabBars(in: nodes).bars.first, app.debugDescription).frame
        print("TAKUPOKE_DUO outer window=\(windowFrame);tabs=\(bar);grid=\(grid.frame)")
        captureWarningEvidence("duo-outer-timetable", anchor: app.navigationBars[timetable], viewport: windowFrame, systemScreen: true)
        XCTAssertGreaterThan(bar.height, bar.width, "The tabs stand at the edge of the outer display")
        XCTAssertGreaterThan(bar.midX, windowFrame.midX, "The tabs stand at the trailing edge")
        XCTAssertLessThanOrEqual(grid.frame.maxX, bar.minX + 1, "The timetable stays clear of the tabs")
        let card = grid.buttons.matching(NSPredicate(format: "label CONTAINS %@", "架空科目A")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10), app.debugDescription)
        for _ in 0..<4 where !card.isHittable { app.swipeUp() }
        XCTAssertTrue(card.isHittable, app.debugDescription)
        card.tap()
        let detail = app.navigationBars[lessonDetails]
        XCTAssertTrue(detail.waitForExistence(timeout: 10), app.debugDescription)
        captureWarningEvidence("duo-outer-timetable-lesson", anchor: detail, viewport: windowFrame, systemScreen: true)
    }

    /// About 110 degrees: neither closed nor flat.
    private static let partlyOpenAngle = 1.92

    private func openTimetableOnTheInnerDisplay() -> (main: XCUIElement, pane: XCUIElement) {
        XCTAssertGreaterThanOrEqual(min(windowFrame.width, windowFrame.height), 600,
            "The iPhone Duo Simulator must run on its inner display: \(windowFrame)")
        tab(ui("時間割", "Timetable"))
        let main = app.navigationBars[ui("時間割", "Timetable")], pane = app.navigationBars[ui("時間割変更一覧", "Timetable Changes")]
        XCTAssertTrue(main.waitForExistence(timeout: 10) && pane.waitForExistence(timeout: 10), app.debugDescription)
        return (main, pane)
    }

    /// Waits for a layout and prints the geometry it ended with, so a failing run shows what the Simulator did.
    private func waitForDuo(_ name: String, until condition: @escaping () -> Bool) -> Bool {
        let reached = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in condition() }, object: nil)],
                                     timeout: 20) == .completed
        let bars = app.navigationBars.allElementsBoundByIndex.map { "\($0.identifier)=\($0.frame)" }
        print("TAKUPOKE_DUO \(name) reached=\(reached);window=\(windowFrame);bars=\(bars)")
        if !reached { recoveryScreenshot("duo-" + name.replacingOccurrences(of: " ", with: "-")) }
        return reached
    }
}
