import SwiftUI
import Foundation
import Darwin

@MainActor
final class FixturePerformanceReports: ObservableObject {
    static let shared = FixturePerformanceReports()
    @Published private(set) var entries: [String: String] = [:]

    nonisolated static func record(_ name: String, _ value: String = "observed") {
        print("TAKUPOKE_PERFORMANCE \(name) \(value)")
        Task { @MainActor in shared.entries[name] = value }
    }
}

struct FixturePerformanceLabels: View {
    var scope = ""
    @ObservedObject private var reports = FixturePerformanceReports.shared

    var body: some View {
        // These passive labels expose only fixed identifiers and synthetic
        // workload counts. They cannot satisfy or intercept the actual input.
        VStack(alignment: .leading, spacing: 0) {
            ForEach(reports.entries.keys.sorted(), id: \.self) { name in
                Text(reports.entries[name] ?? "")
                    .font(.system(size: 8))
                    .accessibilityIdentifier("fixture-" + scope + "perf-" + name)
            }
        }.allowsHitTesting(false)
    }
}

private final class FixtureGateSequence: @unchecked Sendable {
    private let lock = NSLock()
    private var latest = 0
    private var waiting = Set<Int>()

    func begin() -> Int {
        lock.withLock {
            latest += 1
            waiting.insert(latest)
            return latest
        }
    }

    func end(_ identifier: Int) { lock.withLock { _ = waiting.remove(identifier) } }
    var active: Bool { lock.withLock { !waiting.isEmpty } }
}

final class FixtureWorkbookPerformance {
    nonisolated static var enabled: Bool {
        ProcessInfo.processInfo.arguments.contains("--workbook-performance")
    }

    private static let gates = FixtureGateSequence()
    private let gate: String?
    private var checkpoints = 0

    init(rowCount: Int, edits: [Int: ChangeRowEdit]) {
        guard Self.enabled, rowCount == 9_000 else { gate = nil; return }
        switch edits[2]?.values[0] {
        case "0": gate = "obsolete"
        case "a": gate = "closing"
        default: gate = nil
        }
    }

    func checkpoint() throws {
        guard let gate else { return }
        checkpoints += 1
        guard checkpoints == 256 else { return }
        let id = Self.gates.begin()
        defer { Self.gates.end(id) }
        let label = "workbook-" + gate
        FixturePerformanceReports.record(label + "-waiting")
        FixtureCITrace.mark(label + "-waiting")
        let deadline = ContinuousClock.now.advanced(by: .seconds(60))
        while !Task.isCancelled, ContinuousClock.now < deadline {
            Thread.sleep(forTimeInterval: 0.01)
        }
        FixturePerformanceReports.record(label + (Task.isCancelled ? "-cancelled" : "-expired"))
        try Task.checkCancellation()
    }

    @MainActor static func changed(column: Int, value: String) {
        if enabled, column == 0, value == "1", gates.active {
            FixturePerformanceReports.record("workbook-input-during-validation")
            FixtureCITrace.mark("workbook-input-during-validation")
        }
    }

    @MainActor static func dismissed() {
        if enabled, gates.active {
            FixturePerformanceReports.record("workbook-dismiss-during-validation")
            FixtureCITrace.mark("workbook-dismiss-during-validation")
        }
    }

    @MainActor static func applied(rows: Int, edits: [Int: ChangeRowEdit], viable: Bool, issues: Int) {
        guard enabled else { return }
        let kind: String
        switch edits[2]?.values[0] {
        case "0": kind = "obsolete"
        case "1": kind = "latest"
        case "a": kind = "closing"
        case nil: kind = "original"
        default: return
        }
        FixturePerformanceReports.record("workbook-result-" + kind,
                                         "rows=\(rows);viable=\(viable);issues=\(issues)")
    }
}

enum FixtureServiceStatusPerformance {
    nonisolated static var enabled: Bool {
        ProcessInfo.processInfo.arguments.contains("--status-performance")
    }

    private static let nextAccepted = DispatchSemaphore(value: 0)
    private final class RequestCount: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0

