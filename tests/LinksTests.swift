import Foundation
import XCTest
#if canImport(CryptoKit)
import CryptoKit
#elseif canImport(Crypto)
import Crypto
#endif
@testable import TakupokeParsing

final class LinksTests: XCTestCase {
    @MainActor private final class RevisionGate {
        let started = XCTestExpectation(description:"owned revision started")
        let cancelled = XCTestExpectation(description:"owned revision cancelled")
        var calls = 0
        var continuation: CheckedContinuation<MappingRevisionResult,Error>?
        func fetch() async throws -> MappingRevisionResult {
            calls += 1
            return try await withTaskCancellationHandler(operation:{
                try await withCheckedThrowingContinuation { continuation in
                    self.continuation = continuation; started.fulfill()
                }
            },onCancel:{ Task { @MainActor in self.cancelled.fulfill() } })
        }
        func complete(_ value:MappingRevisionResult) {
            continuation?.resume(returning:value); continuation = nil
        }
    }
    @MainActor private func waitForWaiters(_ count:Int,_ coordinator:DistributedRevisionCoordinator) async throws {
        for _ in 0..<1000 {
            if coordinator.pendingWaiterCount == count { return }
            await Task.yield()
        }
        XCTFail("revision callers did not enroll"); throw LinksError.unavailable
    }
    @MainActor func testRevisionWorkCoalescesForcedCallerAndCancelsOnlyItsOwnWait() async throws {
        let coordinator = DistributedRevisionCoordinator(), gate = RevisionGate()
        defer { coordinator.reset(); gate.complete(.unchanged) }
        let first = Task { try await coordinator.value(installed:"fictional-v1",force:false,fetch:gate.fetch) }
        await fulfillment(of:[gate.started],timeout:2)
        let second = Task { try await coordinator.value(installed:"fictional-v1",force:true,fetch:gate.fetch) }
        try await waitForWaiters(2,coordinator)
        first.cancel()
        switch await first.result { case .failure(let error): XCTAssertTrue(error is CancellationError); case .success: XCTFail("cancelled waiter succeeded") }
        XCTAssertEqual(coordinator.pendingWaiterCount,1); XCTAssertEqual(gate.calls,1)
        gate.complete(.available("fictional-v2"))
        let secondValue = try await second.value
        XCTAssertEqual(secondValue,.available("fictional-v2"))
        XCTAssertEqual(coordinator.pendingWaiterCount,0)
    }
    @MainActor func testCancellingTheLaterWaiterStillLetsTheFirstAcceptItsResponse() async throws {
        let coordinator = DistributedRevisionCoordinator(), gate = RevisionGate()
        defer { coordinator.reset(); gate.complete(.unchanged) }
        let first = Task { try await coordinator.value(installed: "fictional-v1", force: true, fetch: gate.fetch) }
        await fulfillment(of: [gate.started], timeout: 2)
        let later = Task { try await coordinator.value(installed: "fictional-v1", force: true, fetch: gate.fetch) }
        try await waitForWaiters(2, coordinator)
        later.cancel()
        do { _ = try await later.value; XCTFail("cancelled waiter succeeded") }
        catch is CancellationError {}
        XCTAssertEqual(coordinator.pendingWaiterCount, 1)
        XCTAssertEqual(gate.calls, 1)
        gate.complete(.unchanged)
        let firstValue = try await first.value
        XCTAssertEqual(firstValue, .unchanged)
    }
    @MainActor func testRevisionTTLForceFailureAndInstalledRevisionUseTheSameCoordinator() async throws {
        var time = 0.0, calls = 0
        let coordinator = DistributedRevisionCoordinator(minimumInterval:300,now:{ time })
        func request(_ installed:String?,_ force:Bool = false,_ fail:Bool = false) async throws -> MappingRevisionResult {
            try await coordinator.value(installed:installed,force:force) {
                calls += 1
                if fail { throw LinksError.unavailable }
                return .available("fictional-v2")
            }
        }
        let initial = try await request(nil)
        XCTAssertEqual(initial,.available("fictional-v2")); XCTAssertEqual(calls,1)
        time = 10; _ = try await request(nil); XCTAssertEqual(calls,1)
        _ = try await request(nil,true); XCTAssertEqual(calls,2)
        time = 309; _ = try await request(nil); XCTAssertEqual(calls,2)
        time = 310
        do { _ = try await request(nil,false,true); XCTFail("expired request failure was cached as success") } catch { XCTAssertTrue(error is LinksError) }
        _ = try await request(nil); XCTAssertEqual(calls,4)
        _ = try await request("fictional-v2"); XCTAssertEqual(calls,5)
        coordinator.reset(); _ = try await request("fictional-v2"); XCTAssertEqual(calls,6)
    }
    @MainActor func testLastRevisionWaiterCancellationCancelsOwnerAndCannotInstallLateSuccess() async throws {
        let coordinator = DistributedRevisionCoordinator(), gate = RevisionGate()
        defer { coordinator.reset(); gate.complete(.unchanged) }
        let request = Task { try await coordinator.value(installed:nil,force:false,fetch:gate.fetch) }
        await fulfillment(of:[gate.started],timeout:2)
        request.cancel()
        switch await request.result { case .failure(let error): XCTAssertTrue(error is CancellationError); case .success: XCTFail("cancelled waiter succeeded") }
        await fulfillment(of:[gate.cancelled],timeout:2)
        gate.complete(.available("fictional-stale"))
        let result = try await coordinator.value(installed:nil,force:false) { .available("fictional-fresh") }
        XCTAssertEqual(result,.available("fictional-fresh"))
    }
    @MainActor func testRevisionResetRejectsOldGenerationWhileNewOwnerCompletes() async throws {
        let coordinator = DistributedRevisionCoordinator(), old = RevisionGate(), current = RevisionGate()
        defer { coordinator.reset(); old.complete(.unchanged); current.complete(.unchanged) }
        let stale = Task { try await coordinator.value(installed:nil,force:false,fetch:old.fetch) }
        await fulfillment(of:[old.started],timeout:2)
        coordinator.reset()
        switch await stale.result { case .failure(let error): XCTAssertTrue(error is CancellationError); case .success: XCTFail("reset waiter succeeded") }
        let fresh = Task { try await coordinator.value(installed:nil,force:false,fetch:current.fetch) }
        await fulfillment(of:[current.started],timeout:2)
        old.complete(.available("fictional-old")); current.complete(.available("fictional-current"))
        let freshValue = try await fresh.value
        XCTAssertEqual(freshValue,.available("fictional-current"))
        let cached = try await coordinator.value(installed:nil,force:false) { XCTFail("current success was not cached"); return .unchanged }
        XCTAssertEqual(cached,.available("fictional-current"))
    }
    func testStableLinkRowInputsIncludeEveryRenderedValueAndActionOwner() {
        let owner = UUID()
        func item(_ href:String, adjustment: String? = nil) -> LinkItem {
            LinkItem(id:"fictional-row",categoryId:"fictional-category",label:"架空リンク",href:href,
                color:"sky",visible:true,sortOrder:0,recommended:false,recommendationOrder:0,searchAliases:[],searchTerms:"",
                adjustment: adjustment)
        }
        let original = item("https://example.invalid/first")
        func value(subtitle:String? = nil,ready:Bool = true,favorite:Bool = false,color:String = "sky",
                   override:Bool = false,actionOwner:UUID? = nil,link:LinkItem? = nil) -> LinkRowPresentation {
            LinkRowPresentation(item:link ?? original,subtitle:subtitle,preferencesReady:ready,favorite:favorite,
                color:color,hasColorOverride:override,actionOwner:actionOwner ?? owner)
        }
        XCTAssertEqual(value(),value())
        for changed in [value(subtitle:"架空カテゴリ"),value(ready:false),value(favorite:true),value(color:"blue"),
                        value(override:true),value(actionOwner:UUID()),value(link:item("https://example.invalid/second")),
                        value(link:item(original.href, adjustment: "syllabusDepartmentYear"))] {
            XCTAssertNotEqual(value(),changed)
        }
    }
    func testLateSearchTermsRemainMatchesWithExactPrefixAndSubstringPriority() throws {
        let terms = (0..<1001).map { "q\($0)" }.joined(separator: "|") + "|needle"
        let late = LinkItem(id: "fictional-late", categoryId: "fictional-category", label: "架空リンク",
            href: "https://example.invalid/late", color: "sky", visible: true, sortOrder: 0,
            recommended: false, recommendationOrder: 0, searchAliases: [], searchTerms: terms)
        _ = try LinksPayload.decode(JSONEncoder().encode(payload([late])))
        XCTAssertLessThanOrEqual(terms.count, 5000)
        let exact = LinkSearch.score(terms: terms, query: "needle")
        let prefix = LinkSearch.score(terms: terms, query: "need")
        let substring = LinkSearch.score(terms: terms, query: "eed")
        XCTAssertGreaterThanOrEqual(substring, 0)
        XCTAssertGreaterThan(exact, prefix)
        XCTAssertGreaterThan(prefix, substring)
        XCTAssertEqual(LinkSearch.score(terms: terms, query: "absent"), -1)
        let kana = (0..<334).map { "あ\($0)" }.joined(separator: "|") + "|finalmatch"
        XCTAssertGreaterThanOrEqual(LinkSearch.score(terms: kana, query: "finalmatch"), 0)
        XCTAssertGreaterThan(LinkSearch.score(terms: "needle|needless", query: "needle"),
                             LinkSearch.score(terms: "another|needle", query: "needle"))
    }

