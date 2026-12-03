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
    let url: URL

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
        let notice = app.alerts["保存期間の復旧"]
        XCTAssertTrue(notice.waitForExistence(timeout: 45), app.debugDescription)
        XCTAssertTrue(notice.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "資料は端末に保全")).firstMatch.exists)
        captureWarningEvidence("retention-recovered-dialog", anchor: notice, viewport: app.frame)
        notice.buttons["閉じる"].tap()
        XCTAssertTrue(notice.waitForNonExistence(timeout: 10), "The recovery completion alert must close")
        XCTAssertTrue(app.staticTexts["fixture-ready"].waitForExistence(timeout: 45), app.debugDescription)
        XCTAssertTrue(app.tabBars.buttons["ホーム"].exists)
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
        XCTAssertTrue(app.tabBars.buttons["ホーム"].exists)
        XCTAssertFalse(app.alerts["保存期間の復旧"].exists)
        captureWarningEvidence("retention-recovered-home", anchor: app.tabBars.buttons["ホーム"], viewport: app.frame)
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
        tap("リンク・名称・授業時刻")
        screen("リンク・名称・授業時刻")
        for title in ["リンク一覧", "名称データ", "授業時刻"] {
            tap(title)
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5), app.debugDescription)
            XCTAssertTrue(app.staticTexts["最終取得"].exists, app.debugDescription)
            XCTAssertTrue(app.staticTexts["件数"].exists, app.debugDescription)
            back(to: "リンク・名称・授業時刻")
        }
        back(to: "設定")
        openSchoolEventsFromSettings()
        XCTAssertTrue(app.buttons["学校行事を更新"].waitForExistence(timeout: 5), app.debugDescription)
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
        XCTAssertFalse(app.buttons["学校行事を更新"].exists)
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
            for action in ["更新を確認", "同じファイルを再取得", "\(title)のファイルを選び直す"] {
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
            ("はじめに", ["1. OneDriveを準備する", "2. データを取得する", "3. 時間割ファイルを選ぶ", "4. 学校行事を取得する", "5. クラスを選ぶ"]),
            ("時間割を見る", ["今日の予定", "週の時間割", "時間割変更"]),
            ("リンクを使う", ["リンクを開く", "お気に入り・色・非表示"]),
            ("更新と通知", ["ファイルと学校行事", "リンク・名称・授業時刻", "通知", "バックグラウンドの確認", "4月・10月の切り替え"]),
            ("困ったとき", ["ファイルが更新されない", "解析に失敗する", "時間割変更の日付がおかしい", "ファイル選択が消えた"]),
        ] {
            tap(title)
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5))
            for title in headings { _ = heading(title) }
            back(to: "使い方")
        }
    }
    func testSettingsGroupsAndCompactDataOverviews() {
        tab("設定")
        for section in ["ステータス", "データ", "時間割・学習", "AI・OCR", "アプリ設定", "サポート"] {
            _ = heading(section)
        }
        XCTAssertTrue(app.buttons["初期設定"].exists)
        tap("リンク・名称・授業時刻", searchEarlierRows: true)
        screen("リンク・名称・授業時刻")
        for title in ["リンク一覧", "名称データ", "授業時刻"] {
            XCTAssertTrue(
                app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch.exists,
                app.debugDescription)
        }
        XCTAssertFalse(app.staticTexts["最終取得"].exists)
        XCTAssertFalse(app.staticTexts["件数"].exists)
        XCTAssertFalse(app.staticTexts["名称対応表"].exists)
        back(to: "設定")
        tap("時間割ファイル")
        screen("時間割ファイル")
        XCTAssertFalse(app.staticTexts["学校行事"].exists)
        XCTAssertFalse(app.staticTexts["最終取得"].exists)
        XCTAssertFalse(app.staticTexts["件数"].exists)
        for (title, filename) in [("通常時間割", "fictional.pdf"), ("時間割変更", "fictional.xlsx"),
                                  ("試験時間割", "fictional-exam.pdf"), ("試験返却時間割", "fictional-examReturn.pdf")] {
            let rows = app.buttons.matching(NSPredicate(format: "label == %@", "\(title)の詳細を見る"))
            let row = visible(rows.element(boundBy: 0), navigation: "時間割ファイル")
            XCTAssertEqual(rows.count, 1)
            XCTAssertTrue((row.value as? String)?.contains(filename) == true)
            XCTAssertFalse(app.buttons["\(title)のファイルを選び直す"].exists)
        }
        _ = visible(app.buttons["すべての更新を確認"], navigation: "時間割ファイル")
        tapToolbar("file-refresh-menu", bar: "時間割ファイル")
        let pause = app.buttons["自動確認を一時停止"]
        XCTAssertTrue(pause.waitForExistence(timeout: 5)); XCTAssertTrue(pause.isHittable)
        pause.tap()
        let resume = app.buttons["自動確認を再開"]
        _ = visible(resume, navigation: "時間割ファイル")
        XCTAssertTrue(app.staticTexts["自動確認を一時停止しています。次にアプリを開き直すと再開します。"].exists)
        captureWarningEvidence("files-automatic-refresh-paused", anchor: resume)
        resume.tap()
        XCTAssertTrue(resume.waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["自動確認を一時停止しています。次にアプリを開き直すと再開します。"].exists)
        captureWarningEvidence("files-automatic-refresh-resumed",
                               anchor: visible(app.buttons["すべての更新を確認"]))
    }
    func testStatusScreenUsesPublicResourcesAndDataRoutes() {
        tab("設定")
        let entry = app.buttons["settings-status"]
        _ = visible(entry, navigation: "設定")
        entry.tap()
        screen("ステータス")
        let summary = app.descendants(matching: .any)["status-data-summary"]
        let confirmed = NSPredicate(format: "label CONTAINS %@", "更新確認済み")
        let aggregateConfirmed = XCTNSPredicateExpectation(predicate: confirmed, object: summary)
        XCTAssertEqual(XCTWaiter.wait(for: [aggregateConfirmed], timeout: 10), .completed)
        captureWarningEvidence("status-data-confirmed", anchor: visible(summary, navigation: "ステータス"))
        _ = heading("配信データ")
        let links = app.buttons["status-links"]
        _ = visible(links, navigation: "ステータス")
        let revisionConfirmed = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", "更新確認済み"), object: links)
        XCTAssertEqual(XCTWaiter.wait(for: [revisionConfirmed], timeout: 10), .completed)
        links.tap()
        screen("リンク一覧")
        XCTAssertTrue(app.staticTexts["最終取得"].exists)
        XCTAssertTrue(app.staticTexts["件数"].exists)
        captureWarningEvidence("data-links-confirmed", anchor: visible(app.staticTexts["最終取得"]))
        back(to: "ステータス")
        _ = heading("時間割ファイル")
        _ = heading("サービス稼働状況")
        for id in ["9028864", "9028865"] {
            let row = app.buttons["status-service-\(id)"]
            _ = visible(row, navigation: "ステータス")
            let healthy = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "正常稼働"), object: row)
            XCTAssertEqual(XCTWaiter.wait(for: [healthy], timeout: 10), .completed)
        }
        let api = app.buttons["status-service-9028864"]
        _ = visible(api, navigation: "ステータス", searchEarlierRows: true)
        api.tap()
        screen("たくポケAPI")
        _ = heading("取得した監視結果")
        _ = heading("公開ページの稼働率")
        _ = heading("日別の稼働履歴")
        XCTAssertFalse(app.staticTexts["停止中"].exists)
        captureWarningEvidence("status-monitored-service-normal",
                               anchor: visible(app.staticTexts["日別の稼働履歴"], navigation: "たくポケAPI"))
        back(to: "ステータス")
        _ = heading("この端末")
        _ = visible(app.descendants(matching: .any)["status-background-refresh"], navigation: "ステータス")
        _ = visible(app.buttons["更新確認の記録をコピー"], navigation: "ステータス")
        back(to: "設定")
        XCTAssertTrue(entry.exists)
        XCTAssertTrue(confirmed.evaluate(with: entry))
    }

    func testEmptyDataCanBeConfigured() {
        XCTAssertTrue(app.tabBars.buttons["設定"].waitForExistence(timeout: 30))
        tab("設定")
        tap("リンク・名称・授業時刻")
        screen("リンク・名称・授業時刻")
        XCTAssertTrue(app.buttons["学校アカウントで取得"].waitForExistence(timeout: 5), app.debugDescription)
        for title in ["リンク一覧", "名称データ", "授業時刻"] {
            let row = app.buttons.matching(
                NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", title, "未取得")
            ).firstMatch
            XCTAssertTrue(row.exists, app.debugDescription)
        }
        captureWarningEvidence("settings-data-unacquired", anchor: visible(app.buttons["学校アカウントで取得"]))
        back(to: "設定")
        tap("時間割ファイル")
        screen("時間割ファイル")
        for title in ["通常時間割", "時間割変更", "試験時間割", "試験返却時間割"] {
            let row = app.buttons["\(title)のファイルを選ぶ"]
            _ = visible(row, navigation: "時間割ファイル")
            XCTAssertTrue(row.isEnabled, app.debugDescription)
            XCTAssertFalse(app.buttons["\(title)の詳細を見る"].exists)
        }
        captureWarningEvidence("files-unselected", anchor: app.buttons["試験返却時間割のファイルを選ぶ"])
    }
    func testChangedAccountDataNoticeOpensSharedAcquisition() {
        XCTAssertTrue(app.tabBars.buttons["ホーム"].waitForExistence(timeout: 30))
        let notice = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "名称データ", "更新があります")
        ).firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 10), app.debugDescription)
        captureWarningEvidence("home-data-update-available", anchor: visible(notice))
        notice.tap()
        XCTAssertTrue(app.navigationBars["リンク・名称・授業時刻"].waitForExistence(timeout: 5))
        for title in ["リンク一覧", "名称データ", "授業時刻"] {
            XCTAssertTrue(
                app.buttons.matching(
                    NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", title, "更新あり")
                ).firstMatch.exists, app.debugDescription)
        }
    }
    func testFileFailuresKeepResultsAndStayInTheirOwnDetails() {
        XCTAssertTrue(app.tabBars.buttons["設定"].waitForExistence(timeout: 30))
        // These titles occupy the same number of full-width characters. The two
        // production warning paths should wrap and scale equally at both sizes.
        let warningLabels = app.collectionViews.staticTexts
        func height(_ title: String, searchEarlier: Bool = false, largerThan baseline: CGFloat? = nil) -> CGFloat {
            let operation = title == "時間割変更" ? "取得" : "解析"
            let text = title + "の資料を" + operation + "できませんでした。適用できる範囲には保存済みの正常な解析結果を表示しています。"
            let label = warningLabels[text]
            _ = visible(label, navigation: "たくポケ", searchEarlierRows: searchEarlier)
            if let baseline {
                let resized = expectation(for: NSPredicate { _, _ in
                    label.exists && label.frame.height > baseline
                }, evaluatedWith: label)
                XCTAssertEqual(XCTWaiter.wait(for: [resized], timeout: 10), .completed)
            }
            XCTAssertEqual(label.label, text)
            let materialID = title == "時間割変更" ? "change" : "exam"
            let state = baseline == nil ? "previous" : "previous-enlarged"
            captureWarningEvidence("home-file-" + materialID + "-" + state, anchor: label,
                                   textSize: baseline == nil ? nil : "accessibility-large")
            return label.frame.height
        }
        let standard = (changes: height("時間割変更"), exam: height("試験時間割"))
        XCTAssertGreaterThan(standard.changes, 0)
        XCTAssertEqual(standard.changes, standard.exam, accuracy: 1)
        app.buttons["fixture-type-size"].tap()
        app.buttons["アクセシビリティ・大"].tap()
        // Start from the last observed exam row. The change warning precedes it.
        let enlarged = (changes: height("時間割変更", searchEarlier: true, largerThan: standard.changes),
                        exam: height("試験時間割", largerThan: standard.exam))
        XCTAssertGreaterThan(enlarged.changes, standard.changes)
        XCTAssertEqual(enlarged.changes, enlarged.exam, accuracy: 1)
        app.buttons["fixture-type-size"].tap()
        app.buttons["標準"].tap()
        tab("設定")
        tap("時間割ファイル")
        screen("時間割ファイル")
        tap("通常時間割の詳細を見る")
        screen("通常時間割")
        XCTAssertFalse(app.staticTexts["架空の変更ファイル取得エラー"].exists)
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "解析済み")).firstMatch.exists,
            app.debugDescription)
        let parsed = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "解析済み")).firstMatch
        captureWarningEvidence("file-normal-parsed", anchor: visible(parsed))
        back(to: "時間割ファイル")
        tap("時間割変更の詳細を見る")
        screen("時間割変更")
        XCTAssertTrue(app.staticTexts["架空の変更ファイル取得エラー"].exists, app.debugDescription)
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "取得失敗（前回結果あり）")).firstMatch
                .exists, app.debugDescription)
        captureWarningEvidence("file-changes-acquisition-failed-previous",
                               anchor: visible(app.staticTexts["架空の変更ファイル取得エラー"]))
        _ = heading("件数")
        back(to: "時間割ファイル")
        tap("試験時間割の詳細を見る")
        screen("試験時間割")
        XCTAssertFalse(app.staticTexts["架空の変更ファイル取得エラー"].exists)
        let message = app.staticTexts["pdf-failure-message"]
        _ = visible(message)
        XCTAssertEqual(message.label,"PDFを解析できませんでした。対応していない書式が含まれています。")
        captureWarningEvidence("file-exam-parse-failed-previous", anchor: message)
        let code = app.staticTexts["pdf-failure-code"]
        _ = visible(code)
        XCTAssertEqual(code.label,"エラーコード、P12 / R126（1ページ目）")
        captureWarningEvidence("file-exam-parse-failed-code", anchor: code)
        XCTAssertFalse(message.label.contains("P12"))
        XCTAssertFalse(message.label.contains("確認箇所"))
        XCTAssertTrue(
            app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "解析失敗（前回結果あり）")).firstMatch
                .exists, app.debugDescription)
        captureWarningEvidence("file-exam-awaits-application",
                               anchor: requireWarning("新しい資料は未反映です。", screen: "試験時間割"))
        _ = heading("件数")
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
        tab("一覧")
        let link = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "架空リンクA")).firstMatch
        XCTAssertTrue(link.waitForExistence(timeout: 10), app.debugDescription)
        linkContextAction(link, title: "お気に入りを解除")
        app.terminate()
        app.launchArguments.removeAll { $0 == "--reset-fixture" }
        launchReady()
        XCTAssertTrue(app.tabBars.buttons["一覧"].waitForExistence(timeout: 30))
        tab("一覧")
        let restored = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "架空リンクA")).firstMatch
        XCTAssertTrue(restored.waitForExistence(timeout: 10))
        linkContextAction(restored, title: "お気に入りに追加")
        // The same native control must keep its primary tap action, too.
        XCTAssertTrue(restored.waitForExistence(timeout: 10))
        guard restored.isHittable else {
            XCTFail("Restored link is not hittable after adding its favorite")
            return
        }
        print("BROWSER_FIXTURE primary-tap;time=\(Date().timeIntervalSince1970)")
        restored.tap()
        // Read the actual fictional page through the real native browser. The
        // old internal BrowserView identifier did not prove its content loaded.
        let browser = app.staticTexts[LoopbackBrowserFixture.pageText]
        XCTAssertTrue(browser.waitForExistence(timeout: 30), app.debugDescription)
        let close = app.buttons["Close"]
        guard close.waitForExistence(timeout: 10), close.isHittable else {
            XCTFail("The primary tap did not present the native browser close control")
            return
        }
        close.tap()
        XCTAssertTrue(browser.waitForNonExistence(timeout: 10))
        let list = app.navigationBars["一覧"]
        XCTAssertTrue(list.waitForExistence(timeout: 10))
        XCTAssertTrue(list.isHittable)
    }
    private func linkContextAction(_ link: XCUIElement, title: String) {
        let bar = app.navigationBars["一覧"]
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
        tab("設定")
        tap("初期設定")
        screen("データを取得")
        XCTAssertTrue(app.buttons["あとで設定"].waitForExistence(timeout: 5))
        captureWarningEvidence("setup-acquisition-normal", anchor: app.navigationBars["データを取得"], viewport: app.frame)
        tapSetupNext(from: "データを取得")
        screen("時間割ファイル")
        for name in ["通常時間割", "時間割変更", "試験時間割", "試験返却時間割"] {
            _ = visible(app.buttons["\(name)の詳細を見る"], navigation: "時間割ファイル")
        }
        captureWarningEvidence("setup-files-normal", anchor: app.buttons["試験返却時間割の詳細を見る"])
        tap("学校行事を取得")
        screen("学校行事")
        back(to: "時間割ファイル")
        tapSetupNext(from: "時間割ファイル")
        screen("クラス")
        XCTAssertTrue(app.staticTexts["3 / 4"].exists, app.debugDescription)
        tapSetupNext(from: "クラス")
        screen("通知")
        XCTAssertTrue(app.buttons["通知をオンにする"].waitForExistence(timeout: 5))
        tapToolbar("あとで設定", bar: "通知")
        XCTAssertTrue(app.tabBars.buttons["設定"].waitForExistence(timeout: 5))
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
        let links = "一覧"
        let retained = "保存済みの一覧を表示しています。"
        let status = "ステータス"
        let failure = "情報を更新できませんでした。現在の状況は未確認です。"

        tab(links)
        screen(links)
        captureWarningEvidence("links-network-failed-cached", anchor: requireWarning(retained, screen: links))
        tap("リンク一覧の更新を確認")
        screen("リンク・名称・授業時刻")
        let review = app.buttons["更新を確認"]
        XCTAssertTrue(visible(review).isHittable, app.debugDescription)
        review.tap()
        let lookupFailure = requireWarning("保存済みの対応表を使用します。", screen: "リンク・名称・授業時刻")
        captureWarningEvidence("settings-distributed-revision-failed", anchor: lookupFailure)
        tap("授業時刻", searchEarlierRows: true)
        screen("授業時刻")
        captureWarningEvidence("data-times-network-revision-failure",
                               anchor: requireWarning("授業時刻を取得できませんでした。", screen: "授業時刻"))

        tab("設定")
        visible(app.buttons["settings-status"], navigation: "設定").tap()
        screen(status)
        let offline = requireWarning("稼働情報を取得できませんでした。", screen: status)
        captureWarningEvidence("status-monitoring-offline", anchor: offline)
        let service = visible(app.buttons["status-service-9028864"], navigation: status, searchEarlierRows: true)
        XCTAssertTrue(service.label.contains("未確認"), app.debugDescription)
        service.tap()
        screen("たくポケAPI")
        captureWarningEvidence("status-service-unconfirmed", anchor: requireWarning(failure, screen: "たくポケAPI"))

        app.launchArguments.removeAll { $0 == "--reset-fixture" || $0 == "--warning-network-failure" }
        launchReady()
        tab(links)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", retained)).firstMatch.exists)
        captureWarningEvidence("links-network-recovered", anchor: visible(app.buttons["架空リンクA"]))
        tab("設定")
        visible(app.buttons["settings-status"], navigation: "設定").tap()
        screen(status)
        let statusRow = visible(app.buttons["status-service-9028864"], navigation: status)
        statusRow.tap()
        screen("たくポケAPI")
        let refresh = app.navigationBars["たくポケAPI"].buttons["稼働状況を更新"]
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in refresh.exists && refresh.isEnabled && refresh.isHittable },
                                              object: refresh)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
        refresh.tap()
        let recovered = requireWarning("正常稼働", screen: "たくポケAPI")
        XCTAssertFalse(app.staticTexts[failure].exists, app.debugDescription)
        captureWarningEvidence("status-service-recovered", anchor: recovered)
    }

    func testAuthenticationFailureIsVisibleInSettingsAndSetup() throws {
        let settings = "設定"
        let accountPage = "リンク・名称・授業時刻"
        let authenticationFailure = "認証を完了できませんでした。"
        let mappingWarning = authenticationFailure + "保存済みの対応表を使用します。"
        let dataTitles = ["リンク一覧", "名称データ", "授業時刻"]
        let needsAttention = "要確認"
        let upToDate = "更新確認済み"

        @discardableResult
        func tapRow(_ title: String, on page: String, searchEarlierRows: Bool = false) -> CGFloat {
            let matches = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title))
            let row = visible(matches.element(boundBy: 0), navigation: page, searchEarlierRows: searchEarlierRows)
            guard row.waitForExistence(timeout: 5), matches.count == 1,
                  let observed = try? row.snapshot(), observed.elementType == .button, observed.isEnabled,
                  ObservedScreenGeometry.contains(observed.frame, in: bodyViewport(navigation: page),
                                                  scale: UIScreen.main.scale), row.isHittable else {
                XCTFail("Expected one fully visible and operable \(title) button on \(page): " + app.debugDescription)
                return 0
            }
            let frame = observed.frame
            if dataTitles.contains(title) {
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
            let labels = dataTitles.map { stateLabel($0, status) }
            let prefixes = dataTitles.map { stateLabel($0, "") }
            let exactLabels = NSPredicate(format: "label IN %@", labels)
            let deadline = ProcessInfo.processInfo.systemUptime + 15
            let scale = UIScreen.main.scale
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
                    footers: nodes.filter { $0.elementType == .button && $0.label == "次へ" }.map(\.frame))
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
            for (upper, lower) in zip(result.frames, result.frames.dropFirst()) {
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
        tapRow(accountPage, on: settings)
        screen(accountPage)
        let settingsRowHeight = tapRow("更新を確認", on: accountPage)
        captureWarningEvidence("settings-acquisition-authentication-failed",
                               anchor: requireWarning(mappingWarning, screen: accountPage))
        try verifyDataRows(needsAttention, on: accountPage, regularHeight: settingsRowHeight, searchEarlierRows: true)
        tapRow("名称データ", on: accountPage, searchEarlierRows: true)
        screen("名称データ")
        verifyDetailRow("名称データ", regularHeight: settingsRowHeight)
        captureWarningEvidence("mapping-authentication-failed-cached",
                               anchor: requireWarning(mappingWarning, screen: "名称データ"))
        back(to: accountPage)
        for (title, identifier) in [("リンク一覧", "data-links-authentication-failed"),
                                    ("授業時刻", "data-times-authentication-failed")] {
            tapRow(title, on: accountPage, searchEarlierRows: title == "リンク一覧")
            screen(title)
            verifyDetailRow(title, regularHeight: settingsRowHeight)
            let warning = requireWarning(authenticationFailure, screen: title)
            captureWarningEvidence(identifier, anchor: warning)
            back(to: accountPage)
        }
        back(to: settings)

        // Keep the saved data and start Setup with fresh in-memory account state.
        app.launchArguments.removeAll { $0 == "--reset-fixture" }
        launchReady()
        tab(settings)
        tapRow("初期設定", on: settings)
        let setup = "データを取得"
        screen(setup)
        XCTAssertFalse(app.staticTexts[mappingWarning].exists, app.debugDescription)
        let setupRowHeight = tapRow("更新を確認", on: setup)
        // The status section sits between the update action and the warnings.
        try verifyDataRows(needsAttention, on: setup, regularHeight: setupRowHeight)
        captureWarningEvidence("setup-acquisition-authentication-failed",
                               anchor: requireWarning(mappingWarning, screen: setup))
        tapToolbar("あとで設定", bar: setup)
        XCTAssertTrue(app.navigationBars[setup].waitForNonExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.tabBars.buttons[settings].waitForExistence(timeout: 10), app.debugDescription)

        app.launchArguments.removeAll { $0 == "--warning-authentication-failure" }
        launchReady()
        tab(settings)
        tapRow(accountPage, on: settings)
        screen(accountPage)
        let recoveryRowHeight = tapRow("更新を確認", on: accountPage)
        let compact = try verifyDataRows(upToDate, on: accountPage, regularHeight: recoveryRowHeight)
        XCTAssertFalse(app.staticTexts[mappingWarning].exists, app.debugDescription)
        captureWarningEvidence("settings-authentication-revision-recovered", anchor: compact)
    }
}

