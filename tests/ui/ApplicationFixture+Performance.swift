import SwiftUI
import Foundation
import Darwin
import os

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
    private var waiting: [String: Int] = [:]

    func begin(_ name: String) -> Int {
        lock.withLock {
            latest += 1
            waiting[name] = latest
            return latest
        }
    }

    func end(_ name: String, generation: Int) {
        lock.withLock {
            if waiting[name] == generation { waiting[name] = nil }
        }
    }

    func active(_ name: String) -> Int? { lock.withLock { waiting[name] } }
}

final class FixtureWorkbookPerformance {
    nonisolated static var enabled: Bool {
        ProcessInfo.processInfo.arguments.contains("--workbook-performance")
    }

    private static let gates = FixtureGateSequence()
    private let gate: String?
    private var checkpoints = 0

    init(rowCount: Int, headers: [String], edits: [Int: ChangeRowEdit]) {
        guard Self.enabled, rowCount == 9_000 else { gate = nil; return }
        if Self.isClosing(headers) { gate = "closing" }
        else { gate = edits[2]?.values[0] == "0" ? "obsolete" : nil }
    }

    private static func isClosing(_ headers: [String]) -> Bool {
        // The UI edits the synthetic subject heading at column 6. The
        // workbook reader appends other optional headings after this column.
        headers.indices.contains(6) && headers[6].contains("9")
    }

    func checkpoint() throws {
        guard let gate else { return }
        checkpoints += 1
        guard checkpoints == 256 else { return }
        let generation = Self.gates.begin(gate)
        let receipt = "generation=\(generation)"
        let label = "workbook-" + gate
        FixturePerformanceReports.record(label + "-waiting", receipt)
        FixtureCITrace.mark(label + "-waiting")
        let deadline = ContinuousClock.now.advanced(by: .seconds(60))
        while !Task.isCancelled, ContinuousClock.now < deadline {
            Thread.sleep(forTimeInterval: 0.01)
        }
        Self.gates.end(gate, generation: generation)
        FixturePerformanceReports.record(label + (Task.isCancelled ? "-cancelled" : "-expired"), receipt)
        try Task.checkCancellation()
    }

    @MainActor static func changed(column: Int, value: String) {
        if enabled, column == 0, value == "1", let generation = gates.active("obsolete") {
            FixturePerformanceReports.record("workbook-input-during-validation", "generation=\(generation)")
            FixtureCITrace.mark("workbook-input-during-validation")
        }
    }

    @MainActor static func dismissed() {
        if enabled, let generation = gates.active("closing") {
            FixturePerformanceReports.record("workbook-dismiss-during-validation", "generation=\(generation)")
            FixtureCITrace.mark("workbook-dismiss-during-validation")
        }
    }

