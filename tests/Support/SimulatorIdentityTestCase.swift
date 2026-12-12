import Foundation
import XCTest
#if canImport(UIKit)
import CryptoKit
import UIKit
#endif

private enum SimulatorIdentityFailure: Error { case notSimulator, timedOut, invalidCaseName }

func simulatorExecutionCaseName(caseName: String, testClass: XCTestCase.Type) throws -> String {
    // XCTestCase.name omits the Swift module; its completion log includes it.
    // Derive that module from the actual executing type, never an expected input.
    let prefix = "-[" + String(describing: testClass) + " "
    guard caseName.hasPrefix(prefix), caseName.hasSuffix("]") else {
        throw SimulatorIdentityFailure.invalidCaseName
    }
    return "-[" + String(reflecting: testClass) + " " + caseName.dropFirst(prefix.count)
}

func simulatorExecutionIdentity(caseName: String) throws -> String {
    let process = ProcessInfo.processInfo
    let started = process.systemUptime
    let os = process.operatingSystemVersion
    #if targetEnvironment(simulator)
    let simulatorTarget = true
    #else
    let simulatorTarget = false
    #endif
    let record: [String: Any] = [
        "case": caseName,
        "udid": process.environment["SIMULATOR_UDID"] ?? "",
        "runtime": String(os.majorVersion) + "." + String(os.minorVersion) + "." + String(os.patchVersion),
        "simulatorCompileTarget": simulatorTarget,
        "pid": process.processIdentifier
    ]
    let data = try JSONSerialization.data(withJSONObject: record, options: .sortedKeys)
    let text = String(decoding: data, as: UTF8.self)
    let elapsed = process.systemUptime - started
    guard elapsed.isFinite, elapsed >= 0, elapsed <= 45 else { throw SimulatorIdentityFailure.timedOut }
    return text
}

class SimulatorIdentityTestCase: XCTestCase {
    #if canImport(UIKit)
    private var warningObservations: [(id: String, label: String, sha256: String, nativeLocale: String)] = []
    private var observedFixtureLocale: String?

    override func tearDownWithError() throws {
        try super.tearDownWithError()
        guard !warningObservations.isEmpty else { return }
        for observation in warningObservations {
            let record = ["label": observation.label, "sha256": observation.sha256, "nativeLocale": observation.nativeLocale]
            let description = try JSONSerialization.data(withJSONObject: record, options: .sortedKeys)
            let metadata = XCTAttachment(data: description, uniformTypeIdentifier: "public.json")
            metadata.name = "takupoke-label--" + observation.id
            metadata.lifetime = .keepAlways
            add(metadata)
        }
    }
    #endif
    #if targetEnvironment(simulator) && canImport(UIKit)
    @MainActor private static var attemptedFailureScreenshot = false

    override func record(_ issue: XCTIssue) {
        if issue.isFailure && Thread.isMainThread {
            let caseName = name
            MainActor.assumeIsolated { Self.recordFailureScreenshot(caseName: caseName) }
        }
        super.record(issue)
    }

    @MainActor
    private static func recordFailureScreenshot(caseName: String) {
        guard !attemptedFailureScreenshot else { return }
        attemptedFailureScreenshot = true
        let screenshot = XCUIScreen.main.screenshot().image
        let size = screenshot.size
        guard size.width > 0, size.height > 0 else { return }
        let limit: CGFloat = 1024
        let scale = min(1, limit / max(size.width, size.height))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let bounds = CGRect(x: 0, y: 0, width: min(limit, (size.width * scale).rounded(.up)),
                            height: min(limit, (size.height * scale).rounded(.up)))
        let renderer = UIGraphicsImageRenderer(bounds: bounds, format: format)
        let image = renderer.pngData { _ in screenshot.draw(in: bounds) }
        guard !image.isEmpty, image.count <= 2 * 1024 * 1024 else { return }
        let hash = SHA256.hash(data: image).map { String(format: "%02x", $0) }.joined()
        let encoded = Array(image.base64EncodedString())
        let chunkSize = 6000
        let name = "simulator-failure"
        let method = caseName.range(of: #"(?<= )test[A-Za-z0-9_]{1,160}(?=\]$)"#, options: .regularExpression)
        let owner = method.map { " " + caseName[$0] } ?? ""
        print("TAKUPOKE_UI_IMAGE BEGIN \(name) \(hash) \(image.count)\(owner)")
        for offset in stride(from: 0, to: encoded.count, by: chunkSize) {
            let chunk = String(encoded[offset..<min(offset + chunkSize, encoded.count)])
            print("TAKUPOKE_UI_IMAGE DATA \(name) \(offset / chunkSize) \(chunk)")
        }
        print("TAKUPOKE_UI_IMAGE END \(name) \((encoded.count + chunkSize - 1) / chunkSize)")
        print("TAKUPOKE_SIMULATOR_FAILURE_SCREEN source=xctest")
    }
    #endif

    override func setUpWithError() throws {
        try super.setUpWithError()
        continueAfterFailure = false
        // Actual Runner identity, once per case; no expected values are inputs.
        let actualCase = try simulatorExecutionCaseName(caseName: name, testClass: type(of: self))
        print("TAKUPOKE_UI_EXECUTION_IDENTITY " + (try simulatorExecutionIdentity(caseName: actualCase)))
        #if canImport(UIKit)
        // The runner checks that each case ran in the language of its pass.
        print("TAKUPOKE_UI_RUNNER_LANGUAGE " + NativeUILanguage.language)
        #endif
        #if !targetEnvironment(simulator)
        throw SimulatorIdentityFailure.notSimulator
        #endif
    }
}

#if canImport(UIKit)
enum NativeUILanguage {
    #if TAKUPOKE_TEST_ENGLISH
    static let language = "en"
    static let locale = "en_US"
    #elseif TAKUPOKE_TEST_FALLBACK
    static let language = "fr"
    static let locale = "fr_FR"
    #elseif TAKUPOKE_TEST_PSEUDOLOCALIZATION
    static let language = "en"
    static let locale = "en_US"
    #else
    // One Japanese build serves both languages of a paired job (2026-12-12): xcodebuild forwards
    // TEST_RUNNER_TKPK_UI_LANGUAGE to this runner as TKPK_UI_LANGUAGE. Any other value stops the run.
    static let language: String = {
        switch ProcessInfo.processInfo.environment["TKPK_UI_LANGUAGE"] ?? "ja" {
        case "ja": return "ja"
        case "en": return "en"
        default: fatalError("Unsupported runtime UI language")
        }
    }()
    static var locale: String { language == "en" ? "en_US" : "ja_JP" }
    #endif

