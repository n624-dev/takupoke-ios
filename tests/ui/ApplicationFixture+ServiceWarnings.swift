import CryptoKit
import Foundation

enum SimulatorServiceWarningsFixture {
    private static let arguments = ProcessInfo.processInfo.arguments
    private static let day = SchoolDate.today()
    private static let eventTag = "\"fictional-events-body\""
    private static let monitorTag = "\"fictional-warning-monitor\""
    private static let storedTitle = "架空保存済み行事A"
    private static let downloadedTitle = "架空再取得行事B"

    private final class Requests: @unchecked Sendable {
        private let lock = NSLock()
        private var counts: [String: Int] = [:]

        func next(_ path: String) -> Int {
            lock.withLock {
                let count = counts[path, default: 0] + 1
                counts[path] = count
                return count
            }
        }
    }

    private static let requests = Requests()

    static func networkReachable(_ reachable: Bool) -> Bool {
        arguments.contains("--warning-device-offline") ? false : reachable
    }

    static func seed(_ base: URL) throws {
        guard arguments.contains("--reset-fixture") else { return }
        let root = base.appendingPathComponent("SchoolEventsAPI", isDirectory: true)
        if arguments.contains("--warning-device-offline") {
            // The existing auxiliary-store fixture replaces this directory.
            _ = try SchoolEventsStore(root: root)
        }
        guard ["--warning-events-cached", "--warning-events-cancelled", "--warning-events-source",
               "--warning-event-publisher"].contains(where: arguments.contains) else { return }
        let store = try SchoolEventsStore(root: root)
        let payload = eventPayload(title: storedTitle)
        let version = try dataVersion(for: payload)
        let observed = Date().addingTimeInterval(-10)
        let saved = SavedSchoolEvents(fetchedAt: observed, payload: payload, apiETag: eventTag,
                                      responseDataVersion: version, lastEventsCheckedAt: observed)
        try store.save(saved)
        let expired = arguments.contains("--warning-events-source")
        let success = expired ? observed.addingTimeInterval(-49 * 3600) : observed
        let matching = sourceStatus(version: version, checkedAt: success)
        try store.saveSourceStatus(.init(receivedAt: success, response: matching, requestedTarget: .init(saved)))
    }

    static func reply(to transport: URLProtocol) -> Bool {
        guard let url = transport.request.url, url.host == "fixture.example.test",
              transport.request.httpMethod == "GET" else { return false }
        switch url.path {
        case "/timetable-times-revision" where arguments.contains("--warning-times-revision"):
            send(to: transport, url: url, status: 503)
        case "/service-status" where arguments.contains("--warning-service-monitoring"):
            guard transport.request.value(forHTTPHeaderField: "If-None-Match") != monitorTag else {
                if requests.next("conditional-monitor-revalidation") == 1 {
                    send(to: transport, url: url, status: 503)
                } else {
                    send(to: transport, url: url, status: 304, etag: monitorTag)
                }
                return true
            }
            send(to: transport, url: url, status: 200, body: monitorBody(includesIncidents: false), etag: monitorTag)
        case "/service-status" where arguments.contains("--warning-service-incidents"):
            send(to: transport, url: url, status: 200, body: monitorBody(includesIncidents: true), etag: monitorTag)
        case "/api-functional-status"
            where arguments.contains("--warning-functional-stale") || arguments.contains("--warning-event-publisher"):
            do { send(to: transport, url: url, status: 200, body: try functionalBody()) }
            catch { transport.client?.urlProtocol(transport, didFailWithError: error) }
        case "/events", "/events/source-status":
            guard ["--warning-events-first", "--warning-events-cached", "--warning-events-cancelled",
                   "--warning-events-save", "--warning-events-source",
                   "--warning-event-publisher"].contains(where: arguments.contains),
                  URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ==
                    [.init(name: "schoolYear", value: String(day.schoolYear))] else { return false }
            do { try replyToEvents(transport, url: url) }
            catch { transport.client?.urlProtocol(transport, didFailWithError: error) }
        default:
            return false
        }
        return true
    }

