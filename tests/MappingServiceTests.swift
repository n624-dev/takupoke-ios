import XCTest
import Foundation
@testable import TakupokeParsing

final class MappingServiceTests: XCTestCase {
    private let revision = String(repeating: "A", count: 43)

    private final class StubProtocol: URLProtocol {
        override class func canInit(with request: URLRequest) -> Bool { true }
        override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
        override func startLoading() {
            let revision = String(repeating: "A", count: 43)
            let status: Int
            let headers: [String: String]
            let body: Data
            switch (request.url?.host ?? "", request.url?.path ?? "") {
            case ("unchanged.example.test", let path)
                where ["/v2/syllabus/revision", "/v2/links/public/revision", "/timetable-times-revision"].contains(path) &&
                      request.value(forHTTPHeaderField: "If-None-Match") == "\"\(revision)\"" &&
                      request.value(forHTTPHeaderField: "Authorization") == nil:
                status = 304; headers = ["ETag": "\"\(revision)\""]; body = Data()
            case (let host, let path)
                where ["wrong-tag.example.test", "missing-tag.example.test", "weak-tag.example.test"].contains(host) &&
                      ["/v2/syllabus/revision", "/v2/links/public/revision", "/timetable-times-revision"].contains(path) &&
                      request.value(forHTTPHeaderField: "If-None-Match") == "\"\(revision)\"" &&
                      request.value(forHTTPHeaderField: "Authorization") == nil:
                status = 304; body = Data()
                switch host {
                case "wrong-tag.example.test": headers = ["ETag": "\"" + String(repeating: "B", count: 43) + "\""]
                case "weak-tag.example.test": headers = ["ETag": "W/\"\(revision)\""]
                default: headers = [:]
                }
            case ("changed.example.test", let path)
                where ["/v2/syllabus/revision", "/v2/links/public/revision"].contains(path) &&
                      request.value(forHTTPHeaderField: "Authorization") == nil:
                status = 200; headers = ["ETag": "\"\(revision)\""]; body = Data()
            case ("outside.example.test", "/v2/links/campus/revision")
                where request.value(forHTTPHeaderField: "Authorization") == nil:
                status = 403; headers = [:]; body = Data(#"{"error":{"code":"OUTSIDE_SCHOOL_NETWORK"}}"#.utf8)
            default:
                status = 400; headers = [:]; body = Data()
            }
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1",
                                           headerFields: headers)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: body)
            client?.urlProtocolDidFinishLoading(self)
        }
        override func stopLoading() {}
    }

    private func service(host: String) -> (MappingService, URLSession) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        let session = URLSession(configuration: configuration)
        return (MappingService(baseURL: URL(string: "https://\(host)/")!, network: session), session)
    }

    func testARefusalKeepsItsReasonOnlyWhenItIsWanted() async throws {
        let (service, network) = service(host: "outside.example.test")
        defer { network.invalidateAndCancel() }
        let path = "v2/links/campus/revision"
        do {
            _ = try await service.checkRevision(installed: nil, path: path, refusalMaximum: 4096, failure: LinksResponse.failure)
            XCTFail("A refusal is not a revision")
        } catch LinksError.outsideSchoolNetwork {}
        do {
            _ = try await service.checkRevision(installed: nil, path: path, failure: LinksResponse.failure)
            XCTFail("A refusal is not a revision")
        } catch LinksError.unavailable {}
        do {
            _ = try await service.checkRevision(installed: nil, path: path, refusalMaximum: 4)
            XCTFail("An oversized answer was read")
        } catch is BoundedHTTPResponse.Failure {}
    }

    func testBothRevisionEndpointsDistinguishMissingSameAndChangedData() async throws {
        for path in ["v2/syllabus/revision", "v2/links/public/revision"] {
            let (changed, firstNetwork) = service(host: "changed.example.test")
            defer { firstNetwork.invalidateAndCancel() }
            let missing = try await changed.checkRevision(installed: nil, path: path)
            XCTAssertEqual(missing, .available(revision))
            let same = try await changed.checkRevision(installed: revision, path: path)
            XCTAssertEqual(same, .unchanged)
            let newer = try await changed.checkRevision(installed: String(repeating: "B", count: 43), path: path)
            XCTAssertEqual(newer, .available(revision))
            let (unchanged, secondNetwork) = service(host: "unchanged.example.test")
            defer { secondNetwork.invalidateAndCancel() }
            let conditional = try await unchanged.checkRevision(installed: revision, path: path)
            XCTAssertEqual(conditional, .unchanged)
        }
    }

    func testRevisionFailureIsNotReportedAsCurrentForEitherEndpoint() async throws {
        let (service, network) = service(host: "failure.example.test")
        defer { network.invalidateAndCancel() }
        for path in ["v2/syllabus/revision", "v2/links/public/revision"] {
            do {
                _ = try await service.checkRevision(installed: revision, path: path)
                XCTFail("A failed check must not clear an available update")
            } catch MappingError.unavailable { }
        }
    }

    func testNotModifiedRequiresMatchingValidatorForAllDistributedData() async throws {
        for path in ["v2/syllabus/revision", "v2/links/public/revision", "timetable-times-revision"] {
            for host in ["wrong-tag.example.test", "missing-tag.example.test"] {
                let (service, network) = service(host: host)
                defer { network.invalidateAndCancel() }
                do {
                    _ = try await service.checkRevision(installed: revision, path: path)
                    XCTFail("Accepted 304 without the matching revision for \(path) at \(host)")
                } catch MappingError.invalidResponse { }
            }
            for host in ["unchanged.example.test", "weak-tag.example.test"] {
                let (service, network) = service(host: host)
                defer { network.invalidateAndCancel() }
                let matched = try await service.checkRevision(installed: revision, path: path)
                XCTAssertEqual(matched, .unchanged)
            }
        }
    }

}
