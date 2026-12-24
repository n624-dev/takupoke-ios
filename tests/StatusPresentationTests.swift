import Foundation
import XCTest
@testable import TakupokeParsing

final class StatusPresentationTests: XCTestCase {
    func testSourceDifferenceIsPublisherUpdateWaitingEvenDuringRecheck() {
        let source = SchoolEventsSourcePresentation(message: "更新待ち。端末の再取得では解消しません。", warningMessage: "配信元の更新待ちです。",
            lastSuccessfulMessage: nil, lastSuccessAt: Date(), receivedAt: Date(), evidence: .differs, updateWaiting: true)
        let value = StatusPresentation.schoolEvents(ready: true, failed: false, checking: true, cacheFailed: false, acquired: true, source: source)
        XCTAssertEqual(value.title, "更新待ち")
        XCTAssertEqual(value.tone, .attention)
        XCTAssertTrue(value.needsAttention)
    }

    func testCancellationIsNeutralAndKeepsTheSavedResult() {
        var state = MaterialLibraryState()
        state.records = [MaterialRecord(kind: .changes, source: MaterialSource(), originalName: "fictional.xlsx",
            storedName: "fictional.xlsx", byteCount: 1, digest: "fictional-digest", acquiredAt: Date())]
        state.changeAnalysis = ChangeAnalysis(sourceDigest: "fictional-digest", sourceName: "fictional.xlsx", defaultYear: 2032,
                                              parsedAt: Date(), records: [])
        for cancelled in [nil, true] as [Bool?] {
            state.attempts["changes"] = .init(date: Date(), failure: MaterialError.cancelled.diagnosticMessage, cancelled: cancelled)
            let value = FileStatusPresentation.material(state, kind: .changes, year: 2032)
            XCTAssertEqual(value.status.tone, .neutral)
            XCTAssertTrue(value.hasSavedAnalysis)
            XCTAssertFalse(value.status.needsAttention)
        }
        state.attempts["changes"] = .init(date: Date(), failure: MaterialError.accessExpired.localizedDescription)
        let failed = FileStatusPresentation.material(state, kind: .changes, year: 2032)
        XCTAssertTrue(failed.status.needsAttention)
        XCTAssertTrue(failed.hasSavedAnalysis)
        XCTAssertEqual(failed.status.detail, MaterialError.accessExpired.localizedDescription)
        state.records = []; state.changeAnalysis = nil
        state.attempts["timetable"] = .init(date: Date(), failure: MaterialError.unavailable.localizedDescription)
        let missing = FileStatusPresentation.material(state, kind: .changes, year: 2032)
        XCTAssertEqual(missing.status.detail, MaterialError.accessExpired.localizedDescription)
        XCTAssertFalse(missing.hasSavedAnalysis)
        let legacyUnknown = "架空の診断情報"
        state.attempts["changes"] = .init(date: Date(), failure: legacyUnknown)
        let unavailable = FileStatusPresentation.material(state, kind: .changes, year: 2032)
        XCTAssertEqual(unavailable.status.detail, MaterialError.unavailable.localizedDescription)
        XCTAssertEqual(state.attempts["changes"]?.failure, legacyUnknown)
        let typed = AcquisitionAttempt(date: Date(), failure: legacyUnknown, cancelled: false, problem: .permission)
        XCTAssertEqual(typed.userFailure, MaterialError.accessExpired.localizedDescription)
    }

