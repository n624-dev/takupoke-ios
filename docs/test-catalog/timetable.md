# 時間割・今日の予定・授業時刻・授業名・芸術の選択・シラバス

対応関係・宣言名・実行方法のSHA-256：
`006a0bcb51255ce6583fe1b266e53cb61dbf2b648cf978ee28c1c7b7909f2026`

環境：Linux Swift／Apple Native（PDFKit・VisionはApple限定）／iOS 26.5・27.0 Simulator（限定計測）

```bash
bash tools/test-parsing.sh
python3 -B -m unittest discover -s tests -p test_syllabus_model_lifecycle.py
python3 -B -m unittest discover -s tests -p test_syllabus_department_lifecycle.py
python3 -B -m unittest discover -s tests -p test_timetable_change_names.py
TKPK_UI_RELAUNCH_PROBE=1 TKPK_UI_PROBE_CASE=mapping-performance bash tools/test-app-ui.sh
```

## 変更時に確認するソース

- [Takupoke/TimetableDaySchedule.swift](../../Takupoke/TimetableDaySchedule.swift)
- [Takupoke/TimetableLessonNames.swift](../../Takupoke/TimetableLessonNames.swift)
- [Takupoke/TimetablePresentation+Details.swift](../../Takupoke/TimetablePresentation+Details.swift)
- [Takupoke/TimetableView+Pane.swift](../../Takupoke/TimetableView+Pane.swift)
- [Takupoke/AdaptiveLayout.swift](../../Takupoke/AdaptiveLayout.swift)
- [Takupoke/AdaptiveLayout+SwiftUI.swift](../../Takupoke/AdaptiveLayout+SwiftUI.swift)
- [Takupoke/TimetablePresentation.swift](../../Takupoke/TimetablePresentation.swift)
- [Takupoke/TimetableSchedule+Blocks.swift](../../Takupoke/TimetableSchedule+Blocks.swift)
- [Takupoke/TimetableSchedule+Events.swift](../../Takupoke/TimetableSchedule+Events.swift)
- [Takupoke/TimetableSchedule+Weeks.swift](../../Takupoke/TimetableSchedule+Weeks.swift)
- [Takupoke/TimetableSchedule.swift](../../Takupoke/TimetableSchedule.swift)
- [Takupoke/PersonalEvents.swift](../../Takupoke/PersonalEvents.swift)
- [Takupoke/PersonalEventsCalendarFile.swift](../../Takupoke/PersonalEventsCalendarFile.swift)
- [Takupoke/PersonalEventsLibrary.swift](../../Takupoke/PersonalEventsLibrary.swift)
- [Takupoke/PersonalEventsRecurrence.swift](../../Takupoke/PersonalEventsRecurrence.swift)
- [Takupoke/PersonalEventsRegisteredModel.swift](../../Takupoke/PersonalEventsRegisteredModel.swift)
- [Takupoke/PersonalEventsRegisteredView.swift](../../Takupoke/PersonalEventsRegisteredView.swift)
- [Takupoke/PersonalEventsRegistration.swift](../../Takupoke/PersonalEventsRegistration.swift)
- [Takupoke/PersonalEventsModel.swift](../../Takupoke/PersonalEventsModel.swift)
- [Takupoke/PersonalEventsView.swift](../../Takupoke/PersonalEventsView.swift)
- [Takupoke/TimetableTimes.swift](../../Takupoke/TimetableTimes.swift)
- [Takupoke/TimetableTimesModel.swift](../../Takupoke/TimetableTimesModel.swift)
- [Takupoke/TimetableTimesService.swift](../../Takupoke/TimetableTimesService.swift)
- [Takupoke/SyllabusData.swift](../../Takupoke/SyllabusData.swift)
- [Takupoke/SyllabusModel.swift](../../Takupoke/SyllabusModel.swift)
- [Takupoke/SyllabusService.swift](../../Takupoke/SyllabusService.swift)
- [Takupoke/SyllabusOpenSection.swift](../../Takupoke/SyllabusOpenSection.swift)
- [Takupoke/SyllabusDepartmentData.swift](../../Takupoke/SyllabusDepartmentData.swift)
- [Takupoke/SyllabusDepartmentModel.swift](../../Takupoke/SyllabusDepartmentModel.swift)
- [Takupoke/SyllabusDepartmentService.swift](../../Takupoke/SyllabusDepartmentService.swift)
- [Takupoke/SyllabusScope.swift](../../Takupoke/SyllabusScope.swift)
- [Takupoke/SyllabusView.swift](../../Takupoke/SyllabusView.swift)
- [Takupoke/SavedRevisionFile.swift](../../Takupoke/SavedRevisionFile.swift)
- [Takupoke/ArtElective.swift](../../Takupoke/ArtElective.swift)
- [Takupoke/TimetableRenderCache.swift](../../Takupoke/TimetableRenderCache.swift)
- [Takupoke/TimetableBoundaryClock.swift](../../Takupoke/TimetableBoundaryClock.swift)

