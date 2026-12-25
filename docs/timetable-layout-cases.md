# 時間割の表示ケースとテストの対応（#243）

#243 の「12. 時間割の原本構造に基づく網羅的な検証」に挙げたケースと、それを確かめるテストの対応表です。
「モデル」は配置や内容の計算、「画面」はシミュレーターでの実画面の検査です。テストはすべて架空のデータを使います。

## 重なりとクラスの選択

| ケース | モデル | 画面 |
|---|---|---|
| 1クラス・2クラス、重複なし（全クラス・平日5日、1年の全組合せ） | `testAllWeekdaysAndEveryPermittedFirstYearPairAvoidUnusedLanes` | `testSharedTimetableRectanglesFollowVisibleOverlap` |
| 1時限だけ・連続2時限・一部の時限だけの重複 | `testSharedDayUsesOnlyTheLanesNeededByVisibleRectangles` | `testSharedTimetableRectanglesFollowVisibleOverlap` |
| 3授業以上の重複 | `testTwoCardsUseEqualWidthsWhereTheirFullRectanglesClearTheThirdLane` | `testSharedTimetableRectanglesFollowVisibleOverlap` |
| 別の所属にある同名の授業、共通授業の重複防止 | `testSharedDayRequiresProvenanceAndRetainsBothSelectedMemberships` | — |

## 留学生向けの授業

| ケース | モデル | 画面 |
|---|---|---|
| 表示のON/OFF、留学生向けだけの枠、一般向けとの重複 | `testSharedDayUsesOnlyTheLanesNeededByVisibleRectangles`、`testInternationalCardsStayRightAcrossStaggeredSpanningOverlaps` | `testSharedTimetableRectanglesFollowVisibleOverlap` |
| 複数クラス・留学生向け・時間割変更の併用 | `testInternationalLessonsKeepTheRightSideBesideChangesOfTwoClasses`（2クラス、同じ日）、`testHiddenInternationalCancellationPreservesOrdinaryLessonsAndClock`（1クラス） | `testSharedTimetableRectanglesFollowVisibleOverlap`（同じ週。留学生向けの重複は月曜、共通変更は金曜） |

## 時間割変更

| ケース | モデル | 画面 |
|---|---|---|
| 学年・複数クラス対象の共通変更（休講・補講・変更・教室変更） | `testSharedXLSXRowIsAppliedOnceToTheSameLogicalLessonPerPeriod`、`testDifferentLessonsAndDifferentOriginalRowsRetainSeparateApplications` | `testSharedTimetableRectanglesFollowVisibleOverlap` |
| 変更どうしの重複と優先 | `testMakeupWinsSharedPeriodAndOtherRowsRemainAvailable`、`testLastChangeWinsWithoutMakeupAndOverlappingWinnersSplitCards`、`testOverlappingChangesUseSeparateLanes` | — |
| 確認待ちと前回の確定結果（#242） | `testDayLayoutKeepsPreviousEditionDistinctAndMarksOnlyPendingPeriods` | — |

## 試験・返却と結合

| ケース | モデル | 画面 |
|---|---|---|
| 連続する時限の結合 | `testMatchingAdjacentNormalAndExamLessonsBecomeSpanningCards` | `testMergedCardsFromAllSources` |
| 試験の同時限の複数授業、専用時刻、空欄 | `testExamAndReturnUseTheSameRectangleRulesAndKeepTheirClockSources` | `testTimetableWeekWarningsStackAboveACompactHeaderAndClearAfterSavedRecovery`（空欄） |
| 試験と返却が重なる日 | `testSpecialDocumentsMergeBySlotAndChangesRetainBothOriginals` | `testTimetableWeekWarningsStackAboveACompactHeaderAndClearAfterSavedRecovery` |
| 資料の未反映 | `testMissingExamNeverBorrowsNormalClockAndWarnsEvenWithChanges` | `testFirstFailedSpecialDocumentsWarnOnHomeAndWeekAndOpenTheirDetails` |

## 行事・休業日・土日

| ケース | モデル | 画面 |
|---|---|---|
| 通常授業を抑制する行事、休業日、全日行事のカード | `testApiNoClassKeepsChangesWhileExamTagSuppressesOrdinaryLessons`、`testFullDayEventCardAppearsOnlyWhenNoLessonIsDisplayed` | `testTimetableCommonClocksAndEventOnlyWeekScale` |
| 土日の補講・行事 | `testWeekendEventAndSupplementaryDaysAppearWithoutLessons` | — |
| 週全体が行事だけ | — | `testTimetableCommonClocksAndEventOnlyWeekScale` |

## 警告と見出し

| ケース | モデル | 画面 |
|---|---|---|
| 複数日・非連続日の警告、複数種類の警告 | `testWeekIssuesAggregateNonconsecutiveDatesAndPreserveClassCoverage` | `testTimetableWeekWarningsStackAboveACompactHeaderAndClearAfterSavedRecovery` |
| 日付見出しに長い行事件名がある | — | `testTimetableWeekWarningsStackAboveACompactHeaderAndClearAfterSavedRecovery` |

## 操作と表示の切替

| ケース | モデル | 画面 |
|---|---|---|
| 週の選択、端を引く週送り、横スクロール | `testWeekPullConsumesHiddenColumnsAndUsesTheFinalFingerPosition` | `testConsecutiveWeekPullsTrackOverlappingContactsWithoutRepeating`、`testHomeTimetableAndWeekCalendar` |
| クラス・表示設定の切替後 | — | `testSharedTimetableRectanglesFollowVisibleOverlap` |
| データの更新後 | — | `testHomeAndTimetableDetailsCloseForSavedUpdatesButRemainDuringBusyWork`、`testTimetableWeekWarningsStackAboveACompactHeaderAndClearAfterSavedRecovery` |
| 文字サイズの変更後 | — | `testTimetableUsesSystemTextSize`、`testTimetableCommonClocksAndEventOnlyWeekScale` |
| 幅の変更後 | `testTimetablePaneFollowsTheHorizontalSizeClassOnly` | `testMainTabsStayReadableInPortraitAndLandscape`、`testIPadWindowMadeNarrowKeepsDetailsInSheets` |
| 詳細を開いた後の復帰 | — | `testHomeTimetableAndWeekCalendar`、`testLessonSyllabusStaysOpenAndReturnsToTheLesson` |

「—」は、その種類の専用テストを挙げられないケースです。

## 原本の構造の確認

2026-12-02 に、非公開で提供された3種のPDFの全7ページと、変更表の2シートで配置の構造を確認しました（`33c5682d` の記録）。

- 通常・返却：17クラスの行と、それぞれ5日分。
- 確認した構造：長い文字列、空欄、結合した時限、時限内の複数授業、留学生向けの記載、複数クラス対象の変更、補講・休講・教室変更・土日。
- 試験：全ページを確認した記録はありますが、クラスと曜日の数までは書かれていません。

原本の内容は、公開している検証には使っていません。
