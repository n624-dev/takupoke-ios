import XCTest

/// Opens the iPhone Duo with the public XCUIHinge API and records what works on the inner display.
@MainActor
final class HingeProbe: XCTestCase {
    private func log(_ text: String) { print("DUO_PROBE " + text) }

    /// Mean brightness (0...1) of an image, to tell a black capture from a real one.
    private func brightness(_ image: CGImage) -> Double {
        var pixels = [UInt8](repeating: 0, count: 32 * 32)
        let drawn = pixels.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 32,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: 32, height: 32))
            return true
        }
        return drawn ? pixels.reduce(0) { $0 + Double($1) } / Double(pixels.count) / 255 : -1
    }

    private func capture(_ screenshot: XCUIScreenshot, _ name: String) {
        let image = screenshot.image.cgImage
        log("screenshot name=\(name) pixels=\(image?.width ?? 0)x\(image?.height ?? 0) brightness=\(image.map(brightness) ?? -1)")
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func captureAll(_ app: XCUIApplication, _ stage: String) {
        capture(XCUIScreen.main.screenshot(), stage + "-main")
        for (index, screen) in XCUIScreen.screens.enumerated() { capture(screen.screenshot(), "\(stage)-screen\(index)") }
        if app.state == .runningForeground { capture(app.screenshot(), stage + "-app") }
    }

    private func windowSize(_ app: XCUIApplication) -> CGSize {
        let window = app.windows.firstMatch
        return window.exists ? window.frame.size : .zero
    }

    private func waitForInnerWindow(_ app: XCUIApplication, timeout: TimeInterval) -> Bool {
        let start = Date()
        while Date().timeIntervalSince(start) < timeout {
            let size = windowSize(app)
            if min(size.width, size.height) >= 600 {
                log("inner window size=\(size) after=\(Date().timeIntervalSince(start))")
                return true
            }
            Thread.sleep(forTimeInterval: 1)
        }
        log("inner window NOT reached size=\(windowSize(app))")
        return false
    }

    private func open() throws {
        let hinge = try XCTUnwrap(XCUIDevice.shared.hinge, "XCUIDevice.hinge is nil on this runtime")
        log("hinge before=\(hinge.angle)")
        let start = Date()
        hinge.angle = .pi
        log("hinge set elapsed=\(Date().timeIntervalSince(start)) after=\(hinge.angle)")
        Thread.sleep(forTimeInterval: 5)
        log("hinge settled=\(hinge.angle) screens=\(XCUIScreen.screens.count)")
        XCTAssertEqual(hinge.angle, .pi, accuracy: 0.05)
    }

    private func close(_ app: XCUIApplication) throws {
        let hinge = try XCTUnwrap(XCUIDevice.shared.hinge, "XCUIDevice.hinge is nil on this runtime")
        hinge.angle = 0
        Thread.sleep(forTimeInterval: 5)
        app.launch()
        let size = windowSize(app)
        log("closed window=\(size) angle=\(hinge.angle)")
        XCTAssertGreaterThan(min(size.width, size.height), 0)
        XCTAssertLessThan(min(size.width, size.height), 600)
        XCTAssertEqual(hinge.angle, 0, accuracy: 0.05)
    }

    private func exerciseInputs(_ app: XCUIApplication) -> [String] {
        var failures: [String] = []
        let count = app.staticTexts["count"], add = app.buttons["add"]
        func attempt(_ name: String, _ action: () throws -> Void, _ passed: () -> Bool) {
            do { try action() } catch { log("input \(name) threw \(error)") }
            let deadline = Date().addingTimeInterval(8)
            while Date() < deadline, !passed() { Thread.sleep(forTimeInterval: 0.5) }
            let ok = passed()
            log("input \(name) ok=\(ok)")
            if !ok { failures.append(name) }
        }
        guard add.waitForExistence(timeout: 10), count.exists else { return ["add button missing"] }
        let shown = app.staticTexts["orientation"].exists ? app.staticTexts["orientation"].label : ""
        let orientation = UIInterfaceOrientation(rawValue: Int(shown.split(separator: " ").last ?? "") ?? 0) ?? .unknown
        log("interface \(shown) device=\(XCUIDevice.shared.orientation.rawValue)")
        log("add exists=\(add.exists) hittable=\(add.isHittable) frame=\(add.frame) app=\(app.frame)")
        var value = 0
        func increased() -> Bool { count.label == "count \(value + 1)" }
        func settle() { value = Int(count.label.dropFirst(6)) ?? value }
        attempt("element-tap", { add.tap() }, increased); settle()
        attempt("element-coordinate", { add.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap() }, increased); settle()
        attempt("app-coordinate", {
            let frame = add.frame
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: frame.midX - app.frame.minX, dy: frame.midY - app.frame.minY)).tap()
        }, increased); settle()
        attempt("native-contacts-portrait", {
            let point = CGPoint(x: add.frame.midX, y: add.frame.midY)
            try NativeTestContacts.send([.init(start: point, end: point, duration: 0.1, pauseAfterLift: 0)], named: "Probe add")
        }, increased); settle()
        attempt("native-contacts-interface", {
            let point = CGPoint(x: add.frame.midX, y: add.frame.midY)
            try NativeTestContacts.send([.init(start: point, end: point, duration: 0.1, pauseAfterLift: 0)], named: "Probe add",
                                        orientation: orientation)
        }, increased)
        let tab = app.buttons["Timetable"].firstMatch
        log("tab exists=\(tab.exists) hittable=\(tab.exists && tab.isHittable) frame=\(tab.exists ? tab.frame : .null)")
        if tab.exists { attempt("tab-element-tap", { tab.tap() }, { app.staticTexts["timetable-page"].exists }) }
        else { failures.append("tab-element-tap") }
        let settings = app.buttons["Settings"].firstMatch
        if settings.exists {
            attempt("tab-native-contacts", {
                let point = CGPoint(x: settings.frame.midX, y: settings.frame.midY)
                try NativeTestContacts.send([.init(start: point, end: point, duration: 0.1, pauseAfterLift: 0)], named: "Probe tab",
                                            orientation: orientation)
            }, { app.staticTexts["settings-page"].exists })
        } else { failures.append("tab-native-contacts") }
        return failures
    }

    func test1OpenBeforeLaunch() throws {
        continueAfterFailure = true
        // Start from a confirmed closed device, so an unchanged simulator cannot pass.
        let app = XCUIApplication()
        try close(app)
        app.terminate()
        try open()
        app.launch()
        let inner = waitForInnerWindow(app, timeout: 60)
        log("tree\n" + app.debugDescription)
        captureAll(app, "open-before-launch")
        let failures = inner ? exerciseInputs(app) : ["not tried: inner display not reached"]
        captureAll(app, "after-inputs")
        log("RESULT open-before-launch inner=\(inner) failedInputs=\(failures)")
        XCTAssertTrue(inner, "The app did not reach the inner display")
        XCTAssertEqual(failures, [])
    }

    func test2CloseAndReopenWhileRunning() throws {
        continueAfterFailure = true
        let app = XCUIApplication()
        try close(app)
        captureAll(app, "closed")
        try open()
        let inner = waitForInnerWindow(app, timeout: 60)
        captureAll(app, "reopened")
        log("RESULT reopen inner=\(inner)")
        XCTAssertTrue(inner)
    }
}
