import Foundation

struct MappingService {
    let baseURL: URL
    let network: URLSession

    /// `failure` explains an answer without a revision. It receives the body of a refusal of up to `refusalMaximum` bytes.
    /// `inspect` receives the response of a confirmed revision, for what else its headers say.
    func checkRevision(installed: String?, path: String, refusalMaximum: Int = 0, inspect: (HTTPURLResponse) -> Void = { _ in },
                       failure: (Int, Data) -> Error = { _, _ in MappingError.unavailable }) async throws -> MappingRevisionResult {
        var request = URLRequest(url: baseURL.appendingPathComponent(path))
        request.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        let requestedTag = installed.flatMap { revision in
            revision.utf8.count == 43 && MappingRevisionResult.isValidRevision(revision) ? "\"\(revision)\"" : nil
        }
        request.setValue(requestedTag, forHTTPHeaderField: "If-None-Match")
        let (data, response) = try await BoundedHTTPResponse.read(request, using: network, maximum: 0, refusalMaximum: refusalMaximum)
        switch response.statusCode {
        case 304:
            guard let requestedTag, let receivedTag = response.value(forHTTPHeaderField: "ETag"),
                  receivedTag == requestedTag || receivedTag == "W/\(requestedTag)" else {
                throw MappingError.invalidResponse
            }
            inspect(response)
            return .unchanged
        case 200:
            guard let etag = response.value(forHTTPHeaderField: "ETag"), etag.count == 45,
                  etag.first == "\"", etag.last == "\"" else { throw MappingError.invalidResponse }
            let revision = String(etag.dropFirst().dropLast())
            guard MappingRevisionResult.isValidRevision(revision) else { throw MappingError.invalidResponse }
            inspect(response)
            return revision == installed ? .unchanged : .available(revision)
        default:
            throw failure(response.statusCode, data)
        }
    }
}
