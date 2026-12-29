# 試験・返却PDF

対応関係・宣言名・実行方法のSHA-256：
`5fdd32c8cb0a81fd9722542b037d1926cfb63f1ce4e4399948c80141cc28f52f`

環境：Linux Swift／Apple Native（PDFKit・VisionはApple限定）

```bash
bash tools/test-parsing.sh
python3 -B -m unittest discover -s tests -p test_change_preview_actions.py -k special_provider_refresh -v
```

## 変更時に確認するソース

- [Takupoke/SpecialSchedule.swift](../../Takupoke/SpecialSchedule.swift)
- [Takupoke/SpecialScheduleAnalysisView.swift](../../Takupoke/SpecialScheduleAnalysisView.swift)
- [Takupoke/SpecialScheduleParser+Pages.swift](../../Takupoke/SpecialScheduleParser+Pages.swift)
- [Takupoke/SpecialScheduleParser+Times.swift](../../Takupoke/SpecialScheduleParser+Times.swift)
- [Takupoke/SpecialScheduleParser.swift](../../Takupoke/SpecialScheduleParser.swift)
- [Takupoke/SpecialScheduleRecord.swift](../../Takupoke/SpecialScheduleRecord.swift)
- [Takupoke/SpecialScheduleStore.swift](../../Takupoke/SpecialScheduleStore.swift)
- [Takupoke/SpecialSchedulesModel+Analysis.swift](../../Takupoke/SpecialSchedulesModel+Analysis.swift)
- [Takupoke/SpecialSchedulesModel+Provider.swift](../../Takupoke/SpecialSchedulesModel+Provider.swift)
- [Takupoke/SpecialSchedulesModel+Startup.swift](../../Takupoke/SpecialSchedulesModel+Startup.swift)
- [Takupoke/SpecialSchedulesModel+Updates.swift](../../Takupoke/SpecialSchedulesModel+Updates.swift)
- [Takupoke/SpecialSchedulesModel.swift](../../Takupoke/SpecialSchedulesModel.swift)
- [tests/SpecialScheduleTests+Fixtures.swift](../../tests/SpecialScheduleTests+Fixtures.swift)

## [tests/SpecialScheduleTests+Persistence.swift](../../tests/SpecialScheduleTests+Persistence.swift)

- `testSpecialStoreRecoversOtherPDFWhenOneSavedPayloadIsUnreadable`
- `testRemovingSelectedExamRollsBackOnFailureAndKeepsReturnAcrossRestart`
- `testScopedReturnSubsetCannotReplaceFullReturnAfterRestart`
- `testVariableExamScopeSurvivesStoreRestartAndRejectsPhantomScope`
- `testInterruptedEmptySpecialDatabaseCanFinishInitializationWithoutLosingSources`
- `testMissingScheduleTableWithOtherSchemaOrVersionIsNotReinitialized`
- `testMissingDatabaseOrTablesPreserveRetainedPDFCopies`
- `testFreshStoreCollectsOrphansOnlyAfterValidMetadataAndUpgradesLegacyRecords`
- `testIncompleteSpecialTimesDoNotReplacePreviousStoreResult`
- `testAcquisitionFailureStatusKeepsGoodAnalysisUntilTheSameSourceIsConfirmed`
- `testFirstAcquisitionFailuresReopenWithoutInventingASelectedPDF`
- `testCancellingSpecialReanalysisKeepsOnlyTheSameOriginalRecoveryJob`
- `testSelectedPDFAndFailurePersistWithoutReplacingPreviousAnalysis`
- `testUnchangedSpecialPDFCheckPersistsWithoutReplacingAcquisitionOrAnalysis`
- `testSameBytesProviderRenamePreservesOriginalAnalysisAndPendingFailure`
- `testPreviousVersionAnalysisStillProvidesSelectedSource`
- `testReturnClockDateAndLegacyRawTimesSurviveSqliteReopen`
- `testRoomOfTheRemarksReachesTheDepartmentsExamAndIsSaved`

## [tests/SpecialScheduleTests.swift](../../tests/SpecialScheduleTests.swift)

