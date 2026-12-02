import Foundation
import CryptoKit
import ZIPFoundation

enum SimulatorMappingWarningFixture {
    static let syntheticAccessToken = "fictional-mapping-transport"
    private static let revision = String(repeating: "Z", count: 43)
    private static let version = "fixture-v2"
    private static var arguments: [String] { ProcessInfo.processInfo.arguments }
    static var enabled: Bool {
        !Set(arguments).isDisjoint(with: ["--warning-mapping-package", "--warning-mapping-save", "--warning-mapping-repair"])
    }

    static func prepare(_ base: URL) throws {
        if arguments.contains("--warning-mapping-cache-unreadable") {
            let path = base.appendingPathComponent("NameMappings/mappings.sqlite")
            try Data("fictional corrupt mapping SQLite header".utf8).write(to: path, options: .atomic)
        }
    }

    static func checkWrite() throws {
        if arguments.contains("--warning-mapping-save") { throw CocoaError(.fileWriteUnknown) }
    }

    static func reply(to protocolInstance: URLProtocol) -> Bool {
        let request = protocolInstance.request
        guard enabled, let url = request.url, url.host == "fixture.example.test", url.path == "/mappings/current",
              request.httpMethod == "GET",
              request.value(forHTTPHeaderField: "Authorization") == "Bearer " + syntheticAccessToken else { return false }
        do {
            let bytes = arguments.contains("--warning-mapping-package")
                ? Data("fictional invalid ZIP".utf8)
                : try package()
            guard let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                headerFields: ["Content-Type": "application/zip", "Content-Length": String(bytes.count),
                               "X-Mapping-Version": version, "X-Mapping-Revision": revision, "ETag": "\"fictional-map\""]) else {
                throw URLError(.badServerResponse)
            }
            protocolInstance.client?.urlProtocol(protocolInstance, didReceive: response, cacheStoragePolicy: .notAllowed)
            protocolInstance.client?.urlProtocol(protocolInstance, didLoad: bytes)
            protocolInstance.client?.urlProtocolDidFinishLoading(protocolInstance)
        } catch {
            protocolInstance.client?.urlProtocol(protocolInstance, didFailWithError: error)
        }
        return true
    }

    private static func package() throws -> Data {
        let mappings = Data(#"{"subjects":[{"alias":"架空科目A","fullName":"架空の更新済み科目A"}],"teachers":[],"rooms":[]}"#.utf8)
        let checksum = SHA256.hash(data: mappings).map { String(format: "%02x", $0) }.joined()
        let manifestObject: [String: Any] = [
            "schemaVersion": 1, "version": version, "publishedAt": "2032-01-02T03:04:05Z",
            "mappings": ["sha256": checksum, "bytes": mappings.count],
        ]
        let manifest = try JSONSerialization.data(withJSONObject: manifestObject)
        let zip = try Archive(data: Data(), accessMode: .create)
        for (name, data) in [("manifest.json", manifest), ("mappings.json", mappings)] {
            try zip.addEntry(with: name, type: .file, uncompressedSize: Int64(data.count)) { offset, length in
                let start = Int(offset)
                return data.subdata(in: start..<(start + length))
            }
        }
        guard let bytes = zip.data else { throw CocoaError(.fileReadCorruptFile) }
        return bytes
    }
}
