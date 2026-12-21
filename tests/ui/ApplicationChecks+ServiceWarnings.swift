import XCTest
import UIKit

extension ApplicationChecks {
    private var statusPage: String { ui("ステータス", "Status") }
    private var servicePage: String { ui("たくポケAPI", "Takupoke API") }
    private var eventsPage: String { ui("学校行事", "School Events") }

    func testTimetableTimesRevisionFailureKeepsSavedTimes() {
        openWarningStatus()
        let times = app.buttons["status-times"]
        // The status row shows the state only; the cause is on the item's own screen (#257).
        requireWarningLabel(times, includes: [ui("要確認", "Needs Attention")], on: statusPage)
        XCTAssertFalse(times.label.contains(ui("前回取得したデータは保持しています。", "The previously downloaded data is still available.")), times.label)
        tapWarningControl(times, on: statusPage)
        screen(ui("授業時刻", "Lesson Times"))

        let warning = app.collectionViews.staticTexts[ui("授業時刻の更新を確認できませんでした。", "Unable to check for updates to the lesson times.")]
        _ = visible(warning, navigation: ui("授業時刻", "Lesson Times"))
        captureWarningEvidence("data-times-revision-failure", anchor: warning)
        _ = heading(ui("最終取得", "Last Download"))
        _ = heading(ui("件数", "Count"))
        let savedTime = app.collectionViews.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", ui("08:00〜08:40", "08:00–08:40"))).firstMatch
        captureWarningEvidence("data-times-revision-failure-retains-saved-time",
                               anchor: visible(savedTime, navigation: ui("授業時刻", "Lesson Times")))
    }

    func testSchoolEventsFirstFetchFailureAndRecovery() {
        openWarningEvents()
        _ = visible(app.collectionViews.staticTexts[ui("未取得", "Not Downloaded")], navigation: eventsPage)
        let fetch = app.buttons[ui("学校行事を取得", "Download School Events")]
        tapWarningControl(fetch, on: eventsPage)

        let warning = showEventWarning(
            ui("学校行事を取得できませんでした。通信状態を確認して再試行してください。", "Unable to download School Events. Check your connection and retry."),
            action: fetch)
        captureWarningEvidence("events-fetch-first-failed", anchor: warning)
        tapWarningControl(fetch, on: eventsPage, searchEarlierRows: true)
        _ = visible(app.collectionViews.staticTexts[ui("更新状況、取得済み", "Update Status, Downloaded")], navigation: eventsPage, searchEarlierRows: true)
        XCTAssertFalse(warning.exists)
        captureWarningEvidence("events-first-fetch-recovered", anchor: verifySavedWarningEvent("架空再取得行事B"))
    }

    func testSchoolEventsCachedFetchFailurePreservesResult() {
        openWarningEvents()
        let update = app.buttons[ui("学校行事の更新を確認", "Check School Events for Updates")]
        tapWarningControl(update, on: eventsPage)
        let warning = showEventWarning(
            ui("学校行事を取得できませんでした。通信状態を確認して再試行してください。", "Unable to download School Events. Check your connection and retry."),
            action: update)
        captureWarningEvidence("events-fetch-failed-cached", anchor: warning)
        captureWarningEvidence("events-failed-refresh-retains-saved-result",
                               anchor: verifySavedWarningEvent("架空保存済み行事A"))
    }