## [tests/HomeScheduleTests.swift](../../tests/HomeScheduleTests.swift)

- `testHomeClockPublishesCardBoundariesAndJapaneseMidnightWithoutPeriodicTicks`
- `testHomeClockHandlesTimeJumpsAndUsesFreshDateForChangedSourcePlans`
- `testConfigureCannotConsumeAnUnpublishedStartOrEndBoundary`
- `testBoundaryPlanKeepsNormalBreaksAndOnlyVerifiedSpecialContinuity`
- `testOverlappingSpecialCardsRetainIndividualClocksAndProgressWhileCommonAndChangeStayAmbiguous`
- `testMergedSpecialCardClocksUseOnlyTheirOwnDocumentAndNeverBorrowMissingTimes`
- `testFragmentsOfMergedSpecialsUseOnlyVerifiedIndividualClocks`
- `testChangeDetailsJoinSeparateExamSlotsAndKeepDisjointPeriodsSeparate`
- `testJapaneseDayAtMidnightAndWeekendWeek`
- `testAllDayKeepsEndedMergedLessonsAndChecksExactClockBoundaries`
- `testChangesWinAndCancellationIsNeverInProgress`
- `testExamAndReturnKeepOwnTimesIncludingReplacements`
- `testMissingExamNeverBorrowsNormalClockAndWarnsEvenWithChanges`
- `testMissingTermClassAndNoClassEventAreDistinct`
- `testMappedInternationalSubjectFilterIsShared`

## [tests/PersonalCalendarFileTests.swift](../../tests/PersonalCalendarFileTests.swift)

- `testRepetitionsMatchAnIndependentLibrary`
- `testZonesExceptionsAndMovedEventsMatchAnIndependentLibrary`
- `testTextIsUnfoldedUnescapedAndCleaned`
- `testDatesAndLengths`
- `testAnUnreadableEventIsCountedAndTheOthersStay`
- `testAnUnreadableRepetitionKeepsOnlyTheCertainStart`
- `testUnknownExceptionsEndWhatIsCertain`
- `testExceptionsOfWholeDaysFollowTheCalendarsZone`
- `testAnUnreadableChangeStillEndsTheStartItReplaces`
- `testACancelledRepetitionEndsItsEarlierChanges`
- `testTheAddressLeavesZonesAndTheLimitCountsAllCalendars`
- `testAMessageThatCancelsShowsNoEvent`
- `testACancellationFromOneStartOnIsComplete`
- `testAnotherStartKeepsItsOwnLength`
- `testOnlyTheUsedLinesAreKeptAndWithoutTheAddress`
- `testTheStartBelongsToTheEventAndDaysNameExceptions`
- `testTheNewestVersionAndMovedEventsReplaceOlderOnes`
- `testAnEventThatStartedBeforeTheShownDaysStays`
- `testOtherContentIsRejected`
- `testTooManyOrEndlessEventsAreReportedAsIncomplete`

## [tests/PersonalEventsTests.swift](../../tests/PersonalEventsTests.swift)

- `testTouchingEndsAndBreaksDoNotOverlapALesson`
- `testAllDayEventsCoverBothEndsAndComeFirst`
- `testTimedEventsAcrossMidnightAreCutToTheDay`
- `testEventsWithoutALengthPartialMinutesAndReversedTimes`
- `testBoxesInLessonTimeKeepTheRowsAndTheirExactTime`
- `testOnlyAnEventFromExactlyALessonsStartToALessonsEndIsAFrame`
- `testAFrameFollowsTheTimeThatTheCardShows`
- `testOutlinesStayOnTheLessonsWhileTheLayerIsOff`
- `testFilledStyleDrawsExactEventsAsBoxesWithoutAnyOutline`
- `testWidgetsNeedTheLinkTheirSwitchAndACalendar`
- `testOverlappingEventsShareTheWidthOnlyWhileTheyTouch`
- `testTimeOutsideTheLessonsOpensOnlyForItsEventsAndFoldsTheRest`
- `testAnEventThatTakesTheWholeLunchBreakStaysOutOfTheLessons`
- `testShortEventsKeepTheirTimeDownToASmallMinimum`
- `testEventsAfterTheLessonsShareTheWidthOnlyWhenTheirTimesOverlap`
- `testEventsAcrossTheEdgeOfTheLessonsAndMidnight`
- `testAWeekWithoutLessonsKeepsTheOrderOfTimeWithoutRows`
- `testADayWithItsOwnClockAndRowsWithoutATimeStayInOrder`
- `testLargerTextScalesEveryPartOfAnOpening`
- `testCalendarChoicesRoundTripAndStartEmpty`