    @MainActor static func applied(rows: Int, headers: [String], edits: [Int: ChangeRowEdit], viable: Bool, issues: Int) {
        guard enabled else { return }
        let kind: String
        if isClosing(headers) {
            kind = "closing"
        } else {
            switch edits[2]?.values[0] {
            case "0": kind = "obsolete"
            case "1": kind = "latest"
            case nil: kind = "original"
            default: return
            }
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

    private final class MainTurn: @unchecked Sendable {
        private let lock = NSLock()
        private var observed: (requested: DispatchTime, delivered: DispatchTime)?

        func enqueue() {
            let requested = DispatchTime.now()
            DispatchQueue.main.async {
                let delivered = DispatchTime.now()
                self.lock.withLock { self.observed = (requested, delivered) }
            }
        }

        var timing: (requested: DispatchTime, delivered: DispatchTime)? { lock.withLock { observed } }
    }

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

    static func decode(_ bytes: Data, using decoder: (Data, () -> Void) throws -> ServiceStatusSnapshot) throws -> ServiceStatusSnapshot {
        guard enabled else { return try decoder(bytes, {}) }
        let mainThread = Thread.isMainThread
        let turn = MainTurn()
        let decodeStarted = DispatchTime.now()
        let snapshot = try decoder(bytes, turn.enqueue)
        let decodeEnded = DispatchTime.now()
        let decodeMs = milliseconds(since: decodeStarted, until: decodeEnded)
        let mainTurn = turn.timing
        let mainTurnMs = mainTurn.map { milliseconds(since: $0.requested, until: $0.delivered) } ?? -1
        let mainTurnDuringDecode = mainTurn.map { $0.delivered <= decodeEnded } ?? false
        let incidents = snapshot.resources[.api]?.incidents ?? []
        let updateCount = incidents.reduce(0) { $0 + $1.updates.count }
        let details = "bytes=\(bytes.count);updates=\(updateCount);mainThread=\(mainThread);" +
            "mainTurnDuringDecode=\(mainTurnDuringDecode);decodeMs=\(decodeMs);mainTurnMs=\(mainTurnMs)"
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

private func milliseconds(since time: DispatchTime, until end: DispatchTime = .now()) -> Double {
    Double(end.uptimeNanoseconds - time.uptimeNanoseconds) / 1_000_000
}

@MainActor
enum FixtureMappingPerformance {
    nonisolated static var enabled: Bool { ProcessInfo.processInfo.arguments.contains("--mapping-performance") }
    nonisolated static var seeding: Bool { ProcessInfo.processInfo.arguments.contains("--mapping-performance-seed") }
    private static var firstSelectedWeek: DispatchTime?
    private static var measuredFrame = false
    nonisolated private static let pendingLookup = OSAllocatedUnfairLock<MappingRules?>(initialState: nil)

    private nonisolated static func file(_ base: URL) -> URL { base.appendingPathComponent("fixture-names.json") }

    /// Written by a separate launch, so that the measured one has not built the same dictionary before.
    static func seed(_ base: URL) throws { try fixtureBytes().write(to: file(base)) }

    private static func fixtureBytes() throws -> Data {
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

    /// Stands in for the names of the fixture's files: the number of rules is what is measured.
    nonisolated static func load(_ make: () throws -> SchoolNames) throws -> SchoolNames {
        guard enabled, !seeding else { return try make() }
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
        let before = footprint()
        let start = DispatchTime.now()
        let names = try SchoolNames(rules: JSONDecoder().decode(MappingRules.self, from: Data(contentsOf: file(base))))
        let elapsed = milliseconds(since: start)
        let after = footprint()
        let rules = names.rules
        let count = rules.subjects.count + rules.teachers.count + rules.rooms.count + rules.teacherContexts.count
        FixturePerformanceReports.record("mapping-loaded", "rules=\(count);loadMs=\(elapsed);beforeBytes=\(before);afterBytes=\(after)")
        pendingLookup.withLock { $0 = rules }
        return names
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
        guard let start, selected, pendingLookup.withLock({ $0 != nil }), firstSelectedWeek == nil, days > 0 else { return }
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
        let rules = pendingLookup.withLock { value in
            defer { value = nil }
            return value
        }
        if let rules { measureLookup(rules) }
    }

    nonisolated private static func footprint() -> Int64 {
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

/// #251: stands in for the App Group container, which the UI-test app does not have. The production
/// code captures, builds and writes the snapshot; only its folder differs.
enum FixtureWidgetSnapshot {
    static let enabled = ProcessInfo.processInfo.arguments.contains("--widget-snapshot")
    static let url: URL? = {
        guard enabled else { return nil }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("fixture-" + WidgetAppGroup.fileName)
        // An earlier launch must not satisfy this one's check.
        try? FileManager.default.removeItem(at: file)
        return file
    }()
    private static let builds = OSAllocatedUnfairLock(initialState: (background: 0, main: 0))

    static func observe(_ build: () -> WidgetSnapshot) -> WidgetSnapshot {
        guard enabled else { return build() }
        let main = Thread.isMainThread
        let start = DispatchTime.now()
        let snapshot = build()
        builds.withLock { if main { $0.main += 1 } else { $0.background += 1 } }
        print("TAKUPOKE_WIDGET build main=\(main) ms=\(milliseconds(since: start))")
        return snapshot
    }

    /// The written file's changed lessons, art electives and personal events, as the widgets decode it.
    static func summary() -> String {
        guard let snapshot = WidgetSnapshotStore.load() else { return "missing" }
        let count = builds.withLock { $0 }
        let lessons = snapshot.days.flatMap { day in
            day.lessons.filter(\.changed).map { "\(day.day) \($0.className) \($0.subject) \($0.room)" }
        }
        let electives = Set(snapshot.days.flatMap(\.lessons).filter { $0.subject.hasPrefix(ArtElective.subject) }
            .map { "\($0.subject) \($0.room)" }).sorted()
        return "main=\(count.main);built=\(count.background > 0);days=\(snapshot.days.count);lessons=\(lessons.joined(separator: ","));changes=\(snapshot.changes.count);"
            + "electives=\(electives.joined(separator: ","));"
            + "personal=\(Set(snapshot.days.flatMap { $0.personal?.map(\.title) ?? [] }).sorted().joined(separator: ","));"
            + "style=\(snapshot.personalStyle?.rawValue ?? "none");priority=\(snapshot.personalPriority?.rawValue ?? "none")"
    }
}

struct FixtureWidgetSnapshotLabel: View {
    @State private var summary = "missing"

    var body: some View {
        Text(verbatim: summary)
            .font(.system(size: 6))
            .foregroundStyle(.clear)
            .lineLimit(1)
            .frame(maxWidth: 120)
            .allowsHitTesting(false)
            .accessibilityIdentifier("fixture-widget-snapshot")
            .task {
                while !Task.isCancelled {
                    let next = FixtureWidgetSnapshot.summary()
                    if next != summary { summary = next }
                    try? await Task.sleep(for: .milliseconds(500))
                }
            }
    }
}
