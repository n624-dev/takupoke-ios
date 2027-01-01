import XCTest
import UIKit
import CryptoKit

// BEGIN PURE LOOPBACK BROWSER FIXTURE
import Foundation
import Dispatch
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Owns only a loopback listener and fixed fictional HTTP responses. Its
/// lifetime spans the test's real app relaunch, not a single app process.
final class LoopbackBrowserFixture: @unchecked Sendable {
    static let pageText = "架空リンクAの検証ページ"
    private let descriptor: Int32
    private let source: DispatchSourceRead
    private let queue = DispatchQueue(label: "takupoke.fictional-browser")
    private let connections = DispatchQueue(label: "takupoke.fictional-browser.clients", attributes: .concurrent)
    private let slots = DispatchSemaphore(value: 8)
    private let countLock = NSLock()
    private var served = 0
    let url: URL
    /// The page is never cached, so a browser that was closed and presented again asks for it again.
    var pageRequests: Int {
        countLock.lock()
        defer { countLock.unlock() }
        return served
    }

    init() throws {
        #if canImport(Darwin)
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        #else
        let fd = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
        #endif
        guard fd >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        var transferred = false
        defer { if !transferred { close(fd) } }
        var address = sockaddr_in()
        #if canImport(Darwin)
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        #endif
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        address.sin_port = 0
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bound == 0, listen(fd, 8) == 0,
              fcntl(fd, F_SETFL, O_NONBLOCK) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let named = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(fd, $0, &length) }
        }
        guard named == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        descriptor = fd
        url = URL(string: "http://127.0.0.1:\(UInt16(bigEndian: address.sin_port))/fictional-link")!
        source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: queue)
        source.setEventHandler { [weak self] in self?.servePending() }
        source.setCancelHandler {
            close(fd)
            FileHandle.standardError.write(Data("BROWSER_FIXTURE listener-closed\n".utf8))
        }
        source.resume()
        transferred = true
    }
    func stop() { source.cancel() }
    deinit { stop() }

    private func servePending() {
        while !source.isCancelled {
            let client = accept(descriptor, nil, nil)
            if client < 0 {
                if errno == EINTR { continue }
                return
            }
            let deadline = ProcessInfo.processInfo.systemUptime + 2
            guard slots.wait(timeout: .now()) == .success else {
                close(client)
                continue
            }
            FileHandle.standardError.write(Data("BROWSER_FIXTURE accepted;fd=\(client);time=\(Date().timeIntervalSince1970)\n".utf8))
            connections.async { [self] in
                defer { slots.signal() }
                respond(client, until: deadline)
            }
        }
    }
    private func respond(_ client: Int32, until deadline: TimeInterval) {
        defer { close(client) }
        let flags = fcntl(client, F_GETFL, 0)
        guard flags >= 0, fcntl(client, F_SETFL, flags | O_NONBLOCK) == 0 else { return }
        #if canImport(Darwin)
        var noSignal: Int32 = 1
        guard setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &noSignal, socklen_t(MemoryLayout<Int32>.size)) == 0 else { return }
        let sendFlags: Int32 = 0
        #else
        let sendFlags = Int32(MSG_NOSIGNAL)
        #endif
        var request = Data(), buffer = [UInt8](repeating: 0, count: 1024)
        while request.range(of: Data([13, 10, 13, 10])) == nil {
            guard wait(client, events: Int16(POLLIN), until: deadline) else { return }
            let count = recv(client, &buffer, buffer.count, 0)
            if count < 0 && (errno == EINTR || errno == EAGAIN) { continue }
            guard count > 0, request.count + count <= 8192 else { return }
            request.append(contentsOf: buffer.prefix(count))
        }
        FileHandle.standardError.write(Data("BROWSER_FIXTURE request-read;fd=\(client);time=\(Date().timeIntervalSince1970)\n".utf8))
        let first = String(decoding: request.prefix { $0 != 10 }, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ")
        let method = first.first.map(String.init) ?? ""
        let found = first.count == 3 && method == "GET" && first[1] == "/fictional-link"
        let status = found ? "200 OK" : method == "GET" ? "404 Not Found" : "405 Method Not Allowed"
        let html = found ? "<!doctype html><html lang='ja'><head><meta name='viewport' content='width=device-width,initial-scale=1'><title>架空ブラウザ</title></head><body><p>\(Self.pageText)</p></body></html>" : "Not available"
        let body = Data(html.utf8)
        var response = Data("HTTP/1.1 \(status)\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: \(body.count)\r\nConnection: close\r\nCache-Control: no-store\r\n\r\n".utf8)
        response.append(body)
        var offset = 0
        while offset < response.count {
            guard wait(client, events: Int16(POLLOUT), until: deadline) else { return }
            let sent = response.withUnsafeBytes {
                send(client, $0.baseAddress!.advanced(by: offset), response.count - offset, sendFlags)
            }
            if sent < 0 && (errno == EINTR || errno == EAGAIN) { continue }
            guard sent > 0 else { return }
            offset += sent
        }
        // Only a complete response counts, so a request repeated after a broken connection does not.
        if found {
            countLock.lock()
            served += 1
            countLock.unlock()
        }
        FileHandle.standardError.write(Data("BROWSER_FIXTURE response=\(status);bytes=\(body.count);fd=\(client);time=\(Date().timeIntervalSince1970)\n".utf8))
        _ = shutdown(client, Int32(SHUT_WR))
    }
    private func wait(_ client: Int32, events: Int16, until deadline: TimeInterval) -> Bool {
        while !source.isCancelled {
            let remaining = deadline - ProcessInfo.processInfo.systemUptime
            guard remaining > 0 else { return false }
            var descriptor = pollfd(fd: client, events: events, revents: 0)
            let result = poll(&descriptor, 1, Int32(ceil(remaining * 1000)))
            if result < 0 && errno == EINTR { continue }
            return result > 0 && descriptor.revents & events != 0
        }
        return false
    }
}
// END PURE LOOPBACK BROWSER FIXTURE

