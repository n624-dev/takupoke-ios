import Foundation
import SwiftUI
import UIKit
import ZIPFoundation
#if canImport(CLlamaRecovery)
import CLlamaRecovery
#endif

/// Only application-reviewed manifests are eligible for download. This API
/// accepts model bytes and never accepts PDFs, prompts, or school information.
@MainActor
final class LocalRecoveryModelManager: ObservableObject {
    static let shared = LocalRecoveryModelManager()
    private var permissionObserver: NSObjectProtocol?
    init() {
        permissionObserver = NotificationCenter.default.addObserver(forName: LocalAIFeaturePolicy.changed, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in if !LocalAIFeaturePolicy.enabled { self?.cancel() } }
        }
    }
    deinit { if let permissionObserver { NotificationCenter.default.removeObserver(permissionObserver) } }
    @Published private(set) var installed: [String:RecoveryModelManifest] = [:]
    @Published private(set) var busy = false
    @Published private(set) var isInUse = false
    @Published private(set) var message: String?
    @Published private(set) var failure: String?
    private var leases = Set<UUID>()
    private var task: Task<Void,Never>?
    private var control: AcquisitionControl?
    // Candidate quality measurements must pass before a release adds a model
    // here. Never download an unreviewed "latest" model from a remote catalog.
    let catalog: [RecoveryModelManifest] = []
    var installableCatalog: [RecoveryModelManifest] {
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let version = "\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)"
        let memory = Self.availableMemory()
        var runtimes = Set<String>()
        #if canImport(CLlamaRecovery)
        runtimes.insert("llamaCpp")
        #endif
        #if canImport(CCoreAIRecovery)
        if os.majorVersion >= 27 { runtimes.insert("coreAI") }
        #endif
        return catalog.filter {
            runtimes.contains($0.runtime) && $0.supportsOs(version) &&
                $0.isUsable(runtime: $0.runtime, availableMemory: memory)
        }
    }
    private var root: URL {
        FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0].appendingPathComponent("LocalRecoveryModels",isDirectory:true)
    }
    private lazy var store = RecoveryModelStore(root:root)
    func refresh() async {
        guard !busy, leases.isEmpty else { return }
        busy = true; failure = nil; defer { busy = false }
        do {
            let store = self.store; try await store.prepareRoot(); try await store.cleanupAbandonedFiles(inUse:[])
            var next = [String:RecoveryModelManifest](), needsRepair = false
            for runtime in ["coreAI","llamaCpp"] {
                if let manifest = try await store.storedManifest(runtime:runtime) {
                    next[runtime] = manifest
                    if (try? await store.active(runtime:runtime)) == nil { needsRepair = true }
                }
            }
            installed = next
            if needsRepair { message = nil; failure = NSLocalizedString("保存済みAIモデルの一部を確認できません。モデルを再取得または削除してください。", comment: "Download, storage, or deletion status for an on-device AI model.") }
        } catch { message = nil; failure = NSLocalizedString("保存済みAIモデルを確認できませんでした。", comment: "Download, storage, or deletion status for an on-device AI model.") }
    }
    func providers(lease: UUID) async -> [any LocalRecoveryProvider] {
        guard LocalAIFeaturePolicy.enabled, !busy else { return [] }
        leases.insert(lease); isInUse = true
        var providers = [any LocalRecoveryProvider]()
        #if canImport(CLlamaRecovery)
        if let (m,url) = try? await store.active(runtime:"llamaCpp") { providers.append(LocalLlamaRecoveryProvider(modelURL:url,manifest:m)) }
        #endif
        #if canImport(CCoreAIRecovery)
        if let (m,url) = try? await store.active(runtime:"coreAI") { providers.append(CoreAIRecoveryProvider(bundleURL:url,manifest:m)) }
        #endif
        return providers
    }
    func release(lease: UUID) { leases.remove(lease); isInUse = !leases.isEmpty }
    func install(_ manifest: RecoveryModelManifest) {
        guard LocalAIFeaturePolicy.enabled, !busy, leases.isEmpty, installableCatalog.contains(manifest),
              UIApplication.shared.applicationState == .active else { return }
        let ticket = LocalAIFeaturePolicy.capture()
        let control = AcquisitionControl(); self.control = control; busy = true; failure = nil; message = NSLocalizedString("AIモデルをダウンロードしています⋯", comment: "Download, storage, or deletion status for an on-device AI model.")
        task = Task { @MainActor in
            var local: URL?
            defer { if let local { try? FileManager.default.removeItem(at:local) }; busy = false; self.control = nil; task = nil }
            do {
                guard let address = URL(string:manifest.url) else { throw RecoveryModelStore.Failure.invalidModel }
                let config = URLSessionConfiguration.ephemeral; config.httpCookieStorage = nil; config.urlCache = nil
                let session = URLSession(configuration:config); defer { session.invalidateAndCancel() }
                let (temporary,response) = try await session.download(from:address)
                defer { try? FileManager.default.removeItem(at:temporary) }
                guard let http = response as? HTTPURLResponse, http.statusCode == 200, (http.expectedContentLength == -1 || http.expectedContentLength == manifest.size) else { throw RecoveryModelStore.Failure.invalidModel }
                try control.check(); try Task.checkCancellation(); try LocalAIFeaturePolicy.check(ticket, requireEnabled: true)
                guard UIApplication.shared.applicationState == .active else { throw CancellationError() }
                let major = ProcessInfo.processInfo.operatingSystemVersion
                let memory = Self.availableMemory()
                _ = try await store.install(manifest,runtime:manifest.runtime,availableMemory:memory,osSupported:manifest.supportsOs("\(major.majorVersion).\(major.minorVersion).\(major.patchVersion)"),foreground:true,openModel:{ _ in
                    guard let stream = InputStream(url:temporary) else { throw RecoveryModelStore.Failure.invalidModel }; return stream
                },prepareAndSmokeTest:{ url in
                    try LocalAIFeaturePolicy.check(ticket, requireEnabled: true)
                    if manifest.runtime == "coreAI" {
                        #if canImport(CCoreAIRecovery)
                        let bundle = url.appendingPathExtension("bundle")
                        if !FileManager.default.fileExists(atPath:bundle.path) {
                            try await Task.detached(priority:.userInitiated) { try Self.prepareCoreAI(archive:url,bundle:bundle,check:{ try control.check() }) }.value
                        }
                        guard Self.availableMemory() >= manifest.minimumMemory else { throw RecoveryModelStore.Failure.unavailable }
                        try await CoreAIRecoveryProvider.smokeTest(bundleURL:bundle)
                        #else
                        throw RecoveryModelStore.Failure.unavailable
                        #endif
                    } else if manifest.runtime == "llamaCpp" {
                        #if canImport(CLlamaRecovery)
                        guard Self.availableMemory() >= manifest.minimumMemory else { throw RecoveryModelStore.Failure.unavailable }
                        try await Task.detached(priority:.userInitiated) { try LocalLlamaRecoveryProvider.smokeTest(url:url,check:{ try control.check() }) }.value
                        #else
                        throw RecoveryModelStore.Failure.unavailable
                        #endif
                    } else { throw RecoveryModelStore.Failure.unavailable }
                },check:{ try control.check(); try Task.checkCancellation(); try LocalAIFeaturePolicy.check(ticket, requireEnabled: true) })
                message = NSLocalizedString("AIモデルを準備しました。", comment: "Download, storage, or deletion status for an on-device AI model."); installed[manifest.runtime] = manifest
            } catch { message = nil; failure = NSLocalizedString("AIモデルを準備できませんでした。前のモデルを保持しています。", comment: "Download, storage, or deletion status for an on-device AI model.") }
        }
    }
    private nonisolated static func availableMemory() -> Int64 {
        #if canImport(CLlamaRecovery)
        return Int64(clamping:tk_llama_available_memory())
        #else
        return 0
        #endif
    }
    private nonisolated static func prepareCoreAI(archive url: URL,bundle: URL,check: () throws -> Void) throws {
        let archive = try Archive(url:url,accessMode:.read)
        let manager = FileManager.default
        var total: Int64 = 0, count = 0, succeeded = false
        defer { if !succeeded { try? manager.removeItem(at:bundle) } }
        try manager.createDirectory(at:bundle,withIntermediateDirectories:true)
        for entry in archive {
            try check(); try Task.checkCancellation(); count += 1
            let parts = entry.path.split(separator:"/",omittingEmptySubsequences:false)
            guard count <= 10000, !entry.path.hasPrefix("/"), !entry.path.contains("\\"), !parts.contains(".."), !parts.contains("."), entry.type == .file || entry.type == .directory else { throw RecoveryModelStore.Failure.invalidModel }
            guard let size = Int64(exactly:entry.uncompressedSize), size <= 8*1024*1024*1024-total else { throw RecoveryModelStore.Failure.invalidModel }
            total += size
            guard total <= 8*1024*1024*1024 else { throw RecoveryModelStore.Failure.invalidModel }
            let target = bundle.appendingPathComponent(entry.path)
            guard target.standardizedFileURL.path.hasPrefix(bundle.standardizedFileURL.path+"/") else { throw RecoveryModelStore.Failure.invalidModel }
            if entry.type == .directory { try manager.createDirectory(at:target,withIntermediateDirectories:true) }
            else {
                try manager.createDirectory(at:target.deletingLastPathComponent(),withIntermediateDirectories:true)
                guard !manager.fileExists(atPath:target.path), manager.createFile(atPath:target.path,contents:nil) else { throw RecoveryModelStore.Failure.invalidModel }
                let output = try FileHandle(forWritingTo:target)
                defer { try? output.close() }
                var written: Int64 = 0
                let checksum = try archive.extract(entry,bufferSize:65536,skipCRC32:false) { bytes in
                    try check(); try Task.checkCancellation(); written += Int64(bytes.count)
                    guard written <= size else { throw RecoveryModelStore.Failure.invalidModel }
                    try output.write(contentsOf:bytes)
                }
                guard written == size, checksum == entry.checksum else { throw RecoveryModelStore.Failure.invalidModel }
                try output.synchronize()
            }
        }
        guard manager.fileExists(atPath:bundle.appendingPathComponent("metadata.json").path), manager.fileExists(atPath:bundle.appendingPathComponent("tokenizer/tokenizer.json").path) else { throw RecoveryModelStore.Failure.invalidModel }
        succeeded = true
    }
    func delete(_ runtime: String) {
        guard !busy, leases.isEmpty else { return }; busy = true; failure = nil
        task = Task { @MainActor in
            defer { busy = false; task = nil }
            do { try await store.delete(runtime:runtime); installed[runtime] = nil; message = NSLocalizedString("AIモデルを削除しました。", comment: "Download, storage, or deletion status for an on-device AI model.") }
            catch { message = nil; failure = NSLocalizedString("AIモデルを削除できませんでした。", comment: "Download, storage, or deletion status for an on-device AI model.") }
        }
    }
    func cancel() { control?.cancel(); task?.cancel() }
}
