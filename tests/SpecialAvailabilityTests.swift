import XCTest
@testable import TakupokeParsing

final class SpecialAvailabilityTests: XCTestCase {
    func testHomeKeepsLoadedLessonsWhenIndependentStoresAreUnavailable() {
        for materials in ScheduleLoadState.allCases {
            for specials in ScheduleLoadState.allCases {
                for events in ScheduleLoadState.allCases {
                    let value = HomeScheduleAvailability(materials: materials, specials: specials, events: events)
                    XCTAssertEqual(value.ready, materials == .ready, "Primary=\(materials), specials=\(specials), events=\(events)")
                    XCTAssertEqual(value.loadFailed, materials == .failed, "Independent store errors need their own warnings")
                }
            }
        }
        XCTAssertEqual(ScheduleLoadState(ready: true, busy: true, failed: true), .ready)
        XCTAssertEqual(ScheduleLoadState(ready: false, busy: true, failed: true), .loading)
    }

    func testHomeWarningsUseTheRetainedResultForEachSelectedMaterial() {
        var state = MaterialLibraryState()
        for kind: MaterialKind in [.timetable, .changes] {
            XCTAssertNil(state.scheduleWarning(for: kind, changeSchoolYear: 2032))
            state.records.append(MaterialRecord(kind: kind, source: MaterialSource(), originalName: "fixture",
                storedName: kind.rawValue, byteCount: 1, digest: "current", acquiredAt: Date()))
            XCTAssertEqual(state.scheduleWarning(for: kind, changeSchoolYear: 2032),
                "\(kind.title)の選択した資料はまだ反映されていません。正常な解析結果がありません。")
            let pending = TimetableDaySchedule.DocumentNotice.material(state, kind: kind, changeSchoolYear: 2032)
            XCTAssertNil(pending?.weekSummary(for: kind.title, busy: true))
            XCTAssertEqual(pending?.weekSummary(for: kind.title, busy: false), "\(kind.title)は未反映")
        }
        state.changeAnalysis = ChangeAnalysis(sourceDigest: "current", sourceName: "fixture", defaultYear: 2032,
            parsedAt: Date(), records: [])
        state.pdfAnalyses = [MaterialKind.timetable.rawValue: PDFAnalysis(kind: .timetable, sourceDigest: "old",
            sourceName: "fixture", parsedAt: Date(), schoolYear: 2032, lessons: [], events: [], notices: [])]
        XCTAssertNil(state.scheduleWarning(for: .changes, changeSchoolYear: 2032))
        XCTAssertEqual(state.scheduleWarning(for: .timetable, changeSchoolYear: 2032),
            "通常時間割の新しい資料はまだ反映されていません。適用できる範囲には保存済みの正常な解析結果を表示しています。")
        XCTAssertEqual(state.scheduleWarning(for: .changes, changeSchoolYear: 2033),
            "時間割変更の新しい資料はまだ反映されていません。適用できる範囲には保存済みの正常な解析結果を表示しています。")
        state.pdfAnalyses?[MaterialKind.timetable.rawValue]?.sourceDigest = "current"
        XCTAssertNil(state.scheduleWarning(for: .timetable, changeSchoolYear: 2032))
        for kind: MaterialKind in [.timetable, .changes] {
            state.attempts[kind.rawValue] = AcquisitionAttempt(date: Date(), failure: "架空の取得失敗")
            XCTAssertEqual(state.scheduleWarning(for: kind, changeSchoolYear: 2032),
                "\(kind.title)の資料を取得できませんでした。適用できる範囲には保存済みの正常な解析結果を表示しています。")
        }
    }

    func testFirstAcquisitionFailureWithNoSelectionIsDistinctFromCancellation() {
        for kind: MaterialKind in [.timetable, .changes] {
            var state = MaterialLibraryState()
            XCTAssertNil(state.scheduleWarning(for: kind, changeSchoolYear: 2032))
            state.attempts[kind.rawValue] = AcquisitionAttempt(date: Date(), failure: "架空の取得失敗", problem: .permission)
            XCTAssertEqual(state.scheduleWarning(for: kind, changeSchoolYear: 2032),
                           "\(kind.title)を取得できませんでした。ファイルを選び直してください。")
            state.attempts[kind.rawValue] = AcquisitionAttempt(date: Date(), failure: MaterialError.cancelled.localizedDescription)
            XCTAssertEqual(state.scheduleWarning(for: kind, changeSchoolYear: 2032),
                           "\(kind.title)の資料の処理を中止しました。正常な解析結果がありません。")
            let cancellation = TimetableDaySchedule.DocumentNotice.material(state, kind: kind, changeSchoolYear: 2032)
            XCTAssertNil(cancellation?.weekSummary(for: kind.title, busy: false))
        }
    }