## [tests/RegisteredCalendarTests.swift](../../tests/RegisteredCalendarTests.swift)

- `testAddressesOfTheCalendarsSiteAreShortenedToItsName`
- `testTheAddressInAnIdentifierKeepsItsEventsTogether`
- `testAnAddressIsRegisteredReadAgainAndRemoved`
- `testRemovalDeletesTheAddressAlsoWhenTheContentStaysForNow`
- `testRemovalDeletesTheAddressAlsoWhenAFileCannotBeDeleted`
- `testAFailedBookmarkRenewalKeepsTheNewEvents`
- `testACalendarIsOnlyRegisteredWhenItCouldBeReadAndSaved`
- `testARemovedCalendarStaysRemovedWhileItIsRead`
- `testACalendarHiddenWhileItIsReadKeepsWhatItHad`
- `testACalendarHiddenAndShownWhileItIsReadIsReadAnew`
- `testFilesNamesColorsAndHiddenCalendars`
- `testDamagedRegistrationsAreKeptUntilTheUserResetsThem`
- `testAddressesOfAnEarlierInstallationAreDeleted`
- `testAddresses`
- `testAnEventWithAShortenedNameIsStillFoundOnTheDevice`
- `testTheAddressAsANameIsShortened`
- `testAReadingIsDueAfterFifteenMinutes`
- `testTheSameEventOfTwoSourcesIsShownOnce`

## [tests/TimetableNameTests.swift](../../tests/TimetableNameTests.swift)

- `testAccessibleLessonKeepsFullNamesAndFieldMeanings`
- `testChangeSubjectTriesOneLineSpellingBeforeWrappingWithoutTruncation`
- `testCardSpellingsAreListedOnceInTheOrderTheyAreTried`
- `testPeriodTimeUsesThreeCenteredLines`
- `testHalfwidthKatakanaChangesOnlyAtPresentationBoundary`
- `testBothFormsSurviveSavingAndDisplayWithoutChangingSource`
- `testPartialMappingFallsBackIndependentlyForEachField`
- `testIndependentLessonsKeepMissingMetadataAfterRoundTrip`

## [tests/TimetableScheduleTests+Blocks.swift](../../tests/TimetableScheduleTests+Blocks.swift)

- `testSharedXLSXRowIsAppliedOnceToTheSameLogicalLessonPerPeriod`
- `testDifferentLessonsAndDifferentOriginalRowsRetainSeparateApplications`
- `testSharedLessonInParallelSlotsStillLeavesEachDistinctEffect`
- `testConfirmedDepartmentChangeSupersedesOnlyTheIdenticalRetainedHomeroomLesson`
- `testMatchingAdjacentNormalAndExamLessonsBecomeSpanningCards`
- `testSpecialDocumentsMergeBySlotAndChangesRetainBothOriginals`
- `testSharedDayUsesOnlyTheLanesNeededByVisibleRectangles`
- `testInternationalCardsStayRightAcrossStaggeredSpanningOverlaps`
- `testInternationalLessonsKeepTheRightSideBesideChangesOfTwoClasses`
- `testTwoCardsUseEqualWidthsWhereTheirFullRectanglesClearTheThirdLane`
- `testSharedDayRequiresProvenanceAndRetainsBothSelectedMemberships`
- `testWeekIssuesAggregateNonconsecutiveDatesAndPreserveClassCoverage`
- `testTimetableNoticesDistinguishFailuresCancellationAndConfirmedEmptyAnalysis`
- `testAllWeekdaysAndEveryPermittedFirstYearPairAvoidUnusedLanes`
- `testExamAndReturnUseTheSameRectangleRulesAndKeepTheirClockSources`
- `testDayLayoutKeepsPreviousEditionDistinctAndMarksOnlyPendingPeriods`
- `testChangesAfterTheEighthPeriodAddRowsOnlyWhereNeeded`
- `testMergedPeriodsKeepEachPrintedText`

