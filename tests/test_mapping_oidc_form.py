"""Run the production OAuth request encoding with fictional inputs."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from urllib.parse import parse_qs
from support_swift_http import LINUX_HTTP_FIXTURE

ROOT = Path(__file__).resolve().parents[1]


class MappingOIDCFormTests(unittest.TestCase):
    def test_browser_cancellation_authentication_and_transport_are_distinct(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift is required to execute the authentication boundary")
        source = (ROOT / "Takupoke/MappingOIDC.swift").read_text(encoding="utf-8")
        models = (ROOT / "Takupoke/MappingModels.swift").read_text(encoding="utf-8")
        browser = source[source.index("    private static func browserResult"):source.index("    private func finish")]
        errors = models[models.index("enum MappingError:"):models.index("struct MappingRule:")]
        program = r'''import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
#if canImport(AuthenticationServices)
import AuthenticationServices
#else
struct ASWebAuthenticationSessionError: Error {
    enum Code { case canceledLogin }
    static let errorDomain = "fictional.web-auth"
    let code: Code
}
#endif

final class Transport: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url, url.host == "auth.example.invalid",
              let status = Int(url.lastPathComponent) else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@main struct Fixture {
''' + browser + r'''
    static func main() async throws {
        let callback = URL(string: "fictional:/oauth/callback")!
        #if canImport(AuthenticationServices)
        let cancelled: Error = NSError(domain: ASWebAuthenticationSessionError.errorDomain,
                                       code: ASWebAuthenticationSessionError.Code.canceledLogin.rawValue)
        #else
        let cancelled: Error = ASWebAuthenticationSessionError(code: .canceledLogin)
        #endif
        switch browserResult(url: nil, error: cancelled) {
        case .failure(let error) where error is CancellationError: break
        default: preconditionFailure("Browser cancellation must preserve cancellation")
        }
        switch browserResult(url: nil, error: URLError(.badURL)) {
        case .failure(MappingError.authentication): break
        default: preconditionFailure("A browser failure must remain an authentication failure")
        }
        let returned = try browserResult(url: callback, error: nil).get()
        precondition(returned == callback)
        precondition(MappingError.authentication.authenticationFailureDescription !=
                     MappingError.authenticationNetwork.authenticationFailureDescription)

        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [Transport.self]
        let network = URLSession(configuration: configuration)
        defer { network.invalidateAndCancel() }
        func request(_ suffix: String) -> URLRequest {
            URLRequest(url: URL(string: "https://auth.example.invalid/" + suffix)!)
        }
        for suffix in ["offline", "429", "503"] {
            do {
                _ = try await fetch(request(suffix), using: network)
                preconditionFailure("Transport and service errors must be classified consistently")
            } catch MappingError.authenticationNetwork {}
        }
        let (_, rejected) = try await fetch(request("401"), using: network)
        precondition((rejected as? HTTPURLResponse)?.statusCode == 401)
        let stopping = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await fetch(request("200"), using: network)
        }
        do { _ = try await stopping.value; preconditionFailure("Explicit app cancellation must stay a cancellation") }
        catch is CancellationError {}
    }
}
''' + errors + LINUX_HTTP_FIXTURE
        with tempfile.TemporaryDirectory(prefix="takupoke-oauth-result-") as scratch:
            root = Path(scratch)
            script = root / "Fixture.swift"
            probe = root / "probe"
            script.write_text(program, encoding="utf-8")
            subprocess.run([compiler, "-parse-as-library", str(ROOT / "Takupoke/BoundedHTTPResponse.swift"), str(script),
                            "-o", str(probe)], check=True, timeout=60)
            subprocess.run([str(probe)], check=True, timeout=15)

    def test_browser_timeout_and_cancel_reject_delayed_callbacks_from_previous_sessions(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift is required to execute the browser completion boundary")
        source = (ROOT / "Takupoke/MappingOIDC.swift").read_text(encoding="utf-8")
        properties = source[source.index("    private var completion:"):source.index("    func presentationAnchor")]
        opening = source[source.index("        let callback: URL"):source.index("        try checkAuthorization(authorization)")]
        timeout = "try await Task.sleep(for: .seconds(600))"
        delivery = "Task { @MainActor in\n                    guard self.completionID == id else { return }"
        self.assertEqual(opening.count(timeout), 1)
        self.assertEqual(opening.count(delivery), 1)
        opening = opening.replace(timeout, "try await self?.timeoutGate.wait(for: id)")
        opening = opening.replace(delivery, delivery.replace("                    guard", "                    self.deliveries += 1\n                    guard"))
        result = source[source.index("    private static func browserResult"):source.index("    private static func fetch")]
        finish = source[source.index("    private func finish"):source.index("    private struct TokenResponse")]
        errors = (ROOT / "Takupoke/MappingModels.swift").read_text(encoding="utf-8")
        errors = errors[errors.index("enum MappingError:"):errors.index("struct MappingRule:")]
        program = r'''import Foundation

struct MappingAccessTokenCache { let value: String }
struct ASWebAuthenticationSessionError: Error {
    enum Code { case canceledLogin }
    let code: Code
}

@MainActor final class ASWebAuthenticationSession {
    static var opened = [ASWebAuthenticationSession]()
    var presentationContextProvider: BrowserFixture?
    private let callback: (URL?, Error?) -> Void
    private(set) var cancellations = 0

    init(url: URL, callbackURLScheme: String, callback: @escaping (URL?, Error?) -> Void) {
        self.callback = callback
    }

    func start() -> Bool { Self.opened.append(self); return true }
    func cancel() { cancellations += 1 }
    func deliver(_ url: URL) { callback(url, nil) }
}

@MainActor final class TimeoutGate {
    private(set) var pending = [UUID: AsyncStream<Void>.Continuation]()

    func wait(for id: UUID) async throws {
        let (stream, continuation) = AsyncStream<Void>.makeStream()
        pending[id] = continuation
        defer { pending[id] = nil }
        var iterator = stream.makeAsyncIterator()
        guard await iterator.next() != nil else { throw CancellationError() }
    }
}

@MainActor final class BrowserFixture {
    let timeoutGate = TimeoutGate()
    var deliveries = 0
''' + properties + r'''
    func open() async throws -> URL {
        let authorizeURL = URL(string: "https://auth.example.invalid/authorize")!
''' + opening + r'''
        return callback
    }
''' + result + finish + r'''
}

@main struct Fixture {
    @MainActor static func waitFor(_ ready: () -> Bool) async {
        let deadline = ContinuousClock.now + .seconds(3)
        while !ready() {
            precondition(ContinuousClock.now < deadline, "A browser transition did not occur")
            await Task.yield()
        }
    }

    @MainActor static func main() async throws {
        let fixture = BrowserFixture()
        let oldURL = URL(string: "fictional:/oauth/old")!
        let currentURL = URL(string: "fictional:/oauth/current")!
        for expires in [false, true] {
            let startCount = ASWebAuthenticationSession.opened.count
            let previous = Task { try await fixture.open() }
            await waitFor { ASWebAuthenticationSession.opened.count == startCount + 1 && fixture.timeoutGate.pending.count == 1 }
            let previousSession = ASWebAuthenticationSession.opened[startCount]
            if expires {
                fixture.timeoutGate.pending.values.first!.yield(())
            } else {
                fixture.cancel()
            }
            switch await previous.result {
            case .failure(MappingError.authenticationTimedOut) where expires: break
            case .failure(let error) where !expires && error is CancellationError: break
            default: preconditionFailure("App cancellation and browser timeout must stay distinct")
            }
            precondition(previousSession.cancellations == 1)
            await waitFor { fixture.timeoutGate.pending.isEmpty }

            let current = Task { try await fixture.open() }
            await waitFor { ASWebAuthenticationSession.opened.count == startCount + 2 && fixture.timeoutGate.pending.count == 1 }
            let currentSession = ASWebAuthenticationSession.opened[startCount + 1]
            let initialDeliveries = fixture.deliveries
            previousSession.deliver(oldURL)
            await waitFor { fixture.deliveries == initialDeliveries + 1 }
            precondition(fixture.timeoutGate.pending.count == 1, "The delayed callback must leave the current timeout untouched")
            currentSession.deliver(currentURL)
            let accepted = try await current.value
            precondition(accepted == currentURL, "A previous session cannot complete the current one")
            currentSession.deliver(oldURL)
            await waitFor { fixture.deliveries == initialDeliveries + 3 && fixture.timeoutGate.pending.isEmpty }
            precondition(currentSession.cancellations == 0)
        }
    }
}
''' + errors
        with tempfile.TemporaryDirectory(prefix="takupoke-oauth-completion-") as scratch:
            root = Path(scratch)
            script = root / "Fixture.swift"
            probe = root / "probe"
            script.write_text(program, encoding="utf-8")
            subprocess.run([compiler, "-parse-as-library", str(script), "-o", str(probe)], check=True, timeout=60)
            subprocess.run([str(probe)], check=True, timeout=15)

    def test_exchange_preserves_opaque_code_in_form_body(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift is required to execute the request encoder")
        source = (ROOT / "Takupoke/MappingOIDC.swift").read_text(encoding="utf-8")
        start = source.index("        var form = URLComponents()")
        end = source.index("        let tokenRequestedAt =", start)
        program = '''import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum Fixture {
    static let clientID = "fictional-app"
    static let redirectURI = "fictional:/oauth/callback"
    static let issuer = "https://issuer.example.invalid"

    static func body(code: String, verifier: String) -> Data {
''' + source[start:end] + '''        precondition(request.httpMethod == "POST")
        precondition(request.value(forHTTPHeaderField: "Content-Type") == "application/x-www-form-urlencoded")
        return request.httpBody!
    }
}
let body = Fixture.body(code: CommandLine.arguments[1], verifier: "fictional-verifier")
print(String(decoding: body, as: UTF8.self))
'''
        with tempfile.TemporaryDirectory(prefix="takupoke-oauth-form-") as scratch:
            root = Path(scratch)
            script = root / "Fixture.swift"
            probe = root / "probe"
            script.write_text(program, encoding="utf-8")
            subprocess.run([compiler, str(script), "-o", str(probe)], check=True, timeout=60)
            for code in ("fictional-base64url_1", "fictional+code=& 日本語 %20"):
                with self.subTest(code=code):
                    result = subprocess.run([str(probe), code], check=True, timeout=5,
                                            capture_output=True, text=True, encoding="utf-8")
                    self.assertEqual(parse_qs(result.stdout.strip(), strict_parsing=True), {
                        "grant_type": ["authorization_code"], "code": [code],
                        "client_id": ["fictional-app"], "redirect_uri": ["fictional:/oauth/callback"],
                        "code_verifier": ["fictional-verifier"],
                    })
