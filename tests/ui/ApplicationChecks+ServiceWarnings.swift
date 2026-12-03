import XCTest
import UIKit

extension ApplicationChecks {
    func testTimetableTimesRevisionFailureKeepsSavedTimes() {
        openWarningStatus()
        let times = app.buttons["status-times"]
        requireWarningLabel(times, includes: ["要確認", "前回取得したデータは保持しています。"], on: "ステータス")
        tapWarningControl(times, on: "ステータス")
        screen("授業時刻")

        let warning = app.collectionViews.staticTexts["授業時刻の更新を確認できませんでした。"]
        _ = visible(warning, navigation: "授業時刻")
        captureWarningEvidence("data-times-revision-failure", anchor: warning)
        _ = heading("最終取得")
        _ = heading("件数")
        let savedTime = app.collectionViews.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "08:00〜08:40")).firstMatch
        captureWarningEvidence("data-times-revision-failure-retains-saved-time",
                               anchor: visible(savedTime, navigation: "授業時刻"))
    }

    func testSchoolEventsFirstFetchFailureAndRecovery() {
        openWarningEvents()
        _ = visible(app.collectionViews.staticTexts["未取得"], navigation: "学校行事")
        let fetch = app.buttons["学校行事を取得"]
        tapWarningControl(fetch, on: "学校行事")

        let warning = showEventWarning(
            "学校行事を取得できませんでした。通信状態を確認して再試行してください。",
            action: fetch)
        captureWarningEvidence("events-fetch-first-failed", anchor: warning)
        tapWarningControl(fetch, on: "学校行事", searchEarlierRows: true)
        _ = visible(app.collectionViews.staticTexts["取得済み"], navigation: "学校行事", searchEarlierRows: true)
        XCTAssertFalse(warning.exists)
        captureWarningEvidence("events-first-fetch-recovered", anchor: verifySavedWarningEvent("架空再取得行事B"))
    }

    func testSchoolEventsCachedFetchFailurePreservesResult() {
        openWarningEvents()
        let update = app.buttons["学校行事を更新"]
        tapWarningControl(update, on: "学校行事")
        let warning = showEventWarning(
            "学校行事を取得できませんでした。通信状態を確認して再試行してください。保存済みの結果は保持しています。",
            action: update)
        captureWarningEvidence("events-fetch-failed-cached", anchor: warning)
        captureWarningEvidence("events-failed-refresh-retains-saved-result",
                               anchor: verifySavedWarningEvent("架空保存済み行事A"))
    }

    func testSchoolEventsCancellationKeepsRetryAvailable() {
        openWarningEvents()
        let update = app.buttons["学校行事を更新"]
        tapWarningControl(update, on: "学校行事")
        let loading = app.collectionViews.staticTexts["学校行事を取得中⋯"]
        _ = visible(loading, navigation: "学校行事")
        tapWarningControl(app.buttons["中止"], on: "学校行事")
        XCTAssertTrue(loading.waitForNonExistence(timeout: 10))
        let cancellation = showEventWarning(
            "学校行事の取得を中止しました。保存済みの結果は保持しています。",
            action: update)
        captureWarningEvidence("events-fetch-cancelled", anchor: cancellation)
        tapWarningControl(update, on: "学校行事", searchEarlierRows: true)
        XCTAssertTrue(cancellation.waitForNonExistence(timeout: 10))
        requireWarningControlEnabled(update)
        captureWarningEvidence("events-cancelled-fetch-recovered", anchor: verifySavedWarningEvent("架空保存済み行事A"))
    }

    func testSchoolEventsSaveFailureAllowsRetry() {
        openWarningEvents()
        let fetch = app.buttons["学校行事を取得"]
        tapWarningControl(fetch, on: "学校行事")
        let warning = showEventWarning(
            "学校行事を保存できませんでした。端末の空き容量を確認して再試行してください。",
            action: fetch)
        captureWarningEvidence("events-cache-save-failed", anchor: warning)
        tapWarningControl(fetch, on: "学校行事", searchEarlierRows: true)
        _ = visible(app.collectionViews.staticTexts["取得済み"], navigation: "学校行事", searchEarlierRows: true)
        XCTAssertFalse(warning.exists)
        captureWarningEvidence("events-cache-save-recovered", anchor: verifySavedWarningEvent("架空再取得行事B"))
    }

    func testSchoolEventsSourceUnverifiedPreservesResult() {
        let text = "学校行事の更新確認がしばらくできていません。保存済みの行事を表示しています。"
        let warning = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", text)).firstMatch
        _ = visible(warning, navigation: "たくポケ")
        captureWarningEvidence("events-source-unverified", anchor: warning)

        openWarningEvents()
        let failedSource = app.collectionViews.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "元PDFの状態を確認できません。")).firstMatch
        captureWarningEvidence("events-settings-source-unverified", anchor: visible(failedSource, navigation: "学校行事"))
        verifySavedWarningEvent("架空保存済み行事A")
    }

    func testStatusShowsDeviceNetworkAndStorageFailures() {
        openWarningStatus()
        let network = warningStatusRow("status-device-network")
        requireWarningLabel(network, includes: ["ネットワーク接続なし", "端末の接続状況です。"], on: "ステータス",
                            missingRowScrollFraction: 0.4)
        captureWarningEvidence("status-device-network-unavailable", anchor: network)

        let storage = warningStatusRow("status-device-storage")
        requireWarningLabel(storage, includes: ["ローカル保存データ", "保存データを読み込めません"], on: "ステータス",
                            missingRowScrollFraction: 0.4)
        captureWarningEvidence("status-device-storage-unavailable", anchor: storage)
    }

    func testStatusShowsExpiredFunctionWithFreshSibling() {
        openWarningService()
        let stale = warningStatusRow("status-functional-events")
        requireWarningLabel(stale, includes: ["行事配信", "未確認", "最終確認"], on: "たくポケAPI")
        let fresh = warningStatusRow("status-functional-links")
        requireWarningLabel(fresh, includes: ["リンク集", "利用可能", "最終確認"], on: "たくポケAPI")
        let viewport = bodyViewport(navigation: "たくポケAPI")
        XCTAssertTrue(contained(stale, in: viewport))
        XCTAssertLessThanOrEqual(stale.frame.maxY, fresh.frame.minY)
        captureWarningEvidence("status-functional-stale", anchor: stale, viewport: viewport)
    }

    func testStatusShowsActiveAndResolvedIncidents() {
        openWarningService()
        let active = warningStatusRow("status-incident-fictional-active")
        requireWarningLabel(active, includes: ["架空障害A", "停止中"], on: "たくポケAPI")
        let resolved = warningStatusRow("status-incident-fictional-resolved")
        requireWarningLabel(resolved, includes: ["架空障害B", "解決済み"], on: "たくポケAPI")
        let viewport = bodyViewport(navigation: "たくポケAPI")
        XCTAssertTrue(contained(active, in: viewport))
        XCTAssertLessThanOrEqual(active.frame.maxY, resolved.frame.minY)
        captureWarningEvidence("status-incidents-active-and-resolved", anchor: resolved, viewport: viewport)

        tapWarningControl(resolved, on: "たくポケAPI")
        captureWarningEvidence("status-resolved-incident-details",
                               anchor: visible(app.collectionViews.staticTexts["架空障害Bの復旧を確認しました。"],
                                               navigation: "たくポケAPI"))
    }

    func testStatusMonitoringFailureRetainsPreviousResult() {
        openWarningStatus()
        let service = app.buttons["status-service-9028864"]
        requireWarningLabel(service, includes: ["正常稼働"], on: "ステータス")
        requireWarningControlEnabled(app.navigationBars["ステータス"].buttons["稼働・配信状況を更新"])
        openWarningService(fromStatus: true)

        let current = warningStatusRow("status-monitor-current")
        requireWarningLabel(current, includes: ["現在の状況は未確認", "前回取得した情報を詳細で確認できます。"], on: "たくポケAPI")
        let failure = app.collectionViews.staticTexts["情報を更新できませんでした。現在の状況は未確認です。"]
        _ = visible(failure, navigation: "たくポケAPI")
        let retained = app.collectionViews.staticTexts["以下は前回取得した情報です。現在の状態とは異なる場合があります。"]
        _ = visible(retained, navigation: "たくポケAPI")
        _ = heading("公開ページの稼働率")
        XCTAssertTrue(contained(retained, in: bodyViewport(navigation: "たくポケAPI")))
        captureWarningEvidence("status-monitoring-failed-previous", anchor: retained)

        requireWarningControlEnabled(app.navigationBars["たくポケAPI"].buttons["稼働状況を更新"])
        tapToolbar("稼働状況を更新", bar: "たくポケAPI")
        _ = visible(current, navigation: "たくポケAPI", searchEarlierRows: true)
        requireWarningLabel(current, includes: ["正常稼働"], on: "たくポケAPI")
        XCTAssertFalse(failure.exists)
        captureWarningEvidence("status-monitoring-revalidated", anchor: current)
    }

    func testStatusShowsPublisherUpdateWaiting() {
        openWarningStatus()
        let row = app.buttons["status-events"]
        let warning = "学校の元PDFと採用原本に差異があり、配信元の更新待ちです。"
        requireWarningLabel(row, includes: ["学校行事", "更新待ち", warning], on: "ステータス")
        captureWarningEvidence("status-publisher-update-waiting", anchor: row)
        tapWarningControl(row, on: "ステータス")
        screen("学校行事")
        captureWarningEvidence("events-publisher-update-waiting",
                               anchor: visible(app.collectionViews.staticTexts[warning], navigation: "学校行事"))
        verifySavedWarningEvent("架空保存済み行事A")
    }

    private func openWarningStatus() {
        tab("設定")
        tapWarningControl(app.buttons["settings-status"], on: "設定")
        screen("ステータス")
    }

    private func openWarningService(fromStatus: Bool = false) {
        if !fromStatus { openWarningStatus() }
        tapWarningControl(app.buttons["status-service-9028864"], on: "ステータス")
        screen("たくポケAPI")
    }

    private func openWarningEvents() {
        tab("設定")
        tapSchoolEventsInSettings()
        screen("学校行事")
    }

    private func warningStatusRow(_ identifier: String) -> XCUIElement {
        app.collectionViews.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func requireWarningLabel(_ row: XCUIElement, includes texts: [String], on page: String,
                                     missingRowScrollFraction: CGFloat = 0.25) {
        _ = visible(row, navigation: page, missingRowScrollFraction: missingRowScrollFraction)
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in
                guard row.exists else { return false }
                let text = row.label
                return texts.allSatisfy { text.contains($0) }
            }, object: row)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed,
                       "Expected rendered row on \(page) to include \(texts)")
        XCTAssertTrue(contained(row, in: bodyViewport(navigation: page)))
    }

    private func requireWarningControlEnabled(_ control: XCUIElement) {
        let ready = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in control.exists && control.isEnabled }, object: control)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
    }

    private func tapWarningControl(_ control: XCUIElement, on page: String, searchEarlierRows: Bool = false) {
        _ = visible(control, navigation: page, searchEarlierRows: searchEarlierRows)
        requireWarningControlEnabled(control)
        XCTAssertTrue(contained(control, in: bodyViewport(navigation: page)) && control.isHittable)
        control.tap()
    }

    private func showEventWarning(_ message: String, action: XCUIElement) -> XCUIElement {
        let warning = app.collectionViews.staticTexts[message]
        _ = visible(warning, navigation: "学校行事")
        requireWarningControlEnabled(action)
        let viewport = bodyViewport(navigation: "学校行事")
        XCTAssertTrue(contained(action, in: viewport) && action.isHittable)
        XCTAssertLessThanOrEqual(action.frame.maxY, warning.frame.minY)
        XCTAssertGreaterThan(warning.frame.width, viewport.width / 2)
        return warning
    }

    @discardableResult
    private func verifySavedWarningEvent(_ title: String) -> XCUIElement {
        let detail = app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", "年度の学校行事の詳細を見る")).firstMatch
        tapWarningControl(detail, on: "学校行事", searchEarlierRows: true)
        // Both the list and its destination have the same navigation title.
        return visible(app.collectionViews.staticTexts[title], navigation: "学校行事")
    }
}
