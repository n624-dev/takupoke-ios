import BackgroundTasks
import Foundation

@MainActor enum BackgroundRefresh {
    /// The identifier the installed app may schedule; the signing tool can have renamed it (#261).
    static let identifier = BackgroundRefreshIdentifier.permitted(
        in: Bundle.main.infoDictionary, bundleID: Bundle.main.bundleIdentifier)
    private static let diagnosticsKey = "backgroundRefreshDiagnostics"
    /// Whether a request was already sent since the app was last in the foreground (#261).
    private static var requestedInThisBackground = false

    /// Moving to the background asks for the next run once; repeated scene changes in the same
    /// background period do not send it again.
    static func scheduleOnEnteringBackground() {
        guard !requestedInThisBackground else { return }
        schedule()
    }

    /// The foreground ends the background period, so the next move to the background asks again.
    static func noteForeground() { requestedInThisBackground = false }

    /// A run used up its request, so it always asks for the next one.
    static func schedule() {
        requestedInThisBackground = true
        schedule(at: Date(), defaults: .standard) { try BGTaskScheduler.shared.submit($0) }
    }

    static func schedule(at date: Date, defaults: UserDefaults,
                         submit: (BGAppRefreshTaskRequest) throws -> Void) {
        let request = BGAppRefreshTaskRequest(identifier: identifier)
        // At least an hour later; iOS decides when, and hourly runs are not guaranteed.
        request.earliestBeginDate = date.addingTimeInterval(60 * 60)
        var state = diagnostics(defaults: defaults)
        state.lastAttemptAt = date
        do {
            // The scheduler replaces an unexecuted request for the same identifier.
            try submit(request)
            state.reservation = .scheduled
            state.lastScheduledAt = date
            state.lastErrorCode = nil
        } catch {
            switch (error as? BGTaskScheduler.Error)?.code {
            case .unavailable: state.reservation = .unavailable
            case .notPermitted: state.reservation = .notPermitted
            case .tooManyPendingTaskRequests: state.reservation = .pendingLimit
            default: state.reservation = .otherFailure
            }
            state.lastErrorCode = (error as NSError).code
        }
        save(state, defaults: defaults)
    }

    /// Whether iOS holds a request for this app now; nil when it could not be read.
    static func pendingRequestExists() async -> Bool? {
        let id = identifier
        return await BGTaskScheduler.shared.pendingTaskRequests().contains { $0.identifier == id }
    }

    static func recordExecution(at date: Date = Date(), defaults: UserDefaults = .standard) {
        var state = diagnostics(defaults: defaults)
        state.lastExecutionAt = date
        state.lastExecutionFinishedAt = nil
        state.lastExecutionResult = nil
        save(state, defaults: defaults)
    }

    static func recordExecutionEnd(_ result: BackgroundRefreshDiagnostics.Execution, at date: Date = Date(),
                                   defaults: UserDefaults = .standard) {
        var state = diagnostics(defaults: defaults)
        state.lastExecutionFinishedAt = date
        state.lastExecutionResult = result
        save(state, defaults: defaults)
    }

    static func diagnostics(defaults: UserDefaults = .standard) -> BackgroundRefreshDiagnostics {
        defaults.data(forKey: diagnosticsKey)
            .flatMap { try? PropertyListDecoder().decode(BackgroundRefreshDiagnostics.self, from: $0) }
            ?? BackgroundRefreshDiagnostics()
    }

    private static func save(_ state: BackgroundRefreshDiagnostics, defaults: UserDefaults) {
        guard let data = try? PropertyListEncoder().encode(state) else { return }
        defaults.set(data, forKey: diagnosticsKey)
    }
}