## [tests/TimetableScheduleTests+Changes.swift](../../tests/TimetableScheduleTests+Changes.swift)

- `testHiddenInternationalCancellationPreservesOrdinaryLessonsAndClock`
- `testHiddenChangesDoNotOverrideVisibleCancellationOrMakeupPriority`
- `testHiddenCancellationPreservesSpecialLessonsWithoutFillingSpecialBlanks`
- `testHiddenCancellationKeepsWeekendWithWeekdayOverrideVisible`
- `testChangeRangesUseDatesWithoutDiscardingPastRows`
- `testChangePeriodDisplayNamesEveryPeriodAndKeepsAnUnreadableSourceValue`
- `testMergedSlotReplacesPeriodButRetainsOriginalForDetails`
- `testConsecutiveChangeNotationCoversBothPeriodsWithoutChangingSource`
- `testMakeupWinsSharedPeriodAndOtherRowsRemainAvailable`
- `testLastChangeWinsWithoutMakeupAndOverlappingWinnersSplitCards`
- `testOverlappingChangesUseSeparateLanes`
- `testSeventhAndEighthPeriodSpanKeepsSeparateEighthPeriodInAnotherLane`

## [tests/TimetableScheduleTests+Events.swift](../../tests/TimetableScheduleTests+Events.swift)

- `testExplicitCalendarTagsAffectWeekWithoutChangingParsedEvents`
- `testUncertainEventRangeOnlyAffectsKnownStartDay`
- `testApiNoClassKeepsChangesWhileExamTagSuppressesOrdinaryLessons`
- `testFullDayEventCardAppearsOnlyWhenNoLessonIsDisplayed`
- `testWeekendEventAndSupplementaryDaysAppearWithoutLessons`
- `testWeekendMemoAndPlainNoClassTagDoNotAddColumns`
- `testWeekdaySupplementaryCardAndHeaderAvoidDuplicateTitles`
- `testConflictingWeekdayOverridesWarnPreserveTagsAndFallBackToRealWeekday`

## [tests/TimetableScheduleTests.swift](../../tests/TimetableScheduleTests.swift)

- `testWeekRangeRetainsBothDatesAtNarrowWidths`
- `testWeekPullCentersOnVisibleLessonsAndContinuesFromNativeEdge`
- `testWeekBadgeHasClearanceOnBothEdgesAndInShortOrScrolledBodies`
- `testLivePageHandoffPreservesTheReleasedContentPosition`
- `testWeekPullConsumesHiddenColumnsAndUsesTheFinalFingerPosition`
- `testWeekPreparationIncludesTheWeekBeyondArrivalAndStaysBounded`
- `testEachWeekPullWaitsForItsOwnReadyPageAndCommitsOnce`
- `testEarlyContactsKeepTheirDisplacementsWhileTheNextScrollViewPrepares`
- `testBoundedRenderingMemoKeepsNilAndExactUnicodeInputs`
- `testCommonClockCacheSeparatesDisplayScopeAndStopsAtRetentionBoundary`
- `testAcceptedSourceIndexMatchesOriginalSelectorsAndBlocksAcrossScopes`
- `testProjectionCacheUsesGenerationAndSuspendsBeforeRebuilding`
- `testPreparedMaterialsGiveTheSameSlotsToEveryIndex`
- `testReachableWeekCacheUsesCurrentSourcesAndDisplayScope`
- `testTermBoundariesAndUnknownTermNeverReuseOldLessons`
- `testSelectableClassesIncludeAbsentKnownClasses`
- `testOnlyFixedFirstYearPairCanBeAdded`
- `testInternationalStudentFilterUsesNormalizedSubjectPrefix`
- `testInternationalStudentMappingFlagHidesNonPrefixedSubjectsAcrossSources`
- `testWeekSlideClockKeepsNormalDurationAndLimitsSingleFrameCatchup`
- `testAcademicHalfNavigationUsesMondayAndKnownWeekData`
- `testPreviousWeekCanCrossBoundaryWhenPartOfWeekIsInCurrentHalf`
- `testOctoberOpeningKeepsSeptemberBoundaryWhenPickingAnotherWeek`
- `testReachableWeeksExtendThroughConsecutiveSavedWeeksAndAllowReturning`

