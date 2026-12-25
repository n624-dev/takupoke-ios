import Foundation
import XCTest
@testable import TakupokeParsing

final class ServiceStatusTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testFunctionalStatusSeparatesFreshFeaturesAndEventEvidence() throws {
        let bytes = Data("""
        {"schemaVersion":1,"service":"takupoke-api","state":"ok",
         "checkedAt":"2032-04-01T00:00:00.123Z","validUntil":"2032-04-01T00:03:00.123Z",
         "features":[{"id":"events","required":true,"state":"ok","checkedAt":"2032-04-01T00:00:00.123Z",
          "validUntil":"2032-04-01T00:03:00.123Z","lastSuccessfulAt":"2032-04-01T00:00:00.123Z"}],
         "data":{"events":{"checkedAt":"2032-04-01T00:00:00.123Z","validUntil":"2032-04-01T00:03:00.123Z","versions":[
          {"schoolYear":2032,"format":"v2","dataVersion":"sha256-\(String(repeating: "a", count: 64))",
           "sourceState":"source_differs","sourceCheckedAt":"2032-03-31T23:59:00Z","reviewState":"unknown","reviewCheckedAt":null}]}}}
        """.utf8)
        let snapshot = try FunctionalStatusSnapshot.decode(bytes, service: .api)
        XCTAssertThrowsError(try FunctionalStatusSnapshot.decode(bytes, service: .authentication))
        let now = snapshot.checkedAt.addingTimeInterval(1)
        XCTAssertEqual(snapshot.feature("events")?.presentation(at: now).tone, .good)
        XCTAssertEqual(snapshot.eventVersion(year: 2032, format: "v2", at: now)?.sourceState, "source_differs")
        XCTAssertNil(snapshot.eventVersion(year: 2032, format: "v1", at: now))
        XCTAssertNil(snapshot.eventVersion(year: 2031, format: "v2", at: now))
        XCTAssertNil(snapshot.eventVersion(year: 2032, format: "v2", at: snapshot.validUntil))
        XCTAssertEqual(snapshot.feature("events")?.presentation(at: snapshot.validUntil).tone, .unknown)
        XCTAssertEqual(snapshot.feature("events")?.lastSuccessfulAt, snapshot.checkedAt)
        var shortened = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
        shortened["validUntil"] = "2032-04-01T00:00:01Z"
        let expired = try FunctionalStatusSnapshot.decode(JSONSerialization.data(withJSONObject: shortened), service: .api)
        XCTAssertEqual(expired.featurePresentation("events", at: now).tone, .unknown)
        XCTAssertNotNil(expired.eventVersion(year: 2032, format: "v2", at: now), "Event evidence has its own validity period")
        var publisher = EventPublisherStatus()
        publisher.accept(snapshot, at: now)
        let waitingPublisher = publisher
        let matched = String(decoding: bytes, as: UTF8.self).replacingOccurrences(of: "source_differs", with: "matched")
        publisher.accept(try FunctionalStatusSnapshot.decode(Data(matched.utf8), service: .api), at: now)
        XCTAssertTrue(publisher.isWaiting(year: 2032, format: "v2"))
        let reviewed = matched.replacingOccurrences(of: "\"unknown\",\"reviewCheckedAt\":null",
            with: "\"reviewed\",\"reviewCheckedAt\":\"2032-03-31T23:55:00Z\"")
        let updated = try FunctionalStatusSnapshot.decode(Data(reviewed.utf8), service: .api)
        publisher.accept(updated, at: snapshot.validUntil)
        XCTAssertTrue(publisher.isWaiting(year: 2032, format: "v2"))
        publisher.accept(updated, at: now)
        XCTAssertFalse(publisher.isWaiting(year: 2032, format: "v2"))
        let observation = try XCTUnwrap(publisher.observation(year: 2032, format: "v2"))
        XCTAssertEqual(observation.version.reviewState, "reviewed")
        XCTAssertEqual(observation.observedAt, snapshot.checkedAt)
        XCTAssertNil(updated.eventVersion(year: 2032, format: "v2", at: snapshot.validUntil))
        XCTAssertEqual(publisher.observation(year: 2032, format: "v2"), observation)
        XCTAssertNil(publisher.observation(year: 2032, format: "v1"))
        // #237 ch.7: the observation survives a relaunch; a damaged archive restores nothing.
        let restored = EventPublisherStatus(archive: publisher.archive)
        XCTAssertEqual(restored.observation(year: 2032, format: "v2"), observation)
        XCTAssertNil(EventPublisherStatus(archive: Data("壊れた記録".utf8)).observation(year: 2032, format: "v2"))
        XCTAssertNil(EventPublisherStatus(archive: nil).observation(year: 2032, format: "v2"))
        var omission = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(reviewed.utf8)) as? [String: Any])
        omission["data"] = ["events": ["checkedAt": "2032-04-01T00:00:01Z",
                                           "validUntil": "2032-04-01T00:03:00Z", "versions": []]]
        let currentWithoutEdition = try FunctionalStatusSnapshot.decode(JSONSerialization.data(withJSONObject: omission), service: .api)
        publisher.accept(currentWithoutEdition, at: now)
        XCTAssertNil(currentWithoutEdition.eventVersion(year: 2032, format: "v2", at: now))
        XCTAssertEqual(publisher.observation(year: 2032, format: "v2"), observation)
        let matchedAt = try XCTUnwrap(updated.eventVersion(year: 2032, format: "v2", at: now)?.sourceCheckedAt)
        XCTAssertFalse(publisher.isWaiting(year: 2032, format: "v2", earlierDifference: matchedAt.addingTimeInterval(-1)))
        XCTAssertTrue(publisher.isWaiting(year: 2032, format: "v2", earlierDifference: matchedAt.addingTimeInterval(1)))
        let earlier = SchoolEventsSourcePresentation(message: "更新待ち", warningMessage: "更新待ち", lastSuccessfulMessage: nil,
            lastSuccessAt: matchedAt.addingTimeInterval(-1), receivedAt: nil, evidence: .differs, updateWaiting: true)
        let reconciled = publisher.presentation(year: 2032, format: "v2", online: updated.eventVersion(year: 2032, format: "v2", at: now),
                                                previous: earlier, at: now)
        XCTAssertFalse(try XCTUnwrap(reconciled).updateWaiting)
        XCTAssertNil(reconciled?.warningMessage)
        // #222: the server compares no PDF for this year any more, so nothing is awaited from it.
        let ended = SchoolEventsSourcePresentation(message: "照合なし", warningMessage: nil, lastSuccessfulMessage: nil,
            lastSuccessAt: nil, receivedAt: nil, sourceLink: .ended)
        let afterEnd = waitingPublisher.presentation(year: 2032, format: "v2", online: nil, previous: ended, at: now)
        XCTAssertEqual(afterEnd?.comparisonEnded, true)
        XCTAssertEqual(afterEnd?.updateWaiting, false)
        let known = SchoolEventsSourcePresentation(message: "一致", warningMessage: nil, lastSuccessfulMessage: nil,
            lastSuccessAt: nil, receivedAt: nil, sourceLink: .address("https://www.kagawa-nct.ac.jp/fictional/2032.pdf"))
        XCTAssertEqual(waitingPublisher.presentation(year: 2032, format: "v2", online: nil, previous: known, at: now)?
            .officialSourceURL?.lastPathComponent, "2032.pdf")
        XCTAssertNil(waitingPublisher.presentation(year: 2032, format: "v2", online: nil, previous: nil, at: now)?.officialSourceURL)
    }

    private func node(_ id: String, _ type: String, _ attributes: [String: Any]) -> [String: Any] {
        ["id": id, "type": type, "attributes": attributes]
    }
    private func node(_ id: String, _ attributes: [String: Any]) -> [String: Any] {
        node(id, "status_page_resource", attributes)
    }
    private func resource(_ id: String, status: String = "operational") -> [String: Any] {
        node(id, ["resource_type": "Monitor", "status": status, "availability": 0.999806,
                  "public_name": "架空サービス", "status_history": []])
    }
    private func reference(_ id: String, _ type: String = "status_page_resource") -> [String: String] { ["id": id, "type": type] }
    private func payload(_ nodes: [[String: Any]], references: [[String: String]]? = nil,
                         reports: [[String: String]] = [], page: String = "267223") throws -> Data {
        try JSONSerialization.data(withJSONObject: [
            "data": ["id": page, "type": "status_page", "attributes": ["aggregate_state": "downtime"],
                     "relationships": ["resources": ["data": references ?? [reference("9028864"), reference("9028865")]],
                                       "status_reports": ["data": reports]]],
            "included": nodes
        ])
    }

    func testUsesLinkedIDsAndIgnoresUnrelatedOutageAndNames() throws {
        let data = try payload([resource("unrelated", status: "downtime"), resource("9028865"), resource("9028864")])
        let value = try ServiceStatusSnapshot.decode(data)
        XCTAssertEqual(value.resources.count, 2)
        XCTAssertEqual(value.resources[.api]?.state, .operational)
        XCTAssertEqual(value.resources[.authentication]?.state, .operational)
        XCTAssertEqual(value.resources[.api]?.availability, 0.999806)
    }

    func testUnlinkedMissingDuplicateWrongTypeAndUnknownStateNeverBecomeHealthy() throws {
        let api = resource("9028864")
        let cases: [(Data, ServiceStatusSnapshot.State?)] = [
            (try payload([api], references: []), nil),
            (try payload([]), nil),
            (try payload([api, api]), nil),
            (try payload([api], references: [reference("9028864"), reference("9028864")]), nil),
            (try payload([node("9028864", "status_page_section", ["status": "operational"])]), nil),
            (try payload([resource("9028864", status: "new_unknown_state")]), .unknown),
            (try payload([resource("9028864", status: "recovered")]), .unknown)
        ]
        for (data, expected) in cases {
            let value = try ServiceStatusSnapshot.decode(data)
            XCTAssertEqual(value.resources[.api]?.state, expected)
            var cache = ServiceStatusCache()
            cache.accept(value, etag: nil, at: now)
            XCTAssertEqual(cache.presentation(for: .api, at: now).tone, .unknown)
        }
    }

    func testHistoryKeepsUnmonitoredRecoveryAndUnknownDaysWithoutInventingDates() throws {
        let history: [[String: Any]] = [
            ["day": "2032-04-03", "status": "recovered", "downtime_duration": 360.5],
            ["day": "2032-04-01", "status": "not_monitored"],
            ["day": "2032-04-02", "status": "unexpected"],
            ["day": "2032-02-31", "status": "operational"],
            ["day": "2032-04-04", "status": "operational"],
            ["day": "2032-04-04", "status": "downtime"]
        ]
        let data = try payload([node("9028864", ["resource_type": "Monitor", "status": "operational",
                                               "status_history": history, "availability": 99.95])])
        let value = try XCTUnwrap(try ServiceStatusSnapshot.decode(data).resources[.api])
        XCTAssertEqual(value.history.map(\.id), ["2032-04-01", "2032-04-02", "2032-04-03", "2032-04-04"])
        XCTAssertEqual(value.history.map(\.state), [.not_monitored, .unknown, .recovered, .unknown])
        XCTAssertEqual(value.history[2].downtime, 360.5)
        XCTAssertNil(value.availability, "Do not guess whether an invalid fraction means a percentage")
    }

    func testResolvedIncidentWithNullEndAndUnsortedUpdatesUsesRelationships() throws {
        func affected(_ id: String, _ status: String) -> [[String: String]] { [["status_page_resource_id": id, "status": status]] }
        var report = node("report", "status_report", ["title": "架空サービス is down", "ends_at": NSNull(),
            "aggregate_state": "resolved", "starts_at": "2032-04-01T00:00:00.000Z",
            "affected_resources": affected("9028864", "resolved")])
        report["relationships"] = ["status_updates": ["data": [reference("down", "status_update"), reference("up", "status_update")]]]
        let down = node("down", "status_update", ["message": "架空サービス停止", "published_at": "2032-04-01T00:00:00Z",
                                                   "affected_resources": affected("9028864", "downtime")])
        let up = node("up", "status_update", ["message": "架空サービス復旧", "published_at": "2032-04-01T00:06:00.000Z",
                                               "affected_resources": affected("9028864", "resolved")])
        let unrelated = node("unrelated", "status_report", ["title": "別の架空サービス停止", "affected_resources": affected("other", "downtime")])
        let data = try payload([resource("9028864"), resource("9028865"), report, down, up, unrelated],
                               reports: [reference("report", "status_report"), reference("unrelated", "status_report")])
        let value = try ServiceStatusSnapshot.decode(data)
        let incident = try XCTUnwrap(value.resources[.api]?.incidents.first)
        XCTAssertEqual(value.resources[.api]?.incidents.count, 1)
        XCTAssertTrue(incident.resolved)
        XCTAssertEqual(incident.updates.map(\.id), ["up", "down"])
        XCTAssertTrue(try XCTUnwrap(value.resources[.authentication]).incidents.isEmpty)
        var ambiguous = report
        var attributes = try XCTUnwrap(ambiguous["attributes"] as? [String: Any])
        attributes["affected_resources"] = affected("9028864", "resolved") + affected("9028864", "downtime")
        ambiguous["attributes"] = attributes
        let conflicted = try ServiceStatusSnapshot.decode(payload([resource("9028864"), ambiguous],
            reports: [reference("report", "status_report")]))
        XCTAssertEqual(conflicted.resources[.api]?.incidents.first?.state, "unknown")
        XCTAssertFalse(try XCTUnwrap(conflicted.resources[.api]?.incidents.first).resolved)
    }

    func testLargePublicPageRetainsUniqueReferencesAndRejectsAmbiguity() throws {
        let updateType = "status_update"
        let reportType = "status_report"
        let affected = [["status_page_resource_id": "9028864", "status": "resolved"]]
        let reportCount = 160
        var reports = [[String: String]]()
        var nodes = [resource("9028864"), resource("9028865")]
        for index in 0..<reportCount {
            let id = "fictional-report-\(index)"
            let updateIDs = (0..<6).map { "\(id)-\($0)" }
            var report = node(id, reportType, ["title": "架空障害", "affected_resources": affected,
                                               "starts_at": "2032-04-01T00:00:00Z"])
            report["relationships"] = ["status_updates": ["data": updateIDs.map { reference($0, updateType) }]]
            reports.append(reference(id, reportType))
            nodes.append(report)
            for (number, updateID) in updateIDs.enumerated() {
                let update = node(updateID, updateType, ["message": "架空の経過",
                    "published_at": number == 5 ? "invalid" : "2032-04-01T00:00:00.123Z",
                    "affected_resources": affected])
                nodes.append(update)
                if index == 0 && number == 0 { nodes.append(update) }
                if index == 0 && number == 1 { nodes.append(node(updateID, ["status": "downtime"])) }
            }
        }
        let data = try payload(nodes, reports: reports)
        XCTAssertLessThan(data.count, ServiceStatusSnapshot.maximumBytes)
        let snapshot = try ServiceStatusSnapshot.decode(data)
        let incidents = try XCTUnwrap(snapshot.resources[.api]?.incidents)
        XCTAssertEqual(incidents.count, reportCount)
        XCTAssertEqual(incidents.first?.updates.map(\.id), (1...4).map { "fictional-report-0-\($0)" })
        XCTAssertTrue(incidents.dropFirst().allSatisfy { $0.updates.count == 5 })
        XCTAssertEqual(snapshot.resources[.authentication]?.incidents, [])
    }

    func testCacheFailureExpiryAndClockRollbackRetainEvidenceButNotCurrentNormal() throws {
        let snapshot = try ServiceStatusSnapshot.decode(payload([resource("9028864")]))
        var cache = ServiceStatusCache()
        XCTAssertThrowsError(try cache.revalidate(at: now))
        cache.accept(snapshot, etag: nil, at: now)
        XCTAssertThrowsError(try cache.revalidate(at: now), "An unsolicited 304 must not renew unvalidated evidence")
        cache.accept(snapshot, etag: "\"fictional\"", at: now)
        XCTAssertThrowsError(try cache.revalidate(responseETag: "\"different\"", at: now.addingTimeInterval(1)))
        XCTAssertEqual(cache.checkedAt, now)
        try cache.revalidate(responseETag: "W/\"fictional\"", at: now)
        XCTAssertEqual(cache.presentation(for: .api, at: now).tone, .good)
        for date in [now.addingTimeInterval(180), now.addingTimeInterval(-1)] {
            XCTAssertEqual(cache.presentation(for: .api, at: date).tone, .unknown)
        }
        cache.recordFailure()
        XCTAssertEqual(cache.snapshot, snapshot)
        XCTAssertEqual(cache.checkedAt, now)
        XCTAssertEqual(cache.presentation(for: .api, at: now).tone, .unknown)
        let later = now.addingTimeInterval(200)
        try cache.revalidate(at: later)
        XCTAssertEqual(cache.checkedAt, later)
        XCTAssertEqual(cache.presentation(for: .api, at: later).tone, .good)
        XCTAssertEqual(cache.presentation(for: .authentication, at: later).tone, .unknown)
    }

    func testMissingResourcesKeepTheirPreviousHistoryWithoutRevalidatingThem() throws {
        let original = try ServiceStatusSnapshot.decode(payload([resource("9028864"), resource("9028865")]))
        var cache = ServiceStatusCache()
        cache.accept(original, etag: "\"first\"", at: now)
        let partial = try ServiceStatusSnapshot.decode(payload([resource("9028865", status: "downtime")]))
        let later = now.addingTimeInterval(10)
        cache.accept(partial, etag: "\"partial\"", at: later)
        XCTAssertEqual(cache.presentation(for: .api, at: later).tone, .unknown)
        XCTAssertEqual(cache.presentation(for: .authentication, at: later).tone, .unavailable)
        XCTAssertEqual(cache.retained[.api]?.value, original.resources[.api])
        XCTAssertEqual(cache.retained[.api]?.checkedAt, now)
        try cache.revalidate(at: later.addingTimeInterval(10))
        XCTAssertEqual(cache.retained[.api]?.checkedAt, now)
        XCTAssertEqual(cache.retained[.authentication]?.checkedAt, later.addingTimeInterval(10))
        XCTAssertFalse(cache.hasCurrentResource(.api, at: later.addingTimeInterval(10)))
        let ambiguous = try ServiceStatusSnapshot.decode(payload([resource("9028864"), resource("9028864")]))
        cache.accept(ambiguous, etag: nil, at: later.addingTimeInterval(20))
        XCTAssertEqual(cache.retained[.api]?.value, original.resources[.api])
        XCTAssertEqual(cache.presentation(for: .api, at: later.addingTimeInterval(20)).tone, .unknown)
    }

    func testInvalidEnvelopeAndOversizedResponseAreRejected() throws {
        XCTAssertThrowsError(try ServiceStatusSnapshot.decode(Data("{}".utf8)))
        XCTAssertThrowsError(try ServiceStatusSnapshot.decode(payload([resource("9028864")], page: "another-page")))
        XCTAssertThrowsError(try ServiceStatusSnapshot.decode(Data(repeating: 32, count: ServiceStatusSnapshot.maximumBytes + 1)))
    }

    func testMonitorStalenessFieldAndPageMetadataAreNotProbeDates() throws {
        let value = try ServiceStatusSnapshot.decode(payload([node("9028864", ["resource_type": "Monitor", "status": "operational",
            "status_not_updated_since": "2032-04-01T00:00:00Z", "updated_at": "2032-04-01T00:00:00Z"])]))
        var cache = ServiceStatusCache()
        cache.accept(value, etag: nil, at: now)
        XCTAssertEqual(cache.checkedAt, now)
        XCTAssertEqual(cache.snapshot?.resources[.api]?.state, .operational)
    }

    func testAHistoryTapChoosesTheDayItLiesInOrTheNearestAcrossTheSpace() {
        // Two rows of three days, 14 by 20 points, with the spacing of the grid.
        let step = CGSize(width: 14 + ServiceStatusSnapshot.historySpacing.width, height: 20 + ServiceStatusSnapshot.historySpacing.height)
        let frames = (0..<6).map { index in
            (id: "day\(index)", frame: CGRect(x: CGFloat(index % 3) * step.width, y: CGFloat(index / 3) * step.height, width: 14, height: 20))
        }
        func day(_ x: CGFloat, _ y: CGFloat) -> String? { ServiceStatusSnapshot.historyDay(at: CGPoint(x: x, y: y), in: frames) }
        XCTAssertEqual(day(0, 0), "day0")
        XCTAssertEqual(day(13.9, 19.9), "day0")
        XCTAssertEqual(day(17.1, 10), "day1")
        XCTAssertEqual(day(24, 34), "day4")
        // Between two days across, and between two rows.
        XCTAssertEqual(day(15, 10), "day0")
        XCTAssertEqual(day(16, 10), "day1")
        XCTAssertEqual(day(7, 21), "day0")
        XCTAssertEqual(day(7, 23), "day3")
        // Every point between the days belongs to one of them, also where four meet.
        for x in stride(from: CGFloat(0), through: 48, by: 0.5) {
            for y in stride(from: CGFloat(0), through: 44, by: 0.5) { XCTAssertNotNil(day(x, y), "\(x), \(y)") }
        }
        // Beside the grid, below it, and where the last row has no day.
        XCTAssertNil(day(60, 10))
        XCTAssertNil(day(-10, 10))
        XCTAssertNil(day(7, 60))
        XCTAssertNil(ServiceStatusSnapshot.historyDay(at: CGPoint(x: 41, y: 34), in: Array(frames.dropLast())))
        XCTAssertNil(ServiceStatusSnapshot.historyDay(at: .zero, in: []))
    }

    func testPastDaysUsePastTenseAndAutomaticReportsArePlain() {
        XCTAssertEqual(ServiceStatusSnapshot.historyPresentation(.downtime).title, "停止あり")
        XCTAssertEqual(ServiceStatusSnapshot.historyPresentation(.downtime).tone, .unavailable)
        XCTAssertEqual(ServiceStatusSnapshot.historyPresentation(.degraded).title, "一部機能に影響あり")
        XCTAssertEqual(ServiceStatusSnapshot.historyPresentation(.maintenance).title, "メンテナンスあり")
        XCTAssertEqual(ServiceStatusSnapshot.historyPresentation(.operational).title, "正常稼働")
        XCTAssertEqual(ServiceStatusSnapshot.historyPresentation(.recovered).title, "障害から復旧")
        XCTAssertEqual(ServiceStatusSnapshot.historyPresentation(.recovered_degraded).title, "一部機能の障害から復旧")
        XCTAssertEqual(ServiceStatusSnapshot.historyPresentation(.not_monitored).title, "監視対象外")
        XCTAssertEqual(ServiceStatusSnapshot.historyPresentation(.unknown).title, "未確認")
        XCTAssertEqual(ServiceStatusSnapshot.incidentText("Takupoke API is down"), "サービス障害")
        XCTAssertEqual(ServiceStatusSnapshot.incidentText("Takupoke API went down."), "障害発生")
        XCTAssertEqual(ServiceStatusSnapshot.incidentText(" Takupoke API recovered.\n"), "復旧")
        XCTAssertEqual(ServiceStatusSnapshot.incidentText("架空の管理者による説明\nこれは is down"), "架空の管理者による説明\nこれは is down")
        XCTAssertEqual(ServiceStatusSnapshot.incidentText(" is down"), " is down")
        XCTAssertEqual(ServiceStatusSnapshot.incidentText("架空の点検を行いました。"), "架空の点検を行いました。")
    }
}