    func testPreparedSearchPreservesRankingOrderAndCurrentVisibilityAcrossQueries() throws {
        func link(_ id: String, terms: String, visible: Bool = true) -> LinkItem {
            LinkItem(id:id,categoryId:"fictional-category",label:"架空リンク",href:"https://example.invalid/" + id,
                color:"sky",visible:visible,sortOrder:0,recommended:false,recommendationOrder:0,searchAliases:[],searchTerms:terms)
        }
        let terms = (0..<350).map { "alias\($0)" }.joined(separator:"|")
        let items = [link("prefix",terms:"chugoku.example"),link("late",terms:terms + "|chugoku"),
                     link("kana",terms:"チューゴク"),link("exact",terms:"chugoku"),link("exact-next",terms:"chugoku"),
                     link("hidden-in-api",terms:"chugoku",visible:false),link("substring",terms:"archugokux")]
        let data = try JSONEncoder().encode(payload(items))
        let decoded = try LinksPayload.decode(data)
        let index = try LinkSearch.Index(categories:decoded.categories)
        let query = LinkSearch.normalize("ＣＨＵＧＯＫＵ")
        let all = try index.search(normalizedQuery:query,excluding:[])
        let expected = ["exact","exact-next","kana","late","prefix","substring"]
        XCTAssertEqual(all.map(\.id),expected)
        XCTAssertEqual(try index.search(normalizedQuery:query,excluding:["exact","late"]).map(\.id),
                       expected.filter { $0 != "exact" && $0 != "late" })
        XCTAssertEqual(try index.search(normalizedQuery:LinkSearch.normalize("alias349"),excluding:[]).map(\.id),["late"])
        XCTAssertTrue(try index.search(normalizedQuery:LinkSearch.normalize(" ！"),excluding:[]).isEmpty)
        let replacement = try LinkSearch.Index(categories:payload([link("new",terms:"chugoku")]).categories)
        XCTAssertEqual(try replacement.search(normalizedQuery:query,excluding:[]).map(\.id),["new"])
    }