    func testWorkbookStatusDistinguishesUnknownPreviousTargetsFromConfirmedZero() throws {
        let now = Date(timeIntervalSince1970: 200)
        let year = 2032
        let name = "fictional.xlsx"
        let headers = ["学 年", "学科・クラス", "月日", "時限", "変更内容", "変更後"]
        let resolution = try ChangeNormalizer.resolve([
            headers, ["3", "全", "2032/4/5", "1", "補講", "架空科目A"],
        ], defaultYear: year)
        XCTAssertEqual(resolution.unresolved.count, 1)
        XCTAssertTrue(resolution.records.isEmpty)
        var state = MaterialLibraryState()
        state.records = [MaterialRecord(kind: .changes, source: .init(), originalName: name, storedName: name,
                                        byteCount: 1, digest: "current", acquiredAt: now)]
        state.changeAnalysis = .init(sourceDigest: "previous", sourceName: name, defaultYear: year, parsedAt: now,
                                     resolution: resolution)
        func status() -> FileStatusPresentation {
            FileStatusPresentation.material(state, kind: .changes, year: year)
        }
        func checkUnresolvedPrevious(_ title: String, file: StaticString = #filePath, line: UInt = #line) {
            let value = status()
            XCTAssertEqual(value.status.title, title, file: file, line: line)
            XCTAssertFalse(value.hasSavedAnalysis, file: file, line: line)
            XCTAssertEqual(value.updateState, .unavailable, file: file, line: line)
            let notice = TimetableDaySchedule.DocumentNotice.material(state, kind: .changes, changeSchoolYear: year)
            XCTAssertEqual(notice?.previousTargetsUnknown, true, file: file, line: line)
            XCTAssertEqual(notice?.hasPrevious, false, file: file, line: line)
        }
        checkUnresolvedPrevious("未解析（前回も対象クラス確認待ち）")
        state.attempts["changes"] = .init(date: now, failure: MaterialError.accessExpired.localizedDescription)
        checkUnresolvedPrevious("取得失敗（前回も対象クラス確認待ち）")
        XCTAssertEqual(status().status.detail, MaterialError.accessExpired.localizedDescription)
        state.attempts.removeAll()
        state.changeParseAttempt = .init(date: now, sourceDigest: "current", defaultYear: year,
                                         failure: ChangeParseError(code: .invalidArchive), parserVersion: ChangeAnalysis.parserVersion)
        checkUnresolvedPrevious("解析失敗（前回も対象クラス確認待ち）")
        state.changeParseAttempt = nil

        state.changeAnalysis?.sourceDigest = "current"
        XCTAssertEqual(status().status.title, "一部確認待ち")
        XCTAssertFalse(status().hasSavedAnalysis)
        XCTAssertEqual(status().updateState, .unconfirmed)

        state.records[0].source.personalChanges = .init(year: year,
            layout: .init(sheet: "架空シート", headerRow: 1, original: headers, headers: headers), rows: nil, history: [])
        var confirmedEmpty = ChangeAnalysis(sourceDigest: "current", sourceName: name, defaultYear: year,
                                            parsedAt: now, records: [])
        confirmedEmpty.personalSourceIdentity = state.records[0].personalChangeIdentity(for: year)
        confirmedEmpty.excludedSourceRowCount = 1
        XCTAssertTrue(confirmedEmpty.hasValidRecordCount)
        state.changeAnalysis = confirmedEmpty
        state.records[0].lastCheckedAt = now
        XCTAssertEqual(status().status.title, "解析済み")
        XCTAssertEqual(status().updateState, .confirmed)
        XCTAssertTrue(status().hasSavedAnalysis)
        state.records[0].digest = "replacement"
        XCTAssertEqual(status().status.title, "未解析（前回結果あり）")
        XCTAssertEqual(status().updateState, .failed)
        XCTAssertTrue(status().hasSavedAnalysis)
    }

    func testUnknownAndUnselectedDoNotBecomeFailuresOrAllNormal() {
        let empty = MaterialLibraryState()
        XCTAssertEqual(FileStatusPresentation.material(empty, kind: .changes, year: 2032).status.tone, .neutral)
        for kind in SpecialScheduleKind.allCases {
            let availability = SpecialScheduleAvailability(ready: true, busy: false, failed: false, sources: [:], records: [:])
            XCTAssertEqual(FileStatusPresentation.special(availability, kind: kind).status.tone, .neutral)
        }
        XCTAssertEqual(StatusPresentation.summary([.init(title: "未確認", tone: .unknown), .init(title: "正常", tone: .good)]).tone, .unknown)
        let unselected = StatusPresentation.summary([.init(title: "未選択", tone: .neutral)])
        XCTAssertEqual(unselected.tone, .neutral)
        XCTAssertEqual(unselected.title, "各項目の状態を確認できます")
        XCTAssertEqual(StatusPresentation.summary([]).tone, .unknown)
    }

