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
    private func openRecoveryPreview(material: String = "通常時間割", recovery: String = "時間割の復旧") {
        tab("設定")
        tap("時間割ファイル")
        screen("時間割ファイル")
        tap("\(material)の詳細を見る")
        screen(material)
        XCTAssertTrue(
            app.staticTexts["fixture-recovery-formal"].firstMatch.label == "前回の正式結果を保持", app.debugDescription)
        tap("端末内で復旧する")
        screen(recovery)
        tap("端末内で復旧を開始")
        _ = recoveryVisible(app.staticTexts["採用する資料全体"].firstMatch)
        _ = recoveryVisible(app.staticTexts["選択クラスだけでなく、以下の資料全体を採用します。元のPDFと読み取り結果を確認してください。"].firstMatch)
    }
    private func openNormalRecoveryDetail(searchEarlierRows: Bool = false) {
        tap("時間割ファイル", searchEarlierRows: searchEarlierRows)
        screen("時間割ファイル")
        tap("通常時間割の詳細を見る")
        screen("通常時間割")
    }

    private func openRecoveryWarningSheet() {
        tap("端末内で復旧する")
        screen("時間割の復旧")
        let start = recoveryList.buttons["端末内で復旧を開始"]
        XCTAssertTrue(start.waitForExistence(timeout: 10) && start.isHittable && start.isEnabled, app.debugDescription)
        start.tap()
    }

    func testRecoveryWarningsShowMissingSourceAndFailedOCR() {
        tab("設定")
        openNormalRecoveryDetail()
        openRecoveryWarningSheet()
        let source = recoveryList.staticTexts["最新の通常解析の失敗を確認できませんでした。この画面を閉じ、資料の解析画面で再解析してから復旧を開始してください。前回の正常結果を保持しています。"]
        XCTAssertTrue(source.waitForExistence(timeout: 20), app.debugDescription)
        captureWarningEvidence("recovery-source-missing", anchor: source)
        XCTAssertFalse(recoveryList.buttons["この資料全体の結果を使用"].exists)

        tapToolbar("閉じる", bar: "時間割の復旧")
        XCTAssertTrue(recoveryBar.waitForNonExistence(timeout: 10), app.debugDescription)
        screen("通常時間割")
        openRecoveryWarningSheet()
        let ocr = recoveryList.staticTexts["資料の内容と位置を安全に確認できませんでした。確認できなかった箇所は画像からの文字認識が必要（P22）です。前回の正常結果を保持しています。"]
        XCTAssertTrue(ocr.waitForExistence(timeout: 20), app.debugDescription)
        captureWarningEvidence("recovery-ocr-failed", anchor: ocr)
        XCTAssertFalse(recoveryList.buttons["この資料全体の結果を使用"].exists)
        let original = recoveryVisible(recoveryList.buttons["元のPDFを確認"])
        XCTAssertTrue(original.isHittable)
        original.tap()
        screen("元のPDF")
    }

    func testRecoveryWarningsShowCancellationAndRestart() {
        tab("設定")
        openNormalRecoveryDetail()
        openRecoveryWarningSheet()
        let cancel = recoveryList.buttons["中止"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 10) && cancel.isHittable && cancel.isEnabled, app.debugDescription)
        cancel.tap()
        let start = recoveryList.buttons["端末内で復旧を開始"]
        XCTAssertTrue(start.waitForExistence(timeout: 15) && start.isHittable && start.isEnabled, app.debugDescription)
        XCTAssertFalse(cancel.exists)
        captureWarningEvidence("recovery-ocr-user-cancelled",
                               anchor: recoveryList.staticTexts["復旧を開始してください。"])
        start.tap()
        let cancelled = recoveryList.staticTexts["復旧を中止しました。前回の正常結果を保持しています。"]
        XCTAssertTrue(cancelled.waitForExistence(timeout: 20), app.debugDescription)
        captureWarningEvidence("recovery-ocr-cancelled", anchor: cancelled)
        XCTAssertFalse(recoveryList.buttons["この資料全体の結果を使用"].exists)

        let restart = recoveryVisible(recoveryList.buttons["復旧を最初からやり直す"])
        XCTAssertTrue(restart.isHittable && restart.isEnabled, app.debugDescription)
        restart.tap()
        let ready = recoveryList.staticTexts["採用前に元のPDFと内容を確認してください。"]
        XCTAssertTrue(ready.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertFalse(cancelled.exists)
        captureWarningEvidence("recovery-restart-succeeded", anchor: ready)
        XCTAssertTrue(recoveryVisible(recoveryList.staticTexts["採用する資料全体"]).exists)
    }

    func testRecoveryModelAvailabilityAndReadFailureShowGuidance() {
        tab("設定")
        tap("端末内AIモデル")
        screen("端末内AIモデル")
        let modelRead = app.staticTexts["保存済みAIモデルを確認できませんでした。"]
        XCTAssertTrue(modelRead.waitForExistence(timeout: 15), app.debugDescription)
        captureWarningEvidence("recovery-model-failed", anchor: modelRead)
        back(to: "設定")
        openNormalRecoveryDetail(searchEarlierRows: true)
        openRecoveryWarningSheet()
        let unavailable = recoveryList.staticTexts["この端末で利用できる復旧用AIモデルはありません。元のPDFは確認できます。"]
        XCTAssertTrue(unavailable.waitForExistence(timeout: 20), app.debugDescription)
        captureWarningEvidence("recovery-model-unavailable", anchor: unavailable)
        XCTAssertFalse(recoveryList.buttons["この資料全体の結果を使用"].exists)
        let original = recoveryVisible(recoveryList.buttons["元のPDFを確認"])
        XCTAssertTrue(original.isHittable)
        original.tap()
        screen("元のPDF")
    }

    func testRecoveryModelRuntimeFailureCanRetry() {
        tab("設定")
        openNormalRecoveryDetail()
        openRecoveryWarningSheet()
        let warning = recoveryList.staticTexts["端末内AIの実行に一時的な問題が発生しました。時間をおいて再試行してください。前回の正常結果を保持しています。"]
        XCTAssertTrue(warning.waitForExistence(timeout: 20), app.debugDescription)
        captureWarningEvidence("recovery-model-runtime-failed", anchor: warning)

        let retry = recoveryVisible(recoveryList.buttons["復旧を再試行"])
        XCTAssertTrue(retry.isHittable && retry.isEnabled)
        retry.tap()
        let pending = recoveryList.staticTexts["OSのAIモデルが準備中です。準備が完了してから再試行してください。"]
        XCTAssertTrue(pending.waitForExistence(timeout: 20), app.debugDescription)
        XCTAssertFalse(warning.exists)
        captureWarningEvidence("recovery-model-runtime-retry", anchor: pending)
        XCTAssertTrue(recoveryVisible(recoveryList.buttons["準備状況を再確認"]).isHittable)
    }

    func testRecoveryAdoptionWriteFailureKeepsPreviewAndCanRetry() {
        openRecoveryPreview()
        let adoption = recoveryList.buttons["この資料全体の結果を使用"]
        XCTAssertTrue(recoveryVisible(adoption).isHittable)
        adoption.tap()
        let warning = recoveryList.staticTexts["復旧結果を保存できませんでした。確認済みの内容を保持しています。もう一度採用をお試しください。"]
        let privacy = recoveryList.staticTexts["学校の資料・OCR文字・授業情報は端末内で処理され、外部のAIへ送信されません。"]
        _ = recoveryVisible(privacy, searchEarlierRows: true)
        XCTAssertTrue(warning.waitForExistence(timeout: 20), app.debugDescription)
        captureWarningEvidence("recovery-adoption-write-failed", anchor: warning, viewport: recoveryViewport)
        XCTAssertEqual(app.staticTexts["fixture-recovery-formal"].firstMatch.label, "前回の正式結果を保持")
        XCTAssertTrue(recoveryVisible(adoption).isHittable)
        adoption.tap()
        XCTAssertTrue(recoveryList.staticTexts["復旧結果を採用しました。"].waitForExistence(timeout: 20), app.debugDescription)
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
        app.navigationBars.matching(NSPredicate(format: "identifier ENDSWITH %@", "の復旧")).firstMatch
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
        let privacy = recoveryList.staticTexts["学校の資料・OCR文字・授業情報は端末内で処理され、外部のAIへ送信されません。"].firstMatch
        guard !(earlier && contained(privacy, in: visibleBody)) else {
            XCTFail("Target was not found before reaching the recovery list top")
            return
        }
        // Begin on a passive row inside this sheet, never an editor/button,
        // the covered underlying List, or the outer sheet's dismissible gutter.
        let candidates = recoveryList.cells.allElementsBoundByIndex.filter {
            let area = $0.frame.intersection(viewport)
            return usable(area) && area.height > 36 && $0.buttons.count == 0 && $0.switches.count == 0
                && $0.textFields.count == 0 && $0.textViews.count == 0 && $0.pickers.count == 0
                && $0.pickerWheels.count == 0 && $0.staticTexts.count > 0
        }
        guard
            let cell = candidates.max(by: {
                earlier ? $0.frame.minY > $1.frame.minY : $0.frame.maxY < $1.frame.maxY
            })
        else {
            XCTFail("No passive recovery row for a safe drag")
            return
        }
        let safe = cell.frame.intersection(viewport)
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
        let adoptionReview = recoveryVisible(app.staticTexts["採用前に元のPDFと内容を確認してください。"].firstMatch,
                                             searchEarlierRows: true)
        captureWarningEvidence("recovery-preview-awaits-adoption", anchor: adoptionReview, viewport: recoveryViewport)
        recoveryScreenshot("ios-recovery-normal-preview")
        let fields = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "教員: 記載なし", "架空教室A")
        ).firstMatch
        _ = recoveryVisible(fields)
        _ = recoveryVisible(app.staticTexts["空欄"].firstMatch)
        XCTAssertEqual(app.staticTexts["fixture-recovery-formal"].firstMatch.label, "前回の正式結果を保持")
        // Stop as soon as the original button is visible. Extra downward
        // swipes at the top can dismiss the sheet through its native gesture.
        let original = recoveryVisible(app.buttons["元のPDFを確認"].firstMatch, searchEarlierRows: true)
        XCTAssertTrue(original.isHittable, app.debugDescription)
        original.tap()
        screen("元のPDF")
        XCTAssertTrue(app.navigationBars["元のPDF"].exists, app.debugDescription)
        recoveryScreenshot("ios-recovery-original")
        app.navigationBars["元のPDF"].buttons["閉じる"].tap()
        screen("時間割の復旧")
        let adoption = app.buttons["この資料全体の結果を使用"]
        _ = recoveryVisible(adoption)
        XCTAssertTrue(adoption.isHittable, app.debugDescription)
        XCTAssertEqual(app.staticTexts["fixture-recovery-formal"].firstMatch.label, "前回の正式結果を保持")
        adoption.tap()
        XCTAssertTrue(app.staticTexts["復旧結果を採用しました。"].waitForExistence(timeout: 20), app.debugDescription)
        captureWarningEvidence("recovery-preview-adopted",
                               anchor: recoveryVisible(app.staticTexts["復旧結果を採用しました。"].firstMatch),
                               viewport: recoveryViewport)
        XCTAssertEqual(app.staticTexts["fixture-recovery-formal"].firstMatch.label, "確認後に正式採用済み")
        app.terminate()
        app.launchArguments = ["--recovery-probe", "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
        launchReady()
        XCTAssertEqual(
            app.staticTexts["fixture-recovery-formal"].firstMatch.label, "確認後に正式採用済み", app.debugDescription)
    }
    func testSpecialRecoveryShowsMergedAndDifferentDayClocksBeforeAdoption() {
        for (index, item) in [
            ("試験時間割", "試験時間割の復旧", "--recovery-exam", "08:05〜08:30"),
            ("試験返却時間割", "試験返却時間割の復旧", "--recovery-return", "08:50〜09:35"),
        ].enumerated() {
            if index > 0 {
                app.terminate()
                app.launchArguments = [
                    "--reset-fixture", "--recovery-preview", item.2, "-AppleLanguages", "(ja)",
                    "-AppleLocale", "ja_JP",
                ]
                launchReady()
            }
            openRecoveryPreview(material: item.0, recovery: item.1)
            _ = recoveryVisible(app.staticTexts["08:00〜09:00"].firstMatch)
            _ = recoveryVisible(app.staticTexts[item.3].firstMatch)
            recoveryScreenshot(index == 0 ? "ios-recovery-exam-preview" : "ios-recovery-return-preview")
            XCTAssertEqual(app.staticTexts["fixture-recovery-formal"].firstMatch.label, "前回の正式結果を保持")
            let adoption = app.buttons["この資料全体の結果を使用"]
            _ = recoveryVisible(adoption)
            XCTAssertTrue(adoption.isHittable, app.debugDescription)
            adoption.tap()
            XCTAssertTrue(app.staticTexts["復旧結果を採用しました。"].waitForExistence(timeout: 20), app.debugDescription)
            XCTAssertEqual(app.staticTexts["fixture-recovery-formal"].firstMatch.label, "確認後に正式採用済み")
            app.terminate()
            app.launchArguments = [
                "--recovery-probe", item.2, "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP",
            ]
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
                        && field.frame.minY >= app.navigationBars["時間割の復旧"].frame.maxY
                        && field.frame.maxY <= app.frame.maxY && field.frame.minY >= previousBottom - 1,
                    app.debugDescription)
                previousBottom = field.frame.maxY
            }
        }
        recoveryScreenshot("ios-recovery-parallel", marker: "TAKUPOKE_PARALLEL_UI_IMAGE")
        XCTAssertEqual(app.staticTexts["fixture-recovery-formal"].firstMatch.label, "前回の正式結果を保持")
        let adoption = app.buttons["この資料全体の結果を使用"]
        _ = recoveryVisible(adoption)
        XCTAssertTrue(adoption.isHittable, app.debugDescription)
        adoption.tap()
        XCTAssertTrue(app.staticTexts["復旧結果を採用しました。"].waitForExistence(timeout: 20), app.debugDescription)
        app.terminate()
        app.launchArguments = ["--recovery-probe", "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
        launchReady()
        XCTAssertEqual(app.staticTexts["fixture-recovery-formal"].firstMatch.label, "確認後に正式採用済み")
        tab("設定")
        tap("時間割ファイル")
        tap("通常時間割の詳細を見る")
        screen("通常時間割")
        _ = heading("解析結果")
        for suffix in ["A", "B"] {
            let paired = app.buttons.matching(
                NSPredicate(
                    format: "label CONTAINS %@ AND label CONTAINS %@ AND label CONTAINS %@",
                    "架空並記科目\(suffix)", "架空並記担当\(suffix)", "架空並記教室\(suffix)")
            ).firstMatch
            _ = visible(paired)
            XCTAssertTrue(paired.label.contains("3-IT · 月曜 · 1限"), app.debugDescription)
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