    func testAllPrivateResourceCombinationsUseOneAppropriateAuthentication() {
        for mask in 0..<8 {
            let selection = AccountDataSelection(rawValue: mask)
            XCTAssertEqual(selection.permitsSchoolNetwork, mask == 1)
            XCTAssertEqual(selection.scope.contains("links.read"), mask & 1 != 0)
            XCTAssertEqual(selection.scope.contains("mapping.read"), mask & 6 != 0)
            XCTAssertTrue(selection.acceptsAssurance(acr: "urn:takunin:assurance:strict", amr: ["microsoft"]))
            XCTAssertEqual(selection.acceptsAssurance(acr: "urn:takunin:assurance:standard", amr: ["school_network"]), mask == 1)
            XCTAssertFalse(selection.acceptsAssurance(acr: "urn:takunin:assurance:standard", amr: ["microsoft"]))
        }
    }

    func testMappingIDTokenChecksClaimsClockAndRealSignatureSeparately() throws {
        let signer = P256.Signing.PrivateKey()
        let issuer = "https://auth.example.invalid", client = "fictional-client", nonce = "fictional-nonce"
        let now: TimeInterval = 10_000
        let base: [String: Any] = ["iss": issuer, "aud": client, "nonce": nonce, "sub": "fictional-subject",
                                  "acr": "urn:takunin:assurance:strict", "amr": ["microsoft"], "iat": now, "exp": now + 600]
        func encodeURL(_ value: Data) -> String {
            value.base64EncodedString().replacingOccurrences(of: "+", with: "-")
                .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        }
        func token(claims: [String: Any] = [:], header: [String: String] = [:],
                   key: P256.Signing.PrivateKey? = nil) throws -> String {
            let fields = ["alg": "ES256", "typ": "JWT", "kid": "fictional-key"].merging(header) { _, new in new }
            let input = try JSONSerialization.data(withJSONObject: fields)
            let payload = try JSONSerialization.data(withJSONObject: base.merging(claims) { _, new in new })
            let signing = encodeURL(input) + "." + encodeURL(payload)
            let signature = try (key ?? signer).signature(for: Data(signing.utf8))
            return signing + "." + encodeURL(signature.rawRepresentation)
        }
        func keys(_ key: P256.Signing.PublicKey? = nil, changes: [String: String] = [:]) throws -> Data {
            let raw = (key ?? signer.publicKey).x963Representation
            let value = ["kid": "fictional-key", "kty": "EC", "crv": "P-256", "alg": "ES256", "use": "sig",
                         "x": encodeURL(Data(raw[1..<33])), "y": encodeURL(Data(raw[33..<65]))]
            return try JSONSerialization.data(withJSONObject: ["keys": [value.merging(changes) { _, new in new }]])
        }
        func check(_ jwt: String) throws -> MappingIDTokenVerification {
            try MappingIDTokenVerification(jwt: jwt, issuer: issuer, clientID: client, nonce: nonce, selection: .all, now: now)
        }

        let verified = try check(token())
        try verified.verifySignature(using: keys())
        try check(token(claims: ["iat": now + 30])).verifySignature(using: keys())
        let invalidClaims: [[String: Any]] = [["iss": "https://other.example.invalid"], ["aud": "other"], ["nonce": "other"],
                                             ["sub": ""], ["exp": now], ["exp": now + 601], ["iat": now + 31],
                                             ["iat": now + 30, "exp": now + 30], ["amr": ["school_network"]]]
        for claims in invalidClaims {
            XCTAssertThrowsError(try check(token(claims: claims)))
        }
        for header in [["alg": "HS256"], ["typ": "other"], ["kid": ""]] {
            XCTAssertThrowsError(try check(token(header: header)))
        }
        XCTAssertThrowsError(try check("fictional.malformed"))
        for jwks in [Data("{}".utf8), Data("fictional".utf8), try keys(changes: ["kid": "other"]),
                     try keys(changes: ["x": "AA"]), try keys(P256.Signing.PrivateKey().publicKey)] {
            XCTAssertThrowsError(try verified.verifySignature(using: jwks))
        }
        let incorrectSignature = try check(token(key: P256.Signing.PrivateKey()))
        XCTAssertThrowsError(try incorrectSignature.verifySignature(using: keys()))
    }