    func testLoadingFailureAndUnselectedAreDistinctForBothKinds() {
        for kind in SpecialScheduleKind.allCases {
            for busy in [false, true] {
                for failed in [false, true] {
                    let value = SpecialScheduleAvailability(ready: false, busy: busy, failed: failed, sources: [:], records: [:])
                    XCTAssertEqual(value.state(for: kind), failed && !busy ? .loadFailed : .loading)
                    XCTAssertEqual(value.loadFailed, failed && !busy)
                }
            }
            XCTAssertEqual(SpecialScheduleAvailability(ready: true, busy: false, failed: false, sources: [:], records: [:]).state(for: kind), .unselected)
        }
    }
    func testFirstFailedAnalysisAndPreviousSuccessUseDifferentWarnings() {
        for kind in SpecialScheduleKind.allCases {
            let source = SpecialScheduleSource(kind: kind, originalName: "fictional.pdf", storedName: "fictional.pdf", byteCount: 1, digest: "new", acquiredAt: Date())
            let analysis = SpecialScheduleAnalysis(kind: kind, sourceDigest: "new", sourceName: "fictional.pdf", parsedAt: Date(), schoolYear: 2032,
                coveredDates: ["2032-04-05"], coveredClasses: ["1_ZZ"], periodTimes: [:], lessons: [])
            func state(_ record: SpecialScheduleRecord?, sourceOverride: SpecialScheduleSource? = nil) -> SpecialScheduleAvailability {
                .init(ready: true, busy: false, failed: true, sources: [kind: sourceOverride ?? source],
                      records: record.map { [kind: $0] } ?? [:])
            }
            XCTAssertEqual(state(nil).state(for: kind), .unanalysed)
            XCTAssertFalse(state(nil).message(for: kind)!.contains("前回"))
            let current = SpecialScheduleRecord(kind: kind, originalName: "fictional.pdf", storedName: "fictional.pdf", byteCount: 1, digest: "new", acquiredAt: Date(), analysis: analysis)
            XCTAssertEqual(state(current).state(for: kind), .current)
            XCTAssertNil(state(current).message(for: kind))
            var failedSource = source
            failedSource.failure = PDFParseError(code: .unsupported)
            XCTAssertEqual(state(current, sourceOverride: failedSource).state(for: kind), .current)
            XCTAssertEqual(state(current, sourceOverride: failedSource).message(for: kind),
                "\(kind.title)の資料を解析できませんでした。適用できる範囲には保存済みの正常な解析結果を表示しています。")
            let failed = TimetableDaySchedule.DocumentNotice.special(state(nil, sourceOverride: failedSource), kind: kind)
            XCTAssertEqual(failed?.weekSummary(for: kind.title, busy: false), "\(kind.title)を解析できません")
            let retained = TimetableDaySchedule.DocumentNotice.special(state(current, sourceOverride: failedSource), kind: kind)
            XCTAssertEqual(retained?.weekSummary(for: kind.title, busy: false), "\(kind.title)は前回の結果を保持")
            XCTAssertEqual(retained?.weekSummary(for: kind.title, busy: false, hasUncoveredScope: true),
                           "\(kind.title)の一部は未反映")
            var obsolete = analysis; obsolete.version -= 1
            let previous = SpecialScheduleRecord(kind: kind, originalName: "fictional.pdf", storedName: "fictional.pdf", byteCount: 1, digest: "old", acquiredAt: Date(), analysis: obsolete)
            XCTAssertEqual(state(previous).state(for: kind), .previous)
            XCTAssertTrue(state(previous).message(for: kind)!.contains("保存済みの正常な解析結果"))
            let orphan = SpecialScheduleAvailability(ready: true, busy: false, failed: false, sources: [:], records: [kind: previous])
            XCTAssertEqual(orphan.state(for: kind), .previous)
        }
    }