extension ApplicationChecks {
    func testUnopenableSavedPDFShowsRecoveryGuidance() {
        let files = "時間割ファイル"
        let warning = "PDFを開けませんでした。元の画面に戻ってファイルを確認してください。"
        let materials = [("通常時間割", "file-original"), ("試験時間割", "file-exam-original"),
                         ("試験返却時間割", "file-return-original")]
        func openFiles() {
            tab("設定")
            tap(files)
            screen(files)
        }
        func openSavedPDF(_ title: String) {
            tap(title + "の詳細を見る")
            screen(title)
            tap("保存済みのPDFを見る")
        }

        openFiles()
        let failure = app.staticTexts[warning]
        for (title, evidence) in materials {
            openSavedPDF(title)
            XCTAssertTrue(failure.waitForExistence(timeout: 10), app.debugDescription)
            captureWarningEvidence(evidence + "-pdf-unreadable", anchor: failure, viewport: app.frame)
            let close = app.navigationBars[title].buttons["閉じる"]
            XCTAssertTrue(close.isHittable, app.debugDescription)
            close.tap()
            XCTAssertTrue(failure.waitForNonExistence(timeout: 10), app.debugDescription)
            let recovery = title == "通常時間割" ? "同じファイルを再取得" : title + "のファイルを選び直す"
            let retry = visible(app.buttons[recovery], navigation: title)
            XCTAssertTrue(retry.isEnabled && retry.isHittable, app.debugDescription)
            if title == "試験返却時間割" {
                tap("架空返却A")
                let lesson = "授業詳細"
                screen(lesson)
                let positions = visible(app.buttons["位置情報を取得"], navigation: lesson)
                XCTAssertTrue(positions.isEnabled && positions.isHittable)
                positions.tap()
                let reportFailure = requireWarning("PDFを読み取れませんでした。", screen: lesson)
                XCTAssertFalse(app.buttons["位置情報をコピー"].exists)
                captureWarningEvidence("file-return-diagnostic-retrieval-failed", anchor: reportFailure)
                back(to: title)
            }
            back(to: files)
        }

        app.launchArguments.removeAll { $0 == "--warning-corrupt-original" }
        app.launchArguments.append("--warning-lease-unavailable")
        launchReady()
        openFiles()
        let unavailable = app.alerts["保存したPDFを開けませんでした"]
        for (title, evidence) in materials {
            openSavedPDF(title)
            XCTAssertTrue(unavailable.waitForExistence(timeout: 10), app.debugDescription)
            captureWarningEvidence(evidence + "-lease-unavailable", anchor: unavailable, viewport: app.frame)
            unavailable.buttons["閉じる"].tap()
            XCTAssertTrue(unavailable.waitForNonExistence(timeout: 10), app.debugDescription)
            back(to: files)
        }

        app.launchArguments.removeAll { $0 == "--warning-lease-unavailable" }
        launchReady()
        openFiles()
        openSavedPDF("通常時間割")
        let document = app.descendants(matching: .any)["saved-pdf-document"].firstMatch
        XCTAssertTrue(document.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertFalse(failure.exists, app.debugDescription)
        captureWarningEvidence("file-original-pdf-opened", anchor: document, viewport: app.frame)
    }
}

extension ApplicationChecks {
    func testLinksCacheAndPreferencesWarningsRemainDistinct() {
        let list = "一覧"
        let storedReadFailure = "保存済みの一覧を読み込めませんでした。"
        let preferencesFailure = "一覧の設定を読み込めませんでした。保存済みの設定は変更していません。"
        let recovered = "読み取れた一覧設定を引き継ぎ、元の設定を端末に保全しました。"

        tab(list)
        captureWarningEvidence("links-preferences-unreadable", anchor: requireWarning(preferencesFailure, screen: list))
        captureWarningEvidence("links-cache-unreadable", anchor: requireWarning(storedReadFailure, screen: list))
        let acquire = app.buttons["リンク一覧を取得"]
        XCTAssertTrue(visible(acquire).isHittable, app.debugDescription)

        app.launchArguments.removeAll {
            $0 == "--warning-links-cache-unreadable" || $0 == "--warning-links-preferences-unreadable" || $0 == "--warning-network-failure"
        }
        app.launchArguments.append("--warning-links-preferences-recoverable")
        launchReady()
        tab(list)
        captureWarningEvidence("links-preferences-partially-recovered", anchor: requireWarning(recovered, screen: list))
        tap("一覧の個人設定を再読み込み")
        XCTAssertTrue(app.staticTexts[recovered].waitForNonExistence(timeout: 10), app.debugDescription)
        let savedLink = visible(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "架空リンクA")).firstMatch)
        XCTAssertTrue(savedLink.exists && savedLink.isHittable, app.debugDescription)
        XCTAssertFalse(app.staticTexts[preferencesFailure].exists, app.debugDescription)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", storedReadFailure)).firstMatch.exists)
        captureWarningEvidence("links-preferences-recovered", anchor: savedLink)
    }

    func testUnhandledLinkAndBundleErrorsShowTheirOwnMessages() {
        tab("一覧")
        let target = visible(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "架空リンクA")).firstMatch)
        XCTAssertTrue(target.isHittable, app.debugDescription)
        target.tap()
        let failure = app.alerts["リンクを開けませんでした"]
        XCTAssertTrue(failure.waitForExistence(timeout: 10), app.debugDescription)
        captureWarningEvidence("links-open-app-failed", anchor: failure, viewport: app.frame)
        failure.buttons["閉じる"].tap()
        XCTAssertTrue(failure.waitForNonExistence(timeout: 10), app.debugDescription)
        screen("一覧")

        tab("設定")
        tap("このアプリについて")
        screen("このアプリについて")
        tap("利用規約")
        screen("利用規約")
        captureWarningEvidence("support-legal-document-unreadable",
                               anchor: requireWarning("文書を読み込めませんでした。", screen: "利用規約"))
        back(to: "このアプリについて")
        tap("オープンソースライセンス")
        screen("オープンソースライセンス")
        tap("ZIPFoundation")
        screen("ZIPFoundation")
        captureWarningEvidence("support-license-unreadable",
                               anchor: requireWarning("ライセンス情報を読み取れません。", screen: "ZIPFoundation"))
    }
}

