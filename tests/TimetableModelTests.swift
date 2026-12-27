import Foundation
import XCTest
@testable import TakupokeParsing

/// The public list waits until the test lets it answer; the campus-only list always answers from outside the school.
private final class LinksTransport: URLProtocol {
    private static let lock = NSLock()
    private static var pending = [LinksTransport]()
    private static var paths = [String]()
    private static var started: XCTestExpectation?
    static let revision = String(repeating: "A", count: 43)
    static func expectStart(_ event: XCTestExpectation) { lock.lock(); started = event; lock.unlock() }
    static func reset() { lock.lock(); pending = []; paths = []; started = nil; lock.unlock() }
    static var publicPaths: [String] { lock.lock(); defer { lock.unlock() }; return paths }
    static func release() throws {
        // A category without links is not shown, so it needs one.
        let link = LinkItem(id: "fictional-link", categoryId: "fictional-category", label: "架空リンク",
                            href: "https://example.invalid/fictional", color: "sky", visible: true, sortOrder: 0, recommended: false,
                            recommendationOrder: 0, searchAliases: [], searchTerms: "架空リンク")
        let payload = LinksPayload(version: "v2", access: .everyone, linksVersion: "sha256-" + String(repeating: "a", count: 64),
                                   categories: [.init(id: "fictional-category", label: "架空分類", sortOrder: 0, buttons: [link])])
        let body = try JSONEncoder().encode(payload)
        lock.lock(); let requests = pending; pending = []; lock.unlock()
        for request in requests {
            request.answer(200, headers: ["ETag": "\"\(revision)\"", "X-Links-Revision": revision],
                           body: request.request.url!.path == "/v2/links/public" ? body : Data())
        }
    }
    private func answer(_ status: Int, headers: [String: String], body: Data) {
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1",
                                                              headerFields: headers)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url, url.host == "links.example.invalid", request.httpMethod == "GET",
              request.value(forHTTPHeaderField: "Authorization") == nil else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL)); return
        }
        if url.path.hasPrefix("/v2/links/campus") {
            answer(403, headers: [:], body: Data(#"{"error":{"code":"OUTSIDE_SCHOOL_NETWORK"}}"#.utf8)); return
        }
        Self.lock.lock(); Self.pending.append(self); Self.paths.append(url.path)
        let event = Self.started; Self.started = nil; Self.lock.unlock()
        event?.fulfill()
    }
    override func stopLoading() { Self.lock.lock(); Self.pending.removeAll { $0 === self }; Self.lock.unlock() }
}

@MainActor
final class TimetableModelTests: XCTestCase {
    func testLinksModelSharesOneRequestAcrossWaiters() async throws {
        let suite = "links-model-network-" + UUID().uuidString
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { try? FileManager.default.removeItem(at: root); defaults.removePersistentDomain(forName: suite); LinksTransport.reset() }
        LinksTransport.reset()
        var sessions = 0
        let model = LinksModel(preferencesStore: LinkPreferencesStore(defaults: defaults), storeRoot: root, network: {
            sessions += 1
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [LinksTransport.self]; configuration.urlCache = nil
            return URLSession(configuration: configuration)
        }, now: { 1000 }, baseURL: try XCTUnwrap(URL(string: "https://links.example.invalid")))
        defer { model.resetForRetention() }
        let started = expectation(description: "single request of the public list")
        LinksTransport.expectStart(started)
        let waiters = (0..<3).map { _ in Task { await model.refresh() } }
        await fulfillment(of: [started], timeout: 5)
        for _ in 0..<1000 { if model.pendingRevisionWaiters == 3 { break }; await Task.yield() }
        XCTAssertEqual(model.pendingRevisionWaiters, 3)
        waiters[0].cancel(); await waiters[0].value
        XCTAssertTrue(model.busy); XCTAssertEqual(model.pendingRevisionWaiters, 2)
        try LinksTransport.release()
        for waiter in waiters { await waiter.value }
        XCTAssertEqual(LinksTransport.publicPaths, ["/v2/links/public"])
        XCTAssertEqual(sessions, 2, "one for each list")
        XCTAssertFalse(model.busy); XCTAssertFalse(model.failed); XCTAssertTrue(model.needsSchoolNetwork)
        XCTAssertEqual(model.categories.map(\.id), ["fictional-category"])

        await model.refresh()
        XCTAssertEqual(LinksTransport.publicPaths.count, 1)
        let forcedStarted = expectation(description: "a forced check does not wait for the interval")
        LinksTransport.expectStart(forcedStarted)
        let forced = Task { await model.refresh(force: true) }
        await fulfillment(of: [forcedStarted], timeout: 5)
        XCTAssertEqual(LinksTransport.publicPaths.last, "/v2/links/public/revision"); XCTAssertTrue(model.busy)
        try LinksTransport.release(); await forced.value
        XCTAssertFalse(model.failed); XCTAssertFalse(model.busy)

        let resetStarted = expectation(description: "request before the retention reset")
        LinksTransport.expectStart(resetStarted)
        let reset = Task { await model.refresh(force: true) }
        await fulfillment(of: [resetStarted], timeout: 5)
        model.resetForRetention(); await reset.value
        XCTAssertFalse(model.ready); XCTAssertFalse(model.busy); XCTAssertFalse(model.acquired)
    }

