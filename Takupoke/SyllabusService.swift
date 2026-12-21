import Foundation

struct SyllabusService {
    let baseURL: URL
    let network: URLSession

    func revision(installed: String?) async throws -> MappingRevisionResult {
        try await MappingService(baseURL: baseURL, network: network)
            .checkRevision(installed: installed, path: "syllabus-revision")
    }

    func download(token: String, revision: String) async throws -> SavedSyllabus {
        guard MappingPackage.validRevision(revision), !token.isEmpty else { throw SyllabusError.invalidData }
        var request = URLRequest(url: baseURL.appendingPathComponent("syllabus"))
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (body, response) = try await BoundedHTTPResponse.read(request, using: network, maximum: SyllabusData.maximumBytes)
        try Task.checkCancellation()
        if response.statusCode == 401 || response.statusCode == 403 { throw SyllabusError.authentication }
        guard response.statusCode == 200,
              response.value(forHTTPHeaderField: "Content-Type")?.lowercased().hasPrefix("application/json") == true else {
            throw SyllabusError.unavailable
        }
        guard response.value(forHTTPHeaderField: "X-Syllabus-Revision") == revision else { throw SyllabusError.changed }
        let data: SyllabusData
        do { data = try JSONDecoder().decode(SyllabusData.self, from: body).validated() }
        catch { throw SyllabusError.invalidData }
        return SavedSyllabus(revision: revision, fetchedAt: Date(), data: data)
    }
}