        func next() -> Int {
            lock.withLock { count += 1; return count }
        }
    }
    private static let requests = RequestCount()

    static func reply(to connection: URLProtocol, url: URL) -> Bool {
        guard enabled else { return false }
        let request = requests.next()
        let reports = request == 1 ? 400 : 160
        let updates = request == 1 ? 8 : 6
        let bytes = payload(reports: reports, updates: updates)
        guard let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json", "Content-Length": String(bytes.count)]) else {
            connection.client?.urlProtocol(connection, didFailWithError: URLError(.badServerResponse))
            return true
        }
        connection.client?.urlProtocol(connection, didReceive: response, cacheStoragePolicy: .notAllowed)
        connection.client?.urlProtocol(connection, didLoad: bytes)
        connection.client?.urlProtocolDidFinishLoading(connection)
        return true
    }

    private static func payload(reports: Int, updates: Int) -> Data {
        func reference(_ id: String, _ type: String) -> String {
            #"{"id":"\#(id)","type":"\#(type)"}"#
        }
        func relationship(_ name: String, _ refs: [String]) -> String {
            #""\#(name)":{"data":[\#(refs.joined(separator: ","))]}"#
        }
        let affected = #"[{"status_page_resource_id":"9028864","status":"resolved"}]"#
        let monitor = "status_page_resource"
        let resources = ["9028864", "9028865"]
        var included = resources.map { id in
            #"{"id":"\#(id)","type":"\#(monitor)","attributes":{"resource_type":"Monitor","status":"operational"}}"#
        }
        let reportRefs = (0..<reports).map { report -> String in
            let id = "r\(report)"
            let refs = (0..<updates).map { update -> String in
                let uid = "\(id)-u\(update)"
                included.append(#"{"id":"\#(uid)","type":"status_update","attributes":{"message":"架空の障害経過","published_at":"2032-04-01T00:00:00.125Z","affected_resources":\#(affected)}}"#)
                return reference(uid, "status_update")
            }
            let links = relationship("status_updates", refs)
            included.append(#"{"id":"\#(id)","type":"status_report","relationships":{\#(links)},"attributes":{"title":"架空障害\#(report)","starts_at":"2032-04-01T00:00:00Z","affected_resources":\#(affected)}}"#)
            return reference(id, "status_report")
        }
        let relationships = relationship("resources", resources.map { reference($0, monitor) })
            + "," + relationship("status_reports", reportRefs)
        return Data(#"{"data":{"id":"267223","type":"status_page","relationships":{\#(relationships)}},"included":[\#(included.joined(separator: ","))]}"#.utf8)
    }

    static func decode(_ bytes: Data) throws -> ServiceStatusSnapshot {
        guard enabled else { return try ServiceStatusSnapshot.decode(bytes) }
        let started = DispatchTime.now()
        let mainThread = Thread.isMainThread
        let availability = DispatchSemaphore(value: 0)
        DispatchQueue.main.async {
            FixturePerformanceReports.record("status-main-turn", "ms=\(milliseconds(since: started))")
            availability.signal()
        }
        let snapshot = try ServiceStatusSnapshot.decode(bytes)
        let completedBeforeMainTurn = availability.wait(timeout: .now()) == .timedOut
        let incidents = snapshot.resources[.api]?.incidents ?? []
        let updateCount = incidents.reduce(0) { $0 + $1.updates.count }
        let details = "bytes=\(bytes.count);updates=\(updateCount);mainThread=\(mainThread);" +
            "mainTurnDuringDecode=\(!completedBeforeMainTurn);decodeMs=\(milliseconds(since: started))"
        FixturePerformanceReports.record("status-decoded-\(incidents.count)", details)
        guard incidents.count == 400 else { return snapshot }

        // Hold an actual completed result at the handoff boundary. Return it
        // even after cancellation so the model must reject stale success.
        FixturePerformanceReports.record("status-handoff-waiting")
        FixtureCITrace.mark("status-handoff-waiting")
        let deadline = ContinuousClock.now.advanced(by: .seconds(60))
        while !Task.isCancelled, ContinuousClock.now < deadline { Thread.sleep(forTimeInterval: 0.01) }
        guard Task.isCancelled else {
            FixturePerformanceReports.record("status-handoff-expired")
            return snapshot
        }
        FixturePerformanceReports.record("status-handoff-cancelled")
        if nextAccepted.wait(timeout: .now() + .seconds(90)) == .success {
            FixturePerformanceReports.record("status-stale-result-returned")
        } else {
            FixturePerformanceReports.record("status-follow-up-expired")
        }
        return snapshot
    }

    @MainActor static func applied(_ snapshot: ServiceStatusSnapshot) {
        guard enabled else { return }
        let incidents = snapshot.resources[.api]?.incidents.count ?? 0
        FixturePerformanceReports.record("status-applied-\(incidents)")
        FixtureCITrace.mark("status-result-applied")
        if incidents == 160 { nextAccepted.signal() }
    }

    @MainActor static func finished() {
        if enabled, Task.isCancelled { FixturePerformanceReports.record("status-cancelled-request-finished") }
    }
}

private func milliseconds(since time: DispatchTime) -> Double {
    Double(DispatchTime.now().uptimeNanoseconds - time.uptimeNanoseconds) / 1_000_000
}

@MainActor
enum FixtureMappingPerformance {
    nonisolated static var enabled: Bool { ProcessInfo.processInfo.arguments.contains("--mapping-performance") }
    static var seeding: Bool { ProcessInfo.processInfo.arguments.contains("--mapping-performance-seed") }
    private static var firstSelectedWeek: DispatchTime?
    private static var measuredFrame = false
    private static var pendingLookup: MappingRules?

    static func fixtureBytes() throws -> Data {
        let count = ProcessInfo.processInfo.arguments.contains("--mapping-near-limit") ? 9_991 : 25
        let subjects = [
            ["alias": "架空科目A", "fullName": "架空科目甲"],
            ["alias": "架空科目B", "fullName": "架空科目乙"]
        ] + (0..<(count - 4)).map { number in
            ["alias": "架空の別科目\(number)", "fullName": "架空の名称\(number)"]
        }
        return try JSONSerialization.data(withJSONObject: [
            "subjects": subjects,
            "teachers": [["alias": "架空教員A", "fullName": "架空教員甲"]],
            "rooms": [["alias": "架空教室A", "fullName": "架空教室甲"]],
        ], options: .sortedKeys)
    }

    static func load(_ read: () throws -> SavedMapping?) rethrows -> SavedMapping? {
        guard enabled, !seeding else { return try read() }
        let before = footprint()
        let start = DispatchTime.now()
        let saved = try read()
        let elapsed = milliseconds(since: start)
        let after = footprint()
        guard let rules = saved?.rules else { return saved }
        let count = rules.subjects.count + rules.teachers.count + rules.rooms.count + rules.teacherContexts.count
        FixturePerformanceReports.record("mapping-loaded", "rules=\(count);loadMs=\(elapsed);beforeBytes=\(before);afterBytes=\(after)")
        pendingLookup = rules
        return saved
    }

    private static func measureLookup(_ rules: MappingRules) {
        Task.detached {
            let query = TimetableLessonNames(subject: "架空科目Ａ", teacher: "架空教員A", room: "架空教室A")
            _ = rules.applying(to: query, className: "3_IT")
            var resolved = 0
            var measurements: [Double] = []
            for _ in 0..<5 {
                let begin = DispatchTime.now()
                for _ in 0..<40 {
                    let mapped = rules.applying(to: query, className: "3_IT")
                    if mapped.subjectFullName == "架空科目甲", mapped.teacherFullName == "架空教員甲",
                       mapped.roomFullName == "架空教室甲" { resolved += 1 }
                }
                measurements.append(milliseconds(since: begin))
            }
            FixturePerformanceReports.record("mapping-lookup", "resolved=\(resolved);batch=40;medianMs=\(measurements.sorted()[2])")
        }
    }

    static func weekStarted() -> DispatchTime? { enabled && !seeding ? .now() : nil }

    static func weekPrepared(_ start: DispatchTime?, selected: Bool, days: Int) {
        guard let start, selected, pendingLookup != nil, firstSelectedWeek == nil, days > 0 else { return }
        firstSelectedWeek = start
        FixturePerformanceReports.record("mapping-grid-prepared", "days=\(days);ms=\(milliseconds(since: start))")
        FixtureCITrace.mark("mapping-grid-prepared")
    }

    static func weekLaidOut(_ size: CGSize, selected: Bool) {
        guard selected, let start = firstSelectedWeek, !measuredFrame,
              size.height > 0, size.width > 0 else { return }
        measuredFrame = true
        FixturePerformanceReports.record("mapping-grid-laid-out", "ms=\(milliseconds(since: start));footprintBytes=\(footprint())")
        FixtureCITrace.mark("mapping-grid-laid-out")
        if let rules = pendingLookup {
            pendingLookup = nil
            measureLookup(rules)
        }
    }

    private static func footprint() -> Int64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? Int64(info.phys_footprint) : -1
    }
}