extension ApplicationChecks {
    func testRetentionMarkerRecoversAutomaticallyAndPreservesOriginals() {
        let notice = app.alerts[ui("保存期間の復旧", "Restore Saved Period")]
        XCTAssertTrue(notice.waitForExistence(timeout: 45), app.debugDescription)
        XCTAssertTrue(notice.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", ui("資料は端末に保全", "are kept on this device."))).firstMatch.exists)
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(contained(notice, in: app.frame))
        let recoveryLabel = notice.label
        let recoveryScreenshot = app.screenshot()
        notice.buttons[ui("閉じる", "Close")].tap()
        XCTAssertTrue(notice.waitForNonExistence(timeout: 10), "The recovery completion alert must close")
        confirmNativeLocale(in: app)
        saveWarningEvidence("retention-recovered-dialog", screenshot: recoveryScreenshot, label: recoveryLabel)
        XCTAssertTrue(app.tabBars.buttons[ui("ホーム", "Home")].exists)
        let proof = app.staticTexts["fixture-retention-proof"]
        let preserved = expectation(for: NSPredicate(format: "label == %@", "marker=1;old=0;prefs=1;public=1;original=1;archive=1"),
                                    evaluatedWith: proof)
        XCTAssertEqual(XCTWaiter.wait(for: [preserved], timeout: 10), .completed, app.debugDescription)
        let fingerprints = app.staticTexts["fixture-retention-bytes"].label.split(separator: ";")
        XCTAssertEqual(fingerprints.count, 4)
        XCTAssertTrue(fingerprints.allSatisfy { $0.count == 64 && $0.allSatisfy { "0123456789abcdef".contains($0) } })
        XCTAssertEqual(Set(fingerprints.dropFirst()).count, 1)
        app.terminate()
        app.launchArguments.removeAll { $0 == "--reset-fixture" || $0 == "--retention-corrupt" }
        launchReady()
        XCTAssertTrue(app.tabBars.buttons[ui("ホーム", "Home")].exists)
        XCTAssertFalse(app.alerts[ui("保存期間の復旧", "Restore Saved Period")].exists)
        captureWarningEvidence("retention-recovered-home", anchor: app.tabBars.buttons[ui("ホーム", "Home")], viewport: app.frame)
    }

    func testSettingsAccountDataAndFileDetails() {
        tab("設定")
        let department = "通信ネットワーク工学科（2026年度以降入学者）"
        let syllabus = app.buttons["syllabus-department"]
        _ = visible(syllabus)
        syllabus.tap()
        screen("シラバスの学科")
        tap(department)
        if app.navigationBars["シラバスの学科"].exists { back(to: "設定") }
        screen("設定")
        _ = visible(syllabus)
        XCTAssertTrue(syllabus.label.contains(department) || (syllabus.value as? String)?.contains(department) == true, app.debugDescription)
        app.terminate()
        app.launchArguments.removeAll { $0 == "--reset-fixture" }
        launchReady()
        tab("設定")
        let persistedSyllabus = app.buttons["syllabus-department"]
        _ = visible(persistedSyllabus)
        XCTAssertTrue(persistedSyllabus.label.contains(department) || (persistedSyllabus.value as? String)?.contains(department) == true, app.debugDescription)
        persistedSyllabus.tap()
        screen("シラバスの学科")
        tap("学科を選択しない")
        if app.navigationBars["シラバスの学科"].exists { back(to: "設定") }
        screen("設定")
        var ai = app.switches["use-ai-features"]
        _ = visible(ai)
        XCTAssertTrue(ai.waitForExistence(timeout: 10))
        XCTAssertEqual(ai.value as? String, "0")
        XCTAssertTrue(ai.label.contains("OCR"))
        XCTAssertEqual(app.staticTexts["fixture-recovery-off-blocked"].label, "1")
        var stored = app.staticTexts["fixture-stored-ai-permission"]
        XCTAssertEqual(stored.label, "0")
        var changeOrdinal = 0
        func changeAI(to value: String, dragThumb: Bool = false) {
            changeOrdinal += 1
            XCTAssertTrue(ai.isHittable, app.debugDescription)
            XCTAssertGreaterThan(ai.frame.width, 40)
            print(
                "AI_SWITCH before frame=\(ai.frame) UI=\(String(describing: ai.value)) stored=\(stored.label)"
            )
            recoveryScreenshot("ai-switch-before-\(changeOrdinal)")
            // The labelled row and the inner native switch have different
            // accessibility bounds. Activate the unique real control directly.
            tapNativeSwitch(ai, dragThumb: dragThumb, thumbDragDuration: dragThumb ? nil : 0.33)
            let reflected = expectation(for: NSPredicate(format: "value == %@", value), evaluatedWith: ai)
            let saved = expectation(for: NSPredicate(format: "label == %@", value), evaluatedWith: stored)
            let completion = XCTWaiter.wait(for: [reflected, saved], timeout: 45)
            guard completion == .completed else {
                print(
                    "AI_SWITCH unresolved UI=\(String(describing: ai.value)) stored=\(stored.label) tree=\(app.debugDescription)"
                )
                recoveryScreenshot("ai-switch-unresolved-\(changeOrdinal)")
                XCTFail("Physical AI/OCR switch gesture did not update both UI and stored permission")
                return
            }
            XCTAssertEqual(ai.value as? String, value)
            XCTAssertEqual(stored.label, value)
            print("AI_SWITCH after UI=\(String(describing: ai.value)) stored=\(stored.label)")
        }
        for value in ["1", "0", "1"] { changeAI(to: value) }
        app.terminate()
        app.launchArguments.removeAll { $0 == "--reset-fixture" }
        launchReady()
        tab("設定")
        // Rebuild both queries on the current Settings page after relaunch.
        ai = app.switches["use-ai-features"]
        stored = app.staticTexts["fixture-stored-ai-permission"]
        _ = visible(ai)
        XCTAssertEqual(ai.value as? String, "1")
        XCTAssertEqual(stored.label, "1")
        changeAI(to: "0", dragThumb: true)
        app.terminate()
        launchReady()
        tab("設定")
        // Rebuild both queries on the current Settings page after relaunch.
        ai = app.switches["use-ai-features"]
        stored = app.staticTexts["fixture-stored-ai-permission"]
        _ = visible(ai)
        XCTAssertEqual(ai.value as? String, "0")
        XCTAssertEqual(stored.label, "0")
        XCTAssertEqual(app.staticTexts["fixture-recovery-off-blocked"].label, "1")
        for _ in 0..<4 { app.swipeDown() }
        tap("リンク・シラバス・授業時刻")
        screen("リンク・シラバス・授業時刻")
        for title in ["リンク一覧", "シラバス", "授業時刻"] {
            tap(title)
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5), app.debugDescription)
            XCTAssertTrue(app.staticTexts["最終取得"].exists, app.debugDescription)
            XCTAssertTrue(app.staticTexts["件数"].exists, app.debugDescription)
            back(to: "リンク・シラバス・授業時刻")
        }
        back(to: "設定")
        tapSchoolEventsInSettings()
        XCTAssertTrue(app.buttons[ui("学校行事の更新を確認", "Check School Events for Updates")].waitForExistence(timeout: 5), app.debugDescription)
        let eventDetails = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "年度の学校行事の詳細を見る"))
            .firstMatch
        XCTAssertTrue(eventDetails.waitForExistence(timeout: 5), app.debugDescription)
        eventDetails.tap()
        XCTAssertTrue(app.staticTexts["件数"].exists)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        screen("学校行事")
        back(to: "設定")
        tap("時間割ファイル")
        screen("時間割ファイル")
        XCTAssertFalse(app.buttons[ui("学校行事の更新を確認", "Check School Events for Updates")].exists)
        for title in ["通常時間割", "時間割変更", "試験時間割", "試験返却時間割"] {
            tap("\(title)の詳細を見る")
            screen(title)
            let state = materialSection("状態", on: title)
            let file = materialSection("ファイル情報", on: title)
            // Compare frames from the same current viewport, before scrolling
            // to later actions and analysis results.
            XCTAssertTrue(contained(state, in: bodyViewport()))
            XCTAssertLessThan(state.frame.minY, file.frame.minY)
            let actions = materialSection("操作", on: title, preserveNearbySections: true)
            // Compare the current List's actual accessibility order, not
            // screen coordinates collected before and after scrolling.
            let sectionIDs = app.staticTexts.matching(NSPredicate(format:
                "identifier == %@ OR identifier == %@", "material-file-section", "material-actions-section"))
                .allElementsBoundByAccessibilityElement.map(\.identifier)
            XCTAssertEqual(sectionIDs, ["material-file-section", "material-actions-section"])
            XCTAssertTrue(contained(actions, in: bodyViewport()))
            for action in ["このファイルの更新を確認", "同じファイルを再取得", "\(title)のファイルを選び直す"] {
                _ = visible(app.buttons[action], navigation: title)
            }
            _ = materialSection("解析結果", on: title)
            _ = heading("件数")
            XCTAssertFalse(app.staticTexts["解析件数"].exists)
            XCTAssertFalse(app.staticTexts["授業枠"].exists)
            XCTAssertTrue(
                app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "解析する")).firstMatch.exists)
            if title == "試験返却時間割" {
                let lesson = app.buttons.matching(NSPredicate(format:"label CONTAINS %@", "架空返却A")).firstMatch
                _ = visible(lesson)
                lesson.tap()
                screen("授業詳細")
                _ = heading("見出し混入の調査")
                let positions = app.buttons["位置情報を取得"]
                _ = visible(positions)
                XCTAssertTrue(positions.isHittable)
                XCTAssertFalse(app.buttons["位置情報をコピー"].exists)
                XCTAssertFalse(app.buttons["読み取り結果をすべてコピー"].exists)
                back(to:title)
            }
            back(to: "時間割ファイル")
        }
        // Actual picker interactions are exercised by the dedicated picker suite.
    }
    func testUsageHelpIsOrganizedByTask() {
        tab("設定")
        tap("使い方")
        screen("使い方")
        for (title, headings) in [
            ("はじめに", ["1. データを取得する", "2. OneDriveを準備する", "3. 時間割ファイルを選ぶ", "4. クラスを選ぶ", "5. 通知をオンにする", "6. 学校行事を取得する"]),
            ("時間割を見る", ["今日の予定", "週の時間割", "時間割変更", "個人予定"]),
            ("リンクを使う", ["リンクを開く", "お気に入り・色・非表示"]),
            ("更新と通知", ["ファイルと学校行事", "リンク・シラバス・授業時刻", "通知", "バックグラウンドの確認", "4月・10月の切り替え"]),
            ("困ったとき", ["ファイルが更新されない", "解析に失敗する", "時間割変更の日付がおかしい", "ファイル選択が消えた"]),
        ] {
            tap(title)
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5))
            for title in headings { _ = heading(title) }
            back(to: "使い方")
        }
    }
    func testSettingsGroupsAndCompactDataOverviews() {
        tab(ui("設定", "Settings"))
        for section in [ui("ステータス", "Status"), ui("データ", "Data"), ui("時間割・学習", "Timetable and Learning"), ui("AI・OCR", "AI and OCR"), ui("アプリ設定", "App Settings"), ui("サポート", "Support")] {
            _ = heading(section)
        }
        XCTAssertTrue(app.buttons[ui("初期設定", "Setup")].exists)
        tap(ui("リンク・シラバス・授業時刻", "Links, Syllabus, and Lesson Times"), searchEarlierRows: true)
        screen(ui("リンク・シラバス・授業時刻", "Data & Updates"))
        for title in [ui("リンク一覧", "Links"), ui("シラバス", "Syllabus"), ui("授業時刻", "Lesson Times")] {
            XCTAssertTrue(
                app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch.exists,
                app.debugDescription)
        }
        XCTAssertFalse(app.staticTexts[ui("最終取得", "Last Download")].exists)
        XCTAssertFalse(app.staticTexts[ui("件数", "Count")].exists)
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", ui("名称データ", "Name Data"))).firstMatch.exists)
        back(to: ui("設定", "Settings"))
        tap(ui("時間割ファイル", "Timetable Files"))
        screen(ui("時間割ファイル", "Timetable Files"))
        XCTAssertFalse(app.staticTexts[ui("学校行事", "School Events")].exists)
        XCTAssertFalse(app.staticTexts[ui("最終取得", "Last Download")].exists)
        XCTAssertFalse(app.staticTexts[ui("件数", "Count")].exists)
        for (title, filename) in [(ui("通常時間割", "Regular Timetable"), "fictional.pdf"), (ui("時間割変更", "Timetable Changes"), "fictional.xlsx"),
                                  (ui("試験時間割", "Exam Timetable"), "fictional-exam.pdf"), (ui("試験返却時間割", "Exam Return Timetable"), "fictional-examReturn.pdf")] {
            let rows = app.buttons.matching(NSPredicate(format: "label == %@", ui("\(title)の詳細を見る", "View \(title) Details")))
            let row = visible(rows.element(boundBy: 0), navigation: ui("時間割ファイル", "Timetable Files"))
            XCTAssertEqual(rows.count, 1)
            XCTAssertTrue((row.value as? String)?.contains(filename) == true)
            XCTAssertFalse(app.buttons[ui("\(title)のファイルを選び直す", "Select \(title) File Again")].exists)
        }
        _ = visible(app.buttons[ui("選択したファイルの更新を確認", "Check Selected Files for Updates")], navigation: ui("時間割ファイル", "Timetable Files"))
        tapToolbar("file-refresh-menu", bar: ui("時間割ファイル", "Timetable Files"))
        let pause = app.buttons[ui("自動確認を一時停止", "Pause Automatic Checks")]
        XCTAssertTrue(pause.waitForExistence(timeout: 5)); XCTAssertTrue(pause.isHittable)
        pause.tap()
        let resume = app.buttons[ui("自動確認を再開", "Resume Automatic Checks")]
        _ = visible(resume, navigation: ui("時間割ファイル", "Timetable Files"))
        XCTAssertTrue(app.staticTexts[ui("自動確認を一時停止しています。次にアプリを開き直すと再開します。", "Automatic checks are paused. They’ll resume the next time you reopen the app.")].exists)
        captureWarningEvidence("files-automatic-refresh-paused", anchor: resume)
        resume.tap()
        XCTAssertTrue(resume.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts[ui("自動確認を一時停止しています。次にアプリを開き直すと再開します。", "Automatic checks are paused. They’ll resume the next time you reopen the app.")].exists)
        captureWarningEvidence("files-automatic-refresh-resumed",
                               anchor: visible(app.buttons[ui("選択したファイルの更新を確認", "Check Selected Files for Updates")]))
        // #237: the batch check always leaves its own answer and finish time on the screen,
        // also when nothing changed. The wording of each outcome is covered by FileCheckRunTests.
        tap(ui("選択したファイルの更新を確認", "Check Selected Files for Updates"))
        let result = app.descendants(matching: .any)["file-check-result"].firstMatch
        let finished = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", ui("に完了", "Finished at")), object: result)
        XCTAssertEqual(XCTWaiter.wait(for: [finished], timeout: 60), .completed, app.debugDescription)
        captureWarningEvidence("files-check-completed", anchor: visible(result, navigation: ui("時間割ファイル", "Timetable Files")))
    }
    /// #260: with one day's details open, another day's tap switches them; large text shows them in a sheet.
    func testStatusDayDetailsSwitchDaysAndUseASheetForLargeText() {
        let status = ui("ステータス", "Status"), service = ui("たくポケAPI", "Takupoke API")
        tab(ui("設定", "Settings"))
        visible(app.buttons["settings-status"], navigation: ui("設定", "Settings")).tap()
        screen(status)
        visible(app.buttons["status-service-9028864"], navigation: status).tap()
        screen(service)
        func day(_ date: String) -> XCUIElement { app.buttons["status-monitor-day-" + date] }
        func detail(_ date: String) -> XCUIElement {
            app.descendants(matching: .any)["status-monitor-day-detail-" + date].firstMatch
        }
        let first = "2032-04-01", second = "2032-04-02"
        visible(day(second), navigation: service).tap()
        XCTAssertTrue(detail(second).waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(day(first).exists && day(first).isHittable, "The other days stay usable: " + app.debugDescription)
        day(first).tap()
        XCTAssertTrue(detail(first).waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(detail(second).waitForNonExistence(timeout: 10), app.debugDescription)
        // Once each way is not enough: the switch failed only on some runs (51291723392).
        for (open, closed) in [(second, first), (first, second), (second, first), (first, second)] {
            day(open).tap()
            XCTAssertTrue(detail(open).waitForExistence(timeout: 10), app.debugDescription)
            XCTAssertTrue(detail(closed).waitForNonExistence(timeout: 10), app.debugDescription)
        }
        XCTAssertTrue(detail(first).label.contains(ui("2032年4月1日（木）", "Thu, Apr 1, 2032")), detail(first).label)
        captureWarningEvidence("status-day-details-switched", anchor: detail(first))
        day(first).tap()
        XCTAssertTrue(detail(first).waitForNonExistence(timeout: 10), "The same day closes its details: " + app.debugDescription)
        day(second).tap()
        XCTAssertTrue(detail(second).waitForExistence(timeout: 10), app.debugDescription)
        // The empty part of the row, right of the two days and below the popover.
        day(second).coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: 220, dy: 0)).tap()
        XCTAssertTrue(detail(second).waitForNonExistence(timeout: 10), "A tap beside the days closes the details: " + app.debugDescription)
        day(second).tap()
        XCTAssertTrue(detail(second).waitForExistence(timeout: 10), app.debugDescription)
        // The row's own margin, left of the first day.
        day(first).coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0.5)).withOffset(CGVector(dx: -8, dy: 0)).tap()
        XCTAssertTrue(detail(second).waitForNonExistence(timeout: 10), "A tap in the row's margin closes the details: " + app.debugDescription)
        XCTAssertFalse(detail(first).waitForExistence(timeout: 2), "The margin is not part of the first day: " + app.debugDescription)

        app.buttons["fixture-type-size"].tap()
        app.buttons["アクセシビリティ・大"].tap()
        visible(day(second), navigation: service).tap()
        let large = detail(second)
        XCTAssertTrue(large.waitForExistence(timeout: 10), app.debugDescription)
        // The medium sheet fills the lower half and centers its text; the screenshot shows that it is a sheet.
        let sheet = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            large.exists && large.frame.minY >= self.app.frame.midY && abs(large.frame.midX - self.app.frame.midX) <= 2
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [sheet], timeout: 10), .completed, "\(large.frame): " + app.debugDescription)
        captureWarningEvidence("status-day-details-sheet", anchor: large, viewport: app.frame, textSize: "accessibility-large")
    }

    func testStatusScreenUsesPublicResourcesAndDataRoutes() {
        tab(ui("設定", "Settings"))
        let entry = app.buttons["settings-status"]
        _ = visible(entry, navigation: ui("設定", "Settings"))
        entry.tap()
        screen(ui("ステータス", "Status"))
        let summary = app.descendants(matching: .any)["status-data-summary"]
        let confirmed = NSPredicate(format: "label CONTAINS %@", ui("更新確認済み", "Up to Date"))
        let aggregateConfirmed = XCTNSPredicateExpectation(predicate: confirmed, object: summary)
        XCTAssertEqual(XCTWaiter.wait(for: [aggregateConfirmed], timeout: 10), .completed)
        captureWarningEvidence("status-data-confirmed", anchor: visible(summary, navigation: ui("ステータス", "Status")))
        // #237: 「更新状況を確認」 covers files, distributed data, School Events and services, and
        // its result stays with the time it finished.
        let check = visible(app.buttons["status-check"], navigation: ui("ステータス", "Status"))
        check.tap()
        let checkResult = app.descendants(matching: .any)["status-check-result"].firstMatch
        let checkFinished = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", ui("に完了", "Finished at")), object: checkResult)
        XCTAssertEqual(XCTWaiter.wait(for: [checkFinished], timeout: 90), .completed, app.debugDescription)
        captureWarningEvidence("status-check-completed", anchor: visible(checkResult, navigation: ui("ステータス", "Status")))
        _ = heading(ui("配信データ", "Published Data"))
        let links = app.buttons["status-links"]
        _ = visible(links, navigation: ui("ステータス", "Status"))
        let revisionConfirmed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", ui("更新確認済み", "Up to Date")), object: links)
        XCTAssertEqual(XCTWaiter.wait(for: [revisionConfirmed], timeout: 10), .completed)
        links.tap()
        screen(ui("リンク一覧", "Links"))
        XCTAssertTrue(app.staticTexts[ui("最終取得", "Last Download")].exists)
        XCTAssertTrue(app.staticTexts[ui("件数", "Count")].exists)
        // The public and the campus-only list each have their own row.
        captureWarningEvidence("data-links-confirmed", anchor: visible(app.staticTexts[ui("最終取得", "Last Download")].firstMatch))
        back(to: ui("ステータス", "Status"))
        _ = visible(app.buttons["status-files"], navigation: ui("ステータス", "Status"))
        _ = heading(ui("サービス稼働状況", "Service Status"))
        for id in ["9028864", "9028865"] {
            let row = app.buttons["status-service-\(id)"]
            _ = visible(row, navigation: ui("ステータス", "Status"))
            let healthy = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", ui("正常稼働", "Operational")), object: row)
            XCTAssertEqual(XCTWaiter.wait(for: [healthy], timeout: 10), .completed)
        }
        let api = app.buttons["status-service-9028864"]
        _ = visible(api, navigation: ui("ステータス", "Status"), searchEarlierRows: true)
        api.tap()
        let service = ui("たくポケAPI", "Takupoke API")
        screen(service)
        _ = heading(ui("取得した監視結果", "Downloaded Monitoring Results"))
        _ = heading(ui("公開ページの稼働率", "Public Page Uptime"))
        let range = ui("2032年4月1日〜2日", "Apr 1, 2032 – Apr 2, 2032")
        let historyRange = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", range)).firstMatch
        XCTAssertTrue(visible(historyRange, navigation: service).exists, app.debugDescription)
        _ = heading(ui("日別の稼働履歴", "Daily Uptime History"))
        XCTAssertFalse(app.staticTexts[ui("停止中", "Outage")].exists)
        captureWarningEvidence("status-monitored-service-normal",
                               anchor: visible(app.staticTexts[ui("日別の稼働履歴", "Daily Uptime History")], navigation: service))
        // #260: a day of the history grid opens its details; the separate daily list is gone.
        XCTAssertFalse(app.buttons[ui("日別の内訳", "Daily Breakdown")].exists)
        let recentDay = visible(app.buttons["status-monitor-day-2032-04-02"], navigation: service)
        recentDay.tap()
        let recentDate = ui("2032年4月2日（金）", "Fri, Apr 2, 2032")
        let daily = app.descendants(matching: .any)["status-monitor-day-detail-2032-04-02"].firstMatch
        XCTAssertTrue(daily.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(daily.label.contains(recentDate), daily.label)
        XCTAssertTrue(daily.label.contains(ui("停止時間", "Downtime")), daily.label)
        let outside = app.otherElements["PopoverDismissRegion"].firstMatch
        if outside.exists { outside.tap() } else { recentDay.tap() }
        let closed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: daily)
        XCTAssertEqual(XCTWaiter.wait(for: [closed], timeout: 10), .completed, app.debugDescription)
        back(to: ui("ステータス", "Status"))
        _ = heading(ui("この端末", "This Device"))
        let background = visible(app.buttons["status-background-refresh"], navigation: ui("ステータス", "Status"))
        // #261: the row shows the short state only; times and results are on the details screen.
        XCTAssertTrue(background.label.contains(ui("バックグラウンド更新", "Background Updates")), background.label)
        XCTAssertFalse(background.label.contains(ui("最後に実行", "Last Run")), background.label)
        XCTAssertFalse(background.label.contains(ui("最後に依頼", "Last Requested")), background.label)
        background.tap()
        let backgroundPage = ui("バックグラウンド更新", "Background Updates")
        screen(backgroundPage)
        for label in [ui("最後に依頼", "Last Requested"), ui("最後に受付", "Last Accepted"), ui("現在の予約", "Current Reservation"),
                      ui("最後に実行", "Last Run"), ui("最後に完了", "Last Finished"), ui("実行結果", "Result")] {
            XCTAssertTrue(visible(app.staticTexts[label], navigation: backgroundPage).exists, app.debugDescription)
        }
        back(to: ui("ステータス", "Status"))
        visible(app.buttons["status-diagnostics"], navigation: ui("ステータス", "Status")).tap()
        screen(ui("診断", "Diagnostics"))
        _ = visible(app.buttons[ui("ファイル更新の記録をコピー", "Copy File Update Log")], navigation: ui("診断", "Diagnostics"))
        back(to: ui("ステータス", "Status"))
        back(to: ui("設定", "Settings"))
        XCTAssertTrue(entry.exists)
        XCTAssertTrue(confirmed.evaluate(with: entry))
    }

    func testEmptyDataCanBeConfigured() {
        let home = ui("たくポケ", "Takupoke"), settings = ui("設定", "Settings")
        let links = ui("リンク", "Links"), hidden = ui("非表示のリンク", "Hidden Links")
        let timetable = ui("時間割", "Timetable"), events = ui("学校行事", "School Events")
        let countdown = ui("カウントダウン", "Countdown"), files = ui("時間割ファイル", "Timetable Files")
        func captureEmptyText(_ id: String, _ text: String, on page: String) {
            captureWarningEvidence(id, anchor: visible(app.staticTexts[text].firstMatch, navigation: page))
        }

        XCTAssertTrue(app.tabBars.buttons[settings].waitForExistence(timeout: 30))
        let selectClass = visible(app.buttons[ui("クラスを選択", "Select Class")], navigation: home)
        XCTAssertTrue(selectClass.isEnabled && selectClass.isHittable, app.debugDescription)
        captureWarningEvidence("localized-empty-home-class", anchor: selectClass)

        openLinks()
        // No sign-in is needed for the links, so the first launch already shows them.
        captureWarningEvidence("localized-first-links", anchor: visible(app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "架空リンクA")).firstMatch, navigation: links))
        tapToolbar(hidden, bar: links)
        captureEmptyText("localized-empty-hidden-links", ui("非表示のリンクはありません。", "There are no hidden links."), on: hidden)
        back(to: links)

        tab(timetable)
        captureEmptyText("localized-empty-timetable", ui("クラスを設定すると時間割を表示します。", "Choose a class to see its timetable."),
                         on: timetable)
        tab(settings)
        tapSchoolEventsInSettings()
        captureEmptyText("localized-empty-school-events", ui("未取得", "Not Downloaded"), on: events)
        XCTAssertTrue(app.buttons[ui("学校行事を取得", "Download School Events")].isEnabled, app.debugDescription)
        back(to: settings)

        tap(countdown)
        captureEmptyText("localized-empty-countdown", ui("学校行事を選ぶか、日付を入力して予定を追加できます。", "Select a school event or enter a date to add a countdown."),
                         on: countdown)
        let schoolEvent = ui("学校行事を選ぶ", "Select School Event")
        openCountdownAddOption(schoolEvent, opens: schoolEvent)
        captureEmptyText("localized-empty-countdown-school-events", ui("行事ID付きの学校行事は未取得です。", "School events with event IDs haven’t been downloaded."),
                         on: schoolEvent)
        back(to: countdown)
        back(to: settings)
        tap(ui("リンク・シラバス・授業時刻", "Links, Syllabus, and Lesson Times"))
        screen(ui("リンク・シラバス・授業時刻", "Data & Updates"))
        XCTAssertTrue(app.buttons[ui("学校アカウントで取得", "Download with School Account")].waitForExistence(timeout: 5), app.debugDescription)
        for title in [ui("リンク一覧", "Links"), ui("シラバス", "Syllabus"), ui("授業時刻", "Lesson Times")] {
            let row = app.buttons.matching(
                NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", title,
                            title == ui("授業時刻", "Lesson Times") ? ui("未取得", "Not Downloaded") : ui("取得済み", "Downloaded"))
            ).firstMatch
            XCTAssertTrue(row.exists, app.debugDescription)
        }
        captureWarningEvidence("settings-data-unacquired", anchor: visible(app.buttons[ui("学校アカウントで取得", "Download with School Account")]))
        back(to: ui("設定", "Settings"))
        tap(ui("時間割ファイル", "Timetable Files"))
        screen(ui("時間割ファイル", "Timetable Files"))
        for title in [ui("通常時間割", "Regular Timetable"), ui("時間割変更", "Timetable Changes"), ui("試験時間割", "Exam Timetable"), ui("試験返却時間割", "Exam Return Timetable")] {
            let row = app.buttons[ui("\(title)のファイルを選ぶ", "Select \(title) File")]
            _ = visible(row, navigation: ui("時間割ファイル", "Timetable Files"))
            XCTAssertTrue(row.isEnabled, app.debugDescription)
            XCTAssertFalse(app.buttons[ui("\(title)の詳細を見る", "View \(title) Details")].exists)
        }
        captureWarningEvidence("files-unselected", anchor: app.buttons[ui("試験返却時間割のファイルを選ぶ", "Select Exam Return Timetable File")])
        back(to: settings)

        tap(ui("初期設定", "Setup"))
        let data = ui("データを取得", "Download Data")
        let acquire = visible(app.buttons[ui("学校アカウントで取得", "Download with School Account")], navigation: data)
        XCTAssertTrue(acquire.isEnabled && acquire.isHittable)
        captureWarningEvidence("localized-empty-setup-data", anchor: acquire)
        tapSetupNext(from: data)
        // The link list has no file list here, so the page offers to download it again.
        let oneDrive = ui("OneDriveの準備", "Set Up OneDrive")
        captureWarningEvidence("localized-empty-setup-onedrive", anchor: requireWarning(
            ui("ファイル一覧のリンクを取得できませんでした。", "Unable to download the link to the file list."), screen: oneDrive))
        let retry = visible(app.buttons[ui("再試行", "Retry")], navigation: oneDrive)
        XCTAssertTrue(retry.isEnabled && retry.isHittable)
        tapSetupNext(from: oneDrive)
        let firstFile = visible(app.buttons[ui("通常時間割のファイルを選ぶ", "Select Regular Timetable File")], navigation: files)
        XCTAssertTrue(firstFile.isEnabled && firstFile.isHittable)
        captureWarningEvidence("localized-empty-setup-files", anchor: firstFile)
        tapSetupNext(from: files)
        let classTitle = ui("クラス", "Class")
        let unset = ui("クラスを選択", "Select Class")
        let classPicker = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", unset)).firstMatch
        let classSelection = visible(classPicker, navigation: classTitle)
        XCTAssertTrue(classSelection.isEnabled && classSelection.isHittable)
        captureWarningEvidence("localized-empty-setup-class", anchor: classSelection)
        tapToolbar(ui("あとで設定", "Set Up Later"), bar: classTitle)
        XCTAssertTrue(app.navigationBars[classTitle].waitForNonExistence(timeout: 10), app.debugDescription)
        screen(settings)
    }
    func testChangedAccountDataNoticeOpensSharedAcquisition() {
        XCTAssertTrue(app.tabBars.buttons[ui("ホーム", "Home")].waitForExistence(timeout: 30))
        let notice = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@", ui("授業時刻に更新があります", "Lesson Times Update Available"))
        ).firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 10), app.debugDescription)
        captureWarningEvidence("home-data-update-available", anchor: visible(notice))
        notice.tap()
        XCTAssertTrue(app.navigationBars[ui("リンク・シラバス・授業時刻", "Data & Updates")].waitForExistence(timeout: 5))
        for title in [ui("リンク一覧", "Links"), ui("シラバス", "Syllabus"), ui("授業時刻", "Lesson Times")] {
            XCTAssertTrue(
                app.buttons.matching(
                    NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", title,
                                // Only the lesson times wait for a sign-in; the others were downloaded already.
                                title == ui("授業時刻", "Lesson Times") ? ui("更新あり", "Update Available") : ui("取得済み", "Downloaded"))
                ).firstMatch.waitForExistence(timeout: 10), app.debugDescription)
        }
    }
    func testFileFailuresKeepResultsAndStayInTheirOwnDetails() {
        XCTAssertTrue(app.tabBars.buttons[ui("設定", "Settings")].waitForExistence(timeout: 30))
        // Check that both production warning paths scale with the same typography.
        // At accessibility large, the longer English warning wraps one more line.
        let warningLabels = app.collectionViews.staticTexts
        func height(_ title: String, searchEarlier: Bool = false, largerThan baseline: CGFloat? = nil) -> CGFloat {
            let isChange = title == ui("時間割変更", "Timetable Changes")
            let operation = isChange ? "取得" : "解析"
            let action = isChange ? "download" : "analyze"
            let text = ui("\(title)の資料を\(operation)できませんでした。適用できる範囲には保存済みの正常な解析結果を表示しています。",
                          "Unable to \(action) the document for \(title). The previous successful result is displayed where it applies.")
            let label = warningLabels[text]
            _ = visible(label, navigation: ui("たくポケ", "Takupoke"), searchEarlierRows: searchEarlier)
            if let baseline {
                let resized = expectation(for: NSPredicate { _, _ in
                    label.exists && label.frame.height > baseline
                }, evaluatedWith: label)
                XCTAssertEqual(XCTWaiter.wait(for: [resized], timeout: 10), .completed)
            }
            XCTAssertEqual(label.label, text)
            let materialID = isChange ? "change" : "exam"
            let state = baseline == nil ? "previous" : "previous-enlarged"
            captureWarningEvidence("home-file-" + materialID + "-" + state, anchor: label,
                                   textSize: baseline == nil ? nil : "accessibility-large")
            return label.frame.height
        }
        let standard = (changes: height(ui("時間割変更", "Timetable Changes")), exam: height(ui("試験時間割", "Exam Timetable")))
        XCTAssertGreaterThan(standard.changes, 0)
        XCTAssertEqual(standard.changes, standard.exam, accuracy: 1)
        app.buttons["fixture-type-size"].tap()
        app.buttons["アクセシビリティ・大"].tap()
        // Start from the last observed exam row. The change warning precedes it.
        let enlarged = (changes: height(ui("時間割変更", "Timetable Changes"), searchEarlier: true, largerThan: standard.changes),
                        exam: height(ui("試験時間割", "Exam Timetable"), largerThan: standard.exam))
        XCTAssertGreaterThan(enlarged.changes, standard.changes)
        XCTAssertGreaterThan(enlarged.exam, standard.exam)
        let accessibilityLarge = UITraitCollection(preferredContentSizeCategory: .accessibilityLarge)
        let calloutLineHeight = UIFont.preferredFont(forTextStyle: .callout, compatibleWith: accessibilityLarge).lineHeight
        if NativeUILanguage.appLanguage == "en" {
            // The longer English change warning wraps to at least one more line. iOS 27.2 wraps it
            // to two more lines than iOS 27.0 (48018339785); the exact count is the OS's choice.
            XCTAssertGreaterThanOrEqual(enlarged.changes - enlarged.exam, calloutLineHeight - 1)
            let difference = enlarged.changes - enlarged.exam
            XCTAssertEqual(difference, (difference / calloutLineHeight).rounded() * calloutLineHeight, accuracy: 2,
                           "The difference must be whole callout lines")
        } else {
            XCTAssertEqual(enlarged.changes - enlarged.exam, 0, accuracy: 1)
        }
        app.buttons["fixture-type-size"].tap()
        app.buttons["標準"].tap()
        tab(ui("設定", "Settings"))
        tap(ui("時間割ファイル", "Timetable Files"))
        screen(ui("時間割ファイル", "Timetable Files"))
        tap(ui("通常時間割の詳細を見る", "View Regular Timetable Details"))
        screen(ui("通常時間割", "Regular Timetable"))
        XCTAssertFalse(app.staticTexts["架空の変更ファイル取得エラー"].exists)
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", ui("解析済み", "Analyzed"))).firstMatch.exists,
            app.debugDescription)
        let parsed = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", ui("解析済み", "Analyzed"))).firstMatch
        captureWarningEvidence("file-normal-parsed", anchor: visible(parsed))
        back(to: ui("時間割ファイル", "Timetable Files"))
        tap(ui("時間割変更の詳細を見る", "View Timetable Changes Details"))
        screen(ui("時間割変更", "Timetable Changes"))
        let oldDiagnostic = app.staticTexts["架空の変更ファイル取得エラー"]
        XCTAssertFalse(oldDiagnostic.exists, app.debugDescription)
        let displayFailure = ui(
            "取得できませんでした。「ファイル」で対象のファイルを開けるか確認し、必要なら選び直してください。",
            "Unable to download the file. Check that it opens in Files, then select it again if needed.")
        let failure = requireWarning(displayFailure, screen: ui("時間割変更", "Timetable Changes"))
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", ui("取得失敗（前回結果あり）", "Download Failed · Previous Result Available"))).firstMatch
                .exists, app.debugDescription)
        captureWarningEvidence("file-changes-acquisition-failed-previous", anchor: failure)
        _ = heading(ui("件数", "Count"))
        back(to: ui("時間割ファイル", "Timetable Files"))
        tap(ui("試験時間割の詳細を見る", "View Exam Timetable Details"))
        screen(ui("試験時間割", "Exam Timetable"))
        XCTAssertFalse(app.staticTexts["架空の変更ファイル取得エラー"].exists)
        let message = app.staticTexts["pdf-failure-message"]
        _ = visible(message)
        XCTAssertEqual(message.label, ui("PDFを解析できませんでした。対応していない書式が含まれています。", "Unable to analyze the PDF because it contains unsupported formatting."))
        captureWarningEvidence("file-exam-parse-failed-previous", anchor: message)
        let code = app.staticTexts["pdf-failure-code"]
        _ = visible(code)
        XCTAssertEqual(code.label, ui("エラーコード、P12 / R126（1ページ目）", "Error Code, P12 / R126 (Page 1)"))
        captureWarningEvidence("file-exam-parse-failed-code", anchor: code)
        XCTAssertFalse(message.label.contains("P12"))
        XCTAssertFalse(message.label.contains(ui("確認箇所", "Check Location")))
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", ui("解析失敗（前回結果あり）", "Analysis Failed · Previous Result Available"))).firstMatch
                .exists, app.debugDescription)
        captureWarningEvidence("file-exam-awaits-application",
                               anchor: requireWarning(ui("新しい資料は未反映です。", "The new document has not been applied."), screen: ui("試験時間割", "Exam Timetable")))
        _ = heading(ui("件数", "Count"))
    }
    func testSettingsClassSelectionSharesTimetablePreference() {
        tab("設定")
        tap("クラス")
        tap("クラス")
        tap("4-IT")
        XCTAssertTrue(app.switches["留学生向けの授業も表示"].exists, app.debugDescription)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tab("時間割")
        let predicate = NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "クラス", "4-IT")
        XCTAssertTrue(
            app.buttons.matching(predicate).firstMatch.waitForExistence(timeout: 5), app.debugDescription)
        app.terminate()
        app.launchArguments = ["-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
        launchReady()
        XCTAssertTrue(app.tabBars.buttons["設定"].waitForExistence(timeout: 30))
        tab("設定")
        XCTAssertTrue(app.buttons.matching(predicate).firstMatch.exists, app.debugDescription)
    }
    func testLinkPreferencesSurviveRelaunch() {
        openLinks()
        let linkName = "架空リンクA"
        let link = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", linkName)).firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 10), app.debugDescription)
        linkContextAction(link, title: "お気に入りを解除")
        app.terminate()
        app.launchArguments.removeAll { $0 == "--reset-fixture" }
        launchReady()
        XCTAssertTrue(app.tabBars.buttons["学習"].waitForExistence(timeout: 30))
        openLinks()
        let restored = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", linkName)).firstMatch
        XCTAssertTrue(restored.waitForExistence(timeout: 10))
        linkContextAction(restored, title: "お気に入りに追加")
        // Observe the link again in the current list after the menu action redraws its row.
        let deadline = ProcessInfo.processInfo.systemUptime + 10
        var primaryLink: XCUIElement?
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard ProcessInfo.processInfo.systemUptime < deadline,
                  let root = try? self.app.snapshot(), let nodes = self.snapshotNodes(in: root) else { return false }
            let rows = nodes.filter { $0.elementType == .button && $0.label.contains(linkName) }
            guard rows.count == 1, let row = rows.first, row.isEnabled,
                  self.usable(row.frame), root.frame.contains(row.frame),
                  ProcessInfo.processInfo.systemUptime < deadline else { return false }
            let current = self.app.buttons.matching(NSPredicate(format: "label == %@", row.label)).element
            guard current.isHittable, ProcessInfo.processInfo.systemUptime <= deadline else { return false }
            primaryLink = current
            return true
        }, object: nil)
        guard XCTWaiter.wait(for: [ready], timeout: 10) == .completed, let primaryLink else {
            XCTFail("Expected one visible, enabled and hittable link button within 10 seconds of adding it to favorites")
            return
        }
        print("BROWSER_FIXTURE primary-tap;time=\(Date().timeIntervalSince1970)")
        primaryLink.tap()
        // Read the actual fictional page through the real native browser. The
        // old internal BrowserView identifier did not prove its content loaded.
        let browser = app.staticTexts[LoopbackBrowserFixture.pageText]
        XCTAssertTrue(browser.waitForExistence(timeout: 30), app.debugDescription)
        let close = app.buttons["Close"]
        guard close.waitForExistence(timeout: 10), close.isHittable else {
            XCTFail("The primary tap did not present the native browser close control")
            return
        }
        tapBrowserClose(close)
        XCTAssertTrue(browser.waitForNonExistence(timeout: 10))
        let list = app.navigationBars["リンク"]
        XCTAssertTrue(list.waitForExistence(timeout: 10))
        XCTAssertTrue(list.isHittable)
    }
    private func linkContextAction(_ link: XCUIElement, title: String) {
        let bar = app.navigationBars["リンク"]
        let tabs = app.tabBars.firstMatch
        recoveryScreenshot("link-context-before-" + title)
        // Bound existence separately. A predicate with seven AX queries can
        // expire while a query is still resolving, despite valid final frames.
        guard bar.waitForExistence(timeout: 45), tabs.waitForExistence(timeout: 45),
            link.waitForExistence(timeout: 45)
        else {
            XCTFail("Link list controls are absent: " + app.debugDescription)
            return
        }
        let rowFrame = link.frame
        let barFrame = bar.frame
        let tabsFrame = tabs.frame
        let enabled = link.isEnabled
        guard enabled, link.isHittable,
            [rowFrame, barFrame, tabsFrame].allSatisfy({
                !$0.isNull && !$0.isInfinite && $0.width > 0 && $0.height > 0
                    && [$0.minX, $0.minY, $0.maxX, $0.maxY].allSatisfy(\.isFinite)
            }), rowFrame.minY >= barFrame.maxY, rowFrame.maxY <= tabsFrame.minY
        else {
            print(
                "LINK_CONTEXT boundaries row=\(rowFrame);bar=\(barFrame);tabs=\(tabsFrame);enabled=\(enabled)"
            )
            print("LINK_CONTEXT unresolved tree=\(app.debugDescription)")
            recoveryScreenshot("link-context-unresolved-" + title)
            XCTFail("Link row is not wholly visible on its actual list screen")
            return
        }
        let text = link.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@", "架空リンクA")).firstMatch
        guard text.waitForExistence(timeout: 10), contained(text, in: rowFrame) else {
            XCTFail("Link text has no visible region inside its own row: " + app.debugDescription)
            return
        }
        // Let XCTest resolve the context-menu owner's native hit point.
        // A single physical long press must open the real menu.
        print("LINK_CONTEXT physical row=\(link.frame);AX-hittable=\(link.isHittable);action=\(title)")
        print("LINK_CONTEXT text=\(text.frame)")
        link.press(forDuration: 2)
        let action = app.buttons[title]
        // Observe the requested menu before taking app snapshots. Capturing a
        // transient presentation must not intervene between input and its result.
        guard action.waitForExistence(timeout: 45) else {
            recoveryScreenshot("link-context-menu-missing-app-" + title)
            recoveryScreenshot("link-context-menu-missing-system-" + title, systemScreen: true)
            print("LINK_CONTEXT menu-missing appState=\(app.state.rawValue)")
            print("LINK_CONTEXT missing-app=" + String(app.debugDescription.prefix(12000)))
            let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
            print("LINK_CONTEXT missing-system=" + String(springboard.debugDescription.prefix(12000)))
            XCTFail("Link menu did not appear after one native long press within 45 seconds")
            return
        }
        guard action.isHittable else {
            XCTFail("Link menu action is not hittable: " + app.debugDescription)
            return
        }
        action.tap()
    }
    func testLegalDocumentsAndIndividualLicenses() {
        tab("設定")
        tap("このアプリについて")
        screen("このアプリについて")
        _ = heading("アプリ情報")
        _ = heading("規約・プライバシー")
        XCTAssertTrue(app.buttons["たくにんの利用規約"].exists)
        XCTAssertTrue(app.buttons["たくにんのプライバシーポリシー"].exists)
        tap("利用規約")
        XCTAssertFalse(app.staticTexts["文書を読み込めませんでした。"].exists)
        XCTAssertTrue(app.navigationBars["利用規約"].exists)
        back(to: "このアプリについて")
        tap("プライバシーポリシー")
        XCTAssertTrue(app.navigationBars["プライバシーポリシー"].exists)
        back(to: "このアプリについて")
        tap("オープンソースライセンス")
        screen("オープンソースライセンス")
        for (index, name) in ["ZIPFoundation", "denpa-schedule-csv", "GRDB.swift"].enumerated() {
            tap(name, searchEarlierRows: index > 0)
            XCTAssertFalse(app.staticTexts["ライセンス情報を読み取れません。"].exists)
            XCTAssertTrue(
                app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Copyright")).firstMatch
                    .exists, app.debugDescription)
            back(to: "オープンソースライセンス")
        }
        back(to: "このアプリについて")
        _ = heading("問い合わせ・配布")
        for title in ["ソースコード", "問い合わせ", "AltStore SourceのURLを共有"] {
            // SwiftUI Link has its own accessibility role; it need not have a
            // static-text child. ShareLink is exposed as a button.
            _ = visible(
                app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", title)).firstMatch
            )
        }
    }
    func testSetupCanBeSkippedAndOffersAllFiles() {
        tab(ui("設定", "Settings"))
        tap(ui("初期設定", "Setup"))
        screen(ui("データを取得", "Download Data"))
        XCTAssertTrue(app.buttons[ui("あとで設定", "Set Up Later")].waitForExistence(timeout: 5))
        captureWarningEvidence("setup-acquisition-normal", anchor: app.navigationBars[ui("データを取得", "Download Data")], viewport: app.frame)
        XCTAssertTrue(app.staticTexts["1 / 6"].exists, app.debugDescription)
        tapSetupNext(from: ui("データを取得", "Download Data"))
        let oneDrive = ui("OneDriveの準備", "Set Up OneDrive")
        screen(oneDrive)
        captureWarningEvidence("setup-onedrive-normal",
                               anchor: visible(app.buttons[ui("学校のファイル一覧を開く", "Open the School’s File List")], navigation: oneDrive))
        // Each figure belongs to its step, and only the step is read out.
        for (id, step) in [
            ("setup-onedrive-figure-add", ui("「ショートカット」か「マイ ファイル」を選びます。どちらでも構いません。", "Choose Shortcuts or My Files. Either one works.")),
            ("setup-onedrive-figure-offline", ui("「オフラインで利用可能にする」をオンにします。中のファイルを1つずつ設定する必要はありません。",
                                                 "Turn on Make Available Offline. You don’t need to do this for each file inside it.")),
        ] {
            let row = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", step)).firstMatch
            captureWarningEvidence(id, anchor: visible(row, navigation: oneDrive))
            XCTAssertTrue(row.label.hasSuffix(step), row.label)
        }
        tapSetupNext(from: oneDrive)
        screen(ui("時間割ファイル", "Timetable Files"))
        for name in [ui("通常時間割", "Regular Timetable"), ui("時間割変更", "Timetable Changes"), ui("試験時間割", "Exam Timetable"), ui("試験返却時間割", "Exam Return Timetable")] {
            _ = visible(app.buttons[ui("\(name)の詳細を見る", "View \(name) Details")], navigation: ui("時間割ファイル", "Timetable Files"))
        }
        captureWarningEvidence("setup-files-normal", anchor: app.buttons[ui("試験返却時間割の詳細を見る", "View Exam Return Timetable Details")])
        tapSetupNext(from: ui("時間割ファイル", "Timetable Files"))
        screen(ui("クラス", "Class"))
        XCTAssertTrue(app.staticTexts["4 / 6"].exists, app.debugDescription)
        tapSetupNext(from: ui("クラス", "Class"))
        screen(ui("通知", "Notifications"))
        XCTAssertTrue(app.buttons[ui("通知をオンにする", "Enable Notifications")].waitForExistence(timeout: 5))
        // The page can be passed without notifications, and the school events are the last thing set up.
        tapSetupNext(from: ui("通知", "Notifications"))
        screen(ui("学校行事", "School Events"))
        XCTAssertTrue(app.staticTexts["6 / 6"].exists, app.debugDescription)
        captureWarningEvidence("setup-events-normal", anchor: app.navigationBars[ui("学校行事", "School Events")], viewport: app.frame)
        XCTAssertTrue(app.buttons[ui("はじめる", "Get Started")].exists && !app.buttons[ui("次へ", "Next")].exists, app.debugDescription)
        tapSetupNext(from: ui("学校行事", "School Events"))
        XCTAssertTrue(app.navigationBars[ui("学校行事", "School Events")].waitForNonExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.tabBars.buttons[ui("設定", "Settings")].waitForExistence(timeout: 5))
        // Finished Setup starts from its first page.
        tap(ui("初期設定", "Setup"))
        screen(ui("データを取得", "Download Data"))
        XCTAssertTrue(app.staticTexts["1 / 6"].exists, app.debugDescription)
    }
}

