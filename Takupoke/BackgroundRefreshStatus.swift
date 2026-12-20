import Foundation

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
        /// The run started while the saved data was locked or another run was still going.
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
