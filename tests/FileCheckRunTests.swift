import Foundation
import XCTest
@testable import TakupokeParsing

private extension FileCheckRun {
    /// Treats every given status as the request of this run's own check operation.
    mutating func updateOwn(statuses: [FileRefreshDiagnostics.Source: FilePipeline.Status], cancelled: Bool = false) {
        adopt(operations: statuses.mapValues { (id: $0.requestID, startedAt: $0.startedAt) })
        update(statuses: statuses, cancelled: cancelled)
    }
}

/// The manual check of selected timetable files reports its own progress and result (#237).
final class FileCheckRunTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 2_000_000_000)

    private func status(_ stage: FilePipeline.Stage, reason: FilePipeline.Reason = .manual, startedAfter offset: TimeInterval = 1,
                        finished: Bool = true, sameContent: Bool = false, request: UUID = UUID()) -> FilePipeline.Status {
        var value = FilePipeline.Status(id: UUID(), requestID: request, reason: reason, stage: stage, waitingForWorker: false, attempt: 0,
                                        startedAt: start.addingTimeInterval(offset))
        value.sameContent = sameContent
        if finished {
            value.finishedAt = start.addingTimeInterval(offset + 5)
            value.requestFinishedAt = value.finishedAt
            value.requestResult = stage == .cancelled ? .cancelled : [.succeeded, .unchanged].contains(stage) ? .succeeded : .failed("架空の失敗")
        }
        return value
    }

    func testProgressCountsFinishedFilesAndNamesTheCurrentStep() {
        var run = FileCheckRun(sources: [.changes, .timetable, .exam], startedAt: start)
        XCTAssertEqual(run.sources, [.timetable, .changes, .exam])
        run.updateOwn(statuses: [.timetable: status(.unchanged), .changes: status(.parsing, finished: false)])
        XCTAssertFalse(run.isFinished)
        XCTAssertEqual(run.completedCount, 1)
        XCTAssertEqual(run.progressTitle, "更新を確認中 — 1/3ファイル完了")
        XCTAssertEqual(run.progressDetail, "時間割変更を読み取り中")
        XCTAssertNil(run.resultMessage)
    }

    func testAllUnchangedStillReportsTheCompletedCheck() {
        var run = FileCheckRun(sources: [.timetable, .changes], startedAt: start)
        run.updateOwn(statuses: [.timetable: status(.unchanged), .changes: status(.unchanged, startedAfter: 3)])
        XCTAssertTrue(run.isFinished)
        XCTAssertEqual(run.finishedAt, start.addingTimeInterval(8))
        XCTAssertEqual(run.resultMessage, "2ファイルを確認しました。変更はありません。")
        XCTAssertEqual(run.resultTone, .good)
    }

    func testUpdatedReanalyzedAndUnchangedAreDistinguished() {
        var run = FileCheckRun(sources: [.timetable, .changes, .exam, .examReturn], startedAt: start)
        run.updateOwn(statuses: [.timetable: status(.succeeded), .changes: status(.succeeded, sameContent: true),
                              .exam: status(.unchanged), .examReturn: status(.unchanged)])
        XCTAssertEqual(run.outcome(.timetable), .updated)
        XCTAssertEqual(run.outcome(.changes), .reanalyzed)
        XCTAssertEqual(run.resultMessage, "1ファイルを更新しました。1ファイルは変更がなく、解析結果を更新しました。ほか2ファイルに変更はありません。")
    }

    func testPartialFailureNamesTheFileAndIsNotReportedAsAllGood() {
        var run = FileCheckRun(sources: [.timetable, .changes, .exam], startedAt: start)
        run.updateOwn(statuses: [.timetable: status(.unchanged), .changes: status(.timedOut), .exam: status(.unchanged)])
        XCTAssertEqual(run.resultMessage, "ほか2ファイルに変更はありません。時間割変更は確認できませんでした。")
        XCTAssertEqual(run.resultTone, .attention)
    }

    func testCancellationReportsHowManyFilesFinished() {
        var run = FileCheckRun(sources: [.timetable, .changes, .exam, .examReturn], startedAt: start)
        run.updateOwn(statuses: [.timetable: status(.unchanged), .changes: status(.unchanged), .exam: status(.cancelled)], cancelled: true)
        XCTAssertTrue(run.isFinished)
        XCTAssertEqual(run.outcome(.examReturn), .cancelled)
        XCTAssertEqual(run.resultMessage, "更新確認を中止しました。2/4ファイルの確認が完了しています。")
        XCTAssertEqual(run.resultTone, .neutral)
    }

    func testOlderOrAutomaticStatusesAreNotThisRunsAnswer() {
        var run = FileCheckRun(sources: [.timetable], startedAt: start)
        run.updateOwn(statuses: [.timetable: status(.failed, startedAfter: -10)])
        XCTAssertEqual(run.outcome(.timetable), .pending)
        run.updateOwn(statuses: [.timetable: status(.unchanged, reason: .automatic)])
        XCTAssertEqual(run.outcome(.timetable), .pending)
        XCTAssertFalse(run.isFinished)
    }

    func testRetryInProgressAndDeferredFilesKeepWaiting() {
        var run = FileCheckRun(sources: [.timetable, .changes], deferred: [.changes], startedAt: start)
        XCTAssertEqual(run.outcome(.changes), .waitingForPrevious)
        // A transient failure goes back to the queue under the same request; it is not the answer yet.
        run.updateOwn(statuses: [.timetable: status(.queued, finished: false)])
        XCTAssertEqual(run.outcome(.timetable), .running(.queued))
        XCTAssertEqual(run.progressDetail, "通常時間割の確認を待っています\n時間割変更は前の処理の終了を待っています。")
        run.updateOwn(statuses: [.timetable: status(.unchanged), .changes: status(.unchanged, startedAfter: 20)])
        XCTAssertTrue(run.isFinished)
    }

    func testFilesWithoutAnyAnswerAreReportedAsNotChecked() {
        var run = FileCheckRun(sources: [.timetable, .changes], startedAt: start)
        run.updateOwn(statuses: [.timetable: status(.unchanged)])
        run.finishRemaining(at: start.addingTimeInterval(30))
        XCTAssertEqual(run.outcome(.changes), .failed)
        XCTAssertEqual(run.finishedAt, start.addingTimeInterval(30))
        XCTAssertEqual(run.resultMessage, "ほか1ファイルに変更はありません。時間割変更は確認できませんでした。")
    }

    func testEmptyRunIsFinishedWithoutAMessage() {
        let run = FileCheckRun(sources: [], startedAt: start)
        XCTAssertTrue(run.isFinished)
        XCTAssertNil(run.resultMessage)
    }

    func testFailedFilesDoNotCountAsCheckedWhenCancelled() {
        var run = FileCheckRun(sources: [.timetable, .changes, .exam], startedAt: start)
        run.updateOwn(statuses: [.timetable: status(.unchanged), .changes: status(.failed)], cancelled: true)
        XCTAssertEqual(run.resultMessage, "更新確認を中止しました。1/3ファイルの確認が完了しています。")
    }

    func testCancellingAModelEndsFilesThatNeverStartedAsCancelled() {
        var run = FileCheckRun(sources: [.timetable, .changes, .exam], deferred: [.changes], startedAt: start)
        let reading = status(.parsing, finished: false)
        run.updateOwn(statuses: [.timetable: reading])
        run.cancel([.timetable, .changes], at: start.addingTimeInterval(4))
        // The running file reports its own end; the waiting one has nothing left to wait for.
        XCTAssertEqual(run.outcome(.timetable), .running(.parsing))
        XCTAssertEqual(run.outcome(.changes), .cancelled)
        XCTAssertEqual(run.outcome(.exam), .pending, "another model's file is not cancelled")
        run.updateOwn(statuses: [.timetable: status(.cancelled, request: reading.requestID), .exam: status(.unchanged)])
        XCTAssertTrue(run.isFinished)
        XCTAssertEqual(run.resultTone, .neutral)
    }

    func testRetryWaitAndWorkerWaitAreNotShownAsSaving() {
        var run = FileCheckRun(sources: [.timetable, .changes], startedAt: start)
        var waiting = status(.cancelled, finished: false)
        waiting.waitingForWorker = true
        run.updateOwn(statuses: [.timetable: status(.timedOut, finished: false), .changes: waiting])
        XCTAssertEqual(run.outcome(.timetable), .running(.timedOut))
        XCTAssertEqual(run.outcome(.changes), .waitingForPrevious)
        XCTAssertEqual(run.progressDetail, "通常時間割の再試行を待っています\n時間割変更は前の処理の終了を待っています。")
    }

    func testSelectingTheFileAgainEndsItsCheckWithoutReusingTheOldAnswer() {
        var run = FileCheckRun(sources: [.timetable, .changes], startedAt: start)
        run.updateOwn(statuses: [.timetable: status(.parsing, finished: false)])
        run.updateOwn(statuses: [.timetable: status(.succeeded, reason: .selection, startedAfter: 3), .changes: status(.unchanged)])
        XCTAssertEqual(run.outcome(.timetable), .replaced)
        XCTAssertEqual(run.resultMessage, "1ファイルを確認しました。変更はありません。通常時間割は選び直したため、確認を取りやめました。")
        XCTAssertEqual(run.resultTone, .neutral)
    }

    func testOnlyTheRunsOwnCheckOperationsAnswerAndAreStopped() {
        var run = FileCheckRun(sources: [.timetable, .changes, .exam, .examReturn], deferred: [.exam], startedAt: start)
        let own = status(.parsing, finished: false)
        let check = own.requestID
        let other = UUID()
        run.adopt(operations: [.timetable: (check, start.addingTimeInterval(1)), .changes: (check, start.addingTimeInterval(1)),
                               .examReturn: (other, start.addingTimeInterval(-5))])
        // The user's re-download of a file this run has no check for is not its answer.
        run.update(statuses: [.timetable: own, .examReturn: status(.unchanged)])
        XCTAssertEqual(run.outcome(.timetable), .running(.parsing))
        XCTAssertEqual(run.outcome(.examReturn), .pending, "an operation from before the run is not adopted")
        var statuses: [FileRefreshDiagnostics.Source: FilePipeline.Status] = [.timetable: own]
        XCTAssertEqual(run.sourcesToStop(statuses: statuses, running: [check], active: [.timetable]), [.timetable, .changes],
                       "the running check's files are stopped; a queued file and one without a check of its own are not")
        XCTAssertEqual(run.sourcesToStop(statuses: statuses, running: [], active: [.timetable]), [.timetable],
                       "a file the finished check never reached is left to whatever runs now")
        statuses[.timetable] = status(.access, startedAfter: 3, finished: false)
        XCTAssertEqual(run.sourcesToStop(statuses: statuses, running: [check, other], active: [.timetable]), [.changes],
                       "a later request for the same file is not the run's own")
    }

    func testALaterCheckDoesNotHideTheAnswerOfAnEarlierOne() {
        var run = FileCheckRun(sources: [.timetable, .changes], startedAt: start)
        let first = status(.timedOut, finished: false)
        let later = UUID()
        run.adopt(operations: [.timetable: (first.requestID, start.addingTimeInterval(1)), .changes: (first.requestID, start.addingTimeInterval(1))])
        run.update(statuses: [.timetable: first])
        // A second check starts while the first one waits to retry.
        run.adopt(operations: [.timetable: (later, start.addingTimeInterval(2))])
        var done = status(.unchanged)
        done = FilePipeline.Status(id: UUID(), requestID: first.requestID, reason: .manual, stage: .unchanged, waitingForWorker: false,
                                   attempt: 1, startedAt: first.startedAt)
        done.finishedAt = start.addingTimeInterval(6); done.requestFinishedAt = done.finishedAt; done.requestResult = .succeeded
        run.update(statuses: [.timetable: done])
        XCTAssertEqual(run.outcome(.timetable), .unchanged)
        // A re-download working on the file is not stopped, even while the run's own check runs.
        let redownload = status(.access, startedAfter: 3, finished: false)
        XCTAssertEqual(run.sourcesToStop(statuses: [.changes: redownload], running: [first.requestID], active: [.changes]), [])
    }

    func testAnAutomaticCheckRightAfterwardsDoesNotTakeTheAnswerAway() {
        var run = FileCheckRun(sources: [.timetable], startedAt: start)
        let own = status(.unchanged)
        run.adopt(operations: [.timetable: (own.requestID, own.startedAt)])
        let automatic = status(.access, reason: .automatic, startedAfter: 7, finished: false)
        run.update(statuses: [.timetable: automatic])
        XCTAssertEqual(run.outcome(.timetable), .pending)
        run.update(statuses: [.timetable: automatic], ended: [.timetable: [status(.failed, startedAfter: -20), own]])
        XCTAssertEqual(run.outcome(.timetable), .unchanged)
        XCTAssertEqual(run.finishedAt, own.requestFinishedAt)
    }

    /// Another run's check of the same file can start before this run was read again.
    func testTheFirstEndedCheckStaysTheAnswer() {
        var run = FileCheckRun(sources: [.timetable], startedAt: start)
        let own = status(.succeeded), next = status(.cancelled, startedAfter: 7)
        run.adopt(operations: [.timetable: (own.requestID, own.startedAt)])
        run.adopt(operations: [.timetable: (next.requestID, next.startedAt)])
        run.update(statuses: [.timetable: next], ended: [.timetable: [own, next]])
        XCTAssertEqual(run.outcome(.timetable), .updated)
    }

    func testTheCancellationMadeByASelectionIsReportedAsTheSelection() {
        var run = FileCheckRun(sources: [.timetable], startedAt: start)
        let own = status(.cancelled)
        run.adopt(operations: [.timetable: (own.requestID, own.startedAt)])
        run.update(statuses: [.timetable: status(.succeeded, reason: .selection, startedAfter: 3)], ended: [.timetable: [own]])
        XCTAssertEqual(run.outcome(.timetable), .replaced)
    }

    func testAFileSelectedBeforeAQueuedCheckBeganIsReportedAsTheSelection() {
        let selected = status(.succeeded, reason: .selection, startedAfter: 2), checked = status(.unchanged, startedAfter: 8)
        let stopped = status(.cancelled, startedAfter: 0.5)
        for ended in [[selected, checked], [stopped, selected, checked]] {
            var run = FileCheckRun(sources: [.timetable], startedAt: start)
            if ended.count == 3 { run.adopt(operations: [.timetable: (stopped.requestID, stopped.startedAt)]) }
            run.adopt(operations: [.timetable: (checked.requestID, checked.startedAt)])
            run.update(statuses: [.timetable: checked], ended: [.timetable: ended])
            XCTAssertEqual(run.outcome(.timetable), .replaced)
        }
        // A selection that failed leaves the file, and one made after the check ended does not change its answer.
        for other in [status(.failed, reason: .selection, startedAfter: 2), status(.succeeded, reason: .selection, startedAfter: 20)] {
            var run = FileCheckRun(sources: [.timetable], startedAt: start)
            run.adopt(operations: [.timetable: (checked.requestID, checked.startedAt)])
            run.update(statuses: [.timetable: checked], ended: [.timetable: [other, checked]])
            XCTAssertEqual(run.outcome(.timetable), .unchanged)
        }
    }

    func testAQueuedCheckWaitsForTheEndOfASelection() {
        let checked = status(.unchanged, startedAfter: 8)
        let choosing = status(.acquiring, reason: .selection, startedAfter: 2, finished: false)
        // The selection fails before it takes the file, so the check answers.
        var run = FileCheckRun(sources: [.timetable], deferred: [.timetable], startedAt: start)
        run.update(statuses: [.timetable: choosing])
        XCTAssertFalse(run.isFinished)
        let failed = status(.failed, reason: .selection, startedAfter: 2, request: choosing.requestID)
        run.update(statuses: [.timetable: failed], ended: [.timetable: [failed]])
        XCTAssertFalse(run.isFinished)
        run.adopt(operations: [.timetable: (checked.requestID, checked.startedAt)])
        run.update(statuses: [.timetable: checked], ended: [.timetable: [failed, checked]])
        XCTAssertEqual(run.outcome(.timetable), .unchanged)
        // The user stops both before the check began.
        var stopped = FileCheckRun(sources: [.timetable], deferred: [.timetable], startedAt: start)
        stopped.update(statuses: [.timetable: status(.cancelled, reason: .selection, startedAfter: 2, finished: false)])
        XCTAssertFalse(stopped.isFinished)
        stopped.cancel([.timetable])
        XCTAssertEqual(stopped.outcome(.timetable), .cancelled)
        // The selection that stopped the check fails before it takes a file.
        let own = status(.cancelled)
        var abandoned = FileCheckRun(sources: [.timetable], startedAt: start)
        abandoned.adopt(operations: [.timetable: (own.requestID, own.startedAt)])
        let second = status(.acquiring, reason: .selection, startedAfter: 6.1, finished: false)
        abandoned.update(statuses: [.timetable: second], ended: [.timetable: [own]])
        XCTAssertFalse(abandoned.isFinished)
        let ended = status(.failed, reason: .selection, startedAfter: 6.1, request: second.requestID)
        abandoned.update(statuses: [.timetable: ended], ended: [.timetable: [own, ended]])
        XCTAssertEqual(abandoned.outcome(.timetable), .cancelled)
        // Another run's check follows before this run looks again.
        var followed = FileCheckRun(sources: [.timetable], startedAt: start)
        XCTAssertTrue(followed.needsQueuedCheck(.timetable))
        followed.adopt(operations: [.timetable: (own.requestID, own.startedAt)])
        XCTAssertFalse(followed.needsQueuedCheck(.timetable), "its check has begun")
        followed.update(statuses: [.timetable: second], ended: [.timetable: [own]])
        let after = status(.unchanged, startedAfter: 11.2)
        followed.adopt(operations: [.timetable: (after.requestID, after.startedAt)])
        followed.update(statuses: [.timetable: after], ended: [.timetable: [own, ended, after]])
        XCTAssertEqual(followed.outcome(.timetable), .cancelled)
        // The selection waits for another file of the same batch.
        var queued = FileCheckRun(sources: [.timetable, .changes], startedAt: start)
        let other = status(.acquiring, finished: false)
        queued.adopt(operations: [.timetable: (own.requestID, own.startedAt), .changes: (other.requestID, other.startedAt)])
        queued.update(statuses: [.timetable: own, .changes: other], selecting: [.timetable])
        XCTAssertFalse(queued.outcome(.timetable).isFinished)
        let chosen = status(.succeeded, reason: .selection, startedAfter: 9)
        queued.update(statuses: [.timetable: chosen, .changes: status(.unchanged, request: other.requestID)], ended: [.timetable: [own, chosen]])
        XCTAssertEqual(queued.outcome(.timetable), .replaced)
        XCTAssertEqual(queued.outcome(.changes), .unchanged)
        // A selection that ran out of time is tried again.
        var timedOut = status(.timedOut, reason: .selection, startedAfter: 6.1, finished: false, request: second.requestID)
        timedOut.waitingForWorker = true
        timedOut.finishedAt = start.addingTimeInterval(36.1)
        var retried = FileCheckRun(sources: [.timetable], startedAt: start)
        retried.adopt(operations: [.timetable: (own.requestID, own.startedAt)])
        retried.update(statuses: [.timetable: timedOut], ended: [.timetable: [own]])
        XCTAssertFalse(retried.isFinished)
        let taken = status(.succeeded, reason: .selection, startedAfter: 38, request: second.requestID)
        retried.update(statuses: [.timetable: taken], ended: [.timetable: [own, taken]])
        XCTAssertEqual(retried.outcome(.timetable), .replaced)
        // The new file was taken but cannot be read. The check after it finds that file unchanged.
        var unread = status(.failed, reason: .selection, startedAfter: 2)
        unread.acquiredThisAttempt = true
        unread.acquiredAt = start.addingTimeInterval(3)
        var replaced = FileCheckRun(sources: [.timetable], startedAt: start)
        replaced.adopt(operations: [.timetable: (checked.requestID, checked.startedAt)])
        replaced.update(statuses: [.timetable: checked], ended: [.timetable: [unread, checked]])
        XCTAssertEqual(replaced.outcome(.timetable), .replaced)
    }

    func testACancelledRunDoesNotWaitForAReadingThatHangs() {
        var held = status(.cancelled)
        held.waitingForWorker = true
        held.requestFinishedAt = nil
        XCTAssertTrue(held.isHeldByWorker)
        var run = FileCheckRun(sources: [.timetable], startedAt: start)
        run.updateOwn(statuses: [.timetable: held])
        XCTAssertEqual(run.outcome(.timetable), .waitingForPrevious)
        run.updateOwn(statuses: [.timetable: held], cancelled: true)
        XCTAssertEqual(run.outcome(.timetable), .cancelled)
        XCTAssertTrue(run.isFinished)
        // The same when the file's own screen stopped the operation instead of this run.
        var stopped = FileCheckRun(sources: [.timetable], startedAt: start)
        stopped.updateOwn(statuses: [.timetable: status(.access, finished: false, request: held.requestID)])
        stopped.cancel([.timetable])
        XCTAssertFalse(stopped.isFinished)
        let later = status(.unchanged, startedAfter: 8)
        stopped.adopt(operations: [.timetable: (later.requestID, later.startedAt)])
        stopped.update(statuses: [.timetable: later])
        XCTAssertEqual(stopped.outcome(.timetable), .cancelled, "another run's check is not the answer")
        XCTAssertTrue(stopped.isFinished)
        // The period changed and the pipeline no longer has a status for the reading.
        var forgotten = FileCheckRun(sources: [.timetable], startedAt: start)
        forgotten.updateOwn(statuses: [.timetable: status(.access, finished: false)])
        forgotten.cancel([.timetable])
        forgotten.update(statuses: [:])
        XCTAssertEqual(forgotten.outcome(.timetable), .cancelled)
        XCTAssertTrue(forgotten.isFinished)
        // The run itself was cancelled while its check was ending, and another check follows.
        var whole = FileCheckRun(sources: [.timetable], startedAt: start)
        let ending = status(.cancelled, finished: false)
        whole.updateOwn(statuses: [.timetable: ending], cancelled: true)
        XCTAssertFalse(whole.isFinished)
        whole.adopt(operations: [.timetable: (later.requestID, later.startedAt)])
        whole.update(statuses: [.timetable: later], ended: [.timetable: [status(.cancelled, request: ending.requestID), later]], cancelled: true)
        XCTAssertEqual(whole.outcome(.timetable), .cancelled)
    }
}