extension ApplicationChecks {
    private func requireWarning(_ text: String, screen: String, earlier: Bool = false) -> XCUIElement {
        let warning = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        let match = visible(warning, navigation: screen, searchEarlierRows: earlier)
        XCTAssertTrue(match.exists, app.debugDescription)
        return match
    }

    func testDistributedFailuresKeepSavedDataAndClearAfterRetry() {
        let links = ui("リンク", "Links")
        let retained = ui("保存済みの一覧を表示しています。", "Showing the saved links.")
        let status = ui("ステータス", "Status")
        let failure = ui("情報を更新できませんでした。現在の状況は未確認です。", "Unable to update the information. The current status is unchecked.")

        openLinks()
        screen(links)
        captureWarningEvidence("links-network-failed-cached", anchor: requireWarning(retained, screen: links))
        let retry = visible(app.buttons[ui("再試行", "Retry")], navigation: links)
        XCTAssertTrue(retry.isEnabled && retry.isHittable, app.debugDescription)
        tab(ui("設定", "Settings"))
        tap(ui("リンク・シラバス・授業時刻", "Links, Syllabus, and Lesson Times"))
        let account = ui("リンク・シラバス・授業時刻", "Data & Updates")
        screen(account)
        let review = app.buttons[ui("更新を確認", "Check for Updates")]
        XCTAssertTrue(visible(review).isHittable, app.debugDescription)
        review.tap()
        captureWarningEvidence("settings-distributed-revision-failed", anchor: requireWarning(retained, screen: account))
        tap(ui("授業時刻", "Lesson Times"), searchEarlierRows: true)
        screen(ui("授業時刻", "Lesson Times"))
        captureWarningEvidence("data-times-network-revision-failure",
                               anchor: requireWarning(ui("授業時刻を取得できませんでした。", "Unable to download the lesson times."), screen: ui("授業時刻", "Lesson Times")))

        tab(ui("設定", "Settings"))
        visible(app.buttons["settings-status"], navigation: ui("設定", "Settings")).tap()
        screen(status)
        let offline = requireWarning(ui("稼働情報を取得できませんでした。", "Unable to download the service status."), screen: status)
        captureWarningEvidence("status-monitoring-offline", anchor: offline)
        let service = visible(app.buttons["status-service-9028864"], navigation: status, searchEarlierRows: true)
        XCTAssertTrue(service.label.contains(ui("未確認", "Not Checked")), app.debugDescription)
        service.tap()
        screen(ui("たくポケAPI", "Takupoke API"))
        captureWarningEvidence("status-service-unconfirmed", anchor: requireWarning(failure, screen: ui("たくポケAPI", "Takupoke API")))

        app.launchArguments.removeAll { $0 == "--reset-fixture" || $0 == "--warning-network-failure" }
        launchReady()
        openLinks()
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", retained)).firstMatch.exists)
        let savedLink = app.collectionViews.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "架空リンクA"))
        XCTAssertEqual(savedLink.count, 1)
        let savedRow = visible(savedLink.element, navigation: links)
        XCTAssertTrue(savedRow.staticTexts["架空リンクA"].exists)
        captureWarningEvidence("links-network-recovered", anchor: savedRow)
        tab(ui("設定", "Settings"))
        visible(app.buttons["settings-status"], navigation: ui("設定", "Settings")).tap()
        screen(status)
        let statusRow = visible(app.buttons["status-service-9028864"], navigation: status)
        statusRow.tap()
        screen(ui("たくポケAPI", "Takupoke API"))
        let refresh = app.navigationBars[ui("たくポケAPI", "Takupoke API")].buttons[ui("稼働状況を更新", "Update Service Status")]
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in refresh.exists && refresh.isEnabled && refresh.isHittable },
                                              object: refresh)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
        refresh.tap()
        let recovered = requireWarning(ui("正常稼働", "Operational"), screen: ui("たくポケAPI", "Takupoke API"))
        XCTAssertFalse(app.staticTexts[failure].exists, app.debugDescription)
        captureWarningEvidence("status-service-recovered", anchor: recovered)
    }

    func testAuthenticationFailureIsVisibleInSettingsAndSetup() throws {
        let settings = ui("設定", "Settings")
        let accountEntry = ui("リンク・シラバス・授業時刻", "Links, Syllabus, and Lesson Times")
        let accountPage = ui("リンク・シラバス・授業時刻", "Data & Updates")
        let authenticationFailure = ui("認証を完了できませんでした。", "Unable to complete authentication.")
        let lessonTimes = ui("授業時刻", "Lesson Times")
        // Only the lesson times need the school account; the rows above them stay current.
        let dataTitles = [ui("リンク一覧", "Links"), ui("シラバス", "Syllabus"), lessonTimes]
        let needsAttention = ui("要確認", "Needs Attention")
        let upToDate = ui("更新確認済み", "Up to Date")
        let update = ui("更新を確認", "Check for Updates")

        @discardableResult
        func tapRow(_ title: String, on page: String, searchEarlierRows: Bool = false) -> CGFloat {
            let dataDetail = dataTitles.contains(title)
            let matches = dataDetail
                ? app.collectionViews.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(title), "))
                : app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title))
            let row = visible(matches.element(boundBy: 0), navigation: page, searchEarlierRows: searchEarlierRows)
            guard row.waitForExistence(timeout: 5), matches.count == 1,
                  let observed = try? row.snapshot(), observed.elementType == .button, observed.isEnabled,
                  ObservedScreenGeometry.contains(observed.frame, in: bodyViewport(navigation: page),
                                                  scale: UIScreen.main.scale), row.isHittable else {
                XCTFail("Expected one fully visible and operable \(title) button on \(page): " + app.debugDescription)
                return 0
            }
            let frame = observed.frame
            if dataDetail {
                // Activate the row in its trailing area, away from its title.
                let window = app.frame
                let offset = CGVector(dx: frame.minX + frame.width * 0.75 - window.minX, dy: frame.midY - window.minY)
                app.coordinate(withNormalizedOffset: .zero).withOffset(offset).tap()
            } else {
                row.tap()
            }
            return frame.height
        }

        func stateLabel(_ title: String, _ status: String) -> String { "\(title), \(status)" }

        @discardableResult
        func verifyDataRows(_ status: String, on page: String, regularHeight: CGFloat,
                            searchEarlierRows: Bool = false) throws -> XCUIElement {
            let labels = dataTitles.map { stateLabel($0, $0 == lessonTimes ? status : upToDate) }
            let prefixes = dataTitles.map { stateLabel($0, "") }
            let exactLabels = NSPredicate(format: "label IN %@", labels)
            let deadline = ProcessInfo.processInfo.systemUptime + 15
            let scale = UIScreen.main.scale
            let next = ui("次へ", "Next")
            var drags = 0
            var observation = "No List observation"
            var settled: (anchor: XCUIElement, frames: [CGRect], viewport: CGRect)?

            typealias ListObservation = (viewport: CGRect, rows: [any XCUIElementSnapshot])
            func observeLists() -> (appFrame: CGRect, body: CGRect, lists: [ListObservation])? {
                // Read the bars, List, and rows from the same AX snapshot.
                // Separate queries use time needed to observe the result of a drag.
                guard let root = try? app.snapshot(), let nodes = snapshotNodes(in: root) else { return nil }
                let bars = nodes.filter { $0.elementType == .navigationBar && ($0.label == page || $0.identifier == page) }
                let tabs = nodes.filter { $0.elementType == .tabBar }
                guard bars.count == 1, let bar = bars.first, tabs.count <= 1 else { return nil }
                let window = ObservedScreenGeometry.windowFrame(containing: bar.frame, app: root.frame,
                    windows: nodes.filter { $0.elementType == .window }.map(\.frame), scale: scale)
                let body = ObservedScreenGeometry.bodyViewport(app: window, navigation: bar.frame, tab: tabs.first?.frame,
                    keyboards: nodes.filter { $0.elementType == .keyboard }.map(\.frame),
                    footers: nodes.filter { $0.elementType == .button && $0.label == next }.map(\.frame))
                guard usable(body) else { return nil }
                let lists = nodes.filter { $0.elementType == .collectionView }.compactMap { list -> ListObservation? in
                    let viewport = list.frame.intersection(body)
                    guard usable(viewport), let children = snapshotNodes(in: list) else { return nil }
                    let rows = children.filter { node in
                        node.elementType == .button && prefixes.contains { node.label.hasPrefix($0) }
                    }
                    return rows.isEmpty ? nil : (viewport, rows)
                }
                return (root.frame, body, lists)
            }

            while ProcessInfo.processInfo.systemUptime < deadline {
                guard let observed = observeLists() else {
                    observation = "No coherent List observation"
                    RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.2))
                    continue
                }
                let candidates = observed.lists
                let list = candidates.count == 1 ? candidates.first : nil
                let viewport = list?.viewport ?? observed.body
                let rows = list?.rows ?? []
                let ordered = prefixes.map { prefix -> (any XCUIElementSnapshot)? in
                    let matches = rows.filter { $0.label.hasPrefix(prefix) }
                    return matches.count == 1 ? matches.first : nil
                }
                let frames = ordered.map { row -> CGRect? in
                    guard let frame = row?.frame, usable(frame) else { return nil }
                    return frame
                }
                let locatedFrames = frames.compactMap { $0 }
                let bounds = locatedFrames.reduce(CGRect.null) { $0.union($1) }
                observation = "lists=\(candidates.count);labels=\(rows.map(\.label));enabled=\(rows.map(\.isEnabled))"
                    + ";frames=\(frames);viewport=\(viewport);afterDrags=\(drags)"
                if list != nil, rows.count == labels.count, ordered.compactMap({ $0?.label }) == labels,
                   rows.allSatisfy(\.isEnabled), locatedFrames.count == labels.count,
                   ObservedScreenGeometry.contains(bounds, in: viewport, scale: scale) {
                    // Resolve live controls only after all three frames fit.
                    // A List can recycle a row between snapshot and hit test.
                    let buttons = app.collectionViews.buttons.matching(exactLabels).allElementsBoundByAccessibilityElement
                    observation += ";matchingButtons=\(buttons.count)"
                    if buttons.count == labels.count {
                        let operable = buttons.compactMap { button -> (label: String, element: XCUIElement)? in
                            guard let bound = try? button.snapshot(), bound.elementType == .button, bound.isEnabled,
                                  rows.contains(where: { $0.label == bound.label && $0.frame == bound.frame }),
                                  button.isHittable else { return nil }
                            return (bound.label, button)
                        }
                        observation += ";operable=\(operable.map(\.label))"
                        if operable.map(\.label).sorted() == labels.sorted(),
                           let middle = operable.first(where: { $0.label == labels[1] }),
                           ProcessInfo.processInfo.systemUptime <= deadline {
                            settled = (middle.element, locatedFrames, viewport)
                            break
                        }
                    }
                }

                if drags < 6, ProcessInfo.processInfo.systemUptime < deadline,
                   usable(viewport), candidates.count <= 1 {
                    var drag = ObservedScreenGeometry.scrollDrag(for: bounds, in: viewport)
                    if drag == nil, locatedFrames.count < labels.count {
                        // Keep the viewports overlapping when an adjacent row
                        // has no native frame yet. Use the observed group's
                        // order before falling back to the caller's direction.
                        let earlier: Bool
                        if frames[0] == nil, frames[2] != nil { earlier = true }
                        else if frames[2] == nil, frames[0] != nil { earlier = false }
                        else if usable(bounds), bounds.midY != viewport.midY { earlier = bounds.midY < viewport.midY }
                        else { earlier = searchEarlierRows }
                        let offset = viewport.height / 4 * (earlier ? 1 : -1)
                        let start = CGPoint(x: viewport.midX, y: viewport.midY)
                        drag = (start, CGPoint(x: start.x, y: start.y + offset))
                    }
                    if let drag {
                        let origin = app.coordinate(withNormalizedOffset: .zero)
                        let window = observed.appFrame
                        let start = origin.withOffset(CGVector(dx: drag.start.x - window.minX, dy: drag.start.y - window.minY))
                        let end = origin.withOffset(CGVector(dx: drag.end.x - window.minX, dy: drag.end.y - window.minY))
                        drags += 1
                        print("ACQUISITION_ROW_SCROLL page=\(page);drag=\(drags);start=\(drag.start);end=\(drag.end);\(observation)")
                        start.press(forDuration: 0.1, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0)
                        continue
                    }
                }
                RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.2))
            }

            let result = try XCTUnwrap(settled,
                "Expected three unique, fully visible and operable status rows on \(page): \(labels);\(observation);drags=\(drags)")
            // The adjacent action uses the same List and body font. Allow for
            // the scaled symbol and the disclosure indicator in a status row.
            let heightLimit = regularHeight + 8
            print("ACQUISITION_ROWS regularHeight=\(regularHeight);frames=\(result.frames);viewport=\(result.viewport)")
            for frame in result.frames {
                XCTAssertGreaterThanOrEqual(frame.height, 44)
                XCTAssertLessThanOrEqual(frame.height, heightLimit)
            }
            // The distance between centers also measures layout outside
            // the accessibility label, including any empty row space.
            // The lesson times are in a section of their own.
            for (upper, lower) in zip(result.frames.dropLast(), result.frames.dropLast().dropFirst()) {
                XCTAssertEqual(lower.midY - upper.midY, regularHeight, accuracy: 8)
            }
            return result.anchor
        }

        func verifyDetailRow(_ title: String, regularHeight: CGFloat) {
            let rows = app.collectionViews.descendants(matching: .any).matching(
                NSPredicate(format: "label == %@", stateLabel(title, needsAttention)))
            let row = visible(rows.firstMatch, navigation: title, searchEarlierRows: true)
            XCTAssertEqual(rows.count, 1)
            let frame = row.frame
            XCTAssertTrue(usable(frame))
            XCTAssertLessThanOrEqual(frame.height, regularHeight + 8)
        }

        tab(settings)
        tapRow(accountEntry, on: settings)
        screen(accountPage)
        let settingsRowHeight = tapRow(update, on: accountPage)
        captureWarningEvidence("settings-acquisition-authentication-failed",
                               anchor: requireWarning(authenticationFailure, screen: accountPage))
        try verifyDataRows(needsAttention, on: accountPage, regularHeight: settingsRowHeight, searchEarlierRows: true)
        tapRow(lessonTimes, on: accountPage, searchEarlierRows: true)
        screen(lessonTimes)
        verifyDetailRow(lessonTimes, regularHeight: settingsRowHeight)
        captureWarningEvidence("data-times-authentication-failed",
                               anchor: requireWarning(authenticationFailure, screen: lessonTimes))
        back(to: accountPage)
        back(to: settings)

        // Keep the saved data and start Setup with fresh in-memory account state.
        app.launchArguments.removeAll { $0 == "--reset-fixture" }
        launchReady()
        tab(settings)
        tapRow(ui("初期設定", "Setup"), on: settings)
        let setup = ui("データを取得", "Download Data")
        screen(setup)
        XCTAssertFalse(app.staticTexts[authenticationFailure].exists, app.debugDescription)
        let setupRowHeight = tapRow(update, on: setup)
        // The status section sits between the update action and the warnings.
        try verifyDataRows(needsAttention, on: setup, regularHeight: setupRowHeight)
        captureWarningEvidence("setup-acquisition-authentication-failed",
                               anchor: requireWarning(authenticationFailure, screen: setup))
        tapToolbar(ui("あとで設定", "Set Up Later"), bar: setup)
        XCTAssertTrue(app.navigationBars[setup].waitForNonExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.tabBars.buttons[settings].waitForExistence(timeout: 10), app.debugDescription)

        app.launchArguments.removeAll { $0 == "--warning-authentication-failure" }
        launchReady()
        tab(settings)
        tapRow(accountEntry, on: settings)
        screen(accountPage)
        let recoveryRowHeight = tapRow(update, on: accountPage)
        let compact = try verifyDataRows(upToDate, on: accountPage, regularHeight: recoveryRowHeight)
        XCTAssertFalse(app.staticTexts[authenticationFailure].exists, app.debugDescription)
        captureWarningEvidence("settings-authentication-revision-recovered", anchor: compact)
    }
}

