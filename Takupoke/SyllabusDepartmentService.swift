import Foundation

/// The syllabus of one department. It is public, so it is obtained without a sign-in.
struct SyllabusDepartmentService {
    /// Nothing is distributed for the department yet. This is not a failure.
    struct NotDistributed: Error {}

    struct Download: Sendable {
        let library: SyllabusLibrary
        /// What is written to the device.
        let bytes: Data
    }

    let baseURL: URL
    let network: URLSession

    func revision(departmentID: String, installed: String?) async throws -> MappingRevisionResult {
        try await MappingService(baseURL: baseURL, network: network)
            .checkRevision(installed: installed, path: "v3/syllabus/\(departmentID)/revision", failure: { status, _ in
                status == 404 ? NotDistributed() : SyllabusError.unavailable
            })
    }

    func download(departmentID: String) async throws -> Download {
        var request = URLRequest(url: baseURL.appendingPathComponent("v3/syllabus/\(departmentID)"))
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (body, response) = try await BoundedHTTPResponse.read(request, using: network, maximum: SyllabusDepartmentData.maximumBytes)
        try Task.checkCancellation()
        if response.statusCode == 404 { throw NotDistributed() }
        guard response.statusCode == 200,
              response.value(forHTTPHeaderField: "Content-Type")?.lowercased().hasPrefix("application/json") == true else {
            throw SyllabusError.unavailable
        }
        guard let revision = response.value(forHTTPHeaderField: "X-Syllabus-Revision"),
              MappingRevisionResult.isValidRevision(revision) else { throw SyllabusError.invalidData }
        // About 1 MB of text: it is decoded and encoded off the main actor, whoever calls.
        let preparation = Task.detached(priority: .userInitiated) { () throws -> Download in
            let data: SyllabusDepartmentData
            do { data = try JSONDecoder().decode(SyllabusDepartmentData.self, from: body).validated() }
            catch { throw SyllabusError.invalidData }
            guard data.departmentId == departmentID else { throw SyllabusError.invalidData }
            let saved = SavedSyllabusDepartment(revision: revision, fetchedAt: Date(), data: data)
            let encoder = JSONEncoder()
            encoder.outputFormatting = .withoutEscapingSlashes
            guard let bytes = try? encoder.encode(saved) else { throw SyllabusError.storage }
            return Download(library: SyllabusLibrary(saved), bytes: bytes)
        }
        return try await withTaskCancellationHandler { try await preparation.value } onCancel: { preparation.cancel() }
    }
}