extension ApplicationChecks {
    func testFileDetailWarningsDistinguishParseAndAcquisitionFailures() {
        let list = "時間割ファイル"
        let ordinary = "通常時間割", changes = "時間割変更", exam = "試験時間割", returns = "試験返却時間割"
        let code = "エラーコード、P12 / R126（1ページ目）"
        func openFiles() {
            tab("設定")
            tap(list)
            screen(list)
        }
        func open(_ title: String, earlier: Bool = false) {
            tap("\(title)の詳細を見る", searchEarlierRows: earlier)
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
                               anchor: requireWarning("XLSXの構造を読み取れません。", screen: changes))
        let year = visible(app.textFields.firstMatch, navigation: changes, searchEarlierRows: true)
        XCTAssertTrue(year.isHittable, app.debugDescription)
        year.tap()
        year.typeText("1899")
        let invalid = app.staticTexts["西暦1900〜9998の学校年度を入力してください。"]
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
            let warning = requireWarning("ファイルを選び直してください。", screen: title)
            XCTAssertFalse(app.staticTexts["pdf-failure-code"].exists, app.debugDescription)
            captureWarningEvidence(identifier, anchor: warning)
            if title != ordinary {
                if title == exam {
                    let chooseAgain = requireWarning("ファイルの自動更新確認には、このPDFをもう一度選んでください。", screen: title)
                    captureWarningEvidence("files-access-expired-reselection", anchor: chooseAgain)
                }
                let removal = visible(app.buttons["選択を解除"], navigation: title)
                XCTAssertTrue(removal.isHittable, app.debugDescription)
                removal.tap()
                let confirmation = app.alerts["\(title)の選択を解除しますか？"]
                XCTAssertTrue(confirmation.waitForExistence(timeout: 10), app.debugDescription)
                let id = title == exam ? "file-exam-confirm-removal" : "file-exam-return-confirm-removal"
                captureWarningEvidence(id, anchor: confirmation, viewport: app.frame)
                confirmation.buttons["キャンセル"].tap()
                XCTAssertTrue(confirmation.waitForNonExistence(timeout: 10), app.debugDescription)
            }
            back(to: list)
        }
    }

    func testMaterialsStoreReadFailureDoesNotBecomeUnselected() {
        let retry = "再試行"
        let failure = "データを読み込めませんでした。"
        let materials = "時間割ファイル"
        captureWarningEvidence("home-primary-store-unreadable", anchor: requireWarning(failure, screen: "たくポケ"))
        let homeRetry = visible(app.buttons[retry], navigation: "たくポケ")
        XCTAssertTrue(homeRetry.isHittable, app.debugDescription)
        homeRetry.tap()
        XCTAssertTrue(app.staticTexts[failure].waitForExistence(timeout: 10), app.debugDescription)

        tab("時間割")
        let weekRetry = visible(app.buttons[retry], navigation: "時間割")
        XCTAssertTrue(weekRetry.isEnabled && weekRetry.isHittable, app.debugDescription)
        captureWarningEvidence("week-material-load-failed", anchor: weekRetry)
        tab("設定")
        tap(materials)
        screen(materials)
        let reload = visible(app.buttons["保存情報を再読み込み"].firstMatch, navigation: materials)
        XCTAssertTrue(reload.isHittable, app.debugDescription)
        captureWarningEvidence("files-materials-database-unreadable", anchor: reload)
        let selection = app.buttons["通常時間割のファイルを選ぶ"]
        XCTAssertTrue(selection.exists, app.debugDescription)
        XCTAssertFalse(selection.isEnabled, app.debugDescription)

        app.launchArguments.removeAll { $0 == "--warning-material-store-unreadable" || $0 == "--reset-fixture" }
        launchReady()
        tab("設定")
        tap(materials)
        screen(materials)
        XCTAssertFalse(reload.exists, app.debugDescription)
        let original = visible(app.buttons["通常時間割の詳細を見る"], navigation: materials)
        XCTAssertTrue(original.isHittable && original.isEnabled, app.debugDescription)
        captureWarningEvidence("files-materials-database-recovered", anchor: original)
    }
}