- `testStrictExamReviewKeepsBlankScopeThroughSQLiteAndRejectsLegacyMissingProof`
- `testStrictExamMayParseWithoutProvingAnUnsampledStripIsEmpty`
- `testStrictExamRequiresEachDateLabelToDescribeOneWholeDay`
- `testPrintedExamWeekdayMustAgreeInStrictCertifiedAndRecovery`
- `testSegmentedCellTopBordersDefineTheCompleteExamBody`
- `testBlankRuledExamEdgeRowsCannotDisappearFromScope`
- `testBlankBandBelowTheExamHeadingIsNotAMissingDay`
- `testInterruptedBorderBetweenExamPeriodsDoesNotMergeThem`
- `testDottedDividerSeparatesTwoExams`
- `testDottedDividerSeparatesTwoExamsOfOnePeriod`
- `testInterruptedRuleBelowTheReturnHeadingsKeepsThemOutOfTheLessons`
- `testDeclaredExamPageCountMustMatchTheSelectedDocument`
- `testExamUsesHeadersForPageOrderColumnsDaysAndScope`
- `testExamRejectsDuplicateScopeAndMissingHeadersWithoutDiscardingBody`
- `testFivePageExamAndReorderedSixPageExamKeepEveryLesson`
- `testSpecialPeriodHeadingsDoNotTruncateNumericTokens`
- `testSpecialConsecutiveHeadingsDoNotAdoptNumericSuffix`
- `testReturnMergedLessonRejectsAPartialPeriodList`
- `testMissingContinuousHeadingKeepsVerifiedSinglePeriodFallback`
- `testSpecialWholeNumericTokensRetainAdjacentAndWidthNormalizedHeadings`
- `testTruncatedSpecialClockCannotReplaceSavedGoodAnalysis`
- `testParsedMergedCellRetainsRawClockButItsRemainingFragmentUsesPeriodClock`
- `testExplicitClockForSeparateExamCellsSurvivesStoreReload`
- `testIndependentExamWithoutPrintedContinuousTimeUsesSeparatePeriods`
- `testRepeatedLowerHeaderBandBelowMergedClassBorderUsesItsOwnRule`
- `testSingleDayPeriodWordAndPartialSeparatorDoNotMoveTheBodyBoundary`
- `testReturnColumnHeadingsAreExcludedWithoutChangingLessonFields`
- `testMatchingPeriodWordsInsideTheClassTableAreRetained`
- `testIndependentExamCellsUseOnlyExplicitClockThroughNativePDFKit`
- `testReturnColumnHeadingSeparationThroughNativePDFKit`
- `testStrict239RetainsEightCellLinesAndNonFixedSeventeenClassSet`
- `testStrict239RetainsPDFPeriodOrderAndReturnDateOrder`
- `testRelativeSpecialSchedulesOutsideViewportCannotBecomeStrictSuccess`
- `testReturnColumnsMustBeInDateOrderBeforeSelectingFirstDayTimes`
- `testAReturnDayOutsideTheNotedDaysIsRefused`
- `testANoteAboutDecemberDoesNotGiveTheTimesOfFebruary`
- `testUnevenReturnGradeBandsBindTheLastDepartmentAndBothAdvancedRows`
- `testPartiallyMergedReturnGradeCannotClaimAClassAcrossItsBorder`
- `testSameReturnPDFRetriesTheLastScopeFailureAfterGradeBandFix`
- `testBlankPartOfADividedReturnClassCellBelongsToTheSameClass`
- `testLastReturnClassCellCanHaveSeveralBlankParts`
- `testBlankReturnClassCellWithoutALostLessonKeepsTheTable`
- `testLessonAcrossTheBorderOfADividedReturnClassCellIsAmbiguous`
- `testRulesAndNotesBelowTheReturnTableKeepTheLastClass`
- `testBlankReturnClassCellOfAnUnknownClassIsAmbiguous`
- `testReturnScheduleTreatsHorizontallyDividedCellAsTwoLessons`
- `testSeventeenExamHeadingsCannotReplaceARequiredClassWithAnUnknownClass`
- `testSpecialSinglePeriodTimesCannotOverlapOrReversePeriodOrder`
- `testAdjacentPeriodTimesAndIndependentConsecutiveChartRemainValid`
- `testExamParsesDatesClassesAndDocumentTimes`
- `testSpecialLessonSeparatesDocumentSubjectTeacherAndRoom`
- `testFullCopyIncludesSpecialKindContentAndFailure`
- `testReturnPositionsExportUsesExactAdoptedRowsAndContainsOnlyNumbers`
- `testSpecialFirstYearMovesOnlyTheLessonAndKeepsSeventeenSourceClasses`
- `testReturnColumnClockDateSurvivesSortedDatesCardsChangesAndPersistence`

