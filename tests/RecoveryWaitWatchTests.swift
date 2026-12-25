import Foundation
import XCTest
@testable import TakupokeParsing

@MainActor
final class RecoveryWaitWatchTests: XCTestCase {
    /// Seconds pass only when the test says so.
    @MainActor private final class Clock {
        private var waiting: [CheckedContinuation<Void, Error>] = []
        func second() async throws {
            try Task.checkCancellation()
            try await withCheckedThrowingContinuation { waiting.append($0) }
        }
        func pass(_ seconds: Int) async {
            for _ in 0..<seconds {
                await settle()
                let due = waiting; waiting = []
                due.forEach { $0.resume() }
            }
            await settle()
        }
        func settle() async { for _ in 0..<20 { await Task.yield() } }
        func stop() { waiting.forEach { $0.resume(throwing: CancellationError()) }; waiting = [] }
    }

    private let clock = Clock()
    private func watch() -> RecoveryWaitWatch<String> {
        let clock = clock
        return .init(slowAfter: 3, endingLimit: 2, second: { try await clock.second() })
    }

    func testLongRunAsksOnceAndOnlyWhileItRuns() async {
        let watch = watch()
        var published: [RecoveryWaitWatch<String>.State] = []
        watch.publish = { published.append($0) }
        watch.runningChanged(true)
        await clock.pass(2)
        XCTAssertFalse(watch.state.takingLong)
        await clock.pass(1)
        XCTAssertTrue(watch.state.takingLong)
        watch.continueWaiting()
        await clock.pass(6)
        XCTAssertFalse(watch.state.takingLong, "The user already chose to go on")

        watch.runningChanged(false)
        watch.runningChanged(true)
        await clock.pass(2)
        watch.runningChanged(false)
        await clock.pass(3)
        XCTAssertFalse(watch.state.takingLong, "A run that ended earlier must not be reported")
        XCTAssertEqual(published.map(\.takingLong), [true, false])
        clock.stop()
    }

    func testCanceledWorkIsReportedPerDocumentUntilItReallyEnds() async {
        let watch = watch()
        watch.endingChanged(["fictional-exam"])
        await clock.pass(1)
        watch.endingChanged(["fictional-exam", "fictional-return"])
        await clock.pass(1)
        XCTAssertEqual(watch.state.notEnding, ["fictional-exam"])
        // A new run of another document does not hide the one that has not ended.
        watch.runningChanged(true)
        XCTAssertEqual(watch.state.notEnding, ["fictional-exam"])
        watch.endingChanged(["fictional-return"])
        XCTAssertTrue(watch.state.notEnding.isEmpty)
        watch.endingChanged([])
        await clock.pass(4)
        XCTAssertTrue(watch.state.notEnding.isEmpty, "Work that ended must not be reported later")
        clock.stop()
    }
}