extension ApplicationChecks {
    func testFirstAcquisitionFailureOpensRecoveryFromListAndSetup() {
        let list = "一覧", data = "リンク・名称・授業時刻"
        let network = "一覧を取得できませんでした。"
        tab(list)
        captureWarningEvidence("links-network-first-failed", anchor: requireWarning(network, screen: list))
        tap("リンク一覧を取得")
        screen(data)
        XCTAssertTrue(visible(app.buttons["学校アカウントで取得"], navigation: data).isHittable, app.debugDescription)

        app.launchArguments.removeAll { $0 == "--warning-network-failure" }
        app.launchArguments.append("--warning-authentication-failure")
        launchReady()
        tab("設定")
        tap("初期設定")
        let setup = "データを取得"
        screen(setup)
        tap("学校アカウントで取得")
        let authentication = requireWarning("認証を完了できませんでした。", screen: setup)
        XCTAssertFalse(authentication.label.contains("保存済み"), app.debugDescription)
        captureWarningEvidence("setup-initial-links-authentication-failed", anchor: authentication)
        tapToolbar("あとで設定", bar: setup)
        XCTAssertTrue(app.tabBars.buttons["設定"].waitForExistence(timeout: 10), app.debugDescription)
    }
}

extension ApplicationChecks {
    func testMappingRejectsInvalidPackageAndWriteFailureThenInstallsValidUpdate() {
        let account = "リンク・名称・授業時刻", mapping = "名称データ"
        let invalid = "名称データの形式または整合性を確認できませんでした。"
        let write = "名称データを保存できませんでした。"
        let read = "保存した名称データを読み込めません。"
        let complete = "名称データを更新しました。"
        func openAccount() {
            tab("設定")
            tap(account)
            screen(account)
        }
        func launch(_ setup: String) {
            app.launchArguments = ["--reset-fixture", setup, "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
            launchReady()
            openAccount()
        }
        func openMapping() {
            tap(mapping, searchEarlierRows: true)
            screen(mapping)
        }

        openAccount()
        tap("更新を確認")
        _ = requireWarning(invalid, screen: account)
        openMapping()
        let invalidPackage = requireWarning(invalid, screen: mapping)
        XCTAssertTrue(invalidPackage.label.contains("保存済みの対応表を使用します。"), app.debugDescription)
        captureWarningEvidence("mapping-package-invalid", anchor: invalidPackage)

        launch("--warning-mapping-save")
        tap("更新を確認")
        _ = requireWarning(write, screen: account)
        openMapping()
        let failedSave = requireWarning(write, screen: mapping)
        XCTAssertTrue(failedSave.label.contains("保存済みの対応表を使用します。"), app.debugDescription)
        captureWarningEvidence("mapping-save-failed", anchor: failedSave)

        launch("--warning-mapping-cache-unreadable")
        openMapping()
        captureWarningEvidence("mapping-cache-unreadable", anchor: requireWarning(read, screen: mapping))

        launch("--warning-mapping-repair")
        tap("更新を確認")
        let acquired = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", mapping, "取得済み")).firstMatch
        XCTAssertTrue(acquired.waitForExistence(timeout: 15), app.debugDescription)
        openMapping()
        let adopted = requireWarning(complete, screen: mapping)
        XCTAssertFalse(app.staticTexts[write].exists, app.debugDescription)
        captureWarningEvidence("mapping-acquisition-recovered", anchor: adopted)
    }
}

extension ApplicationChecks {
    func testFileOperationShowsCancellationAndSaveFailure() {
        let files = "時間割ファイル", ordinary = "通常時間割"
        func openFiles() {
            tab("設定")
            tap(files)
            screen(files)
        }

        openFiles()
        tap("すべての更新を確認")
        let cancel = visible(app.buttons["処理を中止"], navigation: files)
        XCTAssertTrue(cancel.isEnabled && cancel.isHittable, app.debugDescription)
        captureWarningEvidence("files-work-in-progress", anchor: cancel)
        cancel.tap()
        captureWarningEvidence("files-cancellation-awaiting-termination",
                               anchor: requireWarning("中止しました・終了待ち", screen: files))
        captureWarningEvidence("files-cancellation-completed",
                               anchor: requireWarning("前回の処理を中止しました", screen: files, earlier: true))
        let normal = visible(app.buttons["通常時間割の詳細を見る"], navigation: files)
        XCTAssertTrue(normal.isEnabled && normal.isHittable, app.debugDescription)
        normal.tap()
        screen(ordinary)
        _ = heading("件数")

        app.launchArguments.removeAll { $0 == "--warning-file-waiting" }
        app.launchArguments.append("--warning-file-save")
        launchReady()
        openFiles()
        tap("通常時間割の詳細を見る")
        screen(ordinary)
        tap("更新を確認")
        let failed = requireWarning("端末内の保存情報を読み取れません。既存データを保護するため更新を停止しました。", screen: ordinary,
                                    earlier: true)
        captureWarningEvidence("files-save-failed", anchor: failed)

        app.launchArguments.removeAll { $0 == "--warning-file-save" }
        app.launchArguments += ["--warning-cancelled-change", "--auxiliary-store-day"]
        launchReady()
        let home = "たくポケ"
        let lesson = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "架空科目A")).firstMatch
        let retained = visible(lesson, navigation: home)
        XCTAssertTrue(retained.isHittable, app.debugDescription)
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@",
                                                           "時間割変更を取得できませんでした")).firstMatch.exists)
        captureWarningEvidence("home-change-cancelled", anchor: retained)
    }
}