    func testUsingOnlyConfirmedDataReachesGreenAndNamesAffectedData() {
        let confirmed: [(title: String, state: DataUpdateState)] = [("リンク一覧", .confirmed), ("試験時間割", .unused)]
        let ready = StatusPresentation.dataSummary(confirmed)
        XCTAssertEqual(ready.title, "更新確認済み")
        XCTAssertEqual(ready.tone, .good)
        let pending = StatusPresentation.dataSummary(confirmed + [("名称データ", .unconfirmed)])
        XCTAssertEqual(pending.title, "名称データの更新が未確認")
        XCTAssertEqual(pending.tone, .unknown)
        XCTAssertEqual(StatusPresentation.dataSummary([("試験時間割", .unused)]).title, "データを設定してください")
        let failedFirstFetch = DataUpdateState.withoutLocalData(checking: false, failed: true)
        XCTAssertEqual(StatusPresentation.dataSummary(confirmed + [("学校行事", failedFirstFetch)]).tone, .unavailable)
        XCTAssertEqual(StatusPresentation.dataSummary(confirmed + [("授業時刻", .updateAvailable)]).title, "授業時刻に更新があります")
        let waiting = StatusPresentation.dataSummary(confirmed + [("学校行事", .updateWaiting)])
        XCTAssertEqual(waiting.title, "更新待ち")
        XCTAssertTrue(waiting.detail?.contains("学校行事") == true)
        XCTAssertEqual(StatusPresentation.dataSummary(confirmed + [("通常時間割", .unavailable), ("名称データ", .failed)]).tone, .unavailable)
    }

    func testHomeUpdateNoticeJoinsEveryUpdatedDataName() {
        XCTAssertNil(StatusPresentation.updateNotice([]))
        XCTAssertEqual(StatusPresentation.updateNotice(["シラバス"]), "シラバスに更新があります")
        XCTAssertEqual(StatusPresentation.updateNotice(["一覧", "シラバス"]), "一覧・シラバスに更新があります")
        XCTAssertEqual(StatusPresentation.updateNotice(["一覧", "名称データ", "授業時刻", "シラバス"]),
                       "一覧・名称データ・授業時刻・シラバスに更新があります")
    }

    func testSavedFileNeedsAnActualCheckAndKeepsItAcrossCancellation() {
        let date = Date(timeIntervalSince1970: 200)
        let name = "fictional.xlsx"
        let digest = "fictional-digest"
        var state = MaterialLibraryState()
        state.records = [MaterialRecord(kind: .changes, source: .init(), originalName: name, storedName: name,
                                        byteCount: 1, digest: digest, acquiredAt: date)]
        state.changeAnalysis = .init(sourceDigest: digest, sourceName: name, defaultYear: 2032, parsedAt: date, records: [])
        func updateState() -> DataUpdateState { FileStatusPresentation.material(state, kind: .changes, year: 2032).updateState }
        XCTAssertEqual(updateState(), .unconfirmed)
        state.records[0].lastCheckedAt = date.addingTimeInterval(60)
        XCTAssertEqual(updateState(), .confirmed)
        state.attempts["changes"] = .init(date: date.addingTimeInterval(120), failure: MaterialError.cancelled.diagnosticMessage)
        XCTAssertEqual(updateState(), .confirmed)
        state.attempts["changes"] = .init(date: date.addingTimeInterval(180), failure: MaterialError.accessExpired.localizedDescription)
        XCTAssertEqual(updateState(), .failed)
    }

    func testAccountAcquisitionDoesNotAssertLatestOrAuthentication() {
        let acquired = StatusPresentation.downloaded(acquired: true, updateAvailable: false, failed: false, busy: false)
        XCTAssertEqual(acquired.title, "保存済み・更新未確認")
        XCTAssertEqual(acquired.tone, .unknown)
        XCTAssertEqual(StatusPresentation.summary([acquired, .init(title: "接続あり", tone: .neutral)]).tone, .unknown)
        XCTAssertEqual(StatusPresentation.downloaded(acquired: false, updateAvailable: true, failed: false, busy: false).tone, .neutral)
        XCTAssertEqual(StatusPresentation.downloaded(acquired: true, updateAvailable: true, failed: false, busy: false).tone, .attention)
        XCTAssertEqual(StatusPresentation.downloaded(acquired: true, updateAvailable: false, failed: true, busy: false).tone, .attention)
    }

