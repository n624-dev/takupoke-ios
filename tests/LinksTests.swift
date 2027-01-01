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
        func item(_ href:String) -> LinkItem {
            LinkItem(id:"fictional-row",categoryId:"fictional-category",label:"架空リンク",href:href,
                color:"sky",visible:true,sortOrder:0,recommended:false,recommendationOrder:0,searchAliases:[],searchTerms:"")
        }
        let original = item("https://example.invalid/first")
        func value(subtitle:String? = nil,ready:Bool = true,favorite:Bool = false,color:String = "sky",
                   override:Bool = false,actionOwner:UUID? = nil,link:LinkItem? = nil) -> LinkRowPresentation {
            LinkRowPresentation(item:link ?? original,subtitle:subtitle,preferencesReady:ready,favorite:favorite,
                color:color,hasColorOverride:override,actionOwner:actionOwner ?? owner)
        }
        XCTAssertEqual(value(),value())
        for changed in [value(subtitle:"架空カテゴリ"),value(ready:false),value(favorite:true),value(color:"blue"),
                        value(override:true),value(actionOwner:UUID()),value(link:item("https://example.invalid/second"))] {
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
            try MappingIDTokenVerification(jwt: jwt, issuer: issuer, clientID: client, nonce: nonce, now: now)
        }

        let verified = try check(token())
        try verified.verifySignature(using: keys())
        try check(token(claims: ["iat": now + 30])).verifySignature(using: keys())
        let invalidClaims: [[String: Any]] = [["iss": "https://other.example.invalid"], ["aud": "other"], ["nonce": "other"],
                                             ["sub": ""], ["exp": now], ["exp": now + 601], ["iat": now + 31],
                                             ["iat": now + 30, "exp": now + 30], ["amr": ["school_network"]],
                                             ["acr": "urn:takunin:assurance:standard", "amr": ["school_network"]]]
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

    func testSyllabusDepartmentAddsDepartmentToDistributedLinkByID() throws {
        // Fictional short paths only (#232): the real ones are never written in source or tests.
        func link(_ id: String, _ href: String, label: String = "架空シラバス") -> LinkItem {
            LinkItem(id: id, categoryId: "fictional-category", label: label, href: href, color: "sky", visible: true,
                sortOrder: 0, recommended: false, recommendationOrder: 0, searchAliases: [], searchTerms: "")
        }
        func resolve(_ item: LinkItem, department: String = "49", year: Int = 2033) -> String {
            SyllabusLinkPolicy.resolve(item: item, original: try! XCTUnwrap(item.url),
                                       departmentID: department, year: year).absoluteString
        }
        let syllabus = link(SyllabusLinkPolicy.linkID, "https://l.n624.jp/fictional-syllabus?keep=1&year=1999&department_id=1")
        for department in SyllabusLinkPolicy.departments {
            XCTAssertEqual(resolve(syllabus, department: department.id),
                           "https://l.n624.jp/fictional-syllabus?keep=1&department_id=\(department.id)&year=2033")
        }
        // The title is not used to find the link: a renamed link still resolves, and a new short path is followed.
        XCTAssertEqual(resolve(link(SyllabusLinkPolicy.linkID, "https://l.n624.jp/fictional-renewed", label: "改名した架空リンク")),
                       "https://l.n624.jp/fictional-renewed?department_id=49&year=2033")
        // Unknown department, out-of-range year, or another link with the same title: open as delivered.
        for department in ["", "unknown"] { XCTAssertEqual(resolve(syllabus, department: department), syllabus.href) }
        XCTAssertEqual(resolve(syllabus, year: 1899), syllabus.href)
        let sameTitle = link("fictional-other", "https://l.n624.jp/fictional-other", label: "高専Webシラバス")
        XCTAssertEqual(resolve(sameTitle), sameTitle.href)
        // Only an https short link without credentials, port or fragment gets the department.
        for href in ["http://l.n624.jp/fictional-syllabus", "https://example.invalid/fictional-syllabus",
                     "https://user:secret@l.n624.jp/fictional-syllabus", "https://l.n624.jp:8443/fictional-syllabus",
                     "https://l.n624.jp/fictional-syllabus#part", "https://l.n624.jp/", "https://L.N624.JP.example.invalid/x"] {
            XCTAssertEqual(resolve(link(SyllabusLinkPolicy.linkID, href)), href, href)
        }
    }

    func testSyllabusAdjustmentFollowsTheDistributedFieldAndOlderListsUseTheID() throws {
        func opened(_ id: String, _ adjustment: String?) throws -> String {
            let field = adjustment.map { #","adjustment":"\#($0)""# } ?? ""
            let list = Data(#"""
                {"version":"v2","access":"public","linksVersion":"sha256-\#(String(repeating: "a", count: 64))","categories":[
                {"id":"fictional-category","label":"架空カテゴリA","sortOrder":1,"buttons":[{"id":"\#(id)",
                "categoryId":"fictional-category","label":"架空リンクA","href":"https://l.n624.jp/fictional-link","color":"sky",
                "visible":true,"sortOrder":1,"recommended":false,"recommendationOrder":0,"searchAliases":[],"searchTerms":"架空"\#(field)}]}]}
                """#.utf8)
            let received = SavedLinks(payload: try LinksPayload.decode(list), apiETag: tag, checkedAt: Date(timeIntervalSince1970: 1))
            // The field also survives being saved.
            let saved = try JSONDecoder().decode(SavedLinks.self, from: JSONEncoder().encode(received))
            XCTAssertEqual(saved, received)
            let item = saved.payload.categories[0].buttons[0]
            XCTAssertEqual(item.adjustment, adjustment)
            return SyllabusLinkPolicy.resolve(item: item, original: try XCTUnwrap(item.url), departmentID: "49", year: 2033).absoluteString
        }
        let delivered = "https://l.n624.jp/fictional-link", adjusted = delivered + "?department_id=49&year=2033"
        XCTAssertEqual(try opened("fictional-renewed-id", "syllabusDepartmentYear"), adjusted)
        XCTAssertEqual(try opened(SyllabusLinkPolicy.linkID, "syllabusDepartmentYear"), adjusted)
        XCTAssertEqual(try opened(SyllabusLinkPolicy.linkID, nil), adjusted)
        // Another link on the same host, and a value this version does not know, open as delivered.
        XCTAssertEqual(try opened("fictional-other", nil), delivered)
        for id in ["fictional-other", SyllabusLinkPolicy.linkID] {
            XCTAssertEqual(try opened(id, "fictionalUnknown"), delivered)
        }
    }

    func testSourceHasNoRealShortLinkPaths() throws {
        // #232: short paths come only from the authenticated links data. Paths in the repository
        // must be fictional, so a real path cannot be learned from the public source.
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let pattern = try NSRegularExpression(pattern: #"l\.n624\.jp/(?!fictional-)[A-Za-z0-9_-]"#, options: [.caseInsensitive])
        var found: [String] = []
        for folder in ["Takupoke", "tests", "docs", "tools", "TakupokeWidget"] {
            guard let files = FileManager.default.enumerator(at: root.appendingPathComponent(folder), includingPropertiesForKeys: nil) else { continue }
            for case let file as URL in files where ["swift", "md", "py", "json", "plist", "xcstrings"].contains(file.pathExtension) {
                guard let text = try? String(contentsOf: file, encoding: .utf8) else { continue }
                if pattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil { found.append(file.lastPathComponent) }
            }
        }
        XCTAssertEqual(found, [])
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
                      recommended: Bool = false, recommendationOrder: Int = 0, color: String = "sky") -> LinkItem {
        LinkItem(id: id, categoryId: "fictional-category", label: label, href: href,
                 color: color, visible: visible, sortOrder: sortOrder, recommended: recommended,
                 recommendationOrder: recommendationOrder, searchAliases: ["架空別名A"], searchTerms: "かくうりんく|fictional")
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
        XCTAssertEqual(LinksPayload.recommendations(in: decoded.categories, hiddenIDs: ["hidden-by-user"]).map(\.id),
                       ["first", "sort-first", "name-first", "name-second", "later"])
        XCTAssertTrue(LinksPayload.recommendations(in: decoded.categories, hiddenIDs: Set(links.categories[0].buttons.map(\.id))).isEmpty)
    }

    private func payload(_ items: [LinkItem], version: String = "v2", access: LinkAccess? = .everyone) -> LinksPayload {
        LinksPayload(version: version, access: access, linksVersion: "sha256-" + String(repeating: "a", count: 64),
                     categories: [LinkCategory(id: "fictional-category", label: "架空カテゴリA",
                                               sortOrder: 1, buttons: items)])
    }

    func testValidatesResponseBeforeAdoptingIt() throws {
        let valid = payload([item(), item(id: "fictional-hidden", visible: false)])
        XCTAssertEqual(try LinksPayload.decode(JSONEncoder().encode(valid)), valid)
        XCTAssertThrowsError(try LinksPayload.decode(JSONEncoder().encode(payload([item()], version: "v1"))))
        XCTAssertThrowsError(try LinksPayload.decode(JSONEncoder().encode(payload([item()], access: nil))))
        XCTAssertNoThrow(try LinksPayload.decode(JSONEncoder().encode(payload([item()], version: "v1", access: nil))))
        XCTAssertThrowsError(try LinksPayload.decode(JSONEncoder().encode(payload([item(), item()]))))
        XCTAssertThrowsError(try LinksPayload.decode(JSONEncoder().encode(payload([item(href: "http://example.invalid")]))))
        XCTAssertThrowsError(try LinksPayload.decode(JSONEncoder().encode(payload([item(href: "https://user:pass@example.invalid")]))))
        XCTAssertEqual(try LinksPayload.decode(JSONEncoder().encode(payload([item(href: "jrshikoku://open")]))).categories.count, 1)
    }

    func testAnEmptyListIsValidOnlyInTheDividedFormatAndANoteIsShort() throws {
        func list(_ version: String, _ access: LinkAccess?) -> LinksPayload {
            LinksPayload(version: version, access: access, linksVersion: "sha256-" + String(repeating: "a", count: 64), categories: [])
        }
        XCTAssertNoThrow(try LinksPayload.decode(JSONEncoder().encode(list("v2", .campus))))
        XCTAssertThrowsError(try LinksPayload.decode(JSONEncoder().encode(list("v1", nil))))
        var noted = item(); noted.note = "架空の注意"
        XCTAssertEqual(try LinksPayload.decode(JSONEncoder().encode(payload([noted]))).categories[0].buttons[0].note, "架空の注意")
        for note in ["", " 架空", "架空\u{7}注意", "架空\n注意", String(repeating: "架", count: 61)] {
            noted.note = note
            XCTAssertThrowsError(try LinksPayload.decode(JSONEncoder().encode(payload([noted]))))
        }
    }

    func testOnlyTheServersOwnAnswerCountsAsOutsideTheSchoolNetwork() {
        let outside = Data(#"{"error":{"code":"OUTSIDE_SCHOOL_NETWORK"}}"#.utf8)
        func isOutside(_ status: Int, _ data: Data) -> Bool {
            if case .outsideSchoolNetwork = LinksResponse.failure(status: status, data: data) { return true }
            return false
        }
        XCTAssertTrue(isOutside(403, outside))
        XCTAssertFalse(isOutside(503, outside))
        XCTAssertFalse(isOutside(403, Data()))
        XCTAssertFalse(isOutside(403, Data(#"{"error":{"code":"FICTIONAL"}}"#.utf8)))
    }

    func testBothListsBecomeOneWithoutRepeatingALink() {
        func category(_ id: String, _ order: Int, _ items: [LinkItem]) -> LinkCategory {
            LinkCategory(id: id, label: "架空" + id, sortOrder: order, buttons: items)
        }
        let open = [category("later", 20, [item(id: "shared", label: "公開後", sortOrder: 30)]), category("empty", 1, [])]
        let campus = [category("first", 10, [item(id: "own")]),
                      category("later", 20, [item(id: "shared", label: "公開前"), item(id: "before", sortOrder: 10)])]
        let merged = LinksPayload.merged([open, campus])
        XCTAssertEqual(merged.map(\.id), ["first", "later"])
        XCTAssertEqual(merged.last?.buttons.map(\.id), ["before", "shared"])
        XCTAssertEqual(merged.last?.buttons.last?.label, "公開後")
        XCTAssertTrue(LinksPayload.merged([[], []]).isEmpty)
    }

    func testTheUndividedListStandsInForTheCampusOneUntilThatIsSaved() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let everyone = try LinksStore(root: root, access: .everyone), campus = try LinksStore(root: root, access: .campus)
        let old = root.appendingPathComponent("links.json")
        let undivided = SavedLinks(payload: payload([item()], version: "v1", access: nil), apiETag: tag,
                                   checkedAt: Date(timeIntervalSince1970: 1), revision: String(repeating: "A", count: 43))
        try JSONEncoder().encode(undivided).write(to: old)
        XCTAssertNil(try everyone.load())
        let shown = try XCTUnwrap(campus.load())
        XCTAssertEqual(shown.payload, undivided.payload)
        XCTAssertNil(shown.revision)
        try everyone.save(SavedLinks(payload: payload([item()]), apiETag: tag, checkedAt: Date(timeIntervalSince1970: 2)))
        XCTAssertTrue(FileManager.default.fileExists(atPath: old.path))
        let divided = SavedLinks(payload: payload([item(id: "campus")], access: .campus), apiETag: tag, checkedAt: Date(timeIntervalSince1970: 3))
        try campus.save(divided)
        XCTAssertEqual(try campus.load(), divided)
        XCTAssertFalse(FileManager.default.fileExists(atPath: old.path))
        // A damaged old list is not an error of the campus one.
        try FileManager.default.removeItem(at: campus.file)
        try Data("{fictional".utf8).write(to: old)
        XCTAssertNil(try campus.load())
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
        let store = try LinksStore(root: root, access: .everyone)
        let original = SavedLinks(payload: payload([item()]), apiETag: tag, checkedAt: Date(timeIntervalSince1970: 1))
        try store.save(original)
        XCTAssertThrowsError(try store.save(SavedLinks(payload: payload([item()], access: .campus),
                                                        apiETag: tag, checkedAt: Date())))
        XCTAssertEqual(try store.load(), original)
    }

    func testUnknownLinkColorUsesTheStandardColorAndKeepsTheExactPublishedValue() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try LinksStore(root: root, access: .everyone)
        let original = SavedLinks(payload: payload([item()]), apiETag: tag, checkedAt: Date(timeIntervalSince1970: 1))
        try store.save(original)
        let etag = "\"fictional-new-edition\""
        let checked = Date(timeIntervalSince1970: 2)
        let rawColor = "fictional-future-color"
        let published = payload([item(), item(id: "fictional-future", color: rawColor)])
        let adopted = try LinksResponse.decode(status: 200, data: JSONEncoder().encode(published),
            receivedETag: etag, saved: original, checkedAt: checked)
        try store.save(adopted)
        let restored = try XCTUnwrap(LinksStore(root: root, access: .everyone).load())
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
        let store = try LinksStore(root: root, access: .everyone)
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