## [tests/TimetableTimesServiceTests.swift](../../tests/TimetableTimesServiceTests.swift)

- `testPublicConditionalRevision`
- `testAuthenticatedDownloadAndChangedRevisionRejection`
- `testUnreadableSavedTimesStayReportedUntilValidatedDownload`

## [tests/TimetableTimesTests.swift](../../tests/TimetableTimesTests.swift)

- `testDateSpecificTimeAndContinuousRange`
- `testWeekColumnHidesConflictingClockAndIgnoresEmptyDays`
- `testPDFClockHasPriorityOverAPIClock`
- `testMalformedTimesAreRejected`

## [tests/SyllabusTests.swift](../../tests/SyllabusTests.swift)

- `testExactSubjectUsesCodeParameterAndLinkYear`
- `testGradeSelectsAmongSameNamedSubjects`
- `testCandidatesWithTheSameNameShowWhatDiffers`
- `testElectivesListEveryOptionOrTheNamedOnes`
- `testUnknownSubjectsOpenTheSubjectListOfTheirDepartmentAndYear`
- `testGradesOfClasses`
- `testValidationRejectsMalformedData`
- `testOnlySyllabusPagesAreAllowed`

## [tests/SyllabusDepartmentTests.swift](../../tests/SyllabusDepartmentTests.swift)

- `testEveryClassHasItsDepartmentAndGradeInEachSchoolYear`
- `testAdvancedCourseFollowsTheEntryYear`
- `testFirstYearNeedsTheAdditionalClassOrTheSetting`
- `testTheSettingAlwaysComesFirstAndNeverDecidesTheGrade`
- `testWithoutAClassNothingIsGuessed`
- `testTheGradeShownIsTheClassUnlessTheUserSwitches`
- `testTheAdvancedCourseCountsItsOwnYears`
- `testSubjectsAreGroupedInTheOrderOfThePublicList`
- `testDataOfAnotherYearOrDepartmentIsNotUsed`
- `testUnknownFieldsAreIgnoredAndTheRestIsKeptAsWritten`
- `testMalformedDataIsRefused`
- `testThePlanKeepsThePageOrderByTermAndQuarter`
- `testBlankItemsAreNotOffered`
- `testEveryShownFieldCanBeMarkedAsChanged`
- `testTextThatWasLeftOutEntirelyIsStillMentioned`
- `testSearchFindsOnlyTheNamesOfSubjectsInEveryGrade`
- `testACancelledSearchStops`

## [tests/test_syllabus_model_lifecycle.py](../../tests/test_syllabus_model_lifecycle.py)

- `test_syllabus_updates_without_a_login_and_keeps_saved_data`

## [tests/test_syllabus_department_lifecycle.py](../../tests/test_syllabus_department_lifecycle.py)

- `test_the_syllabus_follows_the_department_and_keeps_usable_data`
- `test_every_field_has_its_note_and_no_value_is_cut_to_one_line`
- `test_every_grade_is_named_by_its_department`
- `test_the_english_items_are_those_of_the_public_site`
- `test_settings_and_status_follow_the_shown_syllabus`
- `test_the_two_entries_of_the_learning_tab_are_separate_buttons`
- `test_the_note_of_a_category_stands_in_its_heading`

## [tests/ArtElectiveTests.swift](../../tests/ArtElectiveTests.swift)

- `testOptionsAreReadOnlyFromTheElectiveItself`
- `testChoiceHidesOnlyOtherElectivesOfTheOwnClass`
- `testSavedChoiceAppliesOnlyWhileTheClassIsInTheFirstYear`
- `testChoiceAppliesToTheDayAndTheClassExams`
- `testChoiceAppliesToChangeNotices`

## [tests/AdaptiveLayoutTests.swift](../../tests/AdaptiveLayoutTests.swift)

- `testTimetablePaneFollowsTheHorizontalSizeClassOnly`
- `testFlatRegularWindowsPlaceThePaneOnTheTrailingSide`
- `testCompactOrTooNarrowWindowsKeepTheTimetableAlone`
- `testABookFoldSplitsTheTimetableAndPaneAtTheFold`
- `testATabletopFoldPutsTheTimetableAboveAndTheControlsBelow`
- `testAFoldOutsideTheContainerFallsBackToTheFlatArrangement`
- `testOnlyAFoldRunningDownTheViewCountsAsVertical`
- `testLinkRowsUseColumnsOnlyInRegularWidthAndSplitEvenlyAtAFold`