    func testMappingAccessTokenCacheKeepsScopeAndExpirySeparate() {
        let now = Date(timeIntervalSince1970: 100)
        let cache = MappingAccessTokenCache(value: "fictional-token", scopes: ["links.read", "mapping.read"], expiresAt: now.addingTimeInterval(31))
        XCTAssertEqual(cache.usableToken(requiring: ["links.read"], now: now), "fictional-token")
        XCTAssertNil(cache.usableToken(requiring: ["links.read", "other.read"], now: now))
        XCTAssertNil(cache.usableToken(requiring: ["links.read"], now: now.addingTimeInterval(1)))
        XCTAssertNil(cache.usableToken(requiring: ["links.read"], now: now.addingTimeInterval(32)))
    }

    func testSyllabusAdjustmentPreservesTheDeliveredPathAndUnrelatedQuery() throws {
        let adjustment = "syllabusDepartmentYear"
        let originals = [
            item(href: "https://l.n624.jp/fictional/first%2Fpart?department_id=17&keep=a+%2f&year=2032&keep=b&%79ear=2031&department%5Fid=18&flag#fictional%20anchor",
                 label: "架空表示名A", adjustment: adjustment),
            item(href: "https://l.n624.jp/fictional/renamed-path",
                 label: "架空表示名B", adjustment: adjustment)
        ]
        XCTAssertEqual(originals[0].id, originals[1].id)
        for department in SyllabusLinkPolicy.departments {
            let result = try XCTUnwrap(SyllabusLinkPolicy.resolve(originals[0], departmentID: department.id, year: 2033))
            XCTAssertEqual(result.absoluteString,
                "https://l.n624.jp/fictional/first%2Fpart?keep=a+%2f&keep=b&flag&department_id=\(department.id)&year=2033#fictional%20anchor")
        }
        XCTAssertEqual(SyllabusLinkPolicy.resolve(originals[1], departmentID: "49", year: 2033)?.absoluteString,
                       "https://l.n624.jp/fictional/renamed-path?department_id=49&year=2033")
    }