extension ApplicationChecks {
    func testUnopenableSavedPDFShowsRecoveryGuidance() {
        let files = ui("時間割ファイル", "Timetable Files")
        let warning = ui("PDFを開けませんでした。元の画面に戻ってファイルを確認してください。", "Unable to open the PDF. Return to the previous screen and check the file.")
        let materials = [(ui("通常時間割", "Regular Timetable"), "file-original"), (ui("試験時間割", "Exam Timetable"), "file-exam-original"),
                         (ui("試験返却時間割", "Exam Return Timetable"), "file-return-original")]
        func openFiles() {
            tab(ui("設定", "Settings"))
            tap(files)
            screen(files)
        }
        func openSavedPDF(_ title: String) {
            tap(ui("\(title)の詳細を見る", "View \(title) Details"))
            screen(title)
            tap(ui("保存済みのPDFを見る", "View Saved PDF"))
        }

        openFiles()
        let failure = app.staticTexts[warning]
        for (title, evidence) in materials {
            openSavedPDF(title)
            XCTAssertTrue(failure.waitForExistence(timeout: 10), app.debugDescription)
            captureWarningEvidence(evidence + "-pdf-unreadable", anchor: failure, viewport: app.frame)
            let close = app.navigationBars[title].buttons[ui("閉じる", "Close")]
            XCTAssertTrue(close.isHittable, app.debugDescription)
            tapBrowserClose(close)
            XCTAssertTrue(failure.waitForNonExistence(timeout: 10), app.debugDescription)
            let recovery = title == ui("通常時間割", "Regular Timetable") ? ui("同じファイルを再取得", "Download Same File Again") : ui("\(title)のファイルを選び直す", "Select \(title) File Again")
            let retry = visible(app.buttons[recovery], navigation: title)
            XCTAssertTrue(retry.isEnabled && retry.isHittable, app.debugDescription)
            if title == ui("試験返却時間割", "Exam Return Timetable") {
                tap("架空返却A")
                let lesson = ui("授業詳細", "Lesson Details")
                screen(lesson)
                let positions = visible(app.buttons[ui("位置情報を取得", "Get Position Information")], navigation: lesson)
                XCTAssertTrue(positions.isEnabled && positions.isHittable)
                positions.tap()
                let reportFailure = requireWarning(ui("PDFを読み取れませんでした。", "Unable to read the PDF."), screen: lesson)
                XCTAssertFalse(app.buttons[ui("位置情報をコピー", "Copy Position Information")].exists)
                captureWarningEvidence("file-return-diagnostic-retrieval-failed", anchor: reportFailure)
                back(to: title)
            }
            back(to: files)
        }

        app.launchArguments.removeAll { $0 == "--warning-corrupt-original" }
        app.launchArguments.append("--warning-lease-unavailable")
        launchReady()
        openFiles()
        let unavailable = app.alerts[ui("保存したPDFを開けませんでした", "Unable to Open Saved PDF")]
        for (title, evidence) in materials {
            openSavedPDF(title)
            XCTAssertTrue(unavailable.waitForExistence(timeout: 10), app.debugDescription)
            let guidance = unavailable.staticTexts[ui("時間割ファイルを再取得するか、選び直してください。", "Download the timetable file again or select it again.")]
            XCTAssertTrue(guidance.exists, app.debugDescription)
            captureWarningEvidence(evidence + "-lease-unavailable", anchor: guidance, viewport: app.frame)
            unavailable.buttons[ui("閉じる", "Close")].tap()
            XCTAssertTrue(unavailable.waitForNonExistence(timeout: 10), app.debugDescription)
            back(to: files)
        }

        app.launchArguments.removeAll { $0 == "--warning-lease-unavailable" }
        launchReady()
        openFiles()
        openSavedPDF(ui("通常時間割", "Regular Timetable"))
        let document = app.descendants(matching: .any)["saved-pdf-document"].firstMatch
        XCTAssertTrue(document.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(failure.exists, app.debugDescription)
        captureWarningEvidence("file-original-pdf-opened", anchor: document, viewport: app.frame)
    }
}

extension ApplicationChecks {
    func testLinksCacheAndPreferencesWarningsRemainDistinct() {
        let list = ui("リンク", "Links")
        let storedReadFailure = ui("保存済みの一覧を読み込めませんでした。", "Unable to load the saved links.")
        let preferencesFailure = ui("一覧の設定を読み込めませんでした。保存済みの設定は変更していません。", "Unable to load the links settings. Saved settings are unchanged.")
        let recovered = ui("読み取れた一覧設定を引き継ぎ、元の設定を端末に保全しました。", "Recovered links settings are in use. The original settings are kept on this device.")

        openLinks()
        captureWarningEvidence("links-preferences-unreadable", anchor: requireWarning(preferencesFailure, screen: list))
        captureWarningEvidence("links-cache-unreadable", anchor: requireWarning(storedReadFailure, screen: list))
        let acquire = app.buttons[ui("再試行", "Retry")]
        XCTAssertTrue(visible(acquire).isHittable, app.debugDescription)

        app.launchArguments.removeAll {
            $0 == "--warning-links-cache-unreadable" || $0 == "--warning-links-preferences-unreadable" || $0 == "--warning-network-failure"
        }
        app.launchArguments.append("--warning-links-preferences-recoverable")
        launchReady()
        openLinks()
        captureWarningEvidence("links-preferences-partially-recovered", anchor: requireWarning(recovered, screen: list))
        tap(ui("一覧の個人設定を再読み込み", "Reload Links Preferences"))
        XCTAssertTrue(app.staticTexts[recovered].waitForNonExistence(timeout: 10), app.debugDescription)
        let savedLink = visible(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "架空リンクA")).firstMatch)
        XCTAssertTrue(savedLink.exists && savedLink.isHittable, app.debugDescription)
        XCTAssertFalse(app.staticTexts[preferencesFailure].exists, app.debugDescription)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", storedReadFailure)).firstMatch.exists)
        captureWarningEvidence("links-preferences-recovered", anchor: savedLink)
    }

    func testUnhandledLinkAndBundleErrorsShowTheirOwnMessages() {
        openLinks()
        let target = visible(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "架空リンクA")).firstMatch)
        XCTAssertTrue(target.isHittable, app.debugDescription)
        target.tap()
        let failure = app.alerts[ui("リンクを開けませんでした", "Unable to Open Link")]
        XCTAssertTrue(failure.waitForExistence(timeout: 10), app.debugDescription)
        let guidance = failure.staticTexts[ui("対応するアプリが入っているか確認してください。", "Check that a compatible app is installed.")]
        XCTAssertTrue(guidance.exists, app.debugDescription)
        captureWarningEvidence("links-open-app-failed", anchor: guidance, viewport: app.frame)
        failure.buttons[ui("閉じる", "Close")].tap()
        XCTAssertTrue(failure.waitForNonExistence(timeout: 10), app.debugDescription)
        screen(ui("リンク", "Links"))

        tab(ui("設定", "Settings"))
        tap(ui("このアプリについて", "About"))
        screen(ui("このアプリについて", "About"))
        tap(ui("利用規約", "Terms of Use"))
        screen(ui("利用規約", "Terms of Use"))
        captureWarningEvidence("support-legal-document-unreadable",
                               anchor: requireWarning(ui("文書を読み込めませんでした。", "Unable to load the document."), screen: ui("利用規約", "Terms of Use")))
        back(to: ui("このアプリについて", "About"))
        tap(ui("オープンソースライセンス", "Open Source Licenses"))
        screen(ui("オープンソースライセンス", "Open Source Licenses"))
        tap("ZIPFoundation")
        screen("ZIPFoundation")
        captureWarningEvidence("support-license-unreadable",
                               anchor: requireWarning(ui("ライセンス情報を読み取れません。", "Unable to load license information."), screen: "ZIPFoundation"))
    }
}