    static var launchArguments: [String] {
        var arguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        #if TAKUPOKE_TEST_PSEUDOLOCALIZATION
        // Xcode's Double Length Pseudolanguage, resolved by Foundation.
        arguments += ["-NSDoubleLocalizedStrings", "YES"]
        #endif
        return arguments
    }

    static var appLanguage: String { language == "fr" ? "ja" : language }
}

extension SimulatorIdentityTestCase {
    func ui(_ japanese: @autoclosure () -> String, _ english: @autoclosure () -> String) -> String {
        NativeUILanguage.appLanguage == "en" ? english() : japanese()
    }

    func confirmNativeLocale(in app: XCUIApplication, blockedRetention: Bool = false) {
        let ready = blockedRetention ? app.staticTexts["fixture-blocked-retention-locale"] : app.staticTexts["fixture-ready"]
        XCTAssertTrue(ready.waitForExistence(timeout: 45), app.debugDescription)
        guard let receipt = ready.value as? String else {
            return XCTFail("The app did not report its native localization and region")
        }
        let values = receipt.components(separatedBy: "|")
        guard values.count == 4 else { return XCTFail("Invalid native locale observation") }
        let locale = values[1].components(separatedBy: "@")[0].replacingOccurrences(of: "-", with: "_")
        // Locale.current can retain the Simulator's English language while
        // the French region and Japanese bundle selection are both active.
        let accepted = NativeUILanguage.language == "fr" ? ["fr_FR", "ja_FR", "en_FR"] : [NativeUILanguage.locale]
        let region = NativeUILanguage.locale.components(separatedBy: "_").last
        XCTAssertEqual(values[0], NativeUILanguage.appLanguage)
        XCTAssertTrue(accepted.contains(locale), "Unexpected active locale: \(values[1])")
        XCTAssertEqual(values[2], region)
        XCTAssertEqual(values[3], NativeUILanguage.language)
        observedFixtureLocale = receipt
    }

    func confirmSwitchedNativeLocale(in app: XCUIApplication, language: String) {
        let ready = app.staticTexts["fixture-ready"]
        XCTAssertTrue(ready.waitForExistence(timeout: 45), app.debugDescription)
        guard let receipt = ready.value as? String else {
            return XCTFail("The app did not report its language after iOS Settings changed it")
        }
        let values = receipt.components(separatedBy: "|")
        guard values.count == 4 else { return XCTFail("Invalid native locale observation after changing language") }
        let locale = values[1].components(separatedBy: "@")[0].replacingOccurrences(of: "-", with: "_")
        let allowedLocales = language == "ja" ? ["ja_US", "en_US"] : ["en_US"]
        let allowedPreferences = language == "ja" ? ["ja", "en"] : ["en"]
        XCTAssertEqual(values[0], language)
        XCTAssertTrue(allowedLocales.contains(locale), "Unexpected active locale: \(values[1])")
        XCTAssertEqual(values[2], "US")
        XCTAssertTrue(allowedPreferences.contains(values[3]), "Unexpected preferred language: \(values[3])")
        observedFixtureLocale = receipt
    }

    func saveWarningEvidence(_ id: String, screenshot: XCUIScreenshot, label: String, textSize: String? = nil) {
        guard let observedFixtureLocale else {
            XCTFail("Screenshot checks require an observed native app language and locale")
            return
        }
        let image = screenshot.pngRepresentation
        guard (45...8 * 1024 * 1024).contains(image.count) else {
            XCTFail("The required warning screenshot has an invalid size: " + id)
            return
        }
        guard !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, label.utf8.count <= 4096 else {
            XCTFail("The required screenshot has no bounded observed accessibility label: " + id)
            return
        }
        let digest = SHA256.hash(data: image).map { String(format: "%02x", $0) }.joined()
        warningObservations.append((id: id, label: label, sha256: digest, nativeLocale: observedFixtureLocale))
        let attachment = XCTAttachment(data: image, uniformTypeIdentifier: "public.png")
        attachment.name = "takupoke-warning--" + id + (textSize.map { "--" + $0 } ?? "")
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func snapshotNodes(in root: any XCUIElementSnapshot) -> [any XCUIElementSnapshot]? {
        var pending: [any XCUIElementSnapshot] = [root]
        var nodes: [any XCUIElementSnapshot] = []
        while let node = pending.popLast() {
            guard nodes.count < 4096 else { return nil }
            nodes.append(node)
            pending.append(contentsOf: node.children.reversed())
        }
        return nodes
    }
}
#endif