## [tests/test_timetable_change_names.py](../../tests/test_timetable_change_names.py)

- `test_home_subject_rendering_uses_formal_name_for_all_content_kinds_without_changing_cell_names`
- `test_list_rows_open_from_their_blank_space`
- `test_list_uses_formal_names_for_explicit_and_inferred_subjects_with_source_fallback`

## [tests/TimetableModelTests.swift](../../tests/TimetableModelTests.swift)

- `testLinksModelSharesOneRequestAcrossWaiters`
- `testNamesDownloadedByEarlierVersionsAreRemoved`
- `testListSelectionResolvesExplicitAndInferredSubjectsThroughTheNames`
- `testCorruptTimeCachesCanBeReplacedAndReopened`
- `testFailedTimeDownloadsPreserveCorruptCacheAndOfferRetry`
- `testUnavailableDirectoryAndFailedSaveNeverPublishSuccess`
- `testDisjointChangeDetailsAndGridAgreeOnAffectedPeriods`

## [tests/MappingRulesTests.swift](../../tests/MappingRulesTests.swift)

- `testExactSubjectSpellingResolvesContextDespiteAnotherWidthEquivalentAlias`
- `testExplicitOrdinarySubjectIsNeverHiddenByAnOmittedInternationalPrefix`
- `testLargeMappingKeepsOnlyRawRulesInStorageAndRebuildsForReplacedData`
- `testConditionalTeacherUsesExactThenUniqueWidthMatchWithinItsContext`
- `testOmittedInternationalShortSubjectStillResolvesItsConditionalTeacher`
- `testContextualInternationalChangesUseTheirOwnClassAndSchoolYearBeforeReplacement`
- `testNameMatchingAcceptsWidthVariantsAndKeepsSourceSpelling`
- `testWidthEquivalentAliasesDoNotResolveAnAmbiguousName`
- `testClassSpecificWidthEquivalentSubjectPrecedesGenericExactAlias`
- `testCommaSeparatedTeachersAndRoomsMapMembersAndRetainSeparators`
- `testPartialMetadataKeepsUnknownNamesOrderWhitespaceAndEmptyMembers`
- `testWholeFieldAliasPrecedesMemberMappingAndSubjectIsNotSplit`
- `testChangeSuffixRequiresAllMembersToHaveOneConfirmedRole`
- `testContextualTeacherWithinListRequiresMatchingYearClassAndSubject`
- `testParentheticalCommaIsNotSplitAndBothChangeSidesAreMapped`
- `testContextualTeacherAndConfirmedRoomSeparateInEitherSuffixOrder`
- `testChangeComparisonReportsOnlyConfirmedDifferencesAndKeepsCandidatesByPeriod`
- `testKindsComeFromTheWorkbookColumnOnly`
- `testRoomChangesReadBothWrittenFormsAndKeepTheLesson`
- `testCancellationAndMakeupInTheSamePlaceShareOneListRow`
- `testChangesOnADayAreOrderedByPeriodNumber`

## [tests/TimetableClockEvidenceTests.swift](../../tests/TimetableClockEvidenceTests.swift)

- `testChangeVisualMergesRespectBreaksAndLunchWithDefaultAndCustomClocks`
- `testIndependentSpecialCellsKeepTheirGapWhenVisuallyMerged`
- `testHiddenSpecialLessonDoesNotRemoveTheVisibleCommonClock`
- `testChangeClockRemainsUnknownWhenOneRequiredSpecialKindIsMissing`
- `testChangeCommonClockChecksApplicableDocumentsWithEmptyPeriod`
- `testWholeSpecialReplacementPreservesRecordedContinuousClockAndDetailBoundaries`
- `testPartialReplacementAndUnrecordedWholeRangeUseOnlyVerifiedPeriodClocks`
- `testWholeReplacementRequiresEveryApplicableDocumentToAgree`
- `testNormalVisualMergesRespectBreaksAndLunchWithDefaultAndDateSpecificClocks`

## [tests/ui/ApplicationChecks+Performance.swift](../../tests/ui/ApplicationChecks+Performance.swift)

- `testLargeWorkbookAcceptsInputAndClosesDuringVerification`
- `testLargeServiceStatusDecodesWhileMainActorCanLeaveAndReload`
- `testMappingLookupWeekConstructionAndMemoryForSmallAndNearLimitRules`