extension ApplicationChecks {
    func testFileDetailWarningsDistinguishParseAndAcquisitionFailures() {
        let list = ui("時間割ファイル", "Timetable Files")
        let ordinary = ui("通常時間割", "Regular Timetable"), changes = ui("時間割変更", "Timetable Changes"), exam = ui("試験時間割", "Exam Timetable"), returns = ui("試験返却時間割", "Exam Return Timetable")
        let code = ui("エラーコード、P12 / R126（1ページ目）", "Error Code, P12 / R126 (Page 1)")
        func openFiles() {
            tab(ui("設定", "Settings"))
            tap(list)
            screen(list)
        }
        func open(_ title: String, earlier: Bool = false) {
            tap(ui("\(title)の詳細を見る", "View \(title) Details"), searchEarlierRows: earlier)
            screen(title)
        }

        openFiles()
        for (title, identifier) in [(ordinary, "file-normal-parse-failed-code"),
                                     (returns, "file-exam-return-parse-failed-code")] {
            open(title)
            let failure = visible(app.staticTexts["pdf-failure-code"], navigation: title)
            XCTAssertEqual(failure.label, code, app.debugDescription)
            captureWarningEvidence(identifier, anchor: failure)
            XCTAssertTrue(app.staticTexts["pdf-failure-message"].exists, app.debugDescription)
            back(to: list)
        }
        open(changes, earlier: true)
        captureWarningEvidence("file-changes-parse-failed",
                               anchor: requireWarning(ui("XLSXの構造を読み取れません。", "Unable to read the XLSX structure."), screen: changes))
        let year = visible(app.textFields.firstMatch, navigation: changes, searchEarlierRows: true)
        XCTAssertTrue(year.isHittable, app.debugDescription)
        tapForKeyboard { year.tap() }
        year.typeText("1899")
        let invalid = app.staticTexts[ui("西暦1900〜9998の学校年度を入力してください。", "Enter a school year from 1900 through 9998.")]
        XCTAssertTrue(invalid.waitForExistence(timeout: 10), app.debugDescription)
        captureWarningEvidence("file-changes-invalid-year", anchor: invalid, viewport: app.frame)

        app.launchArguments.removeAll { $0 == "--warning-material-parse-failures" }
        app.launchArguments.append("--warning-material-acquisition-failures")
        launchReady()
        openFiles()
        for (title, identifier) in [(ordinary, "file-normal-acquisition-failed"),
                                     (exam, "file-exam-acquisition-failed"),
                                     (returns, "file-exam-return-acquisition-failed")] {
            open(title)
            let warning = requireWarning(ui("ファイルを選び直してください。", "Select the file again."), screen: title)
            XCTAssertFalse(app.staticTexts["pdf-failure-code"].exists, app.debugDescription)
            captureWarningEvidence(identifier, anchor: warning)
            if title != ordinary {
                if title == exam {
                    let chooseAgain = requireWarning(ui("ファイルの自動更新確認には、このPDFをもう一度選んでください。", "Select this PDF again to enable automatic update checks."), screen: title)
                    captureWarningEvidence("files-access-expired-reselection", anchor: chooseAgain)
                }
                let removal = visible(app.buttons[ui("選択を解除", "Clear Selection")], navigation: title)
                XCTAssertTrue(removal.isHittable, app.debugDescription)
                removal.tap()
                let confirmation = app.alerts[ui("\(title)の選択を解除しますか？", "Clear the selection for \(title)?")]
                XCTAssertTrue(confirmation.waitForExistence(timeout: 10), app.debugDescription)
                let id = title == exam ? "file-exam-confirm-removal" : "file-exam-return-confirm-removal"
                let impactText = ui("端末に保存したこの資料のPDF、解析結果、訂正内容、関連する通知が削除されます。復旧時の退避コピーも、この資料と特定して個別に削除できるものは削除します。OneDriveなどの元ファイルは残ります。",
                                    "This deletes the PDF, analysis results, corrections, and related notifications saved on this device. Recovery backups that can be identified and deleted individually for this document are also deleted. The original files in OneDrive or other providers are kept.")
                let impact = confirmation.staticTexts.matching(NSPredicate(format: "label == %@", impactText)).element
                XCTAssertTrue(impact.exists && confirmation.buttons[ui("選択を解除", "Clear Selection")].exists, app.debugDescription)
                captureWarningEvidence(id, anchor: impact, viewport: app.frame)
                confirmation.buttons[ui("キャンセル", "Cancel")].tap()
                XCTAssertTrue(confirmation.waitForNonExistence(timeout: 10), app.debugDescription)
            }
            back(to: list)
        }
    }