    func testNamesDownloadedByEarlierVersionsAreRemoved() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("names-" + UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let directory = root.appendingPathComponent("NameMappings")
        MappingModel.removeDownloadedNames(applicationSupport: root)
        for other in [false, true] {
            try FileManager.default.createDirectory(at: directory.appendingPathComponent("MappingReplacement"), withIntermediateDirectories: true)
            for name in ["mappings.sqlite", "mappings.sqlite-wal"] + (other ? ["fictional-other"] : []) {
                try Data("fictional".utf8).write(to: directory.appendingPathComponent(name))
            }
            MappingModel.removeDownloadedNames(applicationSupport: root)
            XCTAssertEqual(try? FileManager.default.contentsOfDirectory(atPath: directory.path), other ? ["fictional-other"] : nil)
        }
    }

    func testListSelectionResolvesExplicitAndInferredSubjectsThroughTheNames() async throws {
        let lesson = PDFLesson(className: "4_CN", weekday: 1, period: 1,
            names: TimetableLessonNames(subject: "架空略科A"), sourceText: "", page: 1)
        let timetable = PDFAnalysis(kind: .timetable, sourceDigest: "fixture", sourceName: "fixture.pdf", parsedAt: Date(),
            schoolYear: 2032, term: "前期", lessons: [lesson], events: [], notices: [])
        let mappings = MappingModel()
        XCTAssertFalse(mappings.ready)
        let syllabus = SyllabusData(schemaVersion: 2, schoolId: 1, departments: [.init(departmentId: "49", openingYear: 2032, subjects: [
            .init(subjectCode: "F1", linkParameter: "subject_code", name: "架空専用略式科目A", category: "架空", requirement: "必修",
                  grades: [4], quarters: ["1Q"], linkYear: 2032)])])
        func source(_ materials: UUID, _ syllabus: SyllabusData?) -> MappingModel.Source {
            .init(key: .init(materials: materials, specials: UUID(), syllabus: syllabus == nil ? nil : "fictional", schoolYear: 2032),
                  timetable: timetable, changes: nil, specials: [], syllabus: syllabus)
        }
        mappings.update(from: source(UUID(), nil))
        // The latest source wins although the first one may still be in progress.
        mappings.update(from: source(UUID(), syllabus))
        await mappings.waitUntilCurrent()
        XCTAssertTrue(mappings.ready)
        XCTAssertEqual(mappings.names(for: lesson).detailSubject, "架空専用略式科目A")
        let schedule = TimetableDaySchedule(timetable: timetable, changes: nil, events: nil, specials: [], includesChanges: true)
        let presentation = TimetablePresentation(schedule: schedule, mappings: mappings)
        func change(before: String, after: String) -> ScheduleChange {
            ScheduleChange(change_date: "2032-04-05", class_name: "4_CN", period: "1", before_subject: before,
                after_subject: after, teacher: "", room: "", note: "", raw_text: "", canonical_text: "")
        }
        let inferred = presentation.changeSelection(for: change(before: "", after: "架空未登録B"), classes: [lesson.className])
        XCTAssertEqual(inferred.comparison.summary, "変更　架空専用略式科目A → 架空未登録B")
        XCTAssertEqual(inferred.comparison.summaryParts.last, .init(text: "架空未登録B", emphasized: true))
        XCTAssertEqual(inferred.comparison.groups.first?.pairs.first?.source, .regular)
        XCTAssertEqual(inferred.baseLessons.first?.names.cellSubject, "架空略科A")
        let explicit = presentation.changeSelection(for: change(before: "架空略科A", after: "架空専用略式科目A"), classes: [lesson.className])
        XCTAssertEqual(explicit.comparison.summary, "変更　架空専用略式科目A")
        XCTAssertNil(explicit.comparison.groups.first?.pairs.first?.source)
        XCTAssertEqual(explicit.change.before_subject, "架空略科A")
        mappings.resetForRetention()
        XCTAssertNil(mappings.current)
        mappings.update(from: source(UUID(), syllabus))
        await mappings.waitUntilCurrent()
        XCTAssertNil(mappings.current)
        XCTAssertFalse(mappings.ready)
    }