    func testSyllabusAdjustmentLeavesUnrecognizedOrIneligibleLinksUnchanged() {
        let href = "https://l.n624.jp/fictional/standard?year=2030&ref=fictional"
        for marker in [nil, "fictionalFutureAction", "SyllabusDepartmentYear"] {
            let link = item(id: "fictional-syllabus", href: href, label: "架空シラバス", adjustment: marker)
            XCTAssertEqual(SyllabusLinkPolicy.resolve(link, departmentID: "49", year: 2033), link.url)
        }
        let recognized = item(href: href, adjustment: "syllabusDepartmentYear")
        for (department, year) in [("", 2033), ("unknown", 2033), ("49", 1899), ("49", 10000)] {
            XCTAssertEqual(SyllabusLinkPolicy.resolve(recognized, departmentID: department, year: year), recognized.url)
        }
        let ineligible = [
            "http://l.n624.jp/fictional", "https://example.invalid/fictional",
            "https://l.n624.jp.example.invalid/fictional", "https://L.n624.jp/fictional",
            "https://%6C.n624.jp/fictional", "https://l.n624.jp:443/fictional",
            "https://l.n624.jp:/fictional", "https://user:password@l.n624.jp/fictional",
            "https://l.n624.jp:443?ref=fictional", "https://l.n624.jp:#fictional",
            "https://l.n624.jp@other.example.invalid?ref=fictional", "https://l.n624.jp.#fictional"
        ]
        for href in ineligible {
            let link = item(href: href, adjustment: "syllabusDepartmentYear")
            XCTAssertNotNil(link.url)
            XCTAssertEqual(SyllabusLinkPolicy.resolve(link, departmentID: "49", year: 2033), link.url)
        }
    }

    func testSyllabusAdjustmentAcceptsTheExactAuthorityWithAnEmptyPath() {
        let authority = "https://l.n624.jp"
        let parameters = "department_id=49&year=2033"
        let examples = [
            ("", "?" + parameters),
            ("/", "/?" + parameters),
            ("?ref=fictional", "?ref=fictional&" + parameters),
            ("#fictional", "?" + parameters + "#fictional"),
            ("?year=2032&ref=fictional#anchor", "?ref=fictional&" + parameters + "#anchor")
        ]
        for (suffix, expected) in examples {
            let link = item(href: authority + suffix, adjustment: "syllabusDepartmentYear")
            XCTAssertEqual(SyllabusLinkPolicy.resolve(link, departmentID: "49", year: 2033)?.absoluteString,
                           authority + expected)
        }
    }

    func testSyllabusAdjustmentCanBeAddedToLegacyCacheWithoutChangingLinkPreferences() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let suite = "fictional-links-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = try LinksStore(root: root)
        let preferences = LinkPreferences(favoriteIDs: ["fictional-syllabus"], hiddenIDs: ["fictional-other"],
                                          colorOverrides: ["fictional-syllabus": "green"])
        try LinkPreferencesStore(defaults: defaults).save(preferences)
        let legacy = item(id: "fictional-syllabus", href: "https://l.n624.jp/fictional/old")
        let other = item(id: "fictional-other", href: "https://l.n624.jp/fictional/other")
        try store.save(SavedLinks(payload: payload([legacy, other]), apiETag: tag,
                                  checkedAt: Date(timeIntervalSince1970: 1)))

        let oldBytes = try Data(contentsOf: store.file)
        XCTAssertFalse(String(decoding: oldBytes, as: UTF8.self).contains("\"adjustment\""))
        let oldCache = try XCTUnwrap(LinksStore(root: root).load())
        let oldLink = try XCTUnwrap(oldCache.payload.categories.first?.buttons.first)
        XCTAssertEqual(SyllabusLinkPolicy.resolve(oldLink, departmentID: "49", year: 2033), legacy.url)
        XCTAssertEqual(try Data(contentsOf: store.file), oldBytes)