    func testMaterialsStoreReadFailureDoesNotBecomeUnselected() {
        let retry = ui("再試行", "Retry")
        let failure = ui("データを読み込めませんでした。", "Unable to load the data.")
        let materials = ui("時間割ファイル", "Timetable Files")
        captureWarningEvidence("home-primary-store-unreadable", anchor: requireWarning(failure, screen: ui("たくポケ", "Takupoke")))
        let homeRetry = visible(app.buttons[retry], navigation: ui("たくポケ", "Takupoke"))
        XCTAssertTrue(homeRetry.isHittable, app.debugDescription)
        homeRetry.tap()
        XCTAssertTrue(app.staticTexts[failure].waitForExistence(timeout: 10), app.debugDescription)

        tab(ui("時間割", "Timetable"))
        let weekRetry = visible(app.buttons[retry], navigation: ui("時間割", "Timetable"))
        XCTAssertTrue(weekRetry.isEnabled && weekRetry.isHittable, app.debugDescription)
        captureWarningEvidence("week-material-load-failed", anchor: weekRetry)
        tab(ui("設定", "Settings"))
        tap(materials)
        screen(materials)
        let reload = visible(app.buttons[ui("保存情報を再読み込み", "Reload Saved Information")].firstMatch, navigation: materials)
        XCTAssertTrue(reload.isHittable, app.debugDescription)
        captureWarningEvidence("files-materials-database-unreadable", anchor: reload)
        let selection = app.buttons[ui("通常時間割のファイルを選ぶ", "Select Regular Timetable File")]
        XCTAssertTrue(selection.exists, app.debugDescription)
        XCTAssertFalse(selection.isEnabled, app.debugDescription)

        app.launchArguments.removeAll { $0 == "--warning-material-store-unreadable" || $0 == "--reset-fixture" }
        launchReady()
        tab(ui("設定", "Settings"))
        tap(materials)
        screen(materials)
        XCTAssertFalse(reload.exists, app.debugDescription)
        let original = visible(app.buttons[ui("通常時間割の詳細を見る", "View Regular Timetable Details")], navigation: materials)
        XCTAssertTrue(original.isHittable && original.isEnabled, app.debugDescription)
        captureWarningEvidence("files-materials-database-recovered", anchor: original)
    }
}

