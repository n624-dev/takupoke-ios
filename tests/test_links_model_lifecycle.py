"""Run the actual link model, store and service with owned settings and fictional responses."""
from pathlib import Path
import os
import shutil
import subprocess
import tempfile
import unittest
from support_swift_http import LINUX_HTTP_FIXTURE

ROOT = Path(__file__).resolve().parents[1]


class LinksModelLifecycleTests(unittest.TestCase):
    def test_lists_update_without_a_login_and_corrupt_preferences_stay_visible(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift is required to execute the link preferences model")
        host = r'''import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
protocol ObservableObject: AnyObject {}
@propertyWrapper struct Published<Value> { var wrappedValue: Value }
/// Answers both lists and their revisions as the API does.
final class LinkTransport: URLProtocol, @unchecked Sendable {
    enum Campus { case inside, outside, unavailable }
    static let lock = NSLock()
    static var requests = [String]()
    static var payloads = [String: Data]()
    static var revisions = ["public": String(repeating: "P", count: 43), "campus": String(repeating: "C", count: 43)]
    static var campus = Campus.outside
    static var everyoneStatus = 200
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let parts = request.url!.path.split(separator: "/").map(String.init)
        guard request.url!.host == "links.example.invalid", parts.count >= 3, parts[0] == "v2", parts[1] == "links",
              request.value(forHTTPHeaderField: "Authorization") == nil, let revision = Self.revisions[parts[2]] else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL)); return
        }
        Self.lock.lock(); Self.requests.append(parts.dropFirst(2).joined(separator: "/")); Self.lock.unlock()
        var status = 200, body = Data(), headers = ["ETag": "\"\(revision)\"", "X-Links-Revision": revision]
        if parts[2] == "campus", Self.campus != .inside {
            status = Self.campus == .outside ? 403 : 503; headers = [:]
            body = Data(#"{"error":{"code":"\#(status == 403 ? "OUTSIDE_SCHOOL_NETWORK" : "NETWORK_CHECK_UNAVAILABLE")"}}"#.utf8)
        } else if parts[2] == "public", Self.everyoneStatus != 200 {
            status = Self.everyoneStatus; headers = [:]
        } else if parts.count == 4 {
            if request.value(forHTTPHeaderField: "If-None-Match") == headers["ETag"] { status = 304 }
        } else { body = Self.payloads[parts[2]]! }
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
    static func takeRequests() -> [String] { lock.lock(); defer { requests = []; lock.unlock() }; return requests.sorted() }
}
@main struct Probe {
    @MainActor static func main() async throws {
        let suite = "takupoke-links-lifecycle-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = LinkPreferencesStore(defaults: defaults)
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        var clock: TimeInterval = 1000
        func makeModel(_ root: URL) -> LinksModel {
            LinksModel(preferencesStore: store, storeRoot: root, network: {
                let configuration = URLSessionConfiguration.ephemeral
                configuration.protocolClasses = [LinkTransport.self]
                return URLSession(configuration: configuration)
            }, now: { clock }, baseURL: URL(string: "https://links.example.invalid")!)
        }
        func fictional(_ id: String, access: LinkAccess? = .everyone, acquiredAt: Date = Date(timeIntervalSince1970: 1_800_000_000.25)) -> SavedLinks {
            let item = LinkItem(id:id,categoryId:"fictional",label:"架空リンク",href:"https://example.invalid/page",
                color:"sky",visible:true,sortOrder:0,recommended:false,recommendationOrder:0,searchAliases:[],searchTerms:"fictional match")
            let category = LinkCategory(id:"fictional",label:"架空カテゴリ",sortOrder:0,buttons:[item])
            return SavedLinks(payload:LinksPayload(version:access == nil ? "v1" : "v2",access:access,linksVersion:"sha256-" + String(repeating:"a",count:64),
                categories:[category]),apiETag:"W/\"fictional\"",checkedAt:acquiredAt,revision:String(repeating:"P",count:43))
        }
        LinkTransport.payloads = ["public": try JSONEncoder().encode(fictional("fictional-first").payload),
                                  "campus": try JSONEncoder().encode(fictional("fictional-campus", access: .campus).payload)]
        let model = makeModel(root)
        var failures = [String]()
        func check(_ condition: Bool, _ name: String) {
            if !condition { failures.append(name); print("FAILED: " + name) }
        }
        check(try store.load() == LinkPreferences(), "a missing settings key supplies defaults")
        let wrongTypes: [NSObject] = ["fictional-old-preferences" as NSString,
            ["favoriteIDs": ["fictional-kept"]] as NSDictionary]
        for original in wrongTypes {
            defaults.set(original, forKey: "linkPreferences.v1")
            let reopened = LinksModel(preferencesStore: store, storeRoot: URL(fileURLWithPath: CommandLine.arguments[1]))
            reopened.loadIfNeeded()
            check(reopened.ready && !reopened.preferencesReady && reopened.preferencesError != nil,
                  "an existing value with the wrong type surfaces the unreadable-settings warning")
            reopened.toggleFavorite("fictional-new")
            reopened.hide("fictional-new")
            reopened.setColor("blue", for: "fictional-new")
            check((defaults.object(forKey: "linkPreferences.v1") as? NSObject) == original,
                  "link edits preserve the unreadable value")
        }
        let bad = Data("{fictional-invalid-preferences".utf8)
        defaults.set(bad, forKey: "linkPreferences.v1")
        model.loadIfNeeded()
        check(model.ready && !model.preferencesReady && model.preferencesError != nil, "actual corrupt settings detected")
        check(defaults.data(forKey: "linkPreferences.v1") == bad, "corrupt original is preserved")
        await model.refresh()
        check(!model.preferencesReady && model.preferencesError != nil, "a successful download must retain the preferences error")
        check(defaults.data(forKey: "linkPreferences.v1") == bad, "a download does not overwrite the original")
        check(LinkTransport.takeRequests() == ["campus", "public"], "the first refresh downloads both lists without a revision check")
        check(model.acquired && !model.failed && model.needsSchoolNetwork && model.categories.flatMap(\.buttons).map(\.id) == ["fictional-first"],
              "away from school only the public list is shown, and that is not a failure")
        await model.refresh()
        check(LinkTransport.takeRequests().isEmpty && !model.busy, "a second automatic refresh waits for the interval")
        clock += LinksFeed.retryInterval
        await model.refresh()
        check(LinkTransport.takeRequests() == ["campus"], "a refused list is tried again earlier than a current one")
        check(!model.campusUnavailable, "being away from school is not an outage")
        LinkTransport.campus = .unavailable
        await model.refresh(force: true)
        check(model.campusUnavailable && !model.needsSchoolNetwork && !model.failed && model.message == nil,
              "an outage before the first download is told apart from being away from school")
        _ = LinkTransport.takeRequests()
        LinkTransport.campus = .inside
        await model.refresh(force: true)
        check(LinkTransport.takeRequests() == ["campus", "public/revision"], "a forced refresh checks the saved list and downloads the missing one")
        check(!model.needsSchoolNetwork && !model.campusUnavailable && Set(model.categories.flatMap(\.buttons).map(\.id)) == ["fictional-first", "fictional-campus"],
              "both lists are shown as one")
        let campusSaved = model.feeds[.campus]?.saved
        for state in [LinkTransport.Campus.outside, .unavailable] {
            LinkTransport.campus = state
            await model.refresh(force: true)
            check(model.feeds[.campus]?.saved == campusSaved && campusSaved != nil && model.categories.flatMap(\.buttons).count == 2,
                  "a refusal or an outage never removes the saved campus links")
            check(!model.failed && model.message == nil && !model.campusUnavailable, "the campus list does not raise a warning in the list")
            check(model.feeds[.campus]?.failed == (state == .unavailable), "only an outage is a failure of that list")
        }
        LinkTransport.everyoneStatus = 503
        await model.refresh(force: true)
        check(model.failed && model.message?.hasPrefix(LinksError.unavailable.localizedDescription) == true && model.categories.flatMap(\.buttons).count == 2,
              "a failed public update keeps the list and tells why")
        LinkTransport.everyoneStatus = 200
        await model.refresh(force: true)
        check(!model.failed && model.message == nil && model.preferencesError != nil, "a later success clears the failure but not the preference error")
        _ = LinkTransport.takeRequests()
        let opened = makeModel(root); opened.loadIfNeeded()
        check(opened.feeds[.campus]?.saved == campusSaved && opened.categories == model.categories, "the campus links are available again after a restart")
        let previous = LinkPreferences(favoriteIDs: ["fictional-favorite"], hiddenIDs: ["fictional-hidden"], colorOverrides: ["fictional-colored": "blue"])
        defaults.set(try JSONEncoder().encode(previous), forKey: "linkPreferences.v1")
        model.loadIfNeeded()
        check(model.preferencesReady && model.preferencesError == nil && model.preferences == previous, "ready data must still allow repaired preferences to reload")
        model.toggleFavorite("fictional-new")
        model.setColor("blue", for: "fictional-new")
        model.hide("fictional-new")
        let stored = try store.load()
        check(stored.favoriteIDs == previous.favoriteIDs.union(["fictional-new"]), "favorite editing recovers without erasing old values")
        check(stored.hiddenIDs == previous.hiddenIDs.union(["fictional-new"]), "hidden editing recovers without erasing old values")
        check(stored.colorOverrides["fictional-new"] == "blue" && stored.colorOverrides["fictional-colored"] == "blue", "color editing recovers without erasing old values")
        let dataRoot = root.appendingPathComponent("LinksAPI")
        let links = try LinksStore(root:dataRoot,access:.everyone)
        try FileManager.default.removeItem(at:dataRoot.appendingPathComponent("campus.json"))
        let cacheFile = links.file
        let damagedCache = Data("{fictional-malformed-link-cache".utf8)
        try damagedCache.write(to:cacheFile)
        model.resetForRetention(); model.loadIfNeeded()
        let readWarning = model.message
        check(model.ready && model.failed && readWarning != nil && !model.acquired, "damaged link cache stays distinguishable from missing data")
        LinkTransport.everyoneStatus = 503
        await model.refresh()
        check(model.failed && model.message == readWarning! + "\n" + LinksError.unavailable.localizedDescription, "a failed update keeps the cache warning")
        check(try Data(contentsOf:cacheFile) == damagedCache, "a failed update does not change the cache bytes")
        LinkTransport.everyoneStatus = 200
        await model.refresh(force: true)
        check(!model.failed && model.acquired, "a successful update replaces a damaged cache")
        try links.save(fictional("fictional-first"))
        model.resetForRetention(); model.loadIfNeeded()
        check(!model.failed && model.message == nil, "reading the restored cache clears the warning")
        check(model.revisionConfirmation == nil, "legacy data does not imply that a check took place")
        await model.refresh(force: true)
        let confirmation = model.revisionConfirmation
        check(confirmation?.outcome == .unchanged && confirmation?.lastSuccess != nil, "the live revision records a successful unchanged check")
        await model.refresh()
        check(model.revisionConfirmation == confirmation, "a cache hit preserves the original observation")
        model.resetForRetention(); model.loadIfNeeded()
        check(model.revisionConfirmation == confirmation, "reopening restores the existing observation")
        let originalRevision = model.searchRevision
        let originalHits = await model.search(normalizedQuery:"match",revision:originalRevision,excluding:[])
        check(originalHits?.map(\.id) == ["fictional-first"], "search uses current saved data")
        let hidden = await model.search(normalizedQuery:"match",revision:originalRevision,excluding:["fictional-first"])
        check(hidden?.isEmpty == true, "search applies the current hidden set")
        try links.save(fictional("fictional-second", acquiredAt: Date(timeIntervalSince1970: 1_800_000_000.75)))
        model.resetForRetention(); model.loadIfNeeded()
        check(model.revisionConfirmation == nil, "replacing data with the same revision cannot reuse the older installation's confirmation")
        let updatedRevision = model.searchRevision
        let outdated = await model.search(normalizedQuery:"match",revision:originalRevision,excluding:[])
        let updated = await model.search(normalizedQuery:"match",revision:updatedRevision,excluding:[])
        check(outdated == nil && updated?.map(\.id) == ["fictional-second"], "an old input revision cannot show removed links")
        let cancelled = Task { await model.search(normalizedQuery:"match",revision:updatedRevision,excluding:[]) }
        cancelled.cancel()
        let cancelledResult = await cancelled.value
        check(cancelledResult == nil, "a cancelled search does not publish results")

        let currentLink = fictional("fictional-second").payload.categories[0].buttons[0]
        var unreadableColors = stored
        unreadableColors.colorOverrides["fictional-removed"] = "fictional-old-color"
        unreadableColors.colorOverrides[currentLink.id] = "fictional-invalid-color"
        let original = try JSONEncoder().encode(unreadableColors)
        defaults.set(original,forKey:"linkPreferences.v1")
        model.reloadPreferences()
        check(model.preferencesReady && model.preferencesError == nil, "otherwise valid settings load")
        check(model.color(for:currentLink) == currentLink.color, "an unsupported override uses the link's original color")
        check(defaults.data(forKey:"linkPreferences.v1") == original, "loading does not rewrite old color data")
        model.toggleFavorite("fictional-third")
        model.hide("fictional-third")
        model.setColor("blue",for:"fictional-third")
        let savedAfterOtherLink = try store.load()
        check(model.preferencesError == nil, "an obsolete color does not block unrelated saves")
        check(savedAfterOtherLink.favoriteIDs == stored.favoriteIDs.union(["fictional-third"]), "old and new favorites persist")
        check(savedAfterOtherLink.hiddenIDs == stored.hiddenIDs.union(["fictional-third"]), "old and new hidden links persist")
        check(savedAfterOtherLink.colorOverrides == unreadableColors.colorOverrides.merging(["fictional-third":"blue"]) { old,_ in old },
              "both existing invalid values and valid colors survive the unrelated save")
        var invalidChange = savedAfterOtherLink
        invalidChange.colorOverrides["fictional-removed"] = "fictional-new-invalid-color"
        do { try store.save(invalidChange); check(false,"new unsupported values must be rejected") }
        catch LinksError.invalidResponse {}
        check(try store.load() == savedAfterOtherLink, "rejected color does not change storage")
        model.setColor("blue",for:currentLink.id)
        model.reloadPreferences()
        check(model.color(for:currentLink) == "blue", "choosing a new supported color works after reload")
        check(model.preferences.colorOverrides[currentLink.id] == "blue", "the replacement is stored as an override")
        check(model.preferences.colorOverrides["fictional-removed"] == "fictional-old-color", "unrelated historic color is retained")
        let undividedRoot = root.appendingPathComponent("undivided")
        let undividedLinks = undividedRoot.appendingPathComponent("LinksAPI")
        try FileManager.default.createDirectory(at:undividedLinks,withIntermediateDirectories:true)
        try JSONEncoder().encode(fictional("fictional-old",access:nil)).write(to:undividedLinks.appendingPathComponent("links.json"))
        let updated2 = makeModel(undividedRoot); updated2.loadIfNeeded()
        check(updated2.categories.flatMap(\.buttons).map(\.id) == ["fictional-old"], "the list of an earlier version is shown until it is replaced")
        LinkTransport.campus = .outside
        await updated2.refresh()
        check(Set(updated2.categories.flatMap(\.buttons).map(\.id)) == ["fictional-old","fictional-first"], "it stays while away from school")
        LinkTransport.campus = .inside
        await updated2.refresh(force:true)
        check(Set(updated2.categories.flatMap(\.buttons).map(\.id)) == ["fictional-campus","fictional-first"], "the campus list replaces it at school")
        let adoption = updated2.revisionConfirmation
        let reopened = makeModel(undividedRoot); reopened.loadIfNeeded()
        check(reopened.categories == updated2.categories && reopened.revisionConfirmation == adoption && adoption != nil,
              "the lists and their confirmation survive the storage round trip")
        check(failures.isEmpty, "all preference and search lifecycle assertions")
        if !failures.isEmpty { exit(1) }
        print("Production link preferences: revision, repair and edit persistence passed.")
    }
}
'''
        with tempfile.TemporaryDirectory(prefix="takupoke-links-lifecycle-") as scratch:
            root = Path(scratch)
            models = (ROOT / "Takupoke/MappingModels.swift").read_text(encoding="utf-8")
            revision_models = models[models.index("enum MappingRevisionResult:"):models.index("struct MappingRule:")]
            (root / "Host.swift").write_text(host + "\n" + revision_models + LINUX_HTTP_FIXTURE, encoding="utf-8")
            model = (ROOT / "Takupoke/LinksModel.swift").read_text(encoding="utf-8")
            model = model.replace("import SwiftUI", "#if canImport(FoundationNetworking)\nimport FoundationNetworking\n#endif")
            service = (ROOT / "Takupoke/MappingService.swift").read_text(encoding="utf-8")
            service = service.replace("import Foundation", "import Foundation\n#if canImport(FoundationNetworking)\nimport FoundationNetworking\n#endif")
            (root / "MappingService.swift").write_text(service, encoding="utf-8")
            events = (ROOT / "Takupoke/SchoolEventsStore.swift").read_text(encoding="utf-8")
            loader = events[events.index("@MainActor\nfinal class SavedDataLoader<Value: Sendable> {"):
                            events.index("extension SchoolEventsStore {\n    struct Snapshot: Sendable {")]
            (root / "LinksModel.swift").write_text(model + "\n" + loader, encoding="utf-8")
            subprocess.run([compiler, "-swift-version", "5", "-parse-as-library", "-module-cache-path", str(root / "modules"),
                            str(ROOT / "Takupoke/LinksAPI.swift"), str(ROOT / "Takupoke/LinksStore.swift"), str(ROOT / "Takupoke/LinkSearch.swift"),
                            str(ROOT / "Takupoke/BoundedHTTPResponse.swift"), str(root / "LinksModel.swift"), str(root / "MappingService.swift"),
                            str(root / "Host.swift"), "-o", str(root / "probe")],
                           check=True, timeout=60)
            subprocess.run([str(root / "probe"), str(root / "data")], check=True, timeout=15)
