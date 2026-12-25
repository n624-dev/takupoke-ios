import XCTest
import UIKit
import CryptoKit

extension ApplicationChecks {
    func dismissLesson(title: String = "授業詳細") {
        guard let root = try? app.snapshot(), let nodes = snapshotNodes(in: root) else {
            XCTFail("Could not observe the presented lesson sheet")
            return
        }
        let bars = nodes.filter { $0.elementType == .navigationBar && ($0.identifier == title || $0.label == title) }
        let window = root.frame
        guard bars.count == 1, let bar = bars.first,
              ObservedScreenGeometry.usable(window), ObservedScreenGeometry.usable(bar.frame),
              ObservedScreenGeometry.contains(bar.frame, in: window, scale: UIScreen.main.scale) else {
            XCTFail("Expected a unique lesson sheet navigation bar inside the app window")
            return
        }
        let start = CGVector(dx: bar.frame.midX - window.minX, dy: bar.frame.midY - window.minY)
        let end = CGVector(dx: window.width * 0.5, dy: window.height * 0.95)
        print("LESSON_SHEET_DISMISS title=\(title);bar=\(bar.frame);window=\(window);start=\(start);end=\(end)")
        let origin = app.coordinate(withNormalizedOffset: .zero)
        origin.withOffset(start).press(forDuration: 0.1, thenDragTo: origin.withOffset(end))
    }
    private func openRecoveryPreview(material: String? = nil, recovery: String? = nil) {
        let document = material ?? ui("通常時間割", "Regular Timetable")
        let recoveryTitle = recovery ?? ui("時間割の復旧", "Timetable Recovery")
        tab(ui("設定", "Settings"))
        tap(ui("時間割ファイル", "Timetable Files"))
        screen(ui("時間割ファイル", "Timetable Files"))
        tap(ui("\(document)の詳細を見る", "View \(document) Details"))
        screen(document)
        XCTAssertTrue(
            app.staticTexts["fixture-recovery-formal"].firstMatch.label == "前回の正式結果を保持", app.debugDescription)
        tap(ui("端末内で復旧する", "Recover on This Device"))
        screen(recoveryTitle)
        tap(ui("端末内で復旧を開始", "Start On-Device Recovery"))
        let title = ui("採用する資料全体", "Full Document to Apply")
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            guard let list = try? self.recoveryList.snapshot(),
                  let nodes = self.snapshotNodes(in: list) else { return false }
            return nodes.filter { $0.elementType == .staticText && $0.label == title }.count == 1
        }, object: nil)
        guard XCTWaiter.wait(for: [ready], timeout: 20) == .completed else {
            XCTFail("The recovery preview header did not appear in the active recovery list")
            return
        }
        _ = recoveryVisible(recoveryList.staticTexts[title])
        _ = recoveryVisible(recoveryList.staticTexts[ui("選択クラスだけでなく、以下の資料全体を採用します。元のPDFと読み取り結果を確認してください。", "The full document below will be used, including classes you haven’t selected. Check the source PDF and reading results.")])
    }
    private func openNormalRecoveryDetail(searchEarlierRows: Bool = false) {
        tap(ui("時間割ファイル", "Timetable Files"), searchEarlierRows: searchEarlierRows)
        screen(ui("時間割ファイル", "Timetable Files"))
        tap(ui("通常時間割の詳細を見る", "View Regular Timetable Details"))
        screen(ui("通常時間割", "Regular Timetable"))
    }

    private func openRecoveryWarningSheet() {
        tap(ui("端末内で復旧する", "Recover on This Device"))
        screen(ui("時間割の復旧", "Timetable Recovery"))
        let start = recoveryList.buttons[ui("端末内で復旧を開始", "Start On-Device Recovery")]
        XCTAssertTrue(start.waitForExistence(timeout: 10) && start.isHittable && start.isEnabled, app.debugDescription)
        start.tap()
    }

    func testRecoveryWarningsShowMissingSourceAndFailedOCR() {
        tab(ui("設定", "Settings"))
        openNormalRecoveryDetail()
        openRecoveryWarningSheet()
        let sourceText = ui("最新の通常解析の失敗を確認できませんでした。この画面を閉じ、資料の解析画面で再解析してから復旧を開始してください。",
                            "Unable to verify the latest analysis failure. Close this screen and reanalyze the file on its analysis screen before starting recovery.")
        let source = recoveryList.staticTexts.matching(NSPredicate(format: "label == %@", sourceText)).element
        XCTAssertTrue(source.waitForExistence(timeout: 20), app.debugDescription)
        captureWarningEvidence("recovery-source-missing", anchor: source)
        XCTAssertFalse(recoveryList.buttons[ui("この資料全体の結果を使用", "Use Results for This Entire Document")].exists)

        tapToolbar(ui("閉じる", "Close"), bar: ui("時間割の復旧", "Timetable Recovery"))
        XCTAssertTrue(recoveryBar.waitForNonExistence(timeout: 10), app.debugDescription)
        screen(ui("通常時間割", "Regular Timetable"))
        openRecoveryWarningSheet()
        let ocrText = ui("資料の内容と位置を安全に確認できませんでした。確認できなかった箇所は画像からの文字認識が必要（P22）です。",
                         "Unable to verify the file’s contents and their positions. Unable to verify an area that requires text recognition from images (P22).")
        let ocr = recoveryList.staticTexts.matching(NSPredicate(format: "label == %@", ocrText)).element
        XCTAssertTrue(ocr.waitForExistence(timeout: 20), app.debugDescription)
        captureWarningEvidence("recovery-ocr-failed", anchor: ocr)
        XCTAssertFalse(recoveryList.buttons[ui("この資料全体の結果を使用", "Use Results for This Entire Document")].exists)
        let original = recoveryVisible(recoveryList.buttons[ui("元のPDFを確認", "Check Original PDF")])
        XCTAssertTrue(original.isHittable)
        original.tap()
        screen(ui("元のPDF", "Original PDF"))
    }

    func testRecoveryWarningsShowCancellationAndRestart() {
        tab(ui("設定", "Settings"))
        openNormalRecoveryDetail()
        openRecoveryWarningSheet()
        let cancel = recoveryList.buttons[ui("中止", "Stop")]
        XCTAssertTrue(cancel.waitForExistence(timeout: 10) && cancel.isHittable && cancel.isEnabled, app.debugDescription)
        let checking = recoveryList.staticTexts[ui("保存済みのPDFを確認しています⋯", "Checking the saved PDF…")]
        XCTAssertTrue(checking.waitForExistence(timeout: 10), app.debugDescription)
        captureWarningEvidence("recovery-work-in-progress", anchor: checking)
        cancel.tap()
        let start = recoveryList.buttons[ui("端末内で復旧を開始", "Start On-Device Recovery")]
        XCTAssertTrue(start.waitForExistence(timeout: 15) && start.isHittable && start.isEnabled, app.debugDescription)
        XCTAssertFalse(cancel.exists)
        captureWarningEvidence("recovery-ocr-user-cancelled",
                               anchor: recoveryList.staticTexts[ui("復旧を開始してください。", "Start recovery.")])
        start.tap()
        let cancelled = recoveryList.staticTexts[ui("復旧を中止しました。", "Recovery was canceled.")]
        XCTAssertTrue(cancelled.waitForExistence(timeout: 20), app.debugDescription)
        captureWarningEvidence("recovery-ocr-cancelled", anchor: cancelled)
        XCTAssertFalse(recoveryList.buttons[ui("この資料全体の結果を使用", "Use Results for This Entire Document")].exists)

        let restart = recoveryVisible(recoveryList.buttons[ui("復旧を最初からやり直す", "Restart Recovery")])
        XCTAssertTrue(restart.isHittable && restart.isEnabled, app.debugDescription)
        restart.tap()
        let ready = recoveryList.staticTexts[ui("採用前に元のPDFと内容を確認してください。", "Check the original PDF and its contents before applying the recovery result.")]
        XCTAssertTrue(ready.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertFalse(cancelled.exists)
        captureWarningEvidence("recovery-restart-succeeded", anchor: ready)
        XCTAssertTrue(recoveryVisible(recoveryList.staticTexts[ui("採用する資料全体", "Full Document to Apply")]).exists)
    }

    func testRecoveryOffersToContinueAndReportsWorkThatDoesNotEnd() {
        tab(ui("設定", "Settings"))
        openNormalRecoveryDetail()
        openRecoveryWarningSheet()
        // The fixture shortens both limits; the texts stay until the user or the work acts.
        let slow = recoveryList.staticTexts["recovery-taking-long"]
        XCTAssertTrue(slow.waitForExistence(timeout: 30), app.debugDescription)
        captureWarningEvidence("recovery-taking-long", anchor: slow)
        let goOn = recoveryList.buttons["recovery-continue"], cancel = recoveryList.buttons[ui("中止", "Stop")]
        XCTAssertTrue(goOn.isHittable && cancel.isHittable, app.debugDescription)
        goOn.tap()
        XCTAssertTrue(slow.waitForNonExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(cancel.isHittable, "Continuing must keep the way to cancel: " + app.debugDescription)
        cancel.tap()

        let notEnding = recoveryList.descendants(matching: .any)["recovery-not-ending"].firstMatch
        XCTAssertTrue(notEnding.waitForExistence(timeout: 30), app.debugDescription)
        captureWarningEvidence("recovery-not-ending", anchor: notEnding)
        let start = recoveryList.buttons[ui("端末内で復旧を開始", "Start On-Device Recovery")]
        XCTAssertFalse(start.exists, "The same document must not start again while the canceled work runs")

        app.buttons["fixture-release-recovery-work"].tap()
        XCTAssertTrue(start.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertFalse(notEnding.exists)
        XCTAssertFalse(recoveryList.buttons[ui("この資料全体の結果を使用", "Use Results for This Entire Document")].exists,
                       "A result that arrives after the cancel must not be shown")
        start.tap()
        let ready = recoveryList.staticTexts[ui("採用前に元のPDFと内容を確認してください。", "Check the original PDF and its contents before applying the recovery result.")]
        XCTAssertTrue(ready.waitForExistence(timeout: 20), app.debugDescription)
    }

    func testRecoveryModelAvailabilityAndReadFailureShowGuidance() {
        tab(ui("設定", "Settings"))
        tap(ui("端末内AIモデル", "On-Device AI Models"))
        screen(ui("端末内AIモデル", "On-Device AI Models"))
        let modelRead = app.staticTexts[ui("保存済みAIモデルを確認できませんでした。", "Unable to verify the saved AI models.")]
        XCTAssertTrue(modelRead.waitForExistence(timeout: 15), app.debugDescription)
        captureWarningEvidence("recovery-model-failed", anchor: modelRead)
        back(to: ui("設定", "Settings"))
        openNormalRecoveryDetail(searchEarlierRows: true)
        openRecoveryWarningSheet()
        let unavailable = recoveryList.staticTexts[ui("この端末で利用できる復旧用AIモデルはありません。元のPDFは確認できます。", "No AI model for recovery is available on this device. You can still view the original PDF.")]
        XCTAssertTrue(unavailable.waitForExistence(timeout: 20), app.debugDescription)
        captureWarningEvidence("recovery-model-unavailable", anchor: unavailable)
        XCTAssertFalse(recoveryList.buttons[ui("この資料全体の結果を使用", "Use Results for This Entire Document")].exists)
        let original = recoveryVisible(recoveryList.buttons[ui("元のPDFを確認", "Check Original PDF")])
        XCTAssertTrue(original.isHittable)
        original.tap()
        screen(ui("元のPDF", "Original PDF"))
    }

    func testRecoveryModelRuntimeFailureCanRetry() {
        tab(ui("設定", "Settings"))
        openNormalRecoveryDetail()
        openRecoveryWarningSheet()
        let warning = recoveryList.staticTexts[ui("端末内AIの実行に一時的な問題が発生しました。時間をおいて再試行してください。", "On-device AI encountered a temporary problem. Please retry later.")]
        XCTAssertTrue(warning.waitForExistence(timeout: 20), app.debugDescription)
        captureWarningEvidence("recovery-model-runtime-failed", anchor: warning)

        let retry = recoveryVisible(recoveryList.buttons[ui("復旧を再試行", "Retry Recovery")])
        XCTAssertTrue(retry.isHittable && retry.isEnabled)
        retry.tap()
        let pending = recoveryList.staticTexts[ui("OSのAIモデルが準備中です。準備が完了してから再試行してください。", "The system AI model is getting ready. Retry once it is ready.")]
        XCTAssertTrue(pending.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertFalse(warning.exists)
        captureWarningEvidence("recovery-model-runtime-retry", anchor: pending)
        XCTAssertTrue(recoveryVisible(recoveryList.buttons[ui("準備状況を再確認", "Check Readiness Again")]).isHittable)
    }

    func testRecoveryAdoptionWriteFailureKeepsPreviewAndCanRetry() {
        openRecoveryPreview()
        let adoption = recoveryList.buttons[ui("この資料全体の結果を使用", "Use Results for This Entire Document")]
        XCTAssertTrue(recoveryVisible(adoption).isHittable)
        adoption.tap()
        let warning = recoveryList.staticTexts[ui("復旧結果を保存できませんでした。確認済みの内容を保持しています。もう一度採用をお試しください。", "Unable to save the recovery result. The verified contents are still available. Retry applying the result.")]
        let privacy = recoveryList.staticTexts[ui("学校の資料・OCR文字・授業情報は端末内で処理され、外部のAIへ送信されません。", "School materials, OCR text, and lesson information are processed on this device. Nothing is sent to external AI services.")]
        _ = recoveryVisible(privacy, searchEarlierRows: true)
        XCTAssertTrue(warning.waitForExistence(timeout: 20), app.debugDescription)
        captureWarningEvidence("recovery-adoption-write-failed", anchor: warning, viewport: recoveryViewport)
        XCTAssertEqual(app.staticTexts["fixture-recovery-formal"].firstMatch.label, "前回の正式結果を保持")
        XCTAssertTrue(recoveryVisible(adoption).isHittable)
        adoption.tap()
        XCTAssertTrue(recoveryList.staticTexts[ui("復旧結果を採用しました。", "The recovery result was applied.")].waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertFalse(warning.exists)
        XCTAssertEqual(app.staticTexts["fixture-recovery-formal"].firstMatch.label, "確認後に正式採用済み")
    }

    func recoveryScreenshot(_ name: String, marker: String = "TAKUPOKE_UI_IMAGE", systemScreen: Bool = false) {
        let bytes = (systemScreen ? XCUIScreen.main.screenshot() : app.screenshot()).pngRepresentation
        XCTAssertTrue((9...2 * 1024 * 1024).contains(bytes.count))
        let hash = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        let encoded = bytes.base64EncodedString()
        let chunkSize = 6000
        print("\(marker) BEGIN \(name) \(hash) \(bytes.count)")
        let characters = Array(encoded)
        for offset in stride(from: 0, to: characters.count, by: chunkSize) {
            let chunk = String(characters[offset..<min(offset + chunkSize, characters.count)])
            print("\(marker) DATA \(name) \(offset / chunkSize) \(chunk)")
        }
        print("\(marker) END \(name) \((characters.count + chunkSize - 1) / chunkSize)")
    }
    private var recoveryList: XCUIElement {
        app.collectionViews["fixture-recovery-list"].firstMatch
    }
    private var recoveryBar: XCUIElement {
        app.navigationBars.matching(NSPredicate(format: "identifier ENDSWITH %@", ui("の復旧", " Recovery"))).firstMatch
    }
    private var recoveryViewport: CGRect {
        let list = recoveryList.frame
        let navigation = recoveryBar.frame
        let window = app.frame
        guard [list, navigation, window].allSatisfy(usable) else { return .null }
        let top = max(list.minY, navigation.maxY)
        let bottom = min(list.maxY, window.maxY - 34)
        return CGRect(x: list.minX, y: top, width: list.width, height: max(0, bottom - top))
    }
    private func recoveryDrag(earlier: Bool, distance: CGFloat? = nil) {
        guard recoveryBar.exists, recoveryList.exists else {
            XCTFail("Recovery sheet disappeared before its gesture")
            return
        }
        let visibleBody = recoveryViewport
        guard usable(visibleBody), visibleBody.height > 24 else {
            XCTFail("Invalid recovery viewport")
            return
        }
        // Keep contact away from the sheet edges even when an element reaches
        // the edge of the visible body.
        let viewport = visibleBody.insetBy(dx: 0, dy: 12)
        guard let list = try? recoveryList.snapshot(), let rows = snapshotNodes(in: list) else {
            XCTFail("Could not observe the current recovery list for its drag")
            return
        }
        let privacy = ui("学校の資料・OCR文字・授業情報は端末内で処理され、外部のAIへ送信されません。",
                         "School materials, OCR text, and lesson information are processed on this device. Nothing is sent to external AI services.")
        let reachedTop = rows.contains { $0.elementType == .staticText && $0.label == privacy &&
            ObservedScreenGeometry.contains($0.frame, in: visibleBody, scale: UIScreen.main.scale) }
        guard !(earlier && reachedTop) else {
            XCTFail("Target was not found before reaching the recovery list top")
            return
        }
        // Begin on a passive row inside this sheet, never an editor/button,
        // the covered underlying List, or the outer sheet's dismissible gutter.
        let controls: Set<XCUIElement.ElementType> = [.button, .popUpButton, .switch, .textField, .textView, .picker, .pickerWheel]
        let candidates = rows.compactMap { cell -> CGRect? in
            let frame = cell.frame
            let area = frame.intersection(viewport)
            guard cell.elementType == .cell, usable(area), area.height > 36, area.width > 24,
                  let children = snapshotNodes(in: cell),
                  !children.contains(where: { controls.contains($0.elementType) }),
                  children.contains(where: { $0.elementType == .staticText }) else { return nil }
            return frame
        }
        guard
            let cell = candidates.max(by: {
                earlier ? $0.minY > $1.minY : $0.maxY < $1.maxY
            })
        else {
            XCTFail("No passive recovery row for a safe drag")
            return
        }
        let safe = cell.intersection(viewport)
        let x = max(safe.minX + 12, min(safe.maxX - 12, viewport.minX + 100))
        let y = earlier ? safe.minY + 12 : safe.maxY - 12
        let endY =
            earlier
            ? min(viewport.maxY - 12, y + (distance ?? 120))
            : max(viewport.minY + 12, y - (distance ?? viewport.height))
        guard abs(endY - y) > 1 else {
            XCTFail("No room for a recovery drag")
            return
        }
        let base = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
        let origin = app.frame.origin
        base.withOffset(CGVector(dx: x - origin.x, dy: y - origin.y)).press(
            forDuration: 0.1,
            thenDragTo: base.withOffset(CGVector(dx: x - origin.x, dy: endY - origin.y)))
    }
    private func recoveryVisible(_ element: XCUIElement, searchEarlierRows: Bool = false) -> XCUIElement {
        for _ in 0..<12 {
            guard recoveryBar.exists, recoveryList.exists else {
                XCTFail("The recovery sheet disappeared while locating its row: " + app.debugDescription)
                return element
            }
            let viewport = recoveryViewport
            if contained(element, in: viewport) { return element }
            let frame = element.exists ? element.frame : CGRect.null
            if let drag = ObservedScreenGeometry.scrollDrag(for: frame, in: viewport) {
                // Keep the gesture on this sheet's passive row, but avoid
                // scrolling a known clipped target out of the virtualized List.
                let offset = drag.end.y - drag.start.y
                recoveryDrag(earlier: offset > 0, distance: abs(offset))
            } else {
                recoveryDrag(earlier: usable(frame) ? frame.minY < viewport.minY : searchEarlierRows)
            }
        }
        XCTAssertTrue(
            recoveryBar.exists && recoveryList.exists && contained(element, in: recoveryViewport),
            "Recovery target remains outside its own sheet viewport: " + app.debugDescription)
        return element
    }
    func testRecoveryPreviewOriginalBlankFieldsAndExplicitAdoption() {
        openRecoveryPreview()
        let adoptionReview = recoveryVisible(app.staticTexts[ui("採用前に元のPDFと内容を確認してください。", "Check the original PDF and its contents before applying the recovery result.")].firstMatch,
                                             searchEarlierRows: true)
        captureWarningEvidence("recovery-preview-awaits-adoption", anchor: adoptionReview, viewport: recoveryViewport)
        recoveryScreenshot("ios-recovery-normal-preview")
        let fields = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", ui("教員: 記載なし", "Teacher: Not Listed"), "架空教室A")
        ).firstMatch
        _ = recoveryVisible(fields)
        _ = recoveryVisible(app.staticTexts[ui("空欄", "Blank")].firstMatch)
        XCTAssertEqual(app.staticTexts["fixture-recovery-formal"].firstMatch.label, "前回の正式結果を保持")
        // Stop as soon as the original button is visible. Extra downward
        // swipes at the top can dismiss the sheet through its native gesture.
        let original = recoveryVisible(app.buttons[ui("元のPDFを確認", "Check Original PDF")].firstMatch, searchEarlierRows: true)
        XCTAssertTrue(original.isHittable, app.debugDescription)
        original.tap()
        screen(ui("元のPDF", "Original PDF"))
        XCTAssertTrue(app.navigationBars[ui("元のPDF", "Original PDF")].exists, app.debugDescription)
        recoveryScreenshot("ios-recovery-original")
        app.navigationBars[ui("元のPDF", "Original PDF")].buttons[ui("閉じる", "Close")].tap()
        screen(ui("時間割の復旧", "Timetable Recovery"))
        let adoption = app.buttons[ui("この資料全体の結果を使用", "Use Results for This Entire Document")]
        _ = recoveryVisible(adoption)
        XCTAssertTrue(adoption.isHittable, app.debugDescription)
        XCTAssertEqual(app.staticTexts["fixture-recovery-formal"].firstMatch.label, "前回の正式結果を保持")
        adoption.tap()
        XCTAssertTrue(app.staticTexts[ui("復旧結果を採用しました。", "The recovery result was applied.")].waitForExistence(timeout: 20), app.debugDescription)
        captureWarningEvidence("recovery-preview-adopted",
                               anchor: recoveryVisible(app.staticTexts[ui("復旧結果を採用しました。", "The recovery result was applied.")].firstMatch),
                               viewport: recoveryViewport)
        XCTAssertEqual(app.staticTexts["fixture-recovery-formal"].firstMatch.label, "確認後に正式採用済み")
        app.terminate()
        app.launchArguments = ["--recovery-probe"] + NativeUILanguage.launchArguments
        launchReady()
        XCTAssertEqual(
            app.staticTexts["fixture-recovery-formal"].firstMatch.label, "確認後に正式採用済み", app.debugDescription)
    }
    private func captureSpecialRecoveryRow(_ id: String, title: String, heading: String,
                                           details: [String], clock: String) throws {
        let rows = recoveryList.cells.containing(.staticText, identifier: heading)
        let row = recoveryVisible(rows.firstMatch)
        XCTAssertEqual(rows.count, 1, "Expected one recovery row for \(heading)")
        let viewport = recoveryViewport
        let nodes = try XCTUnwrap(snapshotNodes(in: row.snapshot()))
        var previousBottom = viewport.minY
        for label in [heading] + details + [clock] {
            let matches = nodes.filter { $0.elementType == .staticText && $0.label == label }
            XCTAssertEqual(matches.count, 1, "Expected one exact label in this recovery row: \(label)")
            let frame = try XCTUnwrap(matches.first).frame
            XCTAssertTrue(usable(frame) && ObservedScreenGeometry.contains(frame, in: viewport, scale: UIScreen.main.scale),
                          "Recovery row label is clipped: \(label)")
            XCTAssertGreaterThanOrEqual(frame.minY, previousBottom - 1 / UIScreen.main.scale)
            previousBottom = frame.maxY
        }
        let bar = app.navigationBars[title]
        XCTAssertTrue(contained(bar, in: app.frame) && bar.frame.maxY <= viewport.minY,
                      "The document's localized recovery title must be visible with the row")
        captureWarningEvidence(id, anchor: row.staticTexts[heading], viewport: viewport)
    }
    func testSpecialRecoveryShowsMergedAndDifferentDayClocksBeforeAdoption() throws {
        let documents = [
            (material: ui("試験時間割", "Exam Timetable"), title: ui("試験時間割の復旧", "Exam Timetable Recovery"),
             fixture: "--recovery-exam", kind: "exam", nextDayClock: ui("08:05〜08:30", "08:05–08:30")),
            (material: ui("試験返却時間割", "Exam Return Timetable"),
             title: ui("試験返却時間割の復旧", "Exam Return Timetable Recovery"),
             fixture: "--recovery-return", kind: "return", nextDayClock: ui("08:50〜09:35", "08:50–09:35")),
        ]
        for (index, document) in documents.enumerated() {
            if index > 0 {
                app.terminate()
                app.launchArguments = ["--reset-fixture", "--recovery-preview", document.fixture, "--fixture-input-trace"]
                    + NativeUILanguage.launchArguments
                launchReady()
            }
            // The fictional PDFs start on the first two dates of the current
            // school half so the app's normal retention policy can run.
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
            let parts = calendar.dateComponents([.year, .month], from: Date())
            let year = try XCTUnwrap(parts.year)
            let month = try XCTUnwrap(parts.month)
            let schoolYear = month < 4 ? year - 1 : year
            let firstHalf = (4...9).contains(month)
            // #262: the common 日付 format, 「2032年4月1日」.
            let schoolMonth = "\(schoolYear)年\(firstHalf ? 4 : 10)月"
            let englishMonth = firstHalf ? "Apr" : "Oct"
            openRecoveryPreview(material: document.material, recovery: document.title)
            let yearLabel = recoveryList.staticTexts["recovery-school-year"]
            XCTAssertEqual(recoveryVisible(yearLabel, searchEarlierRows: true).label,
                           ui("年度、\(schoolYear)年度", "Year, School Year \(schoolYear)"), app.debugDescription)
            try captureSpecialRecoveryRow(
                "recovery-\(document.kind)-preview-merged", title: document.title,
                heading: ui("\(schoolMonth)1日 · 1・2限", "\(englishMonth) 1, \(schoolYear) · Periods 1–2"),
                details: ["架空科目A", ui("教員: 架空教員A / 教室: 架空教室A", "Teacher: 架空教員A / Room: 架空教室A")],
                clock: ui("08:00〜09:00", "08:00–09:00"))
            try captureSpecialRecoveryRow(
                "recovery-\(document.kind)-preview-next-day", title: document.title,
                heading: ui("\(schoolMonth)2日 · 1限", "\(englishMonth) 2, \(schoolYear) · Period 1"),
                details: [ui("空欄", "Blank")], clock: document.nextDayClock)
            XCTAssertEqual(app.staticTexts["fixture-recovery-formal"].firstMatch.label, "前回の正式結果を保持")
            let adoption = recoveryList.buttons[ui("この資料全体の結果を使用", "Use Results for This Entire Document")]
            _ = recoveryVisible(adoption)
            XCTAssertTrue(adoption.isHittable, app.debugDescription)
            adoption.tap()
            XCTAssertTrue(
                recoveryList.staticTexts[ui("復旧結果を採用しました。", "The recovery result was applied.")]
                    .waitForExistence(timeout: 20), app.debugDescription)
            XCTAssertEqual(app.staticTexts["fixture-recovery-formal"].firstMatch.label, "確認後に正式採用済み")
            app.terminate()
            app.launchArguments = ["--recovery-probe", document.fixture] + NativeUILanguage.launchArguments
            launchReady()
            XCTAssertEqual(
                app.staticTexts["fixture-recovery-formal"].firstMatch.label, "確認後に正式採用済み",
                app.debugDescription)
        }
    }
    func testParallelRecoveryKeepsBothLessonsInPreviewAndFormalAnalysis() {
        openRecoveryPreview()
        for suffix in ["A", "B"] {
            _ = recoveryVisible(app.staticTexts["架空並記科目\(suffix)"])
            let paired = app.staticTexts.matching(
                NSPredicate(
                    format: "label CONTAINS %@ AND label CONTAINS %@",
                    "架空並記担当\(suffix)", "架空並記教室\(suffix)")
            ).firstMatch
            _ = recoveryVisible(paired)
        }
        let pairedFields = ["A", "B"].flatMap { suffix in
            [
                app.staticTexts["架空並記科目\(suffix)"],
                app.staticTexts.matching(
                    NSPredicate(
                        format: "label CONTAINS %@ AND label CONTAINS %@",
                        "架空並記担当\(suffix)", "架空並記教室\(suffix)")
                ).firstMatch,
            ]
        }
        // Align the whole pair group before measuring it. Full-list swipes
        // used to expose the last field can move the first behind the bar.
        for _ in 0..<10 {
            let top = recoveryViewport.minY
            let bottom = recoveryViewport.maxY
            guard recoveryBar.exists, recoveryList.exists,
                pairedFields.allSatisfy({ $0.exists && usable($0.frame) })
            else {
                XCTFail("Parallel fields lost their recovery sheet or geometry")
                return
            }
            let first = pairedFields.first!.frame.minY
            let last = pairedFields.last!.frame.maxY
            if first >= top && last <= bottom { break }
            let delta = first < top ? min(140, top - first + 12) : -min(140, last - bottom + 12)
            recoveryDrag(earlier: delta > 0, distance: abs(delta))
        }
        var previousBottom: CGFloat = 0
        for suffix in ["A", "B"] {
            let subject = app.staticTexts["架空並記科目\(suffix)"]
            let metadata = app.staticTexts.matching(
                NSPredicate(
                    format: "label CONTAINS %@ AND label CONTAINS %@",
                    "架空並記担当\(suffix)", "架空並記教室\(suffix)")
            ).firstMatch
            for field in [subject, metadata] {
                print("SYNTHETIC_PARALLEL_UI \(field.label) frame=\(field.frame)")
                XCTAssertTrue(
                    field.exists && !field.frame.isEmpty
                        && field.frame.minY >= app.navigationBars[ui("時間割の復旧", "Timetable Recovery")].frame.maxY
                        && field.frame.maxY <= app.frame.maxY && field.frame.minY >= previousBottom - 1,
                    app.debugDescription)
                previousBottom = field.frame.maxY
            }
        }
        captureWarningEvidence("recovery-parallel-preview", anchor: pairedFields[0], viewport: recoveryViewport)
        XCTAssertEqual(app.staticTexts["fixture-recovery-formal"].firstMatch.label, "前回の正式結果を保持")
        let adoption = app.buttons[ui("この資料全体の結果を使用", "Use Results for This Entire Document")]
        _ = recoveryVisible(adoption)
        XCTAssertTrue(adoption.isHittable, app.debugDescription)
        adoption.tap()
        XCTAssertTrue(app.staticTexts[ui("復旧結果を採用しました。", "The recovery result was applied.")].waitForExistence(timeout: 20), app.debugDescription)
        app.terminate()
        // Relaunch in the run's own language; the identity check rejects any other.
        app.launchArguments = ["--recovery-probe"] + NativeUILanguage.launchArguments
        launchReady()
        XCTAssertEqual(app.staticTexts["fixture-recovery-formal"].firstMatch.label, "確認後に正式採用済み")
        tab(ui("設定", "Settings"))
        tap(ui("時間割ファイル", "Timetable Files"))
        tap(ui("通常時間割の詳細を見る", "View Regular Timetable Details"))
        screen(ui("通常時間割", "Regular Timetable"))
        _ = heading(ui("解析結果", "Analysis Results"))
        for suffix in ["A", "B"] {
            let paired = app.buttons.matching(
                NSPredicate(
                    format: "label CONTAINS %@ AND label CONTAINS %@ AND label CONTAINS %@",
                    "架空並記科目\(suffix)", "架空並記担当\(suffix)", "架空並記教室\(suffix)")
            ).firstMatch
            _ = visible(paired)
            XCTAssertTrue(paired.label.contains(ui("3-IT · 月曜 · 1限", "3-IT · Mon · Period 1")), app.debugDescription)
        }
    }
    func testRecoveryClosingKeepsFormalAndModelManagementIsAccessible() {
        openRecoveryPreview()
        let original = recoveryVisible(app.buttons["元のPDFを確認"].firstMatch, searchEarlierRows: true)
        XCTAssertTrue(original.isHittable, app.debugDescription)
        original.tap()
        screen("元のPDF")
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 30), app.debugDescription)
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30), app.debugDescription)
        screen("時間割の復旧")
        XCTAssertFalse(app.navigationBars["元のPDF"].exists, app.debugDescription)
        let close = app.navigationBars["時間割の復旧"].buttons["閉じる"]
        XCTAssertTrue(close.isHittable, "An invalidated PDF sheet must not cover the recovery close action: " + app.debugDescription)
        XCTAssertEqual(app.staticTexts["fixture-recovery-formal"].firstMatch.label, "前回の正式結果を保持")
        app.navigationBars["時間割の復旧"].buttons["閉じる"].tap()
        screen("通常時間割")
        XCTAssertEqual(app.staticTexts["fixture-recovery-formal"].firstMatch.label, "前回の正式結果を保持")
        back(to: "時間割ファイル")
        back(to: "設定")
        tap("端末内AIモデル")
        screen("端末内AIモデル")
        _ = heading("追加モデルは品質評価後に提供します。OSの端末内AIが利用可能な端末では追加ダウンロードは不要です。")
        XCTAssertFalse(app.buttons["モデルをダウンロード"].exists, app.debugDescription)
        recoveryScreenshot("ios-recovery-models")
    }
    func testRecoveryOCRTimesAndCancellationAreRecorded() {
        let result = app.staticTexts["fixture-ocr-timing"]
        XCTAssertTrue(result.waitForExistence(timeout: 10), app.debugDescription)
        let finished = expectation(for: NSPredicate(format: "label != %@", "計測中"), evaluatedWith: result)
        wait(for: [finished], timeout: 420)
        // The times depend on the Mac's load, so they are recorded and not judged.
        print(result.label)
        XCTAssertTrue(result.label.hasPrefix("SYNTHETIC_RECOVERY_TIMING ") && result.label.contains("cancel2.0="), result.label)
    }
    func testRecoveryImageOnlyPDFUsesNativeOCRAndTopLeftRaster() {
        let result = app.staticTexts["fixture-ocr-result"]
        XCTAssertTrue(result.waitForExistence(timeout: 10), app.debugDescription)
        let finished = expectation(for: NSPredicate(format: "label != %@", "OCR実行中"), evaluatedWith: result)
        wait(for: [finished], timeout: 60)
        let accepted = "CropBox/footer検証済み; OCR・上端座標・罫線・未読インク検証済み"
        let safelyRejected = "CropBox/footer検証済み; 低信頼OCRを安全拒否・実raster・上端座標・罫線・未読インク・空欄検証済み; confidence="
        let observedConfidence =
            result.label.hasPrefix(safelyRejected)
            ? Double(result.label.dropFirst(safelyRejected.count)) : nil
        let rejectedLowConfidence = observedConfidence.map { $0.isFinite && $0 >= 0 && $0 < 0.85 } ?? false
        XCTAssertTrue(result.label == accepted || rejectedLowConfidence, app.debugDescription)
        print("SYNTHETIC_NATIVE_OCR_RESULT " + result.label)
        let table = app.staticTexts["fixture-native-table-capture"]
        XCTAssertTrue(table.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertTrue(table.label.contains("wholeDocumentQuality=UNASSESSED"), app.debugDescription)
        print(table.label)
    }
}
