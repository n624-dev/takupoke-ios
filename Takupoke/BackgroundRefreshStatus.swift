import Foundation

/// The app refresh task's identifier (#261).
enum BackgroundRefreshIdentifier {
    /// The identifier in the distributed app's BGTaskSchedulerPermittedIdentifiers.
    static let declared = "io.github.n624dev.takupoke.refresh"

    /// AltStore adds the signing team to the bundle identifier, and AltStore Classic 2.3 renames the permitted
    /// identifiers with it. iOS refuses an identifier that is not in the installed app's list, so the
    /// renamed one is used when it is listed there; a tool that leaves the list alone keeps the declared one.
    static func permitted(in info: [String: Any]?, bundleID: String?) -> String {
        let listed = info?["BGTaskSchedulerPermittedIdentifiers"] as? [String] ?? []
        guard let bundleID else { return declared }
        let renamed = bundleID + ".refresh"
        return listed.contains(renamed) ? renamed : declared
    }
}

/// What the app recorded about background updates (#257, #261). It holds times, fixed result
/// kinds and the scheduler's error code only: no names, addresses, file names or contents.
struct BackgroundRefreshDiagnostics: Codable, Equatable {
    enum Reservation: String, Codable {
        case scheduled, unavailable, notPermitted, pendingLimit, otherFailure
    }

    /// How the last background run ended.
    enum Execution: String, Codable {
        /// Every check of the run finished.
        case completed
        /// iOS ended the run's time before the checks finished.
        case cancelled
        /// The app was opened during the run, and its own checks took over.
        case interrupted
        /// The run checked nothing: the saved data was locked or could not be prepared.
        case skipped
    }

    var reservation: Reservation?
    var lastAttemptAt: Date?
    var lastScheduledAt: Date?
    /// When the last background run started.
    var lastExecutionAt: Date?
    var lastExecutionFinishedAt: Date? = nil
    var lastExecutionResult: Execution? = nil
    /// The scheduler's error code for the last failed request, when it gave one.
    var lastErrorCode: Int? = nil
}

/// The short state on the status screen (#261). The details screen keeps the request, the
/// current reservation and the run apart.
enum BackgroundRefreshState: Equatable {
    case scheduled, disabled, unavailable, notPermitted, pendingLimit, otherFailure, unknown

    /// - Parameters:
    ///   - deniedInSettings: true only when iOS reports that the setting is off.
    ///   - pending: whether iOS holds a request now; nil while that is not known.
    static func derive(_ record: BackgroundRefreshDiagnostics, deniedInSettings: Bool, pending: Bool?) -> Self {
        if deniedInSettings { return .disabled }
        switch record.reservation {
        case .unavailable: return .unavailable
        case .notPermitted: return .notPermitted
        case .pendingLimit: return .pendingLimit
        case .otherFailure: return .otherFailure
        case .scheduled, nil: return pending == true ? .scheduled : .unknown
        }
    }
}