    func testRevisionObservationDistinguishesUnchangedNewerAndFailedWithSavedData() {
        let revision = String(repeating: "A", count: 43)
        let newer = String(repeating: "B", count: 43)
        let acquiredAt = Date(timeIntervalSince1970: 100)
        let checkedAt = acquiredAt.addingTimeInterval(120)
        let installation = DistributedRevisionConfirmation.Installation(revision: revision, acquiredAt: acquiredAt)
        let adopted = DistributedRevisionConfirmation(adopted: installation, at: acquiredAt)
        let confirmed = DistributedRevisionConfirmation(installation: installation, result: .unchanged, at: checkedAt)
        let available = DistributedRevisionConfirmation(installation: installation, result: .available(newer), at: checkedAt)
        let failed = DistributedRevisionConfirmation(failed: installation, previous: confirmed,
                                                     at: checkedAt.addingTimeInterval(10))

        func status(_ record: DistributedRevisionConfirmation?, busy: Bool = false, storageFailed: Bool = false) -> StatusPresentation {
            .downloaded(acquired: !storageFailed, updateAvailable: record?.hasNewerRevision == true,
                        failed: storageFailed, busy: busy, confirmation: record)
        }

        XCTAssertEqual(status(nil).tone, .unknown)
        XCTAssertEqual(status(nil, busy: true).tone, .checking)
        XCTAssertEqual(status(adopted).title, "取得済み")
        // The mark is a check right after the download, before any later check finds no change.
        XCTAssertEqual(status(adopted).tone, .good)
        XCTAssertEqual(status(adopted, busy: true).tone, .checking)
        let downloaded = DataUpdateState.distributed(acquired: true, updateAvailable: false, failed: false, busy: false,
                                                     confirmation: adopted)
        XCTAssertEqual(StatusPresentation.dataSummary([("架空データ", downloaded)]).title, "更新確認済み")
        XCTAssertNil(adopted.lastSuccess)
        XCTAssertEqual(status(confirmed).title, "更新確認済み")
        XCTAssertEqual(status(confirmed).tone, .good)
        XCTAssertEqual(status(available).title, "更新あり")
        XCTAssertEqual(status(failed).tone, .attention)
        XCTAssertEqual(failed.lastSuccess, confirmed.lastSuccess)
        XCTAssertEqual(failed.lastSuccess?.checkedAt, checkedAt)
        XCTAssertGreaterThan(failed.lastAttemptAt, checkedAt)
        XCTAssertEqual(status(confirmed, storageFailed: true).tone, .attention)
    }

    func testRevisionConfirmationRestoresOnlyForTheSameInstallationAndCorruptionIsIndependent() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let data = root.appendingPathComponent("fictional-data.json")
        try Data("fictional payload".utf8).write(to: data)
        let revision = String(repeating: "A", count: 43)
        let acquiredAt = Date(timeIntervalSince1970: 100)
        let original = DistributedRevisionConfirmation.Installation(revision: revision, acquiredAt: acquiredAt)
        let replacement = DistributedRevisionConfirmation.Installation(revision: revision,
                                                                      acquiredAt: acquiredAt.addingTimeInterval(10))
        let checkedAt = acquiredAt.addingTimeInterval(3)
        let record = DistributedRevisionConfirmation(installation: original, result: .unchanged, at: checkedAt)