## [tests/PDFTextGeometryTests+Visibility.swift](../../tests/PDFTextGeometryTests+Visibility.swift)

- `testUnusedDevicePaintDoesNotRejectBlackTextAndSavedColorRestores`
- `testClipContainmentHasNoToleranceAndPreservesLimitsAndCancellation`
- `testStrict239ReadDoesNotPromoteLegacySuccessToCertifiedRecovery`
- `testNativeBoundedOutlinesAndSingletonNormalBlendPreserveDirectText`
- `testNativeOutlineFontBoundsCannotCrossGridOutsideTheAdvanceBox`
- `testNativeDiscardedCurvesUnusedDashAndRestoredDashKeepTheVisibleTable`
- `testNativeVerifiedFilledArrowRetainsItsOriginalGeometryInStrictReaders`
- `testNativeDisjointFilledRulesAndDecorationsPreserveTextAndGeometryInEitherPaintOrder`
- `testNativeOverlappingFilledRulesNeverCompleteDeferredCapture`
- `testNativeLightBackgroundBeforeTextPreservesAcquisitionAndRejectsOverpaint`
- `testNativeBackgroundContrastCannotCertifyHiddenLowContrastOrLateBackgroundText`
- `testNativeBackgroundCannotEraseOrHideStructuralRules`
- `testNativeBackgroundOverprintRequiresKnownNormalCompositingAndRestoresGraphicsState`
- `testNativeInertTagsContainedClipsDeviceSpacesAndUnusedStylesPreserveDirectAcquisition`
- `testNativeSpecialReaderIgnoresRulesHiddenByAClip`
- `testNativeReadersOfExamsReadADottedDivider`
- `testNativeConcealingClipsOptionalReplacementAndUnbalancedTagsRemainRejected`

## [tests/SpecialAvailabilityTests.swift](../../tests/SpecialAvailabilityTests.swift)

- `testHomeKeepsLoadedLessonsWhenIndependentStoresAreUnavailable`
- `testHomeWarningsUseTheRetainedResultForEachSelectedMaterial`
- `testFirstAcquisitionFailureWithNoSelectionIsDistinctFromCancellation`
- `testLoadingFailureAndUnselectedAreDistinctForBothKinds`
- `testFirstFailedAnalysisAndPreviousSuccessUseDifferentWarnings`
- `testOnlyResultsOfAnEarlierParserAreReadAgain`
- `testPreviousPendingOnlyChangeNoticeDoesNotClaimConfirmedEmptyResult`

## [tests/test_change_preview_actions.py](../../tests/test_change_preview_actions.py)

- `test_batch_cancellation_is_separate_from_child_deadline`
- `test_paused_files_do_not_start_background_work_before_foreground_return`
- `test_special_provider_refresh_keeps_cancellation_separate_from_failure`
- `test_recovered_timetable_clears_previous_error_only_after_commit`
- `test_acquisition_acknowledges_only_committed_copy_and_honors_cancellation_during_migration`
- `test_actual_dispatch_retains_review_after_failure_and_closes_only_after_success`
- `test_actual_callbacks_preserve_rejected_preview_and_dispatch_accepted_action_once`
- `test_actual_worker_records_failure_only_for_the_reviewed_original`
- `test_invalid_year_blocks_change_acquisition_without_stalling_other_queued_materials`