    private static func replyToEvents(_ transport: URLProtocol, url: URL) throws {
        if url.path == "/events/source-status" {
            if arguments.contains("--warning-events-source") {
                send(to: transport, url: url, status: 503)
                return
            }
            let title = ["--warning-events-first", "--warning-events-save"].contains(where: arguments.contains)
                ? downloadedTitle : storedTitle
            let version = try dataVersion(for: eventPayload(title: title))
            let body = try JSONEncoder().encode(sourceStatus(version: version, checkedAt: Date().addingTimeInterval(-2)))
            send(to: transport, url: url, status: 200, body: body)
            return
        }
        let attempt = requests.next(url.path)
        if arguments.contains("--warning-events-cached")
            || (arguments.contains("--warning-events-first") && attempt == 1) {
            send(to: transport, url: url, status: 503)
            return
        }
        if arguments.contains("--warning-events-cancelled") {
            // The first request remains pending until URLSession cancels it.
            guard attempt != 1 else {
                FixtureCITrace.mark("warning-events-request-held")
                return
            }
            send(to: transport, url: url, status: 304, etag: eventTag)
            return
        }
        if arguments.contains("--warning-events-save") {
            try obstructEventWrite(attempt == 1)
        }
        let body = try eventData(eventPayload(title: downloadedTitle))
        send(to: transport, url: url, status: 200, body: body, etag: eventTag)
    }

    private static let eventWriteBlocker = "fixture-write-blocker"

