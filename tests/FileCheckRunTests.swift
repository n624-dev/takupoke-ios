import Foundation
import XCTest
@testable import TakupokeParsing

/// The manual check of selected timetable files reports its own progress and result (#237).
final class FileCheckRunTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 2_000_000_000)

    private func status(_ stage: FilePipeline.Stage, reason: FilePipeline.Reason = .manual, startedAfter offset: TimeInterval = 1,
                        finished: Bool = true, sameContent: Bool = false) -> FilePipeline.Status {
        var value = FilePipeline.Status(id: UUID(), requestID: UUID(), reason: reason, stage: stage, waitingForWorker: false, attempt: 0,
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
        run.update(statuses: [.timetable: status(.unchanged), .changes: status(.parsing, finished: false)])
        XCTAssertFalse(run.isFinished)
        XCTAssertEqual(run.completedCount, 1)
        XCTAssertEqual(run.progressTitle, "更新を確認中 — 1/3ファイル完了")
        XCTAssertEqual(run.progressDetail, "時間割変更を読み取り中")
        XCTAssertNil(run.resultMessage)
    }

    func testAllUnchangedStillReportsTheCompletedCheck() {
        var run = FileCheckRun(sources: [.timetable, .changes], startedAt: start)
        run.update(statuses: [.timetable: status(.unchanged), .changes: status(.unchanged, startedAfter: 3)])
        XCTAssertTrue(run.isFinished)
        XCTAssertEqual(run.finishedAt, start.addingTimeInterval(8))
        XCTAssertEqual(run.resultMessage, "2ファイルを確認しました。変更はありません。")
        XCTAssertEqual(run.resultTone, .good)
    }

    func testUpdatedReanalyzedAndUnchangedAreDistinguished() {
        var run = FileCheckRun(sources: [.timetable, .changes, .exam, .examReturn], startedAt: start)
        run.update(statuses: [.timetable: status(.succeeded), .changes: status(.succeeded, sameContent: true),
                              .exam: status(.unchanged), .examReturn: status(.unchanged)])
        XCTAssertEqual(run.outcome(.timetable), .updated)
        XCTAssertEqual(run.outcome(.changes), .reanalyzed)
        XCTAssertEqual(run.resultMessage, "1ファイルを更新しました。1ファイルは変更がなく、解析結果を更新しました。ほか2ファイルに変更はありません。")
    }

    func testPartialFailureNamesTheFileAndIsNotReportedAsAllGood() {
        var run = FileCheckRun(sources: [.timetable, .changes, .exam], startedAt: start)
        run.update(statuses: [.timetable: status(.unchanged), .changes: status(.timedOut), .exam: status(.unchanged)])
        XCTAssertEqual(run.resultMessage, "ほか2ファイルに変更はありません。時間割変更は確認できませんでした。")
        XCTAssertEqual(run.resultTone, .attention)
    }

    func testCancellationReportsHowManyFilesFinished() {
        var run = FileCheckRun(sources: [.timetable, .changes, .exam, .examReturn], startedAt: start)
        run.update(statuses: [.timetable: status(.unchanged), .changes: status(.unchanged), .exam: status(.cancelled)], cancelled: true)
        XCTAssertTrue(run.isFinished)
        XCTAssertEqual(run.outcome(.examReturn), .cancelled)
        XCTAssertEqual(run.resultMessage, "更新確認を中止しました。2/4ファイルの確認が完了しています。")
        XCTAssertEqual(run.resultTone, .neutral)
    }

    func testOlderOrAutomaticStatusesAreNotThisRunsAnswer() {
        var run = FileCheckRun(sources: [.timetable], startedAt: start)
        run.update(statuses: [.timetable: status(.failed, startedAfter: -10)])
        XCTAssertEqual(run.outcome(.timetable), .pending)
        run.update(statuses: [.timetable: status(.unchanged, reason: .automatic)])
        XCTAssertEqual(run.outcome(.timetable), .pending)
        XCTAssertFalse(run.isFinished)
    }

    func testRetryInProgressAndDeferredFilesKeepWaiting() {
        var run = FileCheckRun(sources: [.timetable, .changes], deferred: [.changes], startedAt: start)
        XCTAssertEqual(run.outcome(.changes), .waitingForPrevious)
        // A transient failure goes back to the queue under the same request; it is not the answer yet.
        run.update(statuses: [.timetable: status(.queued, finished: false)])
        XCTAssertEqual(run.outcome(.timetable), .running(.queued))
        XCTAssertEqual(run.progressDetail, "通常時間割の確認を待っています\n時間割変更は前の処理の終了を待っています。")
        run.update(statuses: [.timetable: status(.unchanged), .changes: status(.unchanged, startedAfter: 20)])
        XCTAssertTrue(run.isFinished)
    }

    func testFilesWithoutAnyAnswerAreReportedAsNotChecked() {
        var run = FileCheckRun(sources: [.timetable, .changes], startedAt: start)
        run.update(statuses: [.timetable: status(.unchanged)])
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
        run.update(statuses: [.timetable: status(.unchanged), .changes: status(.failed)], cancelled: true)
        XCTAssertEqual(run.resultMessage, "更新確認を中止しました。1/3ファイルの確認が完了しています。")
    }

    func testCancellingAModelEndsFilesThatNeverStartedAsCancelled() {
        var run = FileCheckRun(sources: [.timetable, .changes, .exam], deferred: [.changes], startedAt: start)
        run.update(statuses: [.timetable: status(.parsing, finished: false)])
        run.cancel([.timetable, .changes], at: start.addingTimeInterval(4))
        // The running file reports its own end; the waiting one has nothing left to wait for.
        XCTAssertEqual(run.outcome(.timetable), .running(.parsing))
        XCTAssertEqual(run.outcome(.changes), .cancelled)
        XCTAssertEqual(run.outcome(.exam), .pending, "another model's file is not cancelled")
        run.update(statuses: [.timetable: status(.cancelled), .exam: status(.unchanged)])
        XCTAssertTrue(run.isFinished)
        XCTAssertEqual(run.resultTone, .neutral)
    }

    func testRetryWaitAndWorkerWaitAreNotShownAsSaving() {
        var run = FileCheckRun(sources: [.timetable, .changes], startedAt: start)
        var waiting = status(.cancelled, finished: false)
        waiting.waitingForWorker = true
        run.update(statuses: [.timetable: status(.timedOut, finished: false), .changes: waiting])
        XCTAssertEqual(run.outcome(.timetable), .running(.timedOut))
        XCTAssertEqual(run.outcome(.changes), .waitingForPrevious)
        XCTAssertEqual(run.progressDetail, "通常時間割の再試行を待っています\n時間割変更は前の処理の終了を待っています。")
    }

    func testSelectingTheFileAgainEndsItsCheckWithoutReusingTheOldAnswer() {
        var run = FileCheckRun(sources: [.timetable, .changes], startedAt: start)
        run.update(statuses: [.timetable: status(.parsing, finished: false)])
        run.update(statuses: [.timetable: status(.succeeded, reason: .selection, startedAfter: 3), .changes: status(.unchanged)])
        XCTAssertEqual(run.outcome(.timetable), .replaced)
        XCTAssertEqual(run.resultMessage, "1ファイルを確認しました。変更はありません。通常時間割は選び直したため、確認を取りやめました。")
        XCTAssertEqual(run.resultTone, .neutral)
    }

    func testStoppingTheRunStopsOnlyItsOwnRequests() {
        var run = FileCheckRun(sources: [.timetable, .changes, .exam, .examReturn], deferred: [.exam], startedAt: start)
        let own = status(.parsing, finished: false)
        run.update(statuses: [.timetable: own])
        // The user's own re-download later replaces the check's request for the file.
        let redownload = status(.access, startedAfter: 3, finished: false)
        var statuses: [FileRefreshDiagnostics.Source: FilePipeline.Status] = [.timetable: own]
        XCTAssertEqual(run.sourcesToStop(statuses: statuses, active: [.timetable, .examReturn]), [.timetable, .changes],
                       "an unstarted requested file is stopped; a queued one and one busy with other work are not")
        statuses[.timetable] = redownload
        XCTAssertEqual(run.sourcesToStop(statuses: statuses, active: [.timetable, .changes, .examReturn]), [],
                       "a later request for the same file is not the run's own")
    }
}
