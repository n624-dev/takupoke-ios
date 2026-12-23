import XCTest
import UIKit
import CryptoKit

extension ApplicationChecks {
    func testStoredChangeTargetsRecoverWithoutSelectingTheWorkbook() {
        func contains(_ label: String) -> NSPredicate { NSPredicate(format: "label CONTAINS %@", label) }
        let confirmed = contains("架空確定変更D")
        let stale = contains("架空前回変更A")
        let homeWarning = pendingTargetWarning("home-change-pending-targets")
        XCTAssertTrue(visible(homeWarning).exists)
        captureWarningEvidence("change-targets-home-pending", anchor: homeWarning)
        XCTAssertTrue(visible(app.collectionViews.buttons.matching(confirmed).element).exists)
        let oldHomeRow = visible(app.collectionViews.buttons.matching(stale).element)
        XCTAssertTrue(oldHomeRow.label.contains(ui("前回結果", "Previous Result")))
        oldHomeRow.tap()
        screen(ui("時間割変更", "Timetable Changes"))
        // Both iOS versions expose a title-only node alongside the combined label and date.
        let analysedAt = NSPredicate(format: "label MATCHES %@",
                                     ui(#"前回結果の解析日時、[0-9]{4}年[0-9]{1,2}月[0-9]{1,2}日 [0-9]{2}:[0-9]{2}"#, #"Previous Results Analyzed At, [A-Z][a-z]{2} [0-9]{1,2}, [0-9]{4} at [0-9]{2}:[0-9]{2}"#))
        let retainedDate = app.collectionViews.staticTexts.matching(analysedAt).element
        XCTAssertTrue(visible(retainedDate, navigation: ui("時間割変更", "Timetable Changes")).exists)
        captureWarningEvidence("change-targets-retained-detail", anchor: retainedDate)
        dismissLesson(title: ui("時間割変更", "Timetable Changes"))

        tab(ui("時間割", "Timetable"))
        setWeekNoticeExpanded(true)
        let grid = app.scrollViews["timetable-week-grid"]
        let weekWarning = pendingTargetWarning("week-change-pending-targets")
        XCTAssertTrue(visible(weekWarning).exists)
        captureWarningEvidence("change-targets-week-pending", anchor: weekWarning)
        let dateAndClass = app.collectionViews.staticTexts[ui("4月5日（3-IT）", "Apr 5 (3-IT)")]
        XCTAssertTrue(visible(dateAndClass).exists)
        captureWarningEvidence("change-targets-week-affected-scope", anchor: dateAndClass)
        XCTAssertTrue(visible(grid.buttons.matching(confirmed).element).exists)
        XCTAssertTrue(visible(grid.buttons.matching(stale).element).label.contains(ui("前回結果", "Previous Result")))
        let listWarning = pendingTargetWarning("change-list-pending-targets")
        XCTAssertTrue(visible(listWarning).exists)
        captureWarningEvidence("change-targets-list-pending", anchor: listWarning)
        let retainedChange = app.collectionViews.buttons.matching(contains(ui("前回結果・対象クラス確認待ち", "Previous Results (Target Classes Pending Review)"))).element
        // The middle of the screen can be the list's segmented control, which takes the drag; start on a label.
        XCTAssertTrue(visible(retainedChange, scrollLabels: app.collectionViews.staticTexts).exists)
        captureWarningEvidence("change-targets-list-retained", anchor: retainedChange)

        func verifySourceStatus(capture: Bool = false) {
            tab(ui("設定", "Settings"))
            visible(app.buttons[ui("時間割ファイル", "Timetable Files")], navigation: ui("設定", "Settings")).tap()
            screen(ui("時間割ファイル", "Timetable Files"))
            visible(app.buttons[ui("時間割変更の詳細を見る", "View Timetable Changes Details")], navigation: ui("時間割ファイル", "Timetable Files")).tap()
            screen(ui("時間割変更", "Timetable Changes"))
            let status = app.collectionViews.descendants(matching: .any).matching(identifier: "change-analysis-status").element
            XCTAssertEqual(visible(status, navigation: ui("時間割変更", "Timetable Changes")).value as? String, ui("一部確認待ち", "Partially Pending Review"))
            if capture { captureWarningEvidence("change-targets-source-partial", anchor: status) }
        }
        verifySourceStatus(capture: true)
        let section = app.collectionViews.staticTexts[ui("対象クラスの確認待ち", "Target Classes Pending Review")]
        XCTAssertTrue(visible(section, navigation: ui("時間割変更", "Timetable Changes")).exists)
        let pendingRow = app.collectionViews.buttons.matching(contains(ui("4行目の「全」・2032年度の対象定義なし（学 年 3）", "“All” in Row 4 · No target classes are defined for school year 2032 (year groups 3)"))).firstMatch
        XCTAssertTrue(visible(pendingRow, navigation: ui("時間割変更", "Timetable Changes")).exists)
        captureWarningEvidence("change-targets-source-pending", anchor: pendingRow)
        let all = contains(ui("「全」の対象", "Target Classes for “All”"))
        XCTAssertTrue(visible(app.collectionViews.staticTexts.matching(all).firstMatch, navigation: ui("時間割変更", "Timetable Changes")).exists)
        app.terminate()
        app.launchArguments.removeAll { $0 == "--reset-fixture" }
        launchReady()
        verifySourceStatus()

        app.terminate()
        app.launchArguments.append("--change-target-unaffected")
        launchReady()
        tab(ui("ホーム", "Home"))
        let unaffected = contains("架空別クラス変更E")
        let unaffectedHomeChange = app.collectionViews.buttons.matching(unaffected).element
        XCTAssertTrue(visible(unaffectedHomeChange).exists)
        XCTAssertFalse(homeWarning.exists)
        captureWarningEvidence("change-targets-home-unaffected", anchor: unaffectedHomeChange)
        tab(ui("時間割", "Timetable"))
        if app.collectionViews.buttons.matching(identifier: "timetable-week-notice-disclosure").count != 0 {
            setWeekNoticeExpanded(true)
        }
        XCTAssertTrue(visible(grid.buttons.matching(unaffected).element).exists)
        XCTAssertFalse(weekWarning.exists)
        XCTAssertFalse(listWarning.exists)

        app.terminate()
        app.launchArguments.removeAll { $0 == "--change-target-unaffected" }
        app.launchArguments.append("--change-target-resolved")
        launchReady()
        tab(ui("ホーム", "Home"))
        let resolved = app.collectionViews.buttons.matching(contains("架空解決変更C")).element
        XCTAssertTrue(visible(resolved).exists)
        XCTAssertFalse(app.collectionViews.buttons.matching(stale).element.exists)
        XCTAssertFalse(homeWarning.exists)
        captureWarningEvidence("change-targets-home-resolved", anchor: resolved)
    }

    private func pendingTargetWarning(_ identifier: String) -> XCUIElement {
        app.collectionViews.staticTexts.matching(identifier: identifier).element
    }

    private var changeReviewTitle: String { ui("内容を確認・修正", "Review and Edit") }

    private func openChangeReview(useObservedContact: Bool = false) {
        func openRow(_ title: String, on page: String) -> Bool {
            if !useObservedContact {
                tap(title)
                return true
            }
            let row = app.collectionViews.buttons.matching(NSPredicate(format: "label == %@", title)).element
            let match: (any XCUIElementSnapshot) -> Bool = { $0.elementType == .button && $0.label == title }
            _ = visible(row, navigation: page, missingRowScrollFraction: 0.25, matchingSnapshot: match)
            guard row.isHittable,
                  let current = observeVisibleTarget(matching: match, navigation: page, requiresKeyboard: false),
                  let button = current.target, button.isEnabled,
                  ObservedScreenGeometry.contains(button.frame, in: current.viewport, scale: UIScreen.main.scale) else {
                XCTFail("No unique, fully visible and enabled row for \(title) on \(page)")
                return false
            }
            let center = CGPoint(x: button.frame.midX, y: button.frame.midY)
            do {
                try NativeTestContacts.send([.init(start: center, end: center, duration: 0.1, pauseAfterLift: 0)],
                                            named: "Open \(title)")
                return true
            } catch {
                XCTFail("The row contact for \(title) failed: \(error)")
                return false
            }
        }

        let settings = ui("設定", "Settings")
        let files = ui("時間割ファイル", "Timetable Files")
        tab(settings)
        guard openRow(files, on: settings) else { return }
        screen(files)
        guard openRow(ui("時間割変更の詳細を見る", "View Timetable Changes Details"), on: files) else { return }
        screen(ui("時間割変更", "Timetable Changes"))
        let detail = ui("時間割変更", "Timetable Changes")
        let review = visible(app.collectionViews.buttons[changeReviewTitle], navigation: detail,
                             missingRowScrollFraction: 0.25)
        XCTAssertTrue(review.isEnabled && review.isHittable)
        review.tap()
        screen(changeReviewTitle)
    }

    func testPartialChangeReviewKeepsConfirmedDraftAndNamesUnresolvedScope() {
        let review = changeReviewTitle
        openChangeReview(useObservedContact: true)
        let pending = app.staticTexts["change-pending-row-count"]
        XCTAssertEqual(visible(pending, navigation: review).label, ui("あと1行の確認が必要です。", "1 row still needs review."))
        XCTAssertTrue(app.staticTexts[ui("確認できた範囲は反映済みです。", "Confirmed changes have been applied.")].exists)
        captureWarningEvidence("change-targets-review-pending", anchor: pending)

        let groupTitle = ui("「全」の対象クラスを確認", "Check Target Classes for “All”")
        let group = visible(app.buttons["change-group-unknownAll-1-4"], navigation: review)
        XCTAssertTrue(group.isEnabled && group.isHittable)
        XCTAssertTrue(group.label.contains(groupTitle) && group.label.contains(ui("4行目", "Row 4")), group.label)
        group.tap()
        screen(groupTitle)
        let row = visible(app.buttons["change-editor-row-4"], navigation: groupTitle)
        XCTAssertTrue(row.isEnabled && row.isHittable)
        captureWarningEvidence("change-targets-review-group", anchor: row)
        row.tap()
        screen(ui("4行目", "Row 4"))
        let scope = ui("2032年度の対象定義なし（学 年 3）", "No target classes are defined for school year 2032 (year groups 3)")
        let rowWarning = app.collectionViews["change-editor-form-4"].staticTexts[
            ui("学科・クラス　「全」の一部または全部を確認してください。\(scope)。",
               "学科・クラス: Check some or all of the classes included in “全.” \(scope).")]
        XCTAssertTrue(visible(rowWarning, navigation: ui("4行目", "Row 4")).exists)
        captureWarningEvidence("change-targets-review-row-scope", anchor: rowWarning)
        back(to: groupTitle)
        back(to: review)

        tapRowReviewApply(in: review)
        let confirmation = app.alerts[ui("個人修正を反映しますか？", "Apply Personal Edits?")]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 15), app.debugDescription)
        let partialMessage = confirmation.staticTexts[ui("確認できた範囲を時間割に反映します。1行に対象クラスの確認が残ります。", "Confirmed changes will appear in the timetable. Target classes still need review for 1 row.")]
        XCTAssertTrue(partialMessage.exists)
        captureWarningEvidence("change-targets-review-partial-confirmation", anchor: partialMessage, viewport: app.frame)
        confirmation.buttons[ui("キャンセル", "Cancel")].tap()
        XCTAssertTrue(confirmation.waitForNonExistence(timeout: 10), app.debugDescription)

        let preview = ui("時間割のプレビュー", "Timetable Preview")
        tap(preview)
        screen(preview)
        let warning = pendingTargetWarning("change-preview-pending-targets")
        XCTAssertEqual(visible(warning, navigation: preview).label,
                       ui("時間割変更の対象を確認中です。\(scope)。", "The target classes for these timetable changes need review. \(scope)."))
        captureWarningEvidence("change-targets-preview-pending", anchor: warning)

        tap(ui("クラス", "Class"))
        tap("3-IT")
        XCTAssertTrue(visible(warning, navigation: preview).exists)
        captureWarningEvidence("change-targets-preview-affected-class", anchor: warning)
        let confirmed = app.collectionViews.staticTexts[ui("変更後、架空確定変更D", "After, 架空確定変更D")]
        XCTAssertTrue(visible(confirmed, navigation: preview).exists)
        XCTAssertFalse(app.collectionViews.staticTexts[ui("変更後、架空解決変更C", "After, 架空解決変更C")].exists)
        XCTAssertFalse(app.collectionViews.staticTexts[ui("変更後、架空前回変更A", "After, 架空前回変更A")].exists)

        tap(ui("クラス", "Class"), searchEarlierRows: true)
        tap("4-IT")
        XCTAssertTrue(warning.waitForNonExistence(timeout: 10), app.debugDescription)
        let unaffected = app.collectionViews.staticTexts[ui("変更後、架空別クラス変更E", "After, 架空別クラス変更E")]
        XCTAssertTrue(visible(unaffected, navigation: preview).exists)
        captureWarningEvidence("change-targets-preview-unaffected-class", anchor: unaffected)
    }