extension ApplicationChecks {
    func testFirstAcquisitionFailureOpensRecoveryFromListAndSetup() {
        let list = ui("リンク", "Links"), data = ui("リンク・シラバス・授業時刻", "Data & Updates")
        let network = ui("一覧を取得できませんでした。通信状態を確認して再試行してください。",
                         "Unable to download the links. Check your connection and retry.")
        openLinks()
        let warnings = app.collectionViews.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", network))
        let warning = visible(warnings.element, navigation: list, matchingSnapshot: {
            $0.elementType == .staticText && $0.label.contains(network)
        })
        XCTAssertTrue(warning.exists, app.debugDescription)
        captureWarningEvidence("links-network-first-failed", anchor: warning)
        XCTAssertTrue(visible(app.buttons[ui("再試行", "Retry")], navigation: list).isHittable, app.debugDescription)
        tab(ui("設定", "Settings"))
        tap(ui("リンク・シラバス・授業時刻", "Links, Syllabus, and Lesson Times"))
        screen(data)
        XCTAssertTrue(visible(app.buttons[ui("学校アカウントで取得", "Download with School Account")], navigation: data).isHittable, app.debugDescription)

        app.launchArguments.removeAll { $0 == "--warning-network-failure" }
        app.launchArguments.append("--warning-authentication-failure")
        launchReady()
        // The links recover without a sign-in, although the school account is refused.
        openLinks()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "架空リンクA")).firstMatch
            .waitForExistence(timeout: 15), app.debugDescription)
        tab(ui("設定", "Settings"))
        tap(ui("初期設定", "Setup"))
        let setup = ui("データを取得", "Download Data")
        screen(setup)
        tap(ui("学校アカウントで取得", "Download with School Account"))
        let authentication = requireWarning(ui("認証を完了できませんでした。", "Unable to complete authentication."), screen: setup)
        XCTAssertFalse(authentication.label.localizedCaseInsensitiveContains(ui("保存済み", "saved")), app.debugDescription)
        captureWarningEvidence("setup-initial-links-authentication-failed", anchor: authentication)
        tapToolbar(ui("あとで設定", "Set Up Later"), bar: setup)
        XCTAssertTrue(app.tabBars.buttons[ui("設定", "Settings")].waitForExistence(timeout: 10), app.debugDescription)
    }
}

extension ApplicationChecks {
    /// The campus-only links need the school network once; the app asks for no sign-in and opens no browser.
    func testCampusLinksAppearAtSchoolAndStayAwayFromIt() {
        let list = ui("リンク", "Links"), account = ui("リンク・シラバス・授業時刻", "Data & Updates"), detail = ui("リンク一覧", "Links")
        let hint = ui("学内ネットワークに接続すると、学内限定のリンクも表示されます。", "Connect to the school network to see campus-only links as well.")
        func link(_ title: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
        }

        openLinks()
        XCTAssertTrue(visible(link("架空リンクA"), navigation: list).exists)
        captureWarningEvidence("links-outside-school", anchor: visible(app.staticTexts[hint], navigation: list))
        XCTAssertFalse(link("架空学内リンク").exists)
        XCTAssertFalse(app.buttons[ui("再試行", "Retry")].exists, "Being away from school is not a failure")
        tab(ui("設定", "Settings"))
        tap(ui("リンク・シラバス・授業時刻", "Links, Syllabus, and Lesson Times"))
        screen(account)
        // By its whole label: other rows start with the same word.
        visible(app.buttons["\(detail), \(ui("更新確認済み", "Up to Date"))"], navigation: account).tap()
        let reason = requireWarning(ui("学内ネットワークに接続すると、学内限定のリンクを自動で取得します。",
                                       "Campus-only links are downloaded automatically when you connect to the school network."), screen: detail)
        captureWarningEvidence("links-outside-school-detail", anchor: reason)

        app.launchArguments.removeAll { $0 == "--reset-fixture" || $0 == "--outside-school" }
        launchReady()
        openLinks()
        let campus = link("架空学内リンク")
        XCTAssertTrue(campus.waitForExistence(timeout: 15), app.debugDescription)
        captureWarningEvidence("links-at-school", anchor: visible(app.staticTexts["架空の説明"], navigation: list))
        XCTAssertFalse(app.staticTexts[hint].exists)

        app.launchArguments.append("--outside-school")
        launchReady()
        openLinks()
        XCTAssertTrue(visible(link("架空リンクA"), navigation: list).exists)
        XCTAssertTrue(visible(campus, navigation: list).exists, "The saved campus-only links stay")
        XCTAssertFalse(app.staticTexts[hint].exists)
    }

    /// OneDrive is prepared outside the app, so Setup must survive the browser and the end of the app.
    func testSetupOpensTheFileListAndContinuesWhereItWasLeft() throws {
        let data = ui("データを取得", "Download Data"), oneDrive = ui("OneDriveの準備", "Set Up OneDrive")
        let files = ui("時間割ファイル", "Timetable Files"), settings = ui("設定", "Settings")
        XCTAssertTrue(app.navigationBars[data].waitForExistence(timeout: 45), app.debugDescription)
        tapSetupNext(from: data)
        screen(oneDrive)
        XCTAssertTrue(app.staticTexts["2 / 6"].exists, app.debugDescription)
        let open = visible(app.buttons[ui("学校のファイル一覧を開く", "Open the School’s File List")], navigation: oneDrive)
        XCTAssertTrue(open.isEnabled && open.isHittable, app.debugDescription)
        let requests = try XCTUnwrap(browserFixture).pageRequests
        open.tap()
        let page = app.staticTexts[LoopbackBrowserFixture.pageText]
        XCTAssertTrue(page.waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertEqual(browserFixture?.pageRequests, requests + 1)
        let close = app.buttons["Close"]
        XCTAssertTrue(close.waitForExistence(timeout: 10) && close.isHittable, app.debugDescription)
        tapBrowserClose(close)
        XCTAssertTrue(page.waitForNonExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(staysOpen(open, seconds: 3), "Closing the browser also closed Setup: " + app.debugDescription)
        tapSetupNext(from: oneDrive)
        screen(files)

        app.launchArguments.removeAll { $0 == "--reset-fixture" }
        launchReady(waitForReadyMarker: false)
        XCTAssertTrue(app.navigationBars[files].waitForExistence(timeout: 45), app.debugDescription)
        XCTAssertTrue(app.staticTexts["3 / 6"].exists, app.debugDescription)
        tapToolbar(ui("あとで設定", "Set Up Later"), bar: files)
        XCTAssertTrue(app.navigationBars[files].waitForNonExistence(timeout: 10), app.debugDescription)
        confirmNativeLocale(in: app)

        // Setup that was ended starts from its first page again.
        tab(settings)
        tap(ui("初期設定", "Setup"))
        screen(data)
        XCTAssertTrue(app.staticTexts["1 / 6"].exists, app.debugDescription)

        // Setup opened from Settings also continues, although the app was set up before.
        tapSetupNext(from: data)
        screen(oneDrive)
        app.launchArguments.removeAll { $0 == "--setup" }
        launchReady(waitForReadyMarker: false)
        XCTAssertTrue(app.navigationBars[oneDrive].waitForExistence(timeout: 45), app.debugDescription)
        XCTAssertTrue(app.staticTexts["2 / 6"].exists, app.debugDescription)
        // Setup covers the marker with the app's language, which an image needs; it was read above, after Setup had closed.
        captureWarningEvidence("setup-continued-onedrive", anchor: app.navigationBars[oneDrive], viewport: app.frame)
        tapToolbar(ui("あとで設定", "Set Up Later"), bar: oneDrive)
        XCTAssertTrue(app.navigationBars[oneDrive].waitForNonExistence(timeout: 10), app.debugDescription)
        confirmNativeLocale(in: app)
    }

    func testArtElectiveChoiceNarrowsTheTimetable() {
        let timetable = ui("時間割", "Timetable"), settings = ui("設定", "Settings"), classTitle = ui("クラス", "Class")
        let picker = ui("芸術の選択科目", "Art Elective"), none = ui("未選択", "Not Selected"), art = ui("美術", "Art")
        func card(_ subject: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "label CONTAINS %@", subject)).firstMatch
        }
        func openClass() {
            tab(settings)
            visible(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", classTitle)).firstMatch, navigation: settings).tap()
            screen(classTitle)
        }
        func row() -> XCUIElement {
            visible(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", picker)).firstMatch, navigation: classTitle)
        }
        func requireChoice(_ choice: String) {
            let element = row()
            XCTAssertTrue(element.label.contains(choice) || (element.value as? String)?.contains(choice) == true, app.debugDescription)
        }

        /// The widgets' file names the same options as the timetable, with the printed rooms.
        func requireWidgets(_ electives: String) {
            let label = app.staticTexts["fixture-widget-snapshot"]
            var seen: [String] = []
            let written = waitThenLookAgain(timeout: 20) {
                let summary = label.exists ? label.label : "no label"
                if seen.last != summary { seen.append(summary) }
                return summary.contains(";electives=" + electives + ";personal=")
            }
            XCTAssertTrue(written, "Widget snapshots: " + seen.joined(separator: " | "))
        }

        tab(timetable)
        XCTAssertTrue(card("芸術（音楽・美術・書道）").waitForExistence(timeout: 30), app.debugDescription)
        requireWidgets("芸術（音楽•美術•書道） a・b・c")
        // The whole grid is taller than the screen, so the image is taken at a card.
        captureWarningEvidence("art-elective-every-option", anchor: visible(card("芸術（音楽・美術・書道）"), navigation: timetable))
        openClass()
        requireChoice(none)
        let international = app.switches[ui("留学生向けの授業も表示", "Also Show Lessons for International Students")]
        XCTAssertTrue(international.exists && row().frame.minY >= international.frame.maxY, app.debugDescription)
        row().tap()
        let option = app.buttons.matching(NSPredicate(format: "label == %@", art)).firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 10) && option.isHittable, app.debugDescription)
        option.tap()
        XCTAssertTrue(option.waitForNonExistence(timeout: 10), app.debugDescription)
        requireChoice(art)
        captureWarningEvidence("art-elective-chosen", anchor: row())

        for relaunched in [false, true] {
            if relaunched {
                app.launchArguments.removeAll { $0 == "--reset-fixture" }
                launchReady()
            }
            tab(timetable)
            let chosen = card("芸術（美術）")
            XCTAssertTrue(chosen.waitForExistence(timeout: 30), app.debugDescription)
            XCTAssertTrue(chosen.label.contains("架空美術室") && !chosen.label.contains("架空音楽室"), chosen.label)
            XCTAssertFalse(card("芸術（音楽・美術・書道）").exists, app.debugDescription)
            requireWidgets("芸術（美術） b")
        }
        captureWarningEvidence("art-elective-timetable", anchor: visible(card("芸術（美術）"), navigation: timetable))
    }
}

extension ApplicationChecks {
    func testFileOperationShowsCancellationAndSaveFailure() {
        let files = ui("時間割ファイル", "Timetable Files"), ordinary = ui("通常時間割", "Regular Timetable")
        func openFiles() {
            tab(ui("設定", "Settings"))
            tap(files)
            screen(files)
        }

        openFiles()
        let refresh = ui("選択したファイルの更新を確認", "Check Selected Files for Updates")
        tap(refresh)
        let cancel = visible(app.buttons[ui("処理を中止", "Stop Processing")], navigation: files)
        XCTAssertTrue(cancel.isEnabled && cancel.isHittable, app.debugDescription)
        XCTAssertTrue(app.buttons[refresh].exists && !app.buttons[refresh].isEnabled, app.debugDescription)
        // Cancel only after the row shows the held download, so that its change of status is what is checked.
        let active = app.descendants(matching: .any)["file-check-active-timetable"].firstMatch
        let downloading = XCTNSPredicateExpectation(predicate: NSPredicate(
            format: "exists == true AND label CONTAINS %@", ui("ファイルを取得中", "Downloading File…")), object: active)
        // The app itself allows 30 s before the download begins.
        XCTAssertEqual(XCTWaiter.wait(for: [downloading], timeout: 60), .completed, app.debugDescription)
        captureWarningEvidence("files-work-in-progress", anchor: cancel)
        cancel.tap()
        let ending = ui("中止しました・終了待ち", "Canceled · Waiting for Completion")
        let waiting = requireWarning(ending, screen: files)
        // The row above the button follows the work too. It kept its first status, such as "downloading",
        // for the rest of the visit (seen in the images of 51789628060).
        XCTAssertTrue(active.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(active.label.contains(ending), active.label)
        captureWarningEvidence("files-cancellation-awaiting-termination", anchor: waiting)
        // The file's own row says so too; the text found above can belong to either row.
        let details = ui("通常時間割の詳細を見る", "View Regular Timetable Details")
        let held = visible(app.buttons[details], navigation: files)
        XCTAssertEqual((held.value as? String)?.contains(ending), true, app.debugDescription)
        XCTAssertTrue(FileManager.default.createFile(atPath: fileRelease.path, contents: nil))
        // The check's own result replaces the generic cancellation line (#237). It appears when
        // the held worker returns (ApplicationFixture.beforeFileRead, after the file above). Wait on the
        // file's row that is on screen now; the lazy list can omit the rows that are scrolled away.
        // The app settles the held worker on a utility queue. At a load of 404 the row was still there
        // after 60 s although the check's result was already shown (51789628060); it must still go away.
        let settled = XCTNSPredicateExpectation(predicate: NSPredicate(
            format: "exists == true AND value CONTAINS %@", ui("確認を中止しました", "Check Canceled")), object: app.buttons[details])
        XCTAssertEqual(XCTWaiter.wait(for: [settled], timeout: 150), .completed, app.debugDescription)
        XCTAssertFalse(FileManager.default.fileExists(atPath: fileRelease.path),
                       "The held file read ended by its time limit, not by this check")
        let cancelledText = ui("更新確認を中止しました。", "The update check was canceled.")
        let cancelled = visible(app.descendants(matching: .any)["file-check-result"].firstMatch, navigation: files, searchEarlierRows: true)
        XCTAssertTrue(cancelled.label.contains(cancelledText), cancelled.label)
        captureWarningEvidence("files-cancellation-completed", anchor: cancelled)
        // The active rows belong between these two. Both must be on screen, or the lazy list could omit a stale one.
        let above = visible(app.descendants(matching: .any)["files-automatic-checks"].firstMatch, navigation: files,
                            searchEarlierRows: true)
        let body = bodyViewport(navigation: files)
        XCTAssertTrue(contained(above, in: body) && contained(app.buttons[refresh], in: body), app.debugDescription)
        XCTAssertFalse(app.descendants(matching: .any).matching(NSPredicate(
            format: "identifier BEGINSWITH %@", "file-check-active-")).firstMatch.exists,
            "A finished check must leave no active file row above its result")
        let normal = visible(app.buttons[details], navigation: files)
        XCTAssertTrue(normal.isEnabled && normal.isHittable, app.debugDescription)
        XCTAssertEqual((normal.value as? String)?.contains(ui("確認を中止しました", "Check Canceled")), true, app.debugDescription)
        normal.tap()
        screen(ordinary)
        _ = heading(ui("件数", "Count"))

        app.launchArguments.removeAll { $0 == "--warning-file-waiting" }
        app.launchArguments.append("--warning-file-save")
        launchReady()
        openFiles()
        tap(ui("通常時間割の詳細を見る", "View Regular Timetable Details"))
        screen(ordinary)
        tap(ui("このファイルの更新を確認", "Check This File for Updates"))
        let failed = requireWarning(ui("端末内の保存情報を読み取れません。既存データを保護するため更新を停止しました。", "Unable to read data stored on this device. The update stopped to protect existing data."), screen: ordinary,
                                    earlier: true)
        captureWarningEvidence("files-save-failed", anchor: failed)

        app.launchArguments.removeAll { $0 == "--warning-file-save" }
        app.launchArguments += ["--warning-cancelled-change", "--auxiliary-store-day"]
        launchReady()
        let home = ui("たくポケ", "Takupoke")
        let lesson = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "架空科目A")).firstMatch
        let retained = visible(lesson, navigation: home)
        XCTAssertTrue(retained.isHittable, app.debugDescription)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@",
                                                           ui("時間割変更を取得できませんでした", "Unable to download the document for Timetable Changes"))).firstMatch.exists)
        captureWarningEvidence("home-change-cancelled", anchor: retained)
    }
}