extension ApplicationChecks {
    func testSetupAndMaterialsCancelTheNativeFilePicker() {
        let files = "時間割ファイル"
        func openAndCancel(_ file: String, instruction: String, checkpoint: String) {
            tap("\(file)のファイルを選ぶ")
            let guide = app.staticTexts[instruction].firstMatch
            XCTAssertTrue(guide.waitForExistence(timeout: 15), app.debugDescription)
            let cancel = app.buttons.matching(NSPredicate(format: "label IN %@", ["Cancel", "キャンセル"])).firstMatch
            XCTAssertTrue(cancel.waitForExistence(timeout: 10), app.debugDescription)
            XCTAssertTrue(cancel.isEnabled && cancel.isHittable, app.debugDescription)
            captureWarningEvidence(checkpoint, anchor: guide, viewport: app.frame, systemScreen: true)
            cancel.tap()
            XCTAssertTrue(guide.waitForNonExistence(timeout: 15), app.debugDescription)
            screen(files)
            XCTAssertFalse(app.buttons["\(file)の詳細を見る"].exists, app.debugDescription)
        }

        tab("設定")
        tap(files)
        screen(files)
        openAndCancel("通常時間割", instruction: "通常時間割のPDFを選んでください", checkpoint: "files-native-picker-cancel")
        back(to: "設定")
        tap("初期設定")
        screen("データを取得")
        tapSetupNext(from: "データを取得")
        screen(files)
        openAndCancel("時間割変更", instruction: "時間割変更のExcelファイルを選んでください",
                      checkpoint: "setup-file-picker-cancel")
    }
}