    func testSchoolEventsCancellationKeepsRetryAvailable() {
        openWarningEvents()
        let update = app.buttons[ui("学校行事の更新を確認", "Check School Events for Updates")]
        tapWarningControl(update, on: eventsPage)
        let loading = app.collectionViews.staticTexts[ui("学校行事を取得中⋯", "Downloading School Events…")]
        XCTAssertTrue(loading.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(update.exists && !update.isEnabled, app.debugDescription)
        let inProgress = visible(loading, navigation: eventsPage)
        captureWarningEvidence("events-fetch-in-progress", anchor: inProgress)
        tapWarningControl(app.buttons[ui("中止", "Stop")], on: eventsPage)
        XCTAssertTrue(loading.waitForNonExistence(timeout: 10))
        let cancellation = showEventWarning(
            ui("学校行事の取得を中止しました。", "The School Events download was canceled."),
            action: update)
        captureWarningEvidence("events-fetch-cancelled", anchor: cancellation)
        tapWarningControl(update, on: eventsPage, searchEarlierRows: true)
        XCTAssertTrue(cancellation.waitForNonExistence(timeout: 10))
        requireWarningControlEnabled(update)
        captureWarningEvidence("events-cancelled-fetch-recovered", anchor: verifySavedWarningEvent("架空保存済み行事A"))
    }

    func testSchoolEventsSaveFailureAllowsRetry() {
        openWarningEvents()
        let fetch = app.buttons[ui("学校行事を取得", "Download School Events")]
        tapWarningControl(fetch, on: eventsPage)
        let warning = showEventWarning(
            ui("学校行事を保存できませんでした。端末の空き容量を確認して再試行してください。", "Unable to save School Events. Check the available storage on your device and retry."),
            action: fetch)
        captureWarningEvidence("events-cache-save-failed", anchor: warning)
        tapWarningControl(fetch, on: eventsPage, searchEarlierRows: true)
        _ = visible(app.collectionViews.staticTexts[ui("更新状況、取得済み", "Update Status, Downloaded")], navigation: eventsPage, searchEarlierRows: true)
        XCTAssertFalse(warning.exists)
        captureWarningEvidence("events-cache-save-recovered", anchor: verifySavedWarningEvent("架空再取得行事B"))
    }

    func testSchoolEventsSourceUnverifiedPreservesResult() {
        let text = ui("学校行事の更新確認がしばらくできていません。保存済みの行事を表示しています。", "School Events have not been checked for updates in a while. The saved events are displayed.")
        let warning = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", text)).firstMatch
        _ = visible(warning, navigation: ui("たくポケ", "Takupoke"))
        captureWarningEvidence("events-source-unverified", anchor: warning)

        // #257: the School Events screen shows only the update status and the last check; the source
        // comparison result is on the status screen's School Events detail.
        openWarningStatus()
        tapWarningControl(app.buttons["status-events"], on: statusPage)
        let detailPage = ui("学校行事の確認状況", "School Events Check Status")
        screen(detailPage)
        let failedSource = app.collectionViews.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", ui("元PDFの状態を確認できません。", "Unable to check the status of the original PDF."))).firstMatch
        captureWarningEvidence("events-settings-source-unverified", anchor: visible(failedSource, navigation: detailPage))
        tapWarningControl(app.buttons[ui("学校行事を開く", "Open School Events")], on: detailPage)
        screen(eventsPage)
        verifySavedWarningEvent("架空保存済み行事A")
    }

    func testStatusShowsDeviceNetworkAndStorageFailures() {
        openWarningStatus()
        let network = warningStatusRow("status-device-network")
        requireWarningLabel(network, includes: [ui("ネットワーク接続なし", "Network Disconnected"), ui("端末の接続状況です。", "This is the device’s connection status.")], on: statusPage,
                            missingRowScrollFraction: 0.4)
        captureWarningEvidence("status-device-network-unavailable", anchor: network)

        let storage = warningStatusRow("status-device-storage")
        requireWarningLabel(storage, includes: [ui("ローカル保存データ", "Locally Saved Data"), ui("保存データを読み込めません", "Unable to Load Saved Data")], on: statusPage,
                            missingRowScrollFraction: 0.4)
        captureWarningEvidence("status-device-storage-unavailable", anchor: storage)
    }

    func testStatusShowsExpiredFunctionWithFreshSibling() {
        openWarningService()
        let stale = warningStatusRow("status-functional-events")
        requireWarningLabel(stale, includes: [ui("行事配信", "School Events Distribution"), ui("未確認", "Not Checked"), ui("最終確認", "Last Checked")], on: servicePage)
        let fresh = warningStatusRow("status-functional-links")
        requireWarningLabel(fresh, includes: [ui("リンク集", "Links"), ui("利用可能", "Available"), ui("最終確認", "Last Checked")], on: servicePage)
        let viewport = bodyViewport(navigation: servicePage)
        XCTAssertTrue(contained(stale, in: viewport))
        XCTAssertLessThanOrEqual(stale.frame.maxY, fresh.frame.minY)
        captureWarningEvidence("status-functional-stale", anchor: stale, viewport: viewport)
    }

    func testStatusShowsActiveAndResolvedIncidents() {
        openWarningService()
        let active = warningStatusRow("status-incident-fictional-active")
        requireWarningLabel(active, includes: ["架空障害A", ui("停止中", "Outage")], on: servicePage)
        let resolved = warningStatusRow("status-incident-fictional-resolved")
        requireWarningLabel(resolved, includes: ["架空障害B", ui("解決済み", "Resolved")], on: servicePage)
        let viewport = bodyViewport(navigation: servicePage)
        XCTAssertTrue(contained(active, in: viewport))
        XCTAssertLessThanOrEqual(active.frame.maxY, resolved.frame.minY)
        captureWarningEvidence("status-incidents-active-and-resolved", anchor: resolved, viewport: viewport)

        tapWarningControl(resolved, on: servicePage)
        captureWarningEvidence("status-resolved-incident-details",
                               anchor: visible(app.collectionViews.staticTexts["架空障害Bの復旧を確認しました。"],
                                               navigation: servicePage))
    }

    func testStatusMonitoringFailureRetainsPreviousResult() {
        openWarningStatus()
        let service = app.buttons["status-service-9028864"]
        requireWarningLabel(service, includes: [ui("正常稼働", "Operational")], on: statusPage)
        // The check sits in the list's first section (#237); reading the service row scrolled past it.
        requireWarningControlEnabled(visible(app.buttons["status-check"], navigation: statusPage, searchEarlierRows: true))
        openWarningService(fromStatus: true)

        let current = warningStatusRow("status-monitor-current")
        requireWarningLabel(current, includes: [ui("現在の状況は未確認", "Current Status Not Checked"), ui("前回取得した情報を詳細で確認できます。", "Details show the last available information.")], on: servicePage)
        let failure = app.collectionViews.staticTexts[ui("情報を更新できませんでした。現在の状況は未確認です。", "Unable to update the information. The current status is unchecked.")]
        _ = visible(failure, navigation: servicePage)
        let retained = app.collectionViews.staticTexts[ui("以下は前回取得した情報です。現在の状態とは異なる場合があります。", "This is the last downloaded information. The current status may differ.")]
        _ = visible(retained, navigation: servicePage)
        _ = heading(ui("公開ページの稼働率", "Public Page Uptime"))
        XCTAssertTrue(contained(retained, in: bodyViewport(navigation: servicePage)))
        captureWarningEvidence("status-monitoring-failed-previous", anchor: retained)

        requireWarningControlEnabled(app.navigationBars[servicePage].buttons[ui("稼働状況を更新", "Update Service Status")])
        tapToolbar(ui("稼働状況を更新", "Update Service Status"), bar: servicePage)
        _ = visible(current, navigation: servicePage, searchEarlierRows: true)
        requireWarningLabel(current, includes: [ui("正常稼働", "Operational")], on: servicePage)
        XCTAssertFalse(failure.exists)
        captureWarningEvidence("status-monitoring-revalidated", anchor: current)
    }

    func testStatusShowsPublisherUpdateWaiting() {
        openWarningStatus()
        let row = app.buttons["status-events"]
        let warning = ui("学校の元PDFと配信データに差異があるため、配信元の更新待ちです。", "The school's original PDF differs from the distributed data, so an update from the data provider is pending.")
        requireWarningLabel(row, includes: [eventsPage, ui("更新待ち", "Awaiting Update")], on: statusPage)
        XCTAssertFalse(row.label.contains(warning), row.label)
        captureWarningEvidence("status-publisher-update-waiting", anchor: row)
        tapWarningControl(row, on: statusPage)
        let detailPage = ui("学校行事の確認状況", "School Events Check Status")
        screen(detailPage)
        // The detail screen shows the waiting message once, in its status row (combined with the title).
        let detailRow = warningStatusRow("status-events-detail")
        requireWarningLabel(detailRow, includes: [warning], on: detailPage)
        captureWarningEvidence("status-events-detail-update-waiting", anchor: detailRow)
        // StatusRow combines its texts into one element, so find each row by identifier and check its label.
        requireWarningLabel(warningStatusRow("status-events-review"),
                            includes: [ui("行事の内容レビュー", "School Event Review")], on: detailPage)
        requireWarningLabel(warningStatusRow("status-events-revision"),
                            includes: [ui("端末に保存した行事", "School Events on This Device")], on: detailPage)
        let open = app.buttons[ui("学校行事を開く", "Open School Events")]
        tapWarningControl(open, on: detailPage)
        screen(eventsPage)
        captureWarningEvidence("events-publisher-update-waiting",
                               anchor: visible(app.collectionViews.staticTexts[warning], navigation: eventsPage))
        verifySavedWarningEvent("架空保存済み行事A")
    }

    private func openWarningStatus() {
        tab(ui("設定", "Settings"))
        tapWarningControl(app.buttons["settings-status"], on: ui("設定", "Settings"))
        screen(statusPage)
    }

    private func openWarningService(fromStatus: Bool = false) {
        if !fromStatus { openWarningStatus() }
        tapWarningControl(app.buttons["status-service-9028864"], on: statusPage)
        screen(servicePage)
    }

    private func openWarningEvents() {
        tab(ui("設定", "Settings"))
        tapSchoolEventsInSettings()
        screen(eventsPage)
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
        _ = visible(warning, navigation: eventsPage)
        requireWarningControlEnabled(action)
        let viewport = bodyViewport(navigation: eventsPage)
        XCTAssertTrue(contained(action, in: viewport) && action.isHittable)
        XCTAssertTrue(ObservedScreenGeometry.isAbove(action.frame, warning.frame, scale: UIScreen.main.scale))
        XCTAssertGreaterThan(warning.frame.width, viewport.width / 2)
        return warning
    }

    @discardableResult
    private func verifySavedWarningEvent(_ title: String) -> XCUIElement {
        let format = ui("label ENDSWITH %@", "label BEGINSWITH %@")
        let label = ui("年度の学校行事の詳細を見る", "View School Events Details for ")
        let detail = app.buttons.matching(NSPredicate(format: format, label)).firstMatch
        tapWarningControl(detail, on: eventsPage, searchEarlierRows: true)
        // Both the list and its destination have the same navigation title.
        return visible(app.collectionViews.staticTexts[title], navigation: eventsPage)
    }
}
