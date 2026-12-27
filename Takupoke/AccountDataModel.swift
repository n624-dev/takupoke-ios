import SwiftUI

/// The user signs in with the school account to obtain the lesson times; nothing else needs it.
/// Tokens are cached only in memory until expiry.
@MainActor
final class AccountDataModel: ObservableObject {
    @Published private(set) var busy = false
    private let oidc = MappingOIDC()
    private var task: Task<Void, Never>?

    func refresh(times: TimetableTimesModel) async {
        guard !busy, !times.busy else { return }
        busy = true
        let operation = Task {
            let network = LinksModel.networkSession()
            defer { network.invalidateAndCancel(); busy = false; task = nil }
            await BoundedHTTPResponse.$communicationBudget.withValue(.init()) {
                do {
                    guard case .available(let revision) = try await times.revision() else { return }
                    let token = try await oidc.accessToken(using: network)
                    try Task.checkCancellation()
                    do { try await times.download(token: token, revision: revision, network: network) }
                    catch { reject(token, after: error); throw error }
                } catch {
                    if !Task.isCancelled, !(error is CancellationError) { times.report(error) }
                }
            }
        }
        task = operation
        await operation.value
    }

    /// The server can refuse a token before its expiry; keeping it would fail every retry in the same way.
    private func reject(_ token: String, after error: Error) {
        switch error {
        case MappingError.authentication, TimetableTimesError.authentication: oidc.discard(token)
        default: break
        }
    }

    func stopForRetention() async {
        cancel()
        await task?.value
    }

    func cancel() {
        task?.cancel()
        oidc.cancel()
    }
}
