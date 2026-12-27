import Foundation

/// The syllabus is public, so it is obtained without a sign-in.
struct SyllabusService {
    let baseURL: URL
    let network: URLSession

    func revision(installed: String?) async throws -> MappingRevisionResult {
        try await MappingService(baseURL: baseURL, network: network)
            .checkRevision(installed: installed, path: "v2/syllabus/revision")
    }

    func download() async throws -> SavedSyllabus {
        var request = URLRequest(url: baseURL.appendingPathComponent("v2/syllabus"))
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (body, response) = try await BoundedHTTPResponse.read(request, using: network, maximum: SyllabusData.maximumBytes)
        try Task.checkCancellation()
        guard response.statusCode == 200,
              response.value(forHTTPHeaderField: "Content-Type")?.lowercased().hasPrefix("application/json") == true else {
            throw SyllabusError.unavailable
        }
        guard let revision = response.value(forHTTPHeaderField: "X-Syllabus-Revision"),
              MappingRevisionResult.isValidRevision(revision) else { throw SyllabusError.invalidData }
        let data: SyllabusData
        do { data = try JSONDecoder().decode(SyllabusData.self, from: body).validated() }
        catch { throw SyllabusError.invalidData }
        return SavedSyllabus(revision: revision, fetchedAt: Date(), data: data)
    }
}