        XCTAssertNil(DistributedRevisionConfirmation.load(beside: data, installation: original))
        record.save(beside: data)
        XCTAssertEqual(DistributedRevisionConfirmation.load(beside: data, installation: original), record)
        XCTAssertNil(DistributedRevisionConfirmation.load(beside: data, installation: replacement))
        try Data("malformed".utf8).write(to: data.appendingPathExtension("revision-check.json"))
        XCTAssertNil(DistributedRevisionConfirmation.load(beside: data, installation: original))
        XCTAssertEqual(try Data(contentsOf: data), Data("fictional payload".utf8))
    }

    func testSummaryCountsAttentionWithoutCountingNeutralCancellation() {
        let result = StatusPresentation.summary([.init(title: "停止", tone: .unavailable), .init(title: "更新", tone: .attention),
                                                .init(title: "中止", tone: .neutral), .init(title: "未選択", tone: .neutral)])
        XCTAssertEqual(result.title, "要確認 2件")
        let translated = StatusPresentation(title: "Awaiting Publisher Update", tone: .attention, updateState: .updateWaiting)
        let unrelated = StatusPresentation(title: "更新待ち", tone: .attention)
        XCTAssertEqual(StatusPresentation.summary([translated]).updateState, .updateWaiting)
        XCTAssertNil(StatusPresentation.summary([unrelated]).updateState)
        XCTAssertNil(StatusPresentation.summary([translated, unrelated]).updateState)
        XCTAssertEqual(StatusPresentation.summary([.init(title: "正常", tone: .good)], paused: true).tone, .neutral)
        XCTAssertEqual(StatusPresentation.summary([.init(title: "正常", tone: .good)], checking: true).tone, .checking)
    }

    func testOnlyCancellationErrorsAreNeutral() {
        for error: Error in [MaterialError.cancelled, CancellationError(), PDFParseError(code: .cancelled), ChangeParseError(code: .cancelled)] {
            XCTAssertTrue(FileOperationOutcome.isCancellation(error))
        }
        for error: Error in [MaterialError.accessExpired, PDFParseError(code: .unsupported), ChangeParseError(code: .storage)] {
            XCTAssertFalse(FileOperationOutcome.isCancellation(error))
        }
    }

    func testExplicitResumeIsInSessionAndDoesNotReplayDiscardedRequests() {
        var queue = FileRefreshQueue()
        queue.setForeground(true)
        queue.request("timetable")
        queue.suspend()
        queue.resume()
        XCTAssertTrue(queue.take(ready: true, busy: false).isEmpty)
        queue.request("changes")
        XCTAssertEqual(queue.take(ready: true, busy: false), ["changes"])
        queue.suspend()
        queue.setForeground(false)
        XCTAssertTrue(queue.suspended)
        queue.setForeground(true)
        XCTAssertFalse(queue.suspended)
        queue.request("exam")
        queue.discardPending()
        XCTAssertFalse(queue.suspended, "Stopping queued work must not disable automatic checks")
        XCTAssertTrue(queue.take(ready: true, busy: false).isEmpty)
    }

    func testDeviceStatesUseTheAgreedColors() {
        // #261: green = working, blue = checking, orange = attention, red = unavailable, gray = paused or unknown.
        XCTAssertEqual(StatusPresentation.network(.satisfied).tone, .good)
        XCTAssertEqual(StatusPresentation.network(.satisfied).title, "ネットワーク接続あり")
        XCTAssertEqual(StatusPresentation.network(.unsatisfied).tone, .unavailable)
        XCTAssertEqual(StatusPresentation.network(.requiresConnection).tone, .attention)
        XCTAssertEqual(StatusPresentation.network(.requiresConnection).title, "接続の確立が必要")
        XCTAssertEqual(StatusPresentation.network(nil).tone, .unknown)
        XCTAssertEqual(StatusPresentation.network(nil).title, "未確認")

        let checks = [(false, false, "有効", StatusPresentation.Tone.good), (true, false, "一部一時停止中", .neutral),
                      (false, true, "一部一時停止中", .neutral), (true, true, "一時停止中", .neutral)]
        for (materials, specials, title, tone) in checks {
            let value = StatusPresentation.automaticFileChecks(materialsPaused: materials, specialsPaused: specials)
            XCTAssertEqual(value.title, title)
            XCTAssertEqual(value.tone, tone)
            XCTAssertFalse(value.needsAttention, "A pause the user chose is not a fault")
        }

        let background: [(BackgroundRefreshState, String, StatusPresentation.Tone)] = [
            (.scheduled, "更新予約済み", .good), (.disabled, "バックグラウンド更新が無効", .neutral),
            (.unavailable, "バックグラウンド更新を利用できません", .attention),
            (.notPermitted, "バックグラウンド更新が許可されていません", .attention),
            (.pendingLimit, "更新予約数の上限に達しました", .attention), (.otherFailure, "更新を予約できませんでした", .attention),
            (.unknown, "未確認", .unknown),
        ]
        for (state, title, tone) in background {
            XCTAssertEqual(StatusPresentation.backgroundRefresh(state).title, title)
            XCTAssertEqual(StatusPresentation.backgroundRefresh(state).tone, tone)
        }
    }

    func testBackgroundRefreshUsesTheIdentifierTheInstalledAppMaySchedule() {
        typealias Identifier = BackgroundRefreshIdentifier
        let key = "BGTaskSchedulerPermittedIdentifiers"
        let original = "io.github.n624dev.takupoke", signed = original + ".ABCDE12345"
        // As distributed, and re-signed by a tool that renames the list with the bundle identifier.
        XCTAssertEqual(Identifier.permitted(in: [key: [Identifier.declared]], bundleID: original), Identifier.declared)
        XCTAssertEqual(Identifier.permitted(in: [key: [signed + ".refresh"]], bundleID: signed), signed + ".refresh")
        // A tool that renames only the bundle identifier leaves the declared one in the list.
        XCTAssertEqual(Identifier.permitted(in: [key: [Identifier.declared]], bundleID: signed), Identifier.declared)
        XCTAssertEqual(Identifier.permitted(in: nil, bundleID: signed), Identifier.declared)
        XCTAssertEqual(Identifier.permitted(in: [key: [signed + ".refresh"]], bundleID: nil), Identifier.declared)
    }
}