extension ApplicationChecks {
    func testRetentionShowsStoreReadFailureAndPeriodChangeConfirmation() {
        let readError = "保存期間の管理情報を読み込めませんでした。端末のロック状態と保存先を確認して再試行してください。"
        let warning = app.staticTexts[readError]
        XCTAssertTrue(warning.waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertFalse(app.tabBars.buttons["ホーム"].exists, app.debugDescription)
        captureWarningEvidence("retention-marker-unreadable", anchor: warning, viewport: app.frame)
        let retry = app.buttons["再試行"]
        XCTAssertTrue(retry.isEnabled && retry.isHittable, app.debugDescription)
        retry.tap()
        XCTAssertTrue(warning.waitForExistence(timeout: 30), app.debugDescription)

        app.launchArguments.removeAll { $0 == "--warning-retention-unreadable" }
        app.launchArguments.append("--warning-retention-prior-period")
        launchReady(waitForReadyMarker: false)
        let changed = app.alerts["保存データを削除しました"]
        XCTAssertTrue(changed.waitForExistence(timeout: 45), app.debugDescription)
        let later = changed.buttons["あとで"]
        XCTAssertTrue(later.isEnabled && later.isHittable, app.debugDescription)
        captureWarningEvidence("retention-period-changed-dialog", anchor: changed, viewport: app.frame)
        later.tap()
        XCTAssertTrue(changed.waitForNonExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(app.tabBars.buttons["ホーム"].waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertFalse(warning.exists, app.debugDescription)
    }
}

extension ApplicationChecks {
    func testPreviouslySavedScopeAndLegacyTimetableWarningsAreReadable() {
        let files = "時間割ファイル", ordinary = "通常時間割", changes = "時間割変更"
        let home = "たくポケ", week = "時間割"
        let unavailable = "選択したクラスは現在の解析結果にありません。選択は保持しています。"
        func openFiles() {
            tab("設定")
            tap(files)
            screen(files)
        }

        captureWarningEvidence("home-normal-period-unconfirmed",
                               anchor: requireWarning("通常時間割の学期を確認できません。", screen: home))
        openFiles()
        tap("通常時間割の詳細を見る")
        screen(ordinary)
        captureWarningEvidence("file-normal-old-parser-result",
                               anchor: requireWarning("旧版の解析結果には文字順の誤りが含まれる場合があります。", screen: ordinary))

        app.launchArguments.removeAll { $0 == "--warning-legacy-timetable" || $0 == "--normal-only" }
        app.launchArguments.append("--warning-unavailable-class")
        launchReady()
        let missing = "このクラスの通常時間割がありません。"
        captureWarningEvidence("home-selected-class-unavailable", anchor: requireWarning(missing, screen: home))
        tab(week)
        let saved = requireWarning("保存したクラスの一部は現在の資料にありません。選択は保持しています。", screen: week)
        XCTAssertEqual(app.buttons["timetable-class-selection"].label, "クラス、1-IT")
        captureWarningEvidence("week-selected-class-unavailable", anchor: saved)
        openFiles()
        tap("時間割変更の詳細を見る")
        screen(changes)
        captureWarningEvidence("file-changes-unavailable-class", anchor: requireWarning(unavailable, screen: changes))
    }

    func testFirstTimetableAcquisitionFailureExplainsReselection() {
        let warning = "通常時間割を取得できませんでした。ファイルを選び直してください。"
        captureWarningEvidence("home-timetable-acquisition-first-failed", anchor: requireWarning(warning, screen: "たくポケ"))
        tab("設定")
        tap("時間割ファイル")
        screen("時間割ファイル")
        let reselect = visible(app.buttons["通常時間割のファイルを選ぶ"])
        XCTAssertTrue(reselect.isEnabled && reselect.isHittable, app.debugDescription)
        XCTAssertTrue((reselect.value as? String)?.contains("取得できませんでした") == true, app.debugDescription)
    }

    func testIPadRunsTheProductWarningInPhoneCompatibilityMode() throws {
        let home = "たくポケ"
        let warning = "通常時間割を取得できませんでした。ファイルを選び直してください。"
        let anchor = requireWarning(warning, screen: home)
        let raster = XCUIScreen.main.screenshot().image.cgImage
        let displayWidth = CGFloat(raster?.width ?? 0) / UIScreen.main.scale
        XCTAssertGreaterThan(displayWidth, 700, "Require an actual iPad display")
        let content = app.collectionViews.firstMatch
        XCTAssertTrue(content.exists, app.debugDescription)
        XCTAssertGreaterThan(content.frame.width, 0, "Require a measurable iPhone compatibility viewport")
        XCTAssertLessThan(content.frame.width, displayWidth, "Require the iPhone compatibility viewport")
        captureWarningEvidence("ipad-phone-compatibility-home-warning", anchor: anchor,
                               viewport: bodyViewport(navigation: home), systemScreen: true)

        app.terminate()
        app.launchArguments.removeAll { $0 == "--warning-first-timetable-acquisition" }
        app.launchArguments += ["--grid-probe", "--first-failed-special", "--week-warning-layout"]
        launchReady()
        let week = "時間割"
        tab(week)
        let layout = try gridMetrics()
        let days = try XCTUnwrap(layout["days"] as? [String])
        XCTAssertEqual(days.count, 5)
        let first = try XCTUnwrap(days.first)
        let frames = try XCTUnwrap(layout["headerFrames"] as? [String: [String: Double]])
        let firstHeader = try XCTUnwrap(frames[first])
        let headerWidth = try XCTUnwrap(firstHeader["width"])
        let headerHeight = try XCTUnwrap(firstHeader["height"])
        XCTAssertGreaterThan(headerWidth, 0)
        XCTAssertGreaterThan(headerHeight, 0)
        XCTAssertLessThan(headerHeight, 160)
        setWeekNoticeExpanded(true)
        let weekWarning = requireWarning("試験時間割の資料を解析できませんでした。正常な解析結果がありません。",
                                         screen: week, earlier: true)
        XCTAssertGreaterThan(weekWarning.frame.width, headerWidth * 2)
        XCTAssertLessThanOrEqual(weekWarning.frame.width, content.frame.width)
        captureWarningEvidence("ipad-phone-compatibility-week-warning", anchor: weekWarning,
                               viewport: bodyViewport(navigation: week), systemScreen: true)
        let header = app.descendants(matching: .any)["timetable-day-" + first].firstMatch
        XCTAssertTrue(visible(header, navigation: week).label.contains("要確認"))
        XCTAssertLessThan(app.scrollViews["timetable-week-grid"].frame.width, displayWidth)
        captureWarningEvidence("ipad-phone-compatibility-week-grid", anchor: header,
                               viewport: bodyViewport(navigation: week), systemScreen: true)
    }
}

extension ApplicationChecks {
    func testMaterialsExplainPartialRecoveryAndKeepTheHealthyDocument() {
        let files = "時間割ファイル"
        tab("設定")
        tap(files)
        screen(files)
        let recovery = requireWarning("使える資料を復旧しました。読み取れなかった保存データは端末内に保全しています。", screen: files)
        captureWarningEvidence("files-partial-retention-repair", anchor: recovery)
        let exam = visible(app.buttons["試験時間割の詳細を見る"], navigation: files)
        XCTAssertTrue(exam.isEnabled && exam.isHittable, app.debugDescription)
        exam.tap()
        screen("試験時間割")
        _ = heading("件数")
        back(to: files)
        let reselect = visible(app.buttons["試験返却時間割のファイルを選ぶ"], navigation: files)
        XCTAssertTrue(reselect.isEnabled && reselect.isHittable, app.debugDescription)
    }
}

extension ApplicationChecks {
    func testWeekChangeRoutesKeepUnresolvedTimesInTheirDetails() {
        let week = "時間割"
        let unavailable = "保存した対象クラスの一部は現在の資料にありません。選択は保持しています。"
        tab(week)
        captureWarningEvidence("week-changes-missing-selected-class", anchor: requireWarning(unavailable, screen: week))
        tap("時間割設定に戻す")
        XCTAssertFalse(app.staticTexts[unavailable].exists, app.debugDescription)
        let unresolved = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@",
                                                         "架空時限要確認科目", "時間割・ホームに未反映")).firstMatch
        let row = visible(unresolved, navigation: week)
        XCTAssertTrue(row.isEnabled && row.isHittable, app.debugDescription)
        row.tap()
        screen("時間割変更")
        captureWarningEvidence("week-invalid-change-period-detail",
                               anchor: requireWarning("対象時限を特定できないため、時間割とホームには反映していません。",
                                                      screen: "時間割変更"))
    }
}