extension ApplicationChecks {
    func testSetupAndMaterialsCancelTheNativeFilePicker() {
        let files = ui("時間割ファイル", "Timetable Files")
        func openAndCancel(_ file: String, instruction: String, checkpoint: String) {
            tap(ui("\(file)のファイルを選ぶ", "Select \(file) File"))
            let guide = app.staticTexts[instruction].firstMatch
            XCTAssertTrue(guide.waitForExistence(timeout: 15), app.debugDescription)
            var cancelCenter: CGPoint?
            var ambiguous = false
            var observation = "no application snapshot"
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                // Walk the observed Files subtree without resolving another
                // live element across the remote document service boundary.
                guard let root = try? self.app.snapshot(), self.usable(root.frame),
                      let nodes = self.snapshotNodes(in: root) else { return false }
                let bars = nodes.filter {
                    $0.elementType == .navigationBar && $0.identifier == "FullDocumentManagerViewControllerNavigationBar"
                }
                observation = "Files navigation bars=\(bars.count)"
                if bars.count > 1 { ambiguous = true; return true }
                guard let observed = bars.first, self.usable(observed.frame), root.frame.contains(observed.frame),
                      observed.isEnabled else { return false }
                let matches = observed.children.filter {
                    $0.elementType == .button && ($0.identifier == "Cancel" || ["Cancel", "キャンセル"].contains($0.label))
                }
                observation += ", Cancel buttons=\(matches.count)"
                if matches.count > 1 { ambiguous = true; return true }
                guard let button = matches.first, self.usable(button.frame), observed.frame.contains(button.frame),
                      root.frame.contains(button.frame), button.isEnabled else { return false }
                cancelCenter = CGPoint(x: button.frame.midX, y: button.frame.midY)
                return true
            }, object: app)
            // The remote Files bar appeared up to 15.5 s after the guide under first-boot load
            // (probe 49521685732, 2026-12-15); 10 s failed 11 of 11 earlier runs.
            guard XCTWaiter.wait(for: [ready], timeout: 30) == .completed,
                  !ambiguous, cancelCenter != nil else {
                XCTFail("Files must expose one visible, enabled Cancel button (\(observation)): " + app.debugDescription)
                return
            }
            // The snapshot reports the remote Files subtree relative to its host view (y=119),
            // so its Cancel centre (y=32) missed the button at screen y=151. The live query of
            // the same single button reports screen coordinates, which the native touch uses.
            let liveCancel = app.navigationBars["FullDocumentManagerViewControllerNavigationBar"].buttons
                .matching(NSPredicate(format: "identifier == %@ OR label IN %@", "Cancel", ["Cancel", "キャンセル"]))
            let button = liveCancel.element(boundBy: 0)
            guard liveCancel.count == 1, usable(button.frame),
                  app.frame.contains(button.frame), button.isEnabled else {
                XCTFail("Files must expose one live, enabled Cancel button: " + app.debugDescription)
                return
            }
            let screenPoint = CGPoint(x: button.frame.midX, y: button.frame.midY)
            captureWarningEvidence(checkpoint, anchor: guide, viewport: app.frame, systemScreen: true)
            print("FILES_CANCEL screen-point=\(screenPoint) snapshot-point=\(cancelCenter!)")
            do {
                try NativeTestContacts.send([.init(start: screenPoint, end: screenPoint, duration: 0.05, pauseAfterLift: 0)],
                                            named: "Cancel native file picker")
            } catch {
                XCTFail("Native Files cancellation contact failed: \(error)")
                return
            }
            XCTAssertTrue(guide.waitForNonExistence(timeout: 15), app.debugDescription)
            screen(files)
            XCTAssertFalse(app.buttons[ui("\(file)の詳細を見る", "View \(file) Details")].exists, app.debugDescription)
        }

        tab(ui("設定", "Settings"))
        tap(files)
        screen(files)
        openAndCancel(ui("通常時間割", "Regular Timetable"), instruction: ui("通常時間割のPDFを選んでください", "Select the Regular Timetable PDF"), checkpoint: "files-native-picker-cancel")
        back(to: ui("設定", "Settings"))
        tap(ui("初期設定", "Setup"))
        screen(ui("データを取得", "Download Data"))
        tapSetupNext(from: ui("データを取得", "Download Data"))
        tapSetupNext(from: ui("OneDriveの準備", "Set Up OneDrive"))
        screen(files)
        openAndCancel(ui("時間割変更", "Timetable Changes"), instruction: ui("時間割変更のExcelファイルを選んでください", "Select the Excel file for Timetable Changes"),
                      checkpoint: "setup-file-picker-cancel")
    }
}

extension ApplicationChecks {
    func testRetentionShowsStoreReadFailureAndPeriodChangeConfirmation() {
        let readError = ui("保存期間の管理情報を読み込めませんでした。端末のロック状態と保存先を確認して再試行してください。", "Unable to read the retention record. Check that the device is unlocked and storage is available, then retry.")
        let warning = app.staticTexts[readError]
        XCTAssertTrue(warning.waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertFalse(app.tabBars.buttons[ui("ホーム", "Home")].exists, app.debugDescription)
        confirmNativeLocale(in: app, blockedRetention: true)
        captureWarningEvidence("retention-marker-unreadable", anchor: warning, viewport: app.frame)
        let retry = app.buttons[ui("再試行", "Retry")]
        XCTAssertTrue(retry.isEnabled && retry.isHittable, app.debugDescription)
        retry.tap()
        XCTAssertTrue(warning.waitForExistence(timeout: 30), app.debugDescription)

        app.launchArguments.removeAll { $0 == "--warning-retention-unreadable" }
        app.launchArguments.append("--warning-retention-prior-period")
        launchReady(waitForReadyMarker: false)
        let changed = app.alerts[ui("保存データを削除しました", "Saved Data Deleted")]
        XCTAssertTrue(changed.waitForExistence(timeout: 45), app.debugDescription)
        let later = changed.buttons[ui("あとで", "Later")]
        XCTAssertTrue(later.isEnabled && later.isHittable, app.debugDescription)
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(contained(changed, in: app.frame))
        let changeLabel = changed.label
        let changeScreenshot = app.screenshot()
        later.tap()
        XCTAssertTrue(changed.waitForNonExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.tabBars.buttons[ui("ホーム", "Home")].waitForExistence(timeout: 30), app.debugDescription)
        confirmNativeLocale(in: app)
        saveWarningEvidence("retention-period-changed-dialog", screenshot: changeScreenshot, label: changeLabel)
        XCTAssertFalse(warning.exists, app.debugDescription)
    }
}

extension ApplicationChecks {
    func testPreviouslySavedScopeAndLegacyTimetableWarningsAreReadable() {
        let files = ui("時間割ファイル", "Timetable Files"), ordinary = ui("通常時間割", "Regular Timetable"), changes = ui("時間割変更", "Timetable Changes")
        let home = ui("たくポケ", "Takupoke"), week = ui("時間割", "Timetable")
        let unavailable = ui("選択したクラスは現在の解析結果にありません。選択は保持しています。", "The selected class is missing from the current results. Your selection was kept.")
        func openFiles() {
            tab(ui("設定", "Settings"))
            tap(files)
            screen(files)
        }

        captureWarningEvidence("home-normal-period-unconfirmed",
                               anchor: requireWarning(ui("通常時間割の学期を確認できません。", "Unable to confirm the term for the Regular Timetable."), screen: home))
        openFiles()
        tap(ui("通常時間割の詳細を見る", "View Regular Timetable Details"))
        screen(ordinary)
        captureWarningEvidence("file-normal-old-parser-result",
                               anchor: requireWarning(ui("旧版の解析結果には文字順の誤りが含まれる場合があります。", "Results from older versions may contain text in the wrong order."), screen: ordinary))

        app.launchArguments.removeAll { $0 == "--warning-legacy-timetable" || $0 == "--normal-only" }
        app.launchArguments.append("--warning-unavailable-class")
        launchReady()
        let missing = ui("このクラスの通常時間割がありません。", "No Regular Timetable is available for this class.")
        captureWarningEvidence("home-selected-class-unavailable", anchor: requireWarning(missing, screen: home))
        tab(week)
        let saved = requireWarning(ui("保存したクラスの一部は現在の資料にありません。選択は保持しています。",
            "Some saved classes are missing from the current document. Your selections were kept."), screen: week)
        XCTAssertEqual(app.buttons["timetable-class-selection"].label, ui("クラス、1-IT", "Class, 1-IT"))
        captureWarningEvidence("week-selected-class-unavailable", anchor: saved)
        openFiles()
        tap(ui("時間割変更の詳細を見る", "View Timetable Changes Details"))
        screen(changes)
        captureWarningEvidence("file-changes-unavailable-class", anchor: requireWarning(unavailable, screen: changes))
    }

    func testFirstTimetableAcquisitionFailureExplainsReselection() {
        let warning = ui("通常時間割を取得できませんでした。ファイルを選び直してください。", "Unable to download Regular Timetable. Select the file again.")
        captureWarningEvidence("home-timetable-acquisition-first-failed", anchor: requireWarning(warning, screen: ui("たくポケ", "Takupoke")))
        tab(ui("設定", "Settings"))
        tap(ui("時間割ファイル", "Timetable Files"))
        screen(ui("時間割ファイル", "Timetable Files"))
        let reselect = visible(app.buttons[ui("通常時間割のファイルを選ぶ", "Select Regular Timetable File")])
        XCTAssertTrue(reselect.isEnabled && reselect.isHittable, app.debugDescription)
        XCTAssertTrue((reselect.value as? String)?.contains(ui("取得できませんでした", "Download Failed")) == true, app.debugDescription)
    }
}

extension ApplicationChecks {
    func testMaterialsExplainPartialRecoveryAndKeepTheHealthyDocument() {
        let files = ui("時間割ファイル", "Timetable Files")
        tab(ui("設定", "Settings"))
        tap(files)
        screen(files)
        let recovery = requireWarning(ui("使える資料を復旧しました。読み取れなかった保存データは端末内に保全しています。", "Usable documents were recovered. Saved data that couldn’t be read was kept on this device."), screen: files)
        captureWarningEvidence("files-partial-retention-repair", anchor: recovery)
        let exam = visible(app.buttons[ui("試験時間割の詳細を見る", "View Exam Timetable Details")], navigation: files)
        XCTAssertTrue(exam.isEnabled && exam.isHittable, app.debugDescription)
        exam.tap()
        screen(ui("試験時間割", "Exam Timetable"))
        _ = heading(ui("件数", "Count"))
        back(to: files)
        let reselect = visible(app.buttons[ui("試験返却時間割のファイルを選ぶ", "Select Exam Return Timetable File")], navigation: files)
        XCTAssertTrue(reselect.isEnabled && reselect.isHittable, app.debugDescription)
    }
}

extension ApplicationChecks {
    func testWeekChangeRoutesKeepUnresolvedTimesInTheirDetails() {
        let week = ui("時間割", "Timetable")
        let unavailable = ui("保存した対象クラスの一部は現在の資料にありません。選択は保持しています。", "Some saved target classes are missing from the current document. Your selections were kept.")
        tab(week)
        captureWarningEvidence("week-changes-missing-selected-class", anchor: requireWarning(unavailable, screen: week))
        tap(ui("時間割設定に戻す", "Restore Timetable Settings"))
        XCTAssertFalse(app.staticTexts[unavailable].exists, app.debugDescription)
        let unresolved = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@",
                                                         "架空時限要確認科目", ui("時間割・ホームに未反映", "Not Applied to Timetable or Home"))).firstMatch
        // The middle of the screen can be the list's segmented control, which takes the drag (51458855725); start on
        // the text of a heading or of another row.
        let listTexts = app.collectionViews.staticTexts.matching(NSPredicate(
            format: "identifier BEGINSWITH %@ OR label CONTAINS %@", "change-list-date-", "架空変更"))
        let row = visible(unresolved, navigation: week, scrollLabels: listTexts)
        XCTAssertTrue(row.isEnabled && row.isHittable, app.debugDescription)
        row.tap()
        screen(ui("時間割変更", "Timetable Changes"))
        captureWarningEvidence("week-invalid-change-period-detail",
                               anchor: requireWarning(ui("対象時限を特定できないため、時間割とホームには反映していません。", "The target periods couldn’t be identified. This change hasn’t been applied to the Timetable or Home."),
                                                      screen: ui("時間割変更", "Timetable Changes")))
    }
}
