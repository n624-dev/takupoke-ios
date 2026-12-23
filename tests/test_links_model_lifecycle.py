"""Run the actual link model/store with owned settings and a revision boundary fake."""
from pathlib import Path
import os
import shutil
import subprocess
import tempfile
import unittest
from support_swift_http import LINUX_HTTP_FIXTURE

ROOT = Path(__file__).resolve().parents[1]


class LinksModelLifecycleTests(unittest.TestCase):
    def test_corrupt_preferences_remain_visible_after_revision_success_and_can_be_reloaded(self):
        compiler = os.environ.get("SWIFTC") or shutil.which("swiftc")
        if not compiler:
            self.skipTest("Swift is required to execute the link preferences model")
        host = r'''import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
protocol ObservableObject: AnyObject {}
@propertyWrapper struct Published<Value> { var wrappedValue: Value }
enum MappingPackage {
    static func validRevision(_ value: String) -> Bool {
        MappingRevisionResult.isValidRevision(value)
    }
}
struct MappingService {
    static var calls = 0
    let baseURL: URL
    let network: URLSession
    func checkRevision(installed: String?, path: String) async throws -> MappingRevisionResult {
        guard path == "links-revision" else { throw MappingError.unavailable }
        Self.calls += 1
        let revision = String(repeating: "F", count: 43)
        return installed == revision ? .unchanged : .available(revision)
    }
}
final class LinkDownloadTransport: URLProtocol, @unchecked Sendable {
    static var payload = Data()
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url, url.host == "links.example.invalid", url.path == "/links" else {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
            headerFields: ["ETag": "\"fictional-download\"", "X-Links-Revision": String(repeating: "F", count: 43)])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Self.payload)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
@main struct Probe {
    @MainActor static func main() async throws {
        let suite = "takupoke-links-lifecycle-" + UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = LinkPreferencesStore(defaults: defaults)
        let model = LinksModel(preferencesStore: store, storeRoot: URL(fileURLWithPath: CommandLine.arguments[1]), endpoint: URL(string: "https://links.example.invalid/links")!)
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
        _ = try await model.revision()
        check(!model.preferencesReady && model.preferencesError != nil, "revision success must retain preferences error")
        check(defaults.data(forKey: "linkPreferences.v1") == bad, "revision does not overwrite original")
        await model.refresh()
        check(MappingService.calls == 1 && !model.busy, "automatic refresh uses successful revision TTL without new work")
        model.report(LinksError.unavailable)
        let failureMessage = model.message
        await model.refresh()
        check(model.failed && model.message == failureMessage && MappingService.calls == 1, "cached success does not erase a later failure")
        await model.refresh(force: true)
        check(MappingService.calls == 2 && !model.failed && model.preferencesError != nil, "forced refresh bypasses TTL and retains independent preference errors")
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
        let dataRoot = URL(fileURLWithPath:CommandLine.arguments[1]).appendingPathComponent("LinksAPI")
        let links = try LinksStore(root:dataRoot)
        func fictional(_ id: String, acquiredAt: Date = Date(timeIntervalSince1970: 1_800_000_000.25)) -> SavedLinks {
            let item = LinkItem(id:id,categoryId:"fictional",label:"架空リンク",href:"https://example.invalid/page",
                color:"sky",visible:true,sortOrder:0,recommended:false,recommendationOrder:0,searchAliases:[],searchTerms:"fictional match")
            let category = LinkCategory(id:"fictional",label:"架空カテゴリ",sortOrder:0,buttons:[item])
            return SavedLinks(payload:LinksPayload(version:"v1",linksVersion:"sha256-" + String(repeating:"a",count:64),
                categories:[category]),apiETag:"W/\"fictional\"",checkedAt:acquiredAt,revision:String(repeating:"F",count:43))
        }
        let cacheFile = dataRoot.appendingPathComponent("links.json")
        let damagedCache = Data("{fictional-malformed-link-cache".utf8)
        try damagedCache.write(to:cacheFile)
        model.resetForRetention(); model.loadIfNeeded()
        let readWarning = model.message
        check(model.ready && model.failed && model.saved == nil, "damaged link cache stays distinguishable from missing data")
        _ = try await model.revision()
        check(model.updateAvailable && model.failed && model.message == readWarning, "public revision does not erase the cache warning")
        check(try Data(contentsOf:cacheFile) == damagedCache, "public revision does not change the cache bytes")
        try links.save(fictional("fictional-first"))
        model.resetForRetention(); model.loadIfNeeded()
        check(!model.failed && model.message == nil, "reading the restored cache clears the warning")
        check(model.revisionConfirmation == nil, "legacy data does not imply that a check took place")
        _ = try await model.revision()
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
        LinkDownloadTransport.payload = try JSONEncoder().encode(fictional("fictional-download").payload)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [LinkDownloadTransport.self]
        let network = URLSession(configuration: configuration)
        defer { network.invalidateAndCancel() }
        try await model.download(token: "fictional-token", revision: String(repeating: "F", count: 43), network: network)
        let adoption = model.revisionConfirmation
        check(adoption?.outcome == .adopted, "a successful live download records an adoption")
        let reopened = LinksModel(preferencesStore:store,storeRoot:URL(fileURLWithPath:CommandLine.arguments[1]))
        reopened.loadIfNeeded()
        check(reopened.saved?.checkedAt == model.saved?.checkedAt && reopened.revisionConfirmation == adoption,
              "the adopted installation survives the payload and confirmation storage round trip")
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
            events = (ROOT / "Takupoke/SchoolEventsStore.swift").read_text(encoding="utf-8")
            loader = events[events.index("@MainActor\nfinal class SavedDataLoader<Value: Sendable> {"):
                            events.index("extension SchoolEventsStore {\n    struct Snapshot: Sendable {")]
            (root / "LinksModel.swift").write_text(model + "\n" + loader, encoding="utf-8")
            subprocess.run([compiler, "-swift-version", "5", "-parse-as-library", "-module-cache-path", str(root / "modules"),
                            str(ROOT / "Takupoke/LinksAPI.swift"), str(ROOT / "Takupoke/LinksStore.swift"), str(ROOT / "Takupoke/LinkSearch.swift"),
                            str(ROOT / "Takupoke/BoundedHTTPResponse.swift"), str(root / "LinksModel.swift"),
                            str(root / "Host.swift"), "-o", str(root / "probe")],
                           check=True, timeout=60)
            subprocess.run([str(root / "probe"), str(root / "data")], check=True, timeout=15)