    // A test that stops before its retry leaves the blocking directory in place
    // of a year's events file. Reset launches remove only directories that hold
    // nothing but this fixture's marker, before any seed writes that year.
    static func removeOwnedEventObstructions(_ base: URL) throws {
        let files = FileManager.default
        let root = base.appendingPathComponent("SchoolEventsAPI", isDirectory: true)
        var isDirectory: ObjCBool = false
        guard files.fileExists(atPath: root.path, isDirectory: &isDirectory), isDirectory.boolValue else { return }
        for item in try files.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)
        where item.lastPathComponent.hasPrefix("events-") && item.pathExtension == "json" {
            var itemIsDirectory: ObjCBool = false
            guard files.fileExists(atPath: item.path, isDirectory: &itemIsDirectory), itemIsDirectory.boolValue,
                  try files.contentsOfDirectory(atPath: item.path) == [eventWriteBlocker] else { continue }
            try files.removeItem(at: item)
        }
    }

    private static func obstructEventWrite(_ shouldObstruct: Bool) throws {
        let files = FileManager.default
        let base = try files.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                 appropriateFor: nil, create: false)
        let target = base.appendingPathComponent("SchoolEventsAPI/events-\(day.schoolYear).json", isDirectory: true)
        let markerName = eventWriteBlocker
        if shouldObstruct {
            // Create the obstruction only after the app has loaded the empty cache.
            try files.createDirectory(at: target, withIntermediateDirectories: false)
            try Data("fictional".utf8).write(to: target.appendingPathComponent(markerName))
            FixtureCITrace.mark("warning-events-save-obstructed")
        } else {
            guard try files.contentsOfDirectory(atPath: target.path) == [markerName] else {
                throw CocoaError(.fileNoSuchFile)
            }
            try files.removeItem(at: target)
            FixtureCITrace.mark("warning-events-save-restored")
        }
    }

    private static func eventPayload(title: String) -> SchoolEventsPayload {
        SchoolEventsPayload(version: "v1", schoolYear: day.schoolYear, sourcePdfSha256: String(repeating: "a", count: 64),
            sourcePdfETag: "\"fictional-school-source\"", events: [.init(startDate: day.iso8601, endDate: day.iso8601,
                title: title, tag: "行事（授業あり）")])
    }

    private static func eventData(_ payload: SchoolEventsPayload) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try encoder.encode(payload)
    }

    private static func dataVersion(for payload: SchoolEventsPayload) throws -> String {
        "sha256-" + (try SHA256.hash(data: eventData(payload))).map { String(format: "%02x", $0) }.joined()
    }

    private static func sourceStatus(version: String, checkedAt: Date) -> SchoolEventsSourceStatus {
        let formatter = ISO8601DateFormatter()
        let stamp = formatter.string(from: checkedAt)
        return .init(version: "v1", schoolYear: day.schoolYear, dataVersion: version,
                     adoptedSourcePdfSha256: String(repeating: "a", count: 64), status: .matched,
                     lastSuccessfulStatus: .matched, lastSuccessAt: stamp, lastAttemptAt: stamp,
                     nextAttemptAt: formatter.string(from: checkedAt.addingTimeInterval(3600)),
                     checking: false, stale: false)
    }

    private static func functionalBody() throws -> Data {
        let now = Date()
        let formatter = ISO8601DateFormatter()
        let checked = formatter.string(from: now.addingTimeInterval(-120))
        let fresh = formatter.string(from: now.addingTimeInterval(600))
        let stale = formatter.string(from: now.addingTimeInterval(-20))
        let expires = arguments.contains("--warning-functional-stale") ? stale : fresh
        let version = try dataVersion(for: eventPayload(title: storedTitle))
        let eventEvidence = arguments.contains("--warning-event-publisher") ? """
        ,"data":{"events":{"checkedAt":"\(checked)","validUntil":"\(fresh)","versions":[
          {"schoolYear":\(day.schoolYear),"format":"v1","dataVersion":"\(version)",
           "sourceState":"source_differs","sourceCheckedAt":"\(checked)","reviewState":"unknown"}]}}
        """ : ""
        return Data("""
        {"schemaVersion":1,"service":"takupoke-api","checkedAt":"\(checked)","validUntil":"\(fresh)","features":[
         {"id":"events","state":"ok","checkedAt":"\(checked)","validUntil":"\(expires)"},
         {"id":"links","state":"ok","checkedAt":"\(checked)","validUntil":"\(fresh)"}]\(eventEvidence)}
        """.utf8)
    }

    private static func monitorBody(includesIncidents: Bool) -> Data {
        let now = Date()
        let formatter = ISO8601DateFormatter()
        let activeAt = formatter.string(from: now.addingTimeInterval(-300))
        let resolvedAt = formatter.string(from: now.addingTimeInterval(-3600))
        let resolvedUpdateAt = formatter.string(from: now.addingTimeInterval(-1800))
        let apiState = includesIncidents ? "downtime" : "operational"
        let reportLinks = includesIncidents ? """
        ,"status_reports":{"data":[{"id":"fictional-active","type":"status_report"},{"id":"fictional-resolved","type":"status_report"}]}
        """ : ""
        let reports = includesIncidents ? """
        ,{"id":"fictional-active","type":"status_report","attributes":{"title":"架空障害A","starts_at":"\(activeAt)",
           "affected_resources":[{"status_page_resource_id":"9028864","status":"downtime"}]}},
         {"id":"fictional-resolved","type":"status_report","attributes":{"title":"架空障害B","starts_at":"\(resolvedAt)",
           "affected_resources":[{"status_page_resource_id":"9028864","status":"resolved"}]},"relationships":{
           "status_updates":{"data":[{"id":"fictional-restored","type":"status_update"}]}}},
         {"id":"fictional-restored","type":"status_update","attributes":{"message":"架空障害Bの復旧を確認しました。",
           "published_at":"\(resolvedUpdateAt)","affected_resources":[{"status_page_resource_id":"9028864","status":"resolved"}]}}
        """ : ""
        return Data("""
        {"data":{"id":"267223","type":"status_page","relationships":{"resources":{"data":[
          {"id":"9028864","type":"status_page_resource"},{"id":"9028865","type":"status_page_resource"}]}\(reportLinks)}},"included":[
          {"id":"9028864","type":"status_page_resource","attributes":{"resource_type":"Monitor","status":"\(apiState)","availability":0.999}},
          {"id":"9028865","type":"status_page_resource","attributes":{"resource_type":"Monitor","status":"operational","availability":0.998}}
          \(reports)]}
        """.utf8)
    }

    private static func send(to transport: URLProtocol, url: URL, status: Int, body: Data = Data(), etag: String? = nil) {
        var headers = ["Content-Type": "application/json", "Content-Length": String(body.count)]
        headers["ETag"] = etag
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
        transport.client?.urlProtocol(transport, didReceive: response, cacheStoragePolicy: .notAllowed)
        if !body.isEmpty { transport.client?.urlProtocol(transport, didLoad: body) }
        transport.client?.urlProtocolDidFinishLoading(transport)
    }
}
