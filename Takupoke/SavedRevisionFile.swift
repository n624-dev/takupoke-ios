import Foundation

/// Revisioned JSON caches share a recovery boundary. A broken directory
/// prevents installation, while a bad current.json can still be replaced.
struct SavedRevisionFile<Value: Decodable & Sendable>: Sendable {
    let file: URL
    let current: Value?
    let confirmation: DistributedRevisionConfirmation?
    let invalid: Bool

    private static func location(_ override: URL?, name: String) throws -> URL {
        if let override { return override }
        return try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent(name, isDirectory: true)
    }

    /// Removes a saved file of an earlier format.
    static func discard<Old: Decodable>(directory override: URL?, name: String, where isEarlier: (Old) -> Bool) throws {
        let file = try location(override, name: name).appendingPathComponent("current.json")
        guard let bytes = try? Data(contentsOf: file), let old = try? JSONDecoder().decode(Old.self, from: bytes), isEarlier(old) else { return }
        try FileManager.default.removeItem(at: file)
    }

    static func read(directory override: URL?, name: String, maximumBytes: Int,
                     validate: (Value) throws -> DistributedRevisionConfirmation.Installation) throws -> Self {
        let directory = try location(override, name: name)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        #if os(iOS)
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: directory.path)
        #endif
        var protectedDirectory = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try protectedDirectory.setResourceValues(values)
        let file = directory.appendingPathComponent("current.json")
        guard FileManager.default.fileExists(atPath: file.path) else {
            return Self(file: file, current: nil, confirmation: nil, invalid: false)
        }
        do {
            guard let size = try file.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                  size <= maximumBytes else { throw MappingError.storage }
            let saved = try JSONDecoder().decode(Value.self, from: Data(contentsOf: file))
            let installation = try validate(saved)
            return Self(file: file, current: saved, confirmation: .load(beside: file, installation: installation), invalid: false)
        } catch {
            return Self(file: file, current: nil, confirmation: nil, invalid: true)
        }
    }
}