    func testChangeReviewShowsInvalidItemAndPreviewFailure() {
        let review = changeReviewTitle
        openChangeReview(useObservedContact: true)
        let groupTitle = ui("曜日を日付から補完", "Fill In Weekday from Date")
        visible(app.buttons["change-group-weekdayMismatch-3-3"], navigation: review).tap()
        screen(groupTitle)
        visible(app.buttons["change-editor-row-3"], navigation: groupTitle).tap()
        screen(ui("3行目", "Row 3"))
        let item = app.collectionViews["change-editor-form-3"].staticTexts[
            ui("曜日　曜日と月日が一致しないか、曜日の表記を確認できません。内容を確認して修正できます。", "曜日: The weekday does not match the date or cannot be verified. You can review and correct it.")]
        XCTAssertTrue(item.waitForExistence(timeout: 10), app.debugDescription)
        captureWarningEvidence("change-review-item-invalid", anchor: item)

        back(to: groupTitle)
        back(to: review)
        let headerSettings = ui("シート・見出しの設定", "Sheet and Header Settings")
        tap(headerSettings, searchEarlierRows: true)
        let dateHeader = visible(app.textFields["change-editor-header-2"], navigation: review)
        XCTAssertEqual(dateHeader.value as? String, "月日")
        XCTAssertTrue(dateHeader.isHittable && dateHeader.isEnabled)
        tapForKeyboard { dateHeader.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap() }
        dateHeader.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 2) + "INVALID\n")
        // typeText can return before the app has applied every key; wait for the exact value.
        let invalid = expectation(for: NSPredicate(format: "value == %@", "INVALID"), evaluatedWith: dateHeader)
        XCTAssertEqual(XCTWaiter.wait(for: [invalid], timeout: 10), .completed)
        XCTAssertEqual(dateHeader.value as? String, "INVALID")
        let apply = app.navigationBars[review].buttons[ui("反映する", "Apply")]
        XCTAssertFalse(apply.isEnabled)
        // Close the expanded settings section before moving to the preview.
        // Its input fields otherwise occupy the entire visible scrolling area.
        tap(headerSettings, searchEarlierRows: true)
        XCTAssertTrue(dateHeader.waitForNonExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(apply.isEnabled)
        let preview = ui("時間割のプレビュー", "Timetable Preview")
        let link = visible(app.collectionViews.buttons[preview], navigation: review, missingRowScrollFraction: 0.25,
                           matchingSnapshot: { $0.elementType == .button && $0.label == preview })
        XCTAssertTrue(link.isEnabled && link.isHittable, app.debugDescription)
        link.tap()
        screen(preview)
        let warning = app.staticTexts[ui("必要な見出し（学 年・学科・クラス・月日）がないか、見出しが重複しています。", "The required headers (学 年, 学科, クラス, 月日) are missing or duplicated.")]
        XCTAssertTrue(warning.waitForExistence(timeout: 10), app.debugDescription)
        captureWarningEvidence("change-preview-load-failed", anchor: warning)
    }

    func testChangeReviewShowsUnusablePreviousEdit() {
        let review = changeReviewTitle
        openChangeReview()
        let pending = app.staticTexts["change-pending-row-count"]
        XCTAssertTrue(pending.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertEqual(pending.label, ui("あと1行の確認が必要です。", "1 row still needs review."))
        let row = visible(app.buttons["change-editor-row-2"], navigation: review)
        XCTAssertTrue(row.label.contains(ui("以前の修正を選んでください。", "Select a previous edit.")), row.label)
        captureWarningEvidence("change-review-previous-edit-conflict", anchor: row)
        XCTAssertFalse(app.navigationBars[review].buttons[ui("反映する", "Apply")].isEnabled)

        XCTAssertTrue(row.isHittable && row.isEnabled)
        row.tap()
        screen(ui("2行目", "Row 2"))
        let form = app.collectionViews["change-editor-form-2"]
        let warning = form.staticTexts[ui("以前の修正を適用する列を確認できません。現在の項目に修正値を入力してください。", "Unable to identify the column for the previous edit. Enter a correction in the current field.")]
        XCTAssertTrue(warning.waitForExistence(timeout: 10), app.debugDescription)
        captureWarningEvidence("change-review-column-unavailable", anchor: warning)
        XCTAssertFalse(form.buttons[ui("以前の7行目の修正を使う", "Use Edit from Previous Row 7")].isEnabled)
        let useInput = visible(form.buttons[ui("この行の入力を使う", "Use Entries in This Row")], navigation: ui("2行目", "Row 2"))
        XCTAssertTrue(useInput.isHittable && useInput.isEnabled)
        useInput.tap()
        XCTAssertTrue(warning.waitForNonExistence(timeout: 10), app.debugDescription)
    }

    func testChangeReviewWriteFailureKeepsEditsAndCanRetry() {
        let review = changeReviewTitle
        openChangeReview()
        tap(ui("すべての行", "All Rows"))
        screen(ui("すべての行", "All Rows"))
        visible(app.buttons["change-editor-row-2"], navigation: ui("すべての行", "All Rows")).tap()
        screen(ui("2行目", "Row 2"))
        let editor = app.collectionViews["change-editor-form-2"]
        let subjects = editor.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", ui("元のファイル", "Original:")))
        let subject = visible(editor.textFields["change-editor-field-6"], navigation: ui("2行目", "Row 2"), scrollLabels: subjects)
        XCTAssertEqual(subject.value as? String, "架空保存前科目A")
        XCTAssertTrue(subject.isHittable && subject.isEnabled)
        tapForKeyboard { subject.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap() }
        subject.typeText("-EDIT\n")
        let edited = expectation(for: NSPredicate(format: "value == %@", "架空保存前科目A-EDIT"), evaluatedWith: subject)
        XCTAssertEqual(XCTWaiter.wait(for: [edited], timeout: 10), .completed)
        XCTAssertEqual(subject.value as? String, "架空保存前科目A-EDIT")
        back(to: ui("すべての行", "All Rows"))
        back(to: review)
        tapRowReviewApply(in: review)

        let alert = app.alerts[ui("個人修正を反映しますか？", "Apply Personal Edits?")]
        XCTAssertTrue(alert.waitForExistence(timeout: 15))
        alert.buttons[ui("反映する", "Apply")].tap()
        let message = ui("解析結果を保存できません。", "Unable to save the analysis result.")
        let warning = app.collectionViews.staticTexts.matching(identifier: "change-review-operation-warning").element
        XCTAssertTrue(warning.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertTrue(app.navigationBars[review].exists)
        XCTAssertEqual(warning.label, message)
        XCTAssertTrue(app.staticTexts[ui("前回の正常結果を表示中です。", "Showing the previous successful results.")].exists)
        captureWarningEvidence("change-review-save-failed", anchor: warning)

        tapRowReviewApply(in: review)
        XCTAssertTrue(alert.waitForExistence(timeout: 15), app.debugDescription)
        alert.buttons[ui("反映する", "Apply")].tap()
        XCTAssertTrue(app.navigationBars[review].waitForNonExistence(timeout: 30), app.debugDescription)
        screen(ui("時間割変更", "Timetable Changes"))
        XCTAssertTrue(visible(app.staticTexts[ui("変更後、架空保存前科目A-EDIT", "After, 架空保存前科目A-EDIT")], navigation: ui("時間割変更", "Timetable Changes")).exists)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label == %@", message)).firstMatch.exists)
    }

    func testUpdatedWeekdayExclusionsCarryOverAndResolveInGroups() {
        let detail = ui("時間割変更", "Timetable Changes"), review = ui("内容を確認・修正", "Review and Edit"), groupPage = ui("「日」だけの行", "Rows Containing Only “日”")
        let pending = app.staticTexts["change-pending-row-count"]
        let count = app.staticTexts["change-skipped-count"]
        let addedLesson = app.staticTexts[ui("変更後、架空追加科目B", "After, 架空追加科目B")]
        func openDetail() {
            tab(ui("設定", "Settings"))
            visible(app.buttons[ui("時間割ファイル", "Timetable Files")], navigation: ui("設定", "Settings")).tap()
            screen(ui("時間割ファイル", "Timetable Files"))
            visible(app.buttons[ui("時間割変更の詳細を見る", "View Timetable Changes Details")], navigation: ui("時間割ファイル", "Timetable Files")).tap()
            screen(detail)
        }
        func refresh() {
            let button = visible(app.buttons[ui("同じファイルを再取得", "Download Same File Again")], navigation: detail)
            XCTAssertTrue(button.isEnabled && button.isHittable)
            button.tap()
            let ready = expectation(for: NSPredicate { _, _ in button.exists && button.isEnabled }, evaluatedWith: button)
            XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 30), .completed)
        }
        func openReview() {
            visible(app.buttons[review], navigation: detail, searchEarlierRows: true).tap()
            screen(review)
        }
        func choose(_ selection: String) {
            let group = visible(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "change-group-weekdayOnly-3-")).element,
                                navigation: review)
            XCTAssertTrue(group.label.contains(groupPage), group.label)
            group.tap()
            screen(groupPage)
            let row = visible(app.buttons[selection], navigation: groupPage)
            XCTAssertTrue(row.isEnabled && row.isHittable)
            row.tap()
            let selected = expectation(for: NSPredicate { _, _ in row.isSelected }, evaluatedWith: row)
            XCTAssertEqual(XCTWaiter.wait(for: [selected], timeout: 15), .completed)
            let confirm = visible(app.buttons["change-confirm-carryover-exclusion"], navigation: groupPage, searchEarlierRows: true)
            XCTAssertTrue(confirm.isEnabled && confirm.isHittable)
            confirm.tap()
            screen(review)
        }
        func requirePending(_ rows: Int) {
            XCTAssertEqual(visible(pending, navigation: review, searchEarlierRows: true).label,
                           ui("あと\(rows)行の確認が必要です。", "\(rows) rows still need review."))
            XCTAssertFalse(app.navigationBars[review].buttons[ui("反映する", "Apply")].isEnabled)
        }

        openDetail()
        XCTAssertTrue(visible(count, navigation: detail).label.contains(ui("90行", "90 rows")))
        app.terminate()
        app.launchArguments.removeAll { $0 == "--reset-fixture" }
        app.launchArguments.append("--change-weekday-carryover-update")
        launchReady()
        app.launchArguments.removeAll { $0 == "--change-weekday-carryover-update" }
        openDetail()
        refresh()
        XCTAssertFalse(addedLesson.exists)
        openReview()
        requirePending(45)
        XCTAssertTrue(visible(app.buttons["change-edited-rows"], navigation: review).label.contains(ui("45行", "45 rows")))
        XCTAssertFalse(app.buttons["change-editor-row-49"].exists)
        choose("change-select-row-49")
        requirePending(44)
        tapToolbar(ui("閉じる", "Close"), bar: review)
        screen(detail)
        XCTAssertFalse(addedLesson.exists)
        openReview()
        requirePending(45)
        choose("change-select-all")
        XCTAssertFalse(pending.exists)
        tapToolbar(ui("反映する", "Apply"), bar: review)
        let confirm = app.alerts[ui("個人修正を反映しますか？", "Apply Personal Edits?")]
        XCTAssertTrue(confirm.waitForExistence(timeout: 15))
        confirm.buttons[ui("キャンセル", "Cancel")].tap()
        XCTAssertTrue(app.navigationBars[review].exists)
        tapToolbar(ui("反映する", "Apply"), bar: review)
        confirm.buttons[ui("反映する", "Apply")].tap()
        XCTAssertTrue(app.navigationBars[review].waitForNonExistence(timeout: 30), app.debugDescription)
        XCTAssertTrue(visible(count, navigation: detail, searchEarlierRows: true).label.contains(ui("90行", "90 rows")))
        XCTAssertTrue(visible(addedLesson, navigation: detail).exists)

        app.terminate()
        launchReady()
        openDetail()
        refresh()
        XCTAssertTrue(visible(count, navigation: detail, searchEarlierRows: true).label.contains(ui("90行", "90 rows")))
        XCTAssertTrue(visible(addedLesson, navigation: detail).exists)
        openReview()
        XCTAssertFalse(pending.exists)
        XCTAssertTrue(visible(app.buttons["change-edited-rows"], navigation: review).label.contains(ui("90行", "90 rows")))
    }

    private func assertRetainedChangeRows(stage: String) {
        let retainedIsVisible = visible(app.staticTexts[ui("変更後、架空科目C", "After, 架空科目C")]).exists
        XCTAssertTrue(retainedIsVisible)
        let excludedExists = app.staticTexts[ui("変更後、架空除外科目B", "After, 架空除外科目B")].exists
        XCTAssertFalse(excludedExists)
        print("RETAINED_CHANGE stage=\(stage) visible=\(retainedIsVisible) excluded=\(!excludedExists)")
    }

    private func tapRowReviewApply(in page: String) {
        let navigation = app.navigationBars[page]
        guard navigation.waitForExistence(timeout: 10) else {
            XCTFail("Row review navigation did not appear: " + page)
            return
        }
        let deadline = ProcessInfo.processInfo.systemUptime + 10
        let scale = UIScreen.main.scale
        let applyTitle = ui("反映する", "Apply")
        var observed: CGRect?
        var observation = "no navigation snapshot"
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard ProcessInfo.processInfo.systemUptime < deadline,
                  let bar = try? navigation.snapshot(), bar.elementType == .navigationBar,
                  bar.identifier == page || bar.label == page,
                  let nodes = self.snapshotNodes(in: bar) else { return false }
            let candidates = nodes.filter { $0.elementType == .button &&
                ($0.identifier == applyTitle || $0.label == applyTitle) }
            observation = "matching=\(candidates.count);bar=\(bar.frame)"
            if candidates.count > 1 { return true }
            guard let button = candidates.first else { return false }
            observation += ";button=\(button.frame);enabled=\(button.isEnabled)"
            guard button.isEnabled, ObservedScreenGeometry.contains(button.frame, in: bar.frame, scale: scale),
                  ProcessInfo.processInfo.systemUptime <= deadline else { return false }
            observed = button.frame
            return true
        }, object: nil)
        guard XCTWaiter.wait(for: [ready], timeout: 10) == .completed, let frame = observed else {
            XCTFail("Row review must expose one visible and enabled apply button: " + observation)
            return
        }
        let center = CGPoint(x: frame.midX, y: frame.midY)
        print("NATIVE_ROW_APPLY \(observation);contact=\(center)")
        do {
            try NativeTestContacts.send([.init(start: center, end: center, duration: 0.1, pauseAfterLift: 0)],
                                        named: "Apply reviewed timetable rows")
        } catch {
            XCTFail("Row apply contact failed: \(error)")
        }
    }

    func testChangeRowsRequireSelectionAndConfirmationAndPersistAfterRelaunch() {
        func openChanges() {
            tab(ui("設定", "Settings"))
            visible(app.buttons[ui("時間割ファイル", "Timetable Files")]).tap()
            screen(ui("時間割ファイル", "Timetable Files"))
            let detail = app.buttons[ui("時間割変更の詳細を見る", "View Timetable Changes Details")]
            XCTAssertTrue(detail.waitForExistence(timeout: 15), app.debugDescription)
            visible(detail).tap()
            screen(ui("時間割変更", "Timetable Changes"))
        }
        let review = ui("内容を確認・修正", "Review and Edit")
        func openReview(searchEarlierRows: Bool = false) {
            let action = visible(app.buttons[review], navigation: ui("時間割変更", "Timetable Changes"), searchEarlierRows: searchEarlierRows)
            XCTAssertTrue(action.isEnabled && action.isHittable, app.debugDescription)
            action.tap()
            screen(review)
            XCTAssertFalse(app.alerts["曜日を確認できないファイルです"].exists)
            XCTAssertEqual(app.alerts.count, 0, app.debugDescription)
        }
        func selectRows(_ identifier: String, on page: String) {
            let matches = app.collectionViews.buttons.matching(identifier: identifier)
            let control = visible(matches.element, navigation: page)
            guard let button = try? control.snapshot(), button.elementType == .button,
                  button.identifier == identifier, button.isEnabled, !button.isSelected,
                  ObservedScreenGeometry.usable(button.frame) else {
                XCTFail("Row selection must expose one visible, enabled and unselected button: " + identifier)
                return
            }
            let center = CGPoint(x: button.frame.midX, y: button.frame.midY)
            print("NATIVE_ROW_SELECTION id=\(identifier);button=\(button.frame);contact=\(center)")
            do {
                try NativeTestContacts.send([.init(start: center, end: center, duration: 0.1, pauseAfterLift: 0)],
                                            named: "Select one timetable change row control")
            } catch {
                XCTFail("Row selection contact failed: \(error)")
                return
            }
            let changed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                guard let current = try? control.snapshot(), current.identifier == identifier else { return false }
                return current.isSelected
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 15), .completed)
        }
        openChanges()
        openReview()
        XCTAssertTrue(visible(app.staticTexts[ui("修正は「反映する」を押すまで時間割に反映されません。", "Edits appear in the timetable after you tap Apply.")], navigation: review).exists)
        let apply = app.navigationBars[review].buttons[ui("反映する", "Apply")]
        XCTAssertTrue(apply.waitForExistence(timeout: 15), app.debugDescription)
        XCTAssertTrue(app.navigationBars[review].buttons[ui("閉じる", "Close")].exists)
        XCTAssertFalse(apply.isEnabled)
        func exclude(_ id: String, page: String, selection: String) {
            visible(app.buttons[id], navigation: review).tap()
            screen(page)
            if selection == "change-select-row-3" {
                let detail = visible(app.buttons["change-editor-row-3"], navigation: page)
                XCTAssertTrue(detail.label.contains(ui("元のファイルの曜日 月 → 補完後 火", "Original weekday: 月 → Calculated weekday: Tue")), detail.label)
                XCTAssertTrue(detail.label.contains(ui("要確認1項目", "1 item needs attention")), detail.label)
                captureWarningEvidence("change-review-weekday-unresolved", anchor: detail)
            }
            selectRows(selection, on: page)
            visible(app.buttons[ui("選んだ行を除外", "Exclude Selected Rows")], navigation: page, searchEarlierRows: true).tap()
            screen(review)
        }
        exclude("change-group-weekdayMismatch-3-3", page: ui("曜日を日付から補完", "Fill In Weekday from Date"), selection: "change-select-row-3")
        exclude("change-group-weekdayOnly-3-4", page: ui("「火」だけの行", "Rows Containing Only “火”"), selection: "change-select-row-4")
        let group = app.buttons["change-group-weekdayOnly-3-200"]
        XCTAssertTrue(visible(group, navigation: review).label.contains(ui("200〜300行目", "Rows 200–300")))
        exclude("change-group-weekdayOnly-3-200", page: ui("「土」だけの行", "Rows Containing Only “土”"), selection: "change-select-all")
        XCTAssertFalse(apply.isEnabled)
        let blankYear = ui("学年が空欄の変更", "Changes with a Blank Year")
        let groupValueField = "change-group-value"
        // The first correction must leave the other grade unresolved.
        for (row, value) in [(6, "1"), (7, "2")] {
            let gradeGroup = app.buttons["change-group-year-0-\(row)"]
            XCTAssertTrue(visible(gradeGroup, navigation: review).label.contains(row == 6 ? ui("2行", "2 rows") : ui("1行", "1 row")))
            gradeGroup.tap()
            screen(blankYear)
            selectRows("change-select-row-\(row)", on: blankYear)
            let input = visible(app.textFields[groupValueField], navigation: blankYear)
            tapForKeyboard { input.tap() }
            input.typeText(value + "\n")
            // Read the committed input from one snapshot after Return closes the keyboard.
            let deadline = ProcessInfo.processInfo.systemUptime + 10
            let entered = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                guard ProcessInfo.processInfo.systemUptime < deadline,
                      let root = try? self.app.snapshot(), let nodes = self.snapshotNodes(in: root) else { return false }
                let fields = nodes.filter { $0.elementType == .textField && $0.identifier == groupValueField }
                guard fields.count == 1 else { return false }
                return (fields[0].value as? String) == value && ProcessInfo.processInfo.systemUptime <= deadline
            }, object: nil)
            guard XCTWaiter.wait(for: [entered], timeout: 10) == .completed else {
                XCTFail("Row \(row) must show its exact grade in one native text field within 10 seconds")
                return
            }
            let applyGrade = visible(app.buttons[ui("選んだ行に入力", "Enter Value for Selected Rows")], navigation: blankYear, searchEarlierRows: true)
            XCTAssertTrue(applyGrade.exists && applyGrade.isEnabled && applyGrade.isHittable, app.debugDescription)
            applyGrade.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.1)
            screen(review)
        }
        tapRowReviewApply(in: review)
        let alert = app.alerts[ui("個人修正を反映しますか？", "Apply Personal Edits?")]
        XCTAssertTrue(alert.waitForExistence(timeout: 15))
        XCTAssertTrue(alert.staticTexts.containing(NSPredicate(format:"label CONTAINS %@",ui("200〜300行目", "Rows 200–300"))).firstMatch.exists)
        captureWarningEvidence("change-review-confirmation", anchor: alert, viewport: app.frame)
        alert.buttons[ui("キャンセル", "Cancel")].tap()
        XCTAssertTrue(app.navigationBars[review].exists)
        tapRowReviewApply(in: review)
        alert.buttons[ui("反映する", "Apply")].tap()
        let count = app.staticTexts["change-skipped-count"]
        func requireCompletedAnalysis() {
            let analysed = ui("解析済み", "Analyzed")
            var ambiguous = false
            let completed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                guard let root = try? self.app.snapshot(), let nodes = self.snapshotNodes(in: root) else { return false }
                let statuses = nodes.filter { $0.identifier == "change-analysis-status" }
                if statuses.count > 1 { ambiguous = true; return true }
                guard let status = statuses.first else { return false }
                return status.label.hasSuffix(analysed) || (status.value as? String) == analysed
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [completed], timeout: 15), .completed)
            XCTAssertFalse(ambiguous, "The change analysis status must be unique")
        }
        // Reaching the review action scrolled this lazy list, and returning keeps
        // that position. Bring the state rows back before reading the summary.
        let changesTitle = ui("時間割変更", "Timetable Changes")
        XCTAssertTrue(app.navigationBars[review].waitForNonExistence(timeout: 30), app.debugDescription)
        screen(changesTitle)
        let analysisStatus = app.collectionViews.descendants(matching: .any).matching(identifier: "change-analysis-status").element
        _ = visible(analysisStatus, navigation: changesTitle, searchEarlierRows: true,
                    matchingSnapshot: { $0.identifier == "change-analysis-status" })
        XCTAssertTrue(count.waitForExistence(timeout: 30), app.debugDescription)
        _ = visible(count, navigation: changesTitle)
        XCTAssertTrue(count.label.contains(ui("103行", "103 rows")), count.label)
        requireCompletedAnalysis()
        let ranges = app.staticTexts["change-skipped-rows"]
        XCTAssertTrue(ranges.waitForExistence(timeout:15))
        XCTAssertEqual(ranges.label,ui("除外した行：3〜4行目、200〜300行目", "Excluded rows: Rows 3–4, Rows 200–300"))
        captureWarningEvidence("change-review-saved", anchor: visible(ranges))
        assertRetainedChangeRows(stage: "after-apply")
        app.terminate()
        app.launchArguments.removeAll { $0 == "--reset-fixture" }
        launchReady()
        openChanges()
        XCTAssertTrue(count.waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertTrue(count.label.contains(ui("103行", "103 rows")), count.label)
        requireCompletedAnalysis()
        XCTAssertTrue(ranges.waitForExistence(timeout:15))
        XCTAssertEqual(ranges.label,ui("除外した行：3〜4行目、200〜300行目", "Excluded rows: Rows 3–4, Rows 200–300"))
        assertRetainedChangeRows(stage: "after-relaunch")

        func openEditedRows(searchEarlierRows: Bool = false) {
            openReview(searchEarlierRows: searchEarlierRows)
            visible(app.buttons["change-edited-rows"], navigation: review).tap()
            screen(ui("修正済み", "Edited"))
        }
        // The retention checks have scrolled past the actions into the saved rows.
        openEditedRows(searchEarlierRows: true)
        visible(app.buttons["change-saved-excluded"], navigation: ui("修正済み", "Edited")).tap()
        screen(ui("除外した行", "Excluded Rows"))
        visible(app.buttons["change-editor-row-3"], navigation: ui("除外した行", "Excluded Rows")).tap()
        screen(ui("3行目", "Row 3"))
        XCTAssertEqual(app.textFields["change-editor-field-0"].value as? String, "1")
        func assertSwitch(_ control: XCUIElement, now value: String) {
            let updated = expectation(for: NSPredicate(format: "value == %@", value), evaluatedWith: control)
            XCTAssertEqual(XCTWaiter.wait(for: [updated], timeout: 15), .completed, app.debugDescription)
        }
        func rowControl(_ element: XCUIElement, row: Int,
                        matchingSnapshot: ((any XCUIElementSnapshot) -> Bool)? = nil) -> XCUIElement {
            let form = app.collectionViews["change-editor-form-\(row)"]
            let labels = form.staticTexts.matching(NSPredicate(format: "label == %@ OR label BEGINSWITH %@", ui("元のファイルは空欄", "The original is blank."), ui("元のファイル　", "Original: ")))
            return visible(element, navigation: ui("\(row)行目", "Row \(row)"), scrollLabels: labels, matchingSnapshot: matchingSnapshot)
        }
        let originalDate = app.collectionViews.staticTexts[ui("元のファイル　2026年11月17日", "Original: 2026年11月17日")]
        XCTAssertTrue(rowControl(originalDate, row: 3).exists)
        let dateField = rowControl(app.textFields["change-editor-field-2"], row: 3)
        XCTAssertEqual(dateField.value as? String, ui("2026年11月17日", "2026-11-17"))
        let excluded = app.switches[ui("この行を除外", "Exclude This Row")]
        XCTAssertEqual(rowControl(excluded, row: 3).value as? String, "1")
        tapNativeSwitch(excluded, navigation: ui("3行目", "Row 3"), thumbDragDuration: 0.33)
        assertSwitch(excluded, now: "0")
        let derive = app.switches[ui("曜日を日付から補完", "Fill In Weekday from Date")]
        XCTAssertEqual(rowControl(derive, row: 3).value as? String, "0")
        tapNativeSwitch(derive, navigation: ui("3行目", "Row 3"), thumbDragDuration: 0.33)
        assertSwitch(derive, now: "1")
        back(to: ui("除外した行", "Excluded Rows"))

        // Row 4 was a weekday-only row, so its original grade really is blank.
        // Supply all required cells through the native form before restoring it.
        visible(app.buttons["change-editor-row-4"], navigation: ui("除外した行", "Excluded Rows")).tap()
        screen(ui("4行目", "Row 4"))
        func field(_ column: Int) -> XCUIElement {
            app.collectionViews.textFields["change-editor-field-\(column)"]
        }
        func enter(_ value: String, in column: Int) {
            let input = rowControl(field(column), row: 4)
            XCTAssertTrue(input.isEnabled && input.isHittable)
            tapForKeyboard { input.tap() }
            input.typeText(value + "\n")
            let typed = expectation(for: NSPredicate(format: "value == %@", column == 2 ? ui("2032年7月13日", "2032-07-13") : value), evaluatedWith: input)
            XCTAssertEqual(XCTWaiter.wait(for: [typed], timeout: 10), .completed)
        }
        let grade = rowControl(field(0), row: 4)
        XCTAssertEqual(grade.placeholderValue, ui("修正値", "Corrected Value"))
        let originalGrade = grade.value as? String ?? ""
        XCTAssertTrue(originalGrade.isEmpty || originalGrade == ui("修正値", "Corrected Value"), originalGrade)
        enter("2", in: 0)
        enter("ZZ", in: 1)
        enter("2032/7/13", in: 2)
        enter("BLANK-GRADE", in: 6)
        let exclusionTitle = ui("この行を除外", "Exclude This Row")
        let blankRowExcluded = app.switches[exclusionTitle]
        let exclusionSwitch: (any XCUIElementSnapshot) -> Bool = {
            $0.elementType == .switch && ($0.identifier == exclusionTitle || $0.label == exclusionTitle)
        }
        XCTAssertEqual(rowControl(blankRowExcluded, row: 4, matchingSnapshot: exclusionSwitch).value as? String, "1")
        tapNativeSwitch(blankRowExcluded, navigation: ui("4行目", "Row 4"), thumbDragDuration: 0.33, matchingSnapshot: exclusionSwitch)
        assertSwitch(blankRowExcluded, now: "0")
        back(to: ui("除外した行", "Excluded Rows"))
        back(to: ui("修正済み", "Edited"))
        back(to: review)
        tapRowReviewApply(in: review)
        alert.buttons[ui("反映する", "Apply")].tap()
        XCTAssertTrue(app.navigationBars[ui("内容を確認・修正", "Review and Edit")].waitForNonExistence(timeout: 30), app.debugDescription)
        XCTAssertTrue(visible(app.staticTexts[ui("変更後、架空除外科目B", "After, 架空除外科目B")]).exists)
        XCTAssertTrue(visible(app.staticTexts[ui("変更後、BLANK-GRADE", "After, BLANK-GRADE")], navigation: ui("時間割変更", "Timetable Changes")).exists)

        app.terminate()
        launchReady()
        openChanges()
        openEditedRows()
        visible(app.buttons["change-saved-derived"], navigation: ui("修正済み", "Edited")).tap()
        screen(ui("曜日を補完した行", "Rows with Filled-In Weekdays"))
        visible(app.buttons["change-editor-row-3"], navigation: ui("曜日を補完した行", "Rows with Filled-In Weekdays")).tap()
        screen(ui("3行目", "Row 3"))
        XCTAssertEqual(rowControl(derive, row: 3).value as? String, "1")
        XCTAssertEqual(rowControl(excluded, row: 3).value as? String, "0")
        back(to: ui("曜日を補完した行", "Rows with Filled-In Weekdays"))
        visible(app.buttons["change-editor-row-4"], navigation: ui("曜日を補完した行", "Rows with Filled-In Weekdays")).tap()
        screen(ui("4行目", "Row 4"))
        XCTAssertEqual(rowControl(field(0), row: 4).value as? String, "2")
    }
}
