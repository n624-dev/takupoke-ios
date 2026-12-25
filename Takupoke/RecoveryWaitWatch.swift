import Foundation

/// Tells the recovery screen when a recovery takes long, and when a canceled one does not end
/// (#211). It never stops anything: Vision can keep running after a cancellation, and only the
/// user decides whether to wait, cancel or reopen the app.
@MainActor
final class RecoveryWaitWatch<Kind: Hashable> {
    struct State: Equatable {
        /// The running recovery passed `slowAfter` and the user has not yet chosen to go on.
        var takingLong = false
        /// Canceled work of these documents is still running after `endingLimit`.
        var notEnding = Set<Kind>()
    }

    private(set) var state = State() { didSet { if state != oldValue { publish?(state) } } }
    var publish: ((State) -> Void)?
    private let slowAfter: Int
    private let endingLimit: Int
    private let second: () async throws -> Void
    private var slowTimer: Task<Void, Never>?
    private var endingTimers: [Kind: Task<Void, Never>] = [:]

    init(slowAfter: Int, endingLimit: Int,
         second: @escaping () async throws -> Void = { try await Task.sleep(nanoseconds: 1_000_000_000) }) {
        self.slowAfter = slowAfter; self.endingLimit = endingLimit; self.second = second
    }

    func runningChanged(_ running: Bool) {
        slowTimer?.cancel(); slowTimer = nil
        state.takingLong = false
        guard running else { return }
        slowTimer = timer(slowAfter) { $0.state.takingLong = true }
    }

    /// The user chose to go on. The cancel button stays; the question is not repeated.
    func continueWaiting() { state.takingLong = false }

    func endingChanged(_ kinds: Set<Kind>) {
        for kind in Array(endingTimers.keys) where !kinds.contains(kind) {
            endingTimers.removeValue(forKey: kind)?.cancel()
        }
        state.notEnding.formIntersection(kinds)
        for kind in kinds where endingTimers[kind] == nil {
            endingTimers[kind] = timer(endingLimit) { $0.state.notEnding.insert(kind) }
        }
    }

    /// Counts seconds one by one: while iOS suspends the app neither the recovery nor the count
    /// goes on, whereas one long sleep would be over at once when the app comes back.
    private func timer(_ seconds: Int, _ reached: @escaping @MainActor (RecoveryWaitWatch) -> Void) -> Task<Void, Never> {
        let second = second
        return Task { @MainActor [weak self] in
            for _ in 0..<seconds {
                do { try await second() } catch { return }
            }
            guard !Task.isCancelled, let self else { return }
            reached(self)
        }
    }
}

enum RecoveryWaitLimits {
    /// Recognizing twelve pages, the most that recovery accepts, took 90 and 148 seconds on the test Macs (#211).
    static let slowAfter = 180
    /// Canceled recognition ended within 0.1 seconds there. The rest is for work that was not measured.
    static let endingLimit = 60
}
