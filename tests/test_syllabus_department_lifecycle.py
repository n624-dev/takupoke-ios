"""Run the actual model and service of the shown syllabus with fictional responses."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

from support_swift_http import LINUX_HTTP_FIXTURE
from test_manual_input_lifecycle import block
from test_syllabus_model_lifecycle import HOST as SHARED_HOST, NETWORKING

ROOT = Path(__file__).resolve().parents[1]

HOST = SHARED_HOST.split("final class SyllabusTransport", 1)[0] + r'''
struct SchoolDate {
    let schoolYear: Int
    static func today() -> Self { .init(schoolYear: 2032) }
}

final class DepartmentTransport: URLProtocol, @unchecked Sendable {
    static let lock = NSLock()
    static var requests = [String]()
    static var bodies = [String: Data]()
    static var revisions = [String: String]()
    static var status = 200
    /// The next request to this path is never answered.
    static var silentPath: String?
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let path = request.url!.path
        guard request.url!.host == "syllabus.example.invalid", request.value(forHTTPHeaderField: "Authorization") == nil,
              path.hasPrefix("/v3/syllabus/") else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL)); return
        }
        let short = String(path.dropFirst("/v3/syllabus/".count))
        Self.lock.lock()
        Self.requests.append(short)
        let silent = Self.silentPath == short
        if silent { Self.silentPath = nil }
        Self.lock.unlock()
        if !silent { answer(short) }
    }
    func answer(_ path: String) {
        let parts = path.split(separator: "/").map(String.init), isRevision = parts.last == "revision"
        let revision = Self.revisions[parts[0]] ?? "", tag = "\"\(revision)\""
        var status = Self.status
        if status == 200, Self.bodies[parts[0]] == nil { status = 404 }
        if status == 200, isRevision, request.value(forHTTPHeaderField: "If-None-Match") == tag { status = 304 }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields:
            status >= 400 ? [:] : ["ETag": isRevision ? tag : "\"body\"", "Content-Type": "application/json; charset=utf-8",
                                   "X-Syllabus-Revision": revision])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: isRevision || status != 200 ? Data() : Self.bodies[parts[0]]!)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
    static func take() -> [String] { lock.lock(); defer { requests = []; lock.unlock() }; return requests }
    static var isSilenced: Bool { lock.lock(); defer { lock.unlock() }; return silentPath == nil }
}

@main struct Probe {
    @MainActor static func main() async throws {
        var failures = 0
        func check(_ condition: Bool, _ message: String) { if !condition { failures += 1; print("FAILED: " + message) } }
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        let file = root.appendingPathComponent("current.json")
        typealias Transport = DepartmentTransport
        func revision(_ letter: String) -> String { String(repeating: letter, count: 43) }
        func syllabus(_ id: String, _ name: String, year: Int = 2032) -> SyllabusDepartmentData {
            let table = SyllabusDepartmentData.Table(columns: [], rows: [])
            return .init(schemaVersion: 3, schoolId: 1, departmentId: id, openingYear: year, subjects: [
                .init(subjectCode: "F001", linkParameter: "subject_code", linkYear: year, name: name, category: "架空", requirement: "必修",
                      grades: [3], teachers: ["架空 一郎"], creditType: "", credits: 2, term: "", weeklyHours: "", classFormat: "", overview: "",
                      method: "", notes: "", textbook: "架空の教科書", goals: "", plan: [], evaluation: table, rubric: table)])
        }
        func serve(_ id: String, _ letter: String, _ data: SyllabusDepartmentData) throws {
            Transport.bodies[id] = try JSONEncoder().encode(data); Transport.revisions[id] = revision(letter)
        }
        var clock: TimeInterval = 1000
        var setting = "", classes = "", year = 2032
        func scope() -> SyllabusScope { SyllabusScope(setting: setting, selectedClasses: classes, schoolYear: year) }
        func makeModel() -> SyllabusDepartmentModel {
            SyllabusDepartmentModel(directory: root, network: {
                let configuration = URLSessionConfiguration.ephemeral
                configuration.protocolClasses = [DepartmentTransport.self]
                return URLSession(configuration: configuration)
            }, now: { clock }, baseURL: URL(string: "https://syllabus.example.invalid")!, scope: { scope() })
        }
        func name(_ model: SyllabusDepartmentModel) -> String? { model.library(for: scope())?.entries.first?.subject.name }
        func staged() -> [String] {
            ((try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []).filter { $0.hasPrefix("download-") }
        }

        // Without a class only the existence of a syllabus is asked.
        let model = makeModel()
        await model.refresh()
        check(model.ready && !model.distributed && !model.failed && model.message == nil && model.current == nil, "404 is not a failure")
        check(Transport.take().allSatisfy { $0.hasSuffix("/revision") }, "nothing is downloaded without a department")
        let sample = scope().sampleDepartmentID!
        try serve(sample, "P", syllabus(sample, "架空科目P"))
        await model.refresh()
        check(Transport.take().isEmpty, "the answer is kept for the interval")
        clock += LinksFeed.interval
        await model.refresh()
        check(model.distributed && model.current == nil && !FileManager.default.fileExists(atPath: file.path), "only its existence is known")
        check(Transport.take() == [sample + "/revision"], "the syllabus itself is not obtained")
        Transport.status = 503
        await model.refresh(force: true)
        check(!model.failed && model.message == nil, "a failed question is not shown")
        Transport.status = 200

        // A chosen class is followed at once.
        classes = "3_IT"
        let it = scope().departmentID!
        await model.refresh()
        check(name(model) == nil && !model.failed && !model.distributed, "404 of the department shows nothing")
        check(Transport.take().last == it, "its own department is asked")
        try serve(it, "A", syllabus(it, "架空科目A"))
        clock += LinksFeed.interval
        await model.refresh()
        check(name(model) == "架空科目A" && !model.busy && !model.failed && staged().isEmpty, "it appears when distributed")
        _ = Transport.take()
        await model.refresh()
        check(Transport.take().isEmpty, "the interval holds")
        clock += LinksFeed.interval
        await model.refresh()
        check(Transport.take() == [it + "/revision"], "an unchanged revision is not downloaded again")
        let found = await model.search(normalizedQuery: LinkSearch.normalize("教科書"), in: model.current!)
        check(found?.count == 1, "the saved syllabus is searched")

        // Every failure keeps what is saved.
        let bytes = try Data(contentsOf: file)
        func keeps(_ reason: String) throws {
            check(try Data(contentsOf: file) == bytes && name(model) == "架空科目A" && staged().isEmpty, reason + " keeps the saved data")
        }
        Transport.status = 503
        await model.refresh(force: true)
        check(model.failed && model.message == SyllabusError.unavailable.localizedDescription, "a failure is reported to the settings")
        try keeps("a failure")
        Transport.status = 404
        await model.refresh(force: true)
        check(!model.failed, "a removed syllabus is not a failure")
        try keeps("404")
        Transport.status = 200
        for (body, reason) in [(Data("{".utf8), "broken JSON"), (Data(#"{"schemaVersion":4}"#.utf8), "another version"),
                               (try JSONEncoder().encode(syllabus("18", "架空科目X")), "another department's data"),
                               (Data(repeating: 32, count: SyllabusDepartmentData.maximumBytes + 1), "an oversized answer")] {
            Transport.bodies[it] = body; Transport.revisions[it] = revision("B")
            await model.refresh(force: true)
            check(model.failed, reason + " is refused")
            try keeps(reason)
        }
        // Next year's data arrives early: this year's stays, and it is not downloaded at every check.
        try serve(it, "N", syllabus(it, "架空科目N", year: 2033))
        _ = Transport.take()
        await model.refresh(force: true)
        try keeps("another school year")
        check(Transport.take() == [it + "/revision", it] && !model.failed, "it was looked at once")
        await model.refresh(force: true)
        check(Transport.take() == [it + "/revision"], "and then compared by its revision")
        // With the new school year the class has another entry year, hence a setting keeps the department here.
        setting = it; year = 2033
        check(name(model) == nil, "last year's syllabus is not shown")
        await model.refresh()
        check(name(model) == "架空科目N", "the new school year obtains its own")
        setting = ""; year = 2032
        try serve(it, "C", syllabus(it, "架空科目C"))
        await model.refresh(force: true)
        check(name(model) == "架空科目C", "newer data replaces it")
        let reopened = makeModel(); reopened.loadIfNeeded()
        check(name(reopened) == "架空科目C" && reopened.revisionConfirmation != nil, "it is there without a connection")

        // The department changes while the former one is still answering.
        classes = "3_ES"
        let es = scope().departmentID!
        try serve(es, "E", syllabus(es, "架空科目E"))
        classes = "3_IT"
        try serve(it, "D", syllabus(it, "架空科目D"))
        Transport.silentPath = it
        async let late: Void = model.refresh(force: true)
        for _ in 0..<500 where !Transport.isSilenced { try await Task.sleep(nanoseconds: 10_000_000) }
        check(Transport.isSilenced && model.busy, "the former answer is pending")
        classes = "3_ES"
        check(name(model) == nil, "the former department is not shown for the new one")
        await model.refresh()
        check(name(model) == "架空科目E", "the new department is obtained at once")
        await late
        check(name(model) == "架空科目E" && !model.busy && !model.failed && staged().isEmpty, "the former request ends without a trace")
        let saved = try JSONDecoder().decode(SavedSyllabusDepartment.self, from: Data(contentsOf: file))
        check(saved.data.departmentId == es, "only the department in use is saved")

        // The setting comes first, whatever the class is.
        setting = it
        await model.refresh()
        check(name(model) == "架空科目D", "the chosen department is followed")
        setting = ""
        await model.refresh()

        // Damaged data is obtained again, and an interrupted write leaves nothing behind.
        try Data("{fictional-damaged".utf8).write(to: file)
        try Data("fictional".utf8).write(to: root.appendingPathComponent("download-interrupted"))
        let repairing = makeModel(); repairing.loadIfNeeded()
        check(repairing.ready && repairing.failed && name(repairing) == nil && staged().isEmpty, "damaged data is not shown")
        await repairing.refresh()
        check(!repairing.failed && name(repairing) == "架空科目E", "the next success repairs it")

        // The end of a half year.
        await repairing.closeForRetention()
        try FileManager.default.removeItem(at: root)
        _ = Transport.take()
        await repairing.refresh(force: true)
        check(repairing.current == nil && !repairing.ready && Transport.take().isEmpty &&
              !FileManager.default.fileExists(atPath: root.path), "nothing is obtained while the period is being changed")
        repairing.resumeAfterRetention()
        await repairing.refresh()
        check(name(repairing) == "架空科目E" && FileManager.default.fileExists(atPath: file.path), "it is obtained again afterwards")
        if failures > 0 { exit(1) }
        print("Production syllabus of the department: download, retention and department changes passed.")
    }
}
'''


class SyllabusDepartmentLifecycleTests(unittest.TestCase):
    def test_the_syllabus_follows_the_department_and_keeps_usable_data(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift compiler required")
        with tempfile.TemporaryDirectory(prefix="takupoke-syllabus-department-") as scratch:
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
            # The production table of departments by entry year.
            departments = block(source("SchoolNames.swift"), "    static func departmentIDs(")
            files = [copied("Host.swift", HOST + "\nenum SchoolNameMatching {\n" + departments + "\n}\n"
                            + models[:models.index("struct MappingRule:")].replace("import Foundation", "") + LINUX_HTTP_FIXTURE),
                     copied("SyllabusDepartmentModel.swift", source("SyllabusDepartmentModel.swift").replace(
                         "import SwiftUI", "import Foundation\n" + NETWORKING) + "\n" + loader)]
            for name in ("SyllabusDepartmentService.swift", "MappingService.swift"):
                files.append(copied(name, source(name).replace("import Foundation", "import Foundation\n" + NETWORKING, 1)))
            files += [str(ROOT / "Takupoke" / name) for name in
                      ("SyllabusData.swift", "SyllabusDepartmentData.swift", "SyllabusScope.swift", "LinkSearch.swift", "LinksAPI.swift",
                       "SavedRevisionFile.swift", "BoundedHTTPResponse.swift")]
            subprocess.run([compiler, "-swift-version", "5", "-parse-as-library", "-module-cache-path", str(root / "modules"),
                            *files, "-o", str(root / "probe")], check=True, timeout=180)
            subprocess.run([str(root / "probe"), str(root / "data")], check=True, timeout=60)


if __name__ == "__main__":
    unittest.main()
