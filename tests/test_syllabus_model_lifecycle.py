"""Run the actual syllabus model, service and saved file with fictional responses."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

from support_swift_http import LINUX_HTTP_FIXTURE

ROOT = Path(__file__).resolve().parents[1]
NETWORKING = "#if canImport(FoundationNetworking)\nimport FoundationNetworking\n#endif"

HOST = r'''
import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
protocol ObservableObject {}
@propertyWrapper struct Published<Value> {
    var wrappedValue: Value
    init(wrappedValue: Value) { self.wrappedValue = wrappedValue }
}
#if !canImport(Darwin)
extension NSData.WritingOptions { static let completeFileProtection: NSData.WritingOptions = [] }
#endif
enum MappingModel { static var protectedDataAvailable = true }
// Only the shown names use these; the download and the saved file do not.
enum MappingRules { static func comparable(_ value: String) -> String { value } }
enum JapaneseDateDisplay { static func schoolYear(_ year: Int) -> String { String(year) } }
enum LinksFeed { static let interval: TimeInterval = 300; static let retryInterval: TimeInterval = 60 }
enum LinksModel { static func networkSession() -> URLSession { fatalError("The production network is never used") } }

final class SyllabusTransport: URLProtocol, @unchecked Sendable {
    static let lock = NSLock()
    static var requests = [String]()
    static var body = Data()
    static var revision = String(repeating: "S", count: 43)
    static var status = 200
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard request.url!.host == "syllabus.example.invalid", request.value(forHTTPHeaderField: "Authorization") == nil,
              ["/v2/syllabus", "/v2/syllabus/revision"].contains(request.url!.path) else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL)); return
        }
        Self.lock.lock(); Self.requests.append(request.url!.lastPathComponent); Self.lock.unlock()
        let tag = "\"\(Self.revision)\""
        let isRevision = request.url!.lastPathComponent == "revision"
        let status = Self.status == 200 && isRevision && request.value(forHTTPHeaderField: "If-None-Match") == tag ? 304 : Self.status
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields:
            status >= 400 ? [:] : ["ETag": tag, "Content-Type": "application/json; charset=utf-8", "X-Syllabus-Revision": Self.revision])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: isRevision || status != 200 ? Data() : Self.body)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
    static func take() -> [String] { lock.lock(); defer { requests = []; lock.unlock() }; return requests }
}

@main struct Probe {
    @MainActor static func main() async throws {
        var failures = 0
        func check(_ condition: Bool, _ message: String) { if !condition { failures += 1; print("FAILED: " + message) } }
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        let file = root.appendingPathComponent("current.json")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        func syllabus(_ name: String) -> SyllabusData {
            SyllabusData(schemaVersion: 2, schoolId: 1, departments: [.init(departmentId: "1", openingYear: 2032, subjects: [
                .init(subjectCode: "F001", linkParameter: "subject_code", name: name, category: "架空", requirement: "必修", grades: [1],
                      quarters: ["1Q"], linkYear: 2032, teachers: ["架空　一郎"])])])
        }
        var clock: TimeInterval = 1000
        func makeModel() -> SyllabusModel {
            SyllabusModel(directory: root, network: {
                let configuration = URLSessionConfiguration.ephemeral
                configuration.protocolClasses = [SyllabusTransport.self]
                return URLSession(configuration: configuration)
            }, now: { clock }, baseURL: URL(string: "https://syllabus.example.invalid")!)
        }
        // The data of an earlier version has no teachers.
        let earlier = #"{"revision":"\#(String(repeating: "O", count: 43))","fetchedAt":0,"data":{"schemaVersion":1,"schoolId":1,"departments":[]}}"#
        try Data(earlier.utf8).write(to: file)
        SyllabusTransport.body = try JSONEncoder().encode(syllabus("架空科目A"))
        SyllabusTransport.status = 503
        let model = makeModel()
        model.loadIfNeeded()
        check(model.ready && model.current == nil && !model.failed && model.message == nil, "earlier data is not reported as damaged")
        check(!FileManager.default.fileExists(atPath: file.path), "earlier data is removed")
        await model.refresh()
        check(model.failed && model.current == nil && model.message == SyllabusError.unavailable.localizedDescription, "a first failure is shown")
        check(SyllabusTransport.take() == ["syllabus"], "without saved data nothing is compared first")
        await model.refresh()
        check(SyllabusTransport.take().isEmpty, "a failed update waits for the retry interval")
        SyllabusTransport.status = 200
        clock += LinksFeed.retryInterval
        await model.refresh()
        check(model.current?.data == syllabus("架空科目A") && !model.failed && !model.busy, "it is obtained without a sign-in")
        check(model.current?.data.departments[0].subjects[0].teachers == ["架空　一郎"], "the teachers are kept")
        _ = SyllabusTransport.take()
        clock += LinksFeed.interval - 1
        await model.refresh()
        check(SyllabusTransport.take().isEmpty, "a current list waits for the interval")
        clock += 1
        await model.refresh()
        check(SyllabusTransport.take() == ["revision"], "unchanged data is not downloaded again")
        let bytes = try Data(contentsOf: file)
        SyllabusTransport.revision = String(repeating: "N", count: 43)
        SyllabusTransport.body = Data(earlier.utf8)
        await model.refresh(force: true)
        check(model.failed && model.message == SyllabusError.invalidData.localizedDescription, "an unexpected answer is refused")
        check(try Data(contentsOf: file) == bytes && model.current?.data == syllabus("架空科目A"), "a refused answer keeps the saved data")
        SyllabusTransport.body = try JSONEncoder().encode(syllabus("架空科目B"))
        await model.refresh(force: true)
        check(!model.failed && model.current?.data == syllabus("架空科目B"), "newer data replaces it")
        let reopened = makeModel(); reopened.loadIfNeeded()
        check(reopened.current == model.current && reopened.revisionConfirmation == model.revisionConfirmation &&
              reopened.revisionConfirmation != nil, "the data and its confirmation survive a restart")

        let damaged = Data("{fictional-damaged".utf8)
        try damaged.write(to: file)
        let repairing = makeModel(); repairing.loadIfNeeded()
        let warning = repairing.message
        check(repairing.ready && repairing.failed && warning != nil && repairing.storedReadWarning == warning, "damaged data is not the same as missing data")
        SyllabusTransport.status = 503
        await repairing.refresh()
        check(repairing.message == warning! + "\n" + SyllabusError.unavailable.localizedDescription, "a failed update keeps the read warning")
        check(try Data(contentsOf: file) == damaged, "a failed update does not change the saved bytes")
        SyllabusTransport.status = 200
        await repairing.refresh(force: true)
        check(!repairing.failed && repairing.storedReadWarning == nil && repairing.current?.data == syllabus("架空科目B"), "the next success repairs it")

        repairing.resetForRetention()
        _ = SyllabusTransport.take()
        await repairing.refresh(force: true)
        check(repairing.current == nil && !repairing.ready && SyllabusTransport.take().isEmpty, "nothing is obtained while the period is being changed")
        repairing.resumeAfterRetention()
        await repairing.refresh()
        check(repairing.ready && repairing.current != nil, "it is obtained again afterwards")
        if failures > 0 { exit(1) }
        print("Production syllabus model: automatic download, retention and repair passed.")
    }
}
'''


class SyllabusModelLifecycleTests(unittest.TestCase):
    def test_syllabus_updates_without_a_login_and_keeps_saved_data(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift compiler required")
        with tempfile.TemporaryDirectory(prefix="takupoke-syllabus-lifecycle-") as scratch:
            root = Path(scratch)

            def source(name):
                return (ROOT / "Takupoke" / name).read_text(encoding="utf-8")

            def copied(name, text):
                path = root / name
                path.write_text(text, encoding="utf-8")
                return str(path)

            models = source("MappingModels.swift")
            events = source("SchoolEventsStore.swift")
            loader = events[events.index("@MainActor\nfinal class SavedDataLoader<Value: Sendable> {"):
                            events.index("extension SchoolEventsStore {\n    struct Snapshot: Sendable {")]
            files = [copied("Host.swift", HOST + models[:models.index("struct MappingRule:")].replace("import Foundation", "")
                            + LINUX_HTTP_FIXTURE),
                     copied("SyllabusModel.swift", source("SyllabusModel.swift").replace("import SwiftUI", "import Foundation\n" + NETWORKING)
                            + "\n" + loader)]
            for name in ("SyllabusService.swift", "MappingService.swift"):
                files.append(copied(name, source(name).replace("import Foundation", "import Foundation\n" + NETWORKING, 1)))
            files += [str(ROOT / "Takupoke" / name) for name in
                      ("SyllabusData.swift", "SyllabusDepartmentData.swift", "LinkSearch.swift", "LinksAPI.swift", "SavedRevisionFile.swift", "BoundedHTTPResponse.swift")]
            subprocess.run([compiler, "-swift-version", "5", "-parse-as-library", "-module-cache-path", str(root / "modules"),
                            *files, "-o", str(root / "probe")], check=True, timeout=120)
            subprocess.run([str(root / "probe"), str(root / "data")], check=True, timeout=30)


if __name__ == "__main__":
    unittest.main()