        let current = item(id: legacy.id, href: "https://l.n624.jp/fictional/current", label: "架空更新名",
                           adjustment: "syllabusDepartmentYear")
        let delivered = try JSONEncoder().encode(payload([current, other]))
        let updated = try LinksResponse.decode(status: 200, data: delivered, receivedETag: "\"fictional-updated\"",
                                               saved: oldCache, checkedAt: Date(timeIntervalSince1970: 2))
        try store.save(updated)
        let restored = try XCTUnwrap(LinksStore(root: root).load())
        let buttons = try XCTUnwrap(restored.payload.categories.first?.buttons)
        XCTAssertEqual(buttons, [current, other])
        XCTAssertEqual(try LinkPreferencesStore(defaults: defaults).load(), preferences)
        for department in ["49", "50"] {
            XCTAssertEqual(SyllabusLinkPolicy.resolve(buttons[0], departmentID: department, year: 2033)?.absoluteString,
                           "https://l.n624.jp/fictional/current?department_id=\(department)&year=2033")
        }
        XCTAssertEqual(try store.load(), restored)
        XCTAssertEqual(try LinkPreferencesStore(defaults: defaults).load(), preferences)
    }

    private let tag = "W/\"fictional-links-etag\""

    func testLinkOpeningModeUsesHTTPSOnlyAndKeepsOverrideTemporary() throws {
        let web = try XCTUnwrap(URL(string: "https://example.invalid/path"))
        let app = try XCTUnwrap(URL(string: "jrshikoku://fictional"))
        XCTAssertEqual(LinkOpeningMode.external.destination(for: web), .external)
        XCTAssertEqual(LinkOpeningMode.external.destination(for: web, opposite: true), .inApp)
        XCTAssertEqual(LinkOpeningMode.external.destination(for: web), .external)
        XCTAssertEqual(LinkOpeningMode.inApp.destination(for: web), .inApp)
        XCTAssertEqual(LinkOpeningMode.inApp.destination(for: web, opposite: true), .external)
        XCTAssertEqual(LinkOpeningMode.inApp.destination(for: app, opposite: true), .external)
        XCTAssertEqual(LinkOpeningMode.inApp.destination(for: app), .external)
    }

    private func item(id: String = "fictional-link", href: String = "https://example.invalid/path",
                      visible: Bool = true, label: String = "架空リンクA", sortOrder: Int = 1,
                      recommended: Bool = false, recommendationOrder: Int = 0, color: String = "sky",
                      adjustment: String? = nil) -> LinkItem {
        LinkItem(id: id, categoryId: "fictional-category", label: label, href: href,
                 color: color, visible: visible, sortOrder: sortOrder, recommended: recommended,
                 recommendationOrder: recommendationOrder, searchAliases: ["架空別名A"], searchTerms: "かくうりんく|fictional",
                 adjustment: adjustment)
    }

    func testRecommendationsRespectVisibilityAndAstroOrdering() throws {
        let links = payload([
            item(id: "later", recommended: true, recommendationOrder: 20),
            item(id: "name-second", label: "架空リンクい", sortOrder: 20, recommended: true, recommendationOrder: 10),
            item(id: "name-first", label: "架空リンクあ", sortOrder: 20, recommended: true, recommendationOrder: 10),
            item(id: "first", sortOrder: 90, recommended: true, recommendationOrder: 0),
            item(id: "sort-first", sortOrder: 10, recommended: true, recommendationOrder: 10),
            item(id: "hidden-by-user", recommended: true),
            item(id: "hidden-by-api", visible: false, recommended: true),
            item(id: "not-recommended")
        ])
        let decoded = try LinksPayload.decode(JSONEncoder().encode(links))
        XCTAssertEqual(decoded.recommendations(hiddenIDs: ["hidden-by-user"]).map(\.id),
                       ["first", "sort-first", "name-first", "name-second", "later"])
        XCTAssertTrue(decoded.recommendations(hiddenIDs: Set(links.categories[0].buttons.map(\.id))).isEmpty)
    }

    private func payload(_ items: [LinkItem], version: String = "v1") -> LinksPayload {
        LinksPayload(version: version, linksVersion: "sha256-" + String(repeating: "a", count: 64),
                     categories: [LinkCategory(id: "fictional-category", label: "架空カテゴリA",
                                               sortOrder: 1, buttons: items)])
    }

    func testValidatesResponseBeforeAdoptingIt() throws {
        let valid = payload([item(), item(id: "fictional-hidden", visible: false)])
        XCTAssertEqual(try LinksPayload.decode(JSONEncoder().encode(valid)), valid)
        XCTAssertThrowsError(try LinksPayload.decode(JSONEncoder().encode(payload([item()], version: "v2"))))
        XCTAssertThrowsError(try LinksPayload.decode(JSONEncoder().encode(payload([item(), item()]))))
        XCTAssertThrowsError(try LinksPayload.decode(JSONEncoder().encode(payload([item(href: "http://example.invalid")]))))
        XCTAssertThrowsError(try LinksPayload.decode(JSONEncoder().encode(payload([item(href: "https://user:pass@example.invalid")]))))
        XCTAssertEqual(try LinksPayload.decode(JSONEncoder().encode(payload([item(href: "jrshikoku://open")]))).categories.count, 1)
    }

    func testWeakETagComparisonPreservesOpaqueEmbeddedMarker() throws {
        let saved = SavedLinks(payload:payload([item()]),apiETag:"\"abcW/def\"",checkedAt:Date())
        XCTAssertThrowsError(try LinksResponse.decode(status:304,data:Data(),receivedETag:"\"abcdef\"",saved:saved))
        XCTAssertNoThrow(try LinksResponse.decode(status:304,data:Data(),receivedETag:"W/\"abcW/def\"",saved:saved))
    }
    func test200304AndFailureKeepPreviousResult() throws {
        let first = try LinksResponse.decode(status: 200, data: JSONEncoder().encode(payload([item()])),
                                             receivedETag: tag, saved: nil, checkedAt: Date(timeIntervalSince1970: 1))
        let unchanged = try LinksResponse.decode(status: 304, data: Data(), receivedETag: tag,
                                                 saved: first, checkedAt: Date(timeIntervalSince1970: 2))
        XCTAssertEqual(unchanged.payload, first.payload)
        XCTAssertEqual(unchanged.checkedAt, Date(timeIntervalSince1970: 2))
        XCTAssertThrowsError(try LinksResponse.decode(status: 304, data: Data(), receivedETag: tag, saved: nil))
        XCTAssertThrowsError(try LinksResponse.decode(status: 304, data: Data("x".utf8), receivedETag: tag, saved: first))
        XCTAssertThrowsError(try LinksResponse.decode(status: 304, data: Data(), receivedETag: "W/\"other\"", saved: first))
        XCTAssertThrowsError(try LinksResponse.decode(status: 503, data: Data(), receivedETag: tag, saved: first))
    }

    func testCacheReplacementOnlyAfterValidSave() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try LinksStore(root: root)
        let original = SavedLinks(payload: payload([item()]), apiETag: tag, checkedAt: Date(timeIntervalSince1970: 1))
        try store.save(original)
        XCTAssertThrowsError(try store.save(SavedLinks(payload: payload([item()], version: "v2"),
                                                        apiETag: tag, checkedAt: Date())))
        XCTAssertEqual(try store.load(), original)
    }

    func testUnknownLinkColorUsesTheStandardColorAndKeepsTheExactPublishedValue() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try LinksStore(root: root)
        let original = SavedLinks(payload: payload([item()]), apiETag: tag, checkedAt: Date(timeIntervalSince1970: 1))
        try store.save(original)
        let etag = "\"fictional-new-edition\""
        let checked = Date(timeIntervalSince1970: 2)
        let rawColor = "fictional-future-color"
        let published = payload([item(), item(id: "fictional-future", color: rawColor)])
        let adopted = try LinksResponse.decode(status: 200, data: JSONEncoder().encode(published),
            receivedETag: etag, saved: original, checkedAt: checked)
        try store.save(adopted)
        let restored = try XCTUnwrap(LinksStore(root: root).load())
        XCTAssertEqual(restored, adopted)
        let buttons = try XCTUnwrap(restored.payload.categories.first?.buttons)
        XCTAssertEqual(buttons.map(\.id), ["fictional-link", "fictional-future"])
        XCTAssertEqual(buttons.map(\.color), ["sky", rawColor])
        XCTAssertEqual(buttons.map(\.displayColor), ["sky", "gray"])
        let checkedAgain = try LinksResponse.decode(status: 304, data: Data(), receivedETag: etag, saved: restored)
        XCTAssertEqual(checkedAgain.payload, published)

        let invalidURL = payload([item(href: "http://example.invalid", color: rawColor)])
        let blank = payload([item(color: " \n")])
        for rejected in [invalidURL, blank] {
            XCTAssertThrowsError(try store.save(SavedLinks(payload: rejected, apiETag: etag, checkedAt: checked)))
            XCTAssertEqual(try store.load(), adopted)
        }
    }

    func testAcceptedLinkResponseWithUnescapedSlashesSurvivesReload() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try LinksStore(root: root)
        let items = (0..<550).map { index in
            LinkItem(id: "fictional-\(index)", categoryId: "fictional-category", label: "架空リンク",
                     href: "https://example.invalid/path", color: "sky", visible: true, sortOrder: index,
                     recommended: false, recommendationOrder: 0, searchAliases: [],
                     searchTerms: "架空検索|" + String(repeating: "a/", count: 2_450))
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .withoutEscapingSlashes
        let body = try encoder.encode(payload(items))
        XCTAssertLessThanOrEqual(body.count, LinksPayload.maximumBytes)
        let accepted = try LinksResponse.decode(status: 200, data: body, receivedETag: tag, saved: nil)

        try store.save(accepted)
        XCTAssertEqual(try store.load(), accepted)
    }

    func testPreferencesFollowIDAndRetainMissingItems() throws {
        let suite = "links-tests-\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = LinkPreferencesStore(defaults: defaults)
        XCTAssertEqual(try store.load(), LinkPreferences())
        let storedKey = "linkPreferences.v1"
        let unexpected = ["favoriteIDs": ["fictional-saved-favorite"]]
        defaults.set(unexpected, forKey: storedKey)
        XCTAssertThrowsError(try store.load())
        XCTAssertEqual(defaults.dictionary(forKey: storedKey) as? [String: [String]], unexpected)
        defaults.removeObject(forKey: storedKey)
        var value = LinkPreferences()
        value.favoriteIDs.insert("fictional-link")
        value.hiddenIDs.insert("temporarily-absent")
        value.colorOverrides["fictional-link"] = "teal"
        try store.save(value)
        XCTAssertEqual(try store.load(), value)
        XCTAssertEqual(try store.load().favoriteIDs, ["fictional-link"])
        value.colorOverrides["fictional-link"] = "not-a-color"
        XCTAssertThrowsError(try store.save(value))
        XCTAssertEqual(try store.load().colorOverrides["fictional-link"], "teal")
    }

    func testDamagedLinkPreferencesRestoreEachReadableValueAndKeepTheOriginal() throws {
        let suite = "link-partial-" + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = LinkPreferencesStore(defaults: defaults)
        let key = "linkPreferences.v1"
        let damaged = Data(#"{"favoriteIDs":["fictional-a",1],"hiddenIDs":["fictional-b"],"colorOverrides":{"fictional-c":"blue","fictional-d":false,"fictional-e":"future-color"}}"#.utf8)
        defaults.set(damaged, forKey: key)
        XCTAssertThrowsError(try store.save(LinkPreferences()))
        let recovered = try XCTUnwrap(store.recoverReadableValues())
        XCTAssertEqual(recovered.favoriteIDs, ["fictional-a"])
        XCTAssertEqual(recovered.hiddenIDs, ["fictional-b"])
        XCTAssertEqual(recovered.colorOverrides, ["fictional-c": "blue", "fictional-e": "future-color"])
        XCTAssertEqual(try store.load(), recovered)
        let archive = try XCTUnwrap(defaults.dictionaryRepresentation().keys.first { $0.hasPrefix(key + ".retained.") })
        XCTAssertEqual(defaults.data(forKey: archive), damaged)
        XCTAssertNil(try store.recoverReadableValues())
        let unknown = Data(#"{"version":2,"favoriteIDs":["fictional-f"]}"#.utf8)
        defaults.set(unknown, forKey: key)
        XCTAssertThrowsError(try store.recoverReadableValues())
        XCTAssertEqual(defaults.data(forKey: key), unknown)
    }

    func testSearchMatchesKanaRomajiAndRanking() {
        XCTAssertEqual(LinkSearch.normalize("ｶﾀｶﾅ！"), "かたかな")
        XCTAssertEqual(LinkSearch.romaji("しゃっくり"), "shakkuri")
        XCTAssertGreaterThanOrEqual(LinkSearch.score(terms: "しら|しらばす", query: "sira"), 0)
        XCTAssertGreaterThan(LinkSearch.score(terms: "かくう|かくうりんく", query: "かくう"),
                             LinkSearch.score(terms: "かくうりんく", query: "かくう"))
        for term in ["ちゅうごく","チュウゴク","ﾁｭｳｺﾞｸ"] {
            XCTAssertGreaterThanOrEqual(LinkSearch.score(terms:term,query:"chugoku"),0)
            XCTAssertGreaterThanOrEqual(LinkSearch.score(terms:term,query:"chuugoku"),0)
        }
        XCTAssertGreaterThanOrEqual(LinkSearch.score(terms:"ＡＢＣ",query:"abc"),0)
        XCTAssertEqual(LinkSearch.score(terms: "かくうりんく", query: "unrelated"), -1)
    }
}