    private let revision = String(repeating: "T", count: 43)
    private final class Stub: URLProtocol {
        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func startLoading() {
            guard let url = request.url, let host = url.host,
                  ["times.example.test", "failure.example.test", "invalid.example.test"].contains(host) else {
                client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL)); return
            }
            let revision = String(repeating: "T", count: 43)
            let isRevision = url.path == "/timetable-times-revision"
            if isRevision { precondition(request.value(forHTTPHeaderField: "If-None-Match") == nil) }
            let status = url.host == "failure.example.test" ? 503 :
                (!isRevision && request.value(forHTTPHeaderField: "Authorization") != "Bearer synthetic-token" ? 401 : 200)
            let headers = isRevision ? ["ETag": "\"\(revision)\""] :
                ["Content-Type": "application/json", "X-Timetable-Times-Revision": revision]
            let body = isRevision ? Data() : Data((url.host == "invalid.example.test" ? "{invalid" : "{\"schemaVersion\":1,\"days\":[]}").utf8)
            client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: status,
                httpVersion: "HTTP/1.1", headerFields: headers)!, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        }
        override func stopLoading() {}
    }

    private func session() -> URLSession {
        let config = URLSessionConfiguration.ephemeral; config.protocolClasses = [Stub.self]
        return URLSession(configuration: config)
    }
    private func model(_ root: URL, host: String = "times.example.test") -> TimetableTimesModel {
        TimetableTimesModel(directory: root, baseURL: URL(string: "https://\(host)")!)
    }

    func testCorruptTimeCachesCanBeReplacedAndReopened() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("current.json")
        let invalidRevision = SavedTimetableTimes(revision: "invalid", fetchedAt: Date(), data: .init(schemaVersion: 1, days: []))
        let invalidData = SavedTimetableTimes(revision: revision, fetchedAt: Date(), data: .init(schemaVersion: 2, days: []))
        let network = session(); defer { network.invalidateAndCancel() }
        for bytes in [Data("{invalid".utf8), try JSONEncoder().encode(invalidRevision),
                      try JSONEncoder().encode(invalidData), Data(repeating: 32, count: 133 * 1024)] {
            try bytes.write(to: file)
            let current = model(root)
            current.loadIfNeeded()
            XCTAssertTrue(current.ready); XCTAssertTrue(current.failed); XCTAssertNil(current.current)
            XCTAssertEqual(try Data(contentsOf: file), bytes)
            let result = try await current.revision(using: network)
            XCTAssertEqual(result, .available(revision))
            XCTAssertEqual(try Data(contentsOf: file), bytes)
            try await current.download(token: "synthetic-token", revision: revision, network: network)
            XCTAssertFalse(current.failed); XCTAssertFalse(current.updateAvailable)
            let reopened = model(root); reopened.loadIfNeeded()
            XCTAssertFalse(reopened.failed); XCTAssertEqual(reopened.current?.revision, revision)
            XCTAssertEqual(reopened.revisionConfirmation?.outcome, .adopted)
            XCTAssertEqual(reopened.revisionConfirmation, current.revisionConfirmation)
            XCTAssertEqual(reopened.current?.data, TimetableTimes(schemaVersion: 1, days: []))
        }
    }

    func testFailedTimeDownloadsPreserveCorruptCacheAndOfferRetry() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("current.json"), bytes = Data("{invalid".utf8)
        try bytes.write(to: file)
        let network = session(); defer { network.invalidateAndCancel() }
        for (host, token, requestedRevision) in [
            ("failure.example.test", "synthetic-token", revision),
            ("invalid.example.test", "synthetic-token", revision),
            ("times.example.test", "invalid-token", revision),
            ("times.example.test", "synthetic-token", String(repeating: "U", count: 43))] {
            let current = model(root, host: host); current.loadIfNeeded()
            let warning = try XCTUnwrap(current.message)
            if host == "failure.example.test" {
                do { _ = try await current.revision(using: network); XCTFail("Failed revision was accepted") }
                catch { current.report(error) }
                XCTAssertEqual(current.message, warning + "\n" + TimetableTimesError.unavailable.localizedDescription)
            }
            do {
                try await current.download(token: token, revision: requestedRevision, network: network)
                XCTFail("Failed download must not replace the cache")
            } catch {
                XCTAssertTrue(error is TimetableTimesError)
                current.report(error)
                XCTAssertEqual(current.message, warning + "\n" + error.localizedDescription)
            }
            XCTAssertNil(current.current)
            XCTAssertEqual(try Data(contentsOf: file), bytes)
        }
    }

    func testUnavailableDirectoryAndFailedSaveNeverPublishSuccess() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let bytes = Data("fictional unavailable directory".utf8)
        try bytes.write(to: root)
        let unavailable = model(root); unavailable.loadIfNeeded()
        XCTAssertFalse(unavailable.ready); XCTAssertTrue(unavailable.failed)
        XCTAssertEqual(try Data(contentsOf: root), bytes)
        try FileManager.default.removeItem(at: root)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("current.json")
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
        let sentinel = file.appendingPathComponent("fictional.pdf"); try bytes.write(to: sentinel)
        let current = model(root); current.loadIfNeeded()
        let network = session(); defer { network.invalidateAndCancel() }
        do {
            try await current.download(token: "synthetic-token", revision: revision, network: network)
            XCTFail("Failed save must not publish the response")
        } catch { XCTAssertTrue(error is TimetableTimesError) }
        XCTAssertNil(current.current)
        XCTAssertEqual(try Data(contentsOf: sentinel), bytes)
    }

    func testDisjointChangeDetailsAndGridAgreeOnAffectedPeriods() throws {
        let day = SchoolDate(iso8601: "2032-04-05")!
        func change(_ periods: String, date: String = "2032-04-05", cls: String = "2_IT", before: String = "") -> ScheduleChange {
            ScheduleChange(change_date: date, class_name: cls, period: periods, before_subject: before,
                after_subject: "架空科目B", teacher: "", room: "", note: "", raw_text: "", canonical_text: "")
        }
        let target = change("1,3"), overlap = change("3"), disjointOverlap = change("3,5")
        let rows = [target, overlap, disjointOverlap, change("2"), change("1", cls: "1_CN"), change("1", date: "2032-04-06")]
        let lessons = (1...3).map { PDFLesson(className: "2_IT", weekday: 1, period: $0,
            names: TimetableLessonNames(subject: "架空科目\($0)"), sourceText: "", page: 1) }
        let timetable = PDFAnalysis(kind: .timetable, sourceDigest: "fictional", sourceName: "fictional.pdf",
            parsedAt: Date(), schoolYear: 2032, term: "前期", lessons: lessons, events: [], notices: [])
        let changes = ChangeAnalysis(sourceDigest: "fictional", sourceName: "fictional.xlsx", defaultYear: 2032, parsedAt: Date(), records: rows)
        let schedule = TimetableDaySchedule(timetable: timetable, changes: changes, events: nil, specials: [], includesChanges: true)
        let presentation = TimetablePresentation(schedule: schedule, mappings: MappingModel())
        let classes = [target.displayClassName]
        let selection = presentation.changeSelection(for: target, classes: classes)
        XCTAssertEqual(selection.baseLessons.map(\.period), [1, 3])
        XCTAssertEqual(selection.comparison.groups.compactMap { $0.pairs.first?.before }, ["架空科目1", "架空科目3"])
        XCTAssertEqual(selection.comparison.groups.map(\.periods), [[1], [3]])
        XCTAssertEqual(selection.relatedChanges, [overlap, disjointOverlap])
        let explicit = presentation.changeSelection(for: change("1,3", before: "架空明記科目A"), classes: classes)
        XCTAssertEqual(explicit.comparison.groups.first?.pairs.first?.before, "架空明記科目A")
        for notation in ["1,3", "3,1", "1・3限", "確認が必要"] {
            let row = change(notation)
            let changes = ChangeAnalysis(sourceDigest: "fictional", sourceName: "fictional.xlsx",
                defaultYear: 2032, parsedAt: Date(), records: [row])
            let schedule = TimetableDaySchedule(timetable: timetable, changes: changes,
                events: nil, specials: [], includesChanges: true)
            let changedPeriods = notation == "確認が必要" ? [] : [1, 3]
            for period in 1...3 {
                let expected = changedPeriods.contains(period) ? [row] : []
                let slot = TimetableSchedule.slot(on: day, period: period, className: "2_IT", timetable: timetable,
                    changes: changes, includesChanges: true)
                XCTAssertEqual(slot.changes, expected)
                XCTAssertEqual(schedule.sourceIndex.slot(on: day, period: period, className: "2_IT",
                    includesChanges: true), slot)
            }
            let blocks = schedule.blocks(on: day, className: "2_IT", visibility: false)
            let changed = blocks.filter { if case .change = $0.content { true } else { false } }
            XCTAssertEqual(changed.map(\.startPeriod), changedPeriods)
            XCTAssertEqual(changed.map(\.endPeriod), changedPeriods)
            XCTAssertTrue(blocks.contains { block in
                guard case .normal(let lesson) = block.content else { return false }
                return lesson.names.subject == "架空科目2" && block.startPeriod == 2 && block.endPeriod == 2
            })
        }
        for kind in SpecialScheduleKind.allCases {
            let special = SpecialScheduleAnalysis(kind: kind, sourceDigest: "fictional", sourceName: "fictional.pdf",
                parsedAt: Date(), schoolYear: 2032, coveredDates: [day.iso8601], coveredClasses: ["2_IT"],
                periodTimes: [1: "09:00〜09:20", 3: "10:00〜10:20"], lessons: [1, 3].map {
                    SpecialScheduleLesson(date: day.iso8601, className: "2_IT", period: $0, spanStart: $0, spanEnd: $0,
                        timeRange: nil, lines: ["架空試験科目\($0)"], page: 1)
                })
            let source = TimetableDaySchedule(timetable: timetable, changes: changes, events: nil, specials: [special], includesChanges: true)
            let result = TimetablePresentation(schedule: source, mappings: MappingModel()).changeSelection(for: target, classes: classes)
            XCTAssertTrue(result.baseLessons.isEmpty)
            XCTAssertEqual(result.baseSpecialLessons.map { $0.lesson.period }, [1, 3])
            XCTAssertEqual(result.comparison.groups.compactMap { $0.pairs.first?.source?.title }, [kind.title, kind.title])
        }
        XCTAssertTrue(presentation.changeSelection(for: change("invalid"), classes: classes).baseLessons.isEmpty)
        XCTAssertTrue(presentation.changeSelection(for: change("1", date: "invalid"), classes: classes).relatedChanges.isEmpty)
    }
}