    func testOnlyResultsOfAnEarlierParserAreReadAgain() {
        let version = SpecialScheduleAnalysis.parserVersion
        func needsRenewal(saved: Int, attempted: Int?, selected: String = "same", failed: Int? = nil) -> Bool {
            var analysis = SpecialScheduleAnalysis(kind: .exam, sourceDigest: "same", sourceName: "fictional.pdf", parsedAt: Date(), schoolYear: 2032,
                coveredDates: ["2032-04-05"], coveredClasses: ["1_ZZ"], periodTimes: [:], lessons: [])
            analysis.version = saved
            var source = SpecialScheduleSource(kind: .exam, originalName: "fictional.pdf", storedName: "fictional.pdf", byteCount: 1, digest: selected, acquiredAt: Date())
            source.attemptParserVersion = attempted
            return source.needsRenewal(of: .init(kind: .exam, originalName: "fictional.pdf", storedName: "fictional.pdf", byteCount: 1,
                                                 digest: "same", acquiredAt: Date(), analysis: analysis, failedRenewalVersion: failed))
        }
        XCTAssertFalse(needsRenewal(saved: version, attempted: version))
        XCTAssertTrue(needsRenewal(saved: version - 1, attempted: version - 1))
        XCTAssertTrue(needsRenewal(saved: version - 1, attempted: nil))
        XCTAssertFalse(needsRenewal(saved: version - 1, attempted: version), "the current parser already failed on this file")
        XCTAssertTrue(needsRenewal(saved: version - 1, attempted: version, selected: "next"), "the file in use differs from the selected one")
        XCTAssertFalse(needsRenewal(saved: version - 1, attempted: version, selected: "next", failed: version), "a file that cannot be read is not read at every launch")
        XCTAssertTrue(needsRenewal(saved: version - 1, attempted: version, selected: "next", failed: version - 1))
    }

    func testPreviousPendingOnlyChangeNoticeDoesNotClaimConfirmedEmptyResult() throws {
        let resolution = try ChangeNormalizer.resolve([
            ["学 年", "学科・クラス", "月日", "時限", "変更内容", "変更後"],
            ["3", "全", "2032/4/5", "1", "補講", "架空科目A"],
        ], defaultYear: 2032)
        XCTAssertTrue(resolution.records.isEmpty)
        XCTAssertEqual(resolution.unresolved.count, 1)
        var state = MaterialLibraryState()
        state.records = [MaterialRecord(kind: .changes, source: .init(), originalName: "架空資料.xlsx", storedName: "fictional.xlsx",
                                        byteCount: 1, digest: "current", acquiredAt: Date())]
        state.attempts[MaterialKind.changes.rawValue] = AcquisitionAttempt(date: Date(), failure: "架空の取得失敗")
        state.changeAnalysis = ChangeAnalysis(sourceDigest: "old", sourceName: "架空資料.xlsx", defaultYear: 2032,
                                              parsedAt: Date(), resolution: resolution)
        let pending = try XCTUnwrap(TimetableDaySchedule.DocumentNotice.material(state, kind: .changes, changeSchoolYear: 2032))
        XCTAssertFalse(pending.hasPrevious)
        XCTAssertEqual(pending.message(for: MaterialKind.changes.title),
                       "時間割変更の資料を取得できませんでした。前回の結果にも対象クラスの確認が残っています。利用できる変更を確認できません。")
        XCTAssertEqual(state.scheduleWarning(for: .changes, changeSchoolYear: 2032), pending.message(for: MaterialKind.changes.title))

        state.changeAnalysis = ChangeAnalysis(sourceDigest: "old", sourceName: "架空資料.xlsx", defaultYear: 2032,
                                              parsedAt: Date(), records: [])
        let confirmedEmpty = try XCTUnwrap(TimetableDaySchedule.DocumentNotice.material(state, kind: .changes, changeSchoolYear: 2032))
        XCTAssertTrue(confirmedEmpty.hasPrevious)
        XCTAssertFalse(confirmedEmpty.previousTargetsUnknown)
    }
}
