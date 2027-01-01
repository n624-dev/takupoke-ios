# 正式名称・教室の凡例・学校アカウントの認証

対応関係・宣言名・実行方法のSHA-256：
`ff7bdd6f19ff918a28ef8c4bf84e1ca1df037f8ae639fd58b63b7a3fd26e3328`

環境：Linux Swift／Apple Native（PDFKit・VisionはApple限定）／iOS 26.5・27.0 Simulator（限定計測）

```bash
bash tools/test-parsing.sh
python3 -B -m unittest discover -s tests -p test_mapping_oidc_form.py -v
TKPK_UI_RELAUNCH_PROBE=1 TKPK_UI_PROBE_CASE=mapping-performance bash tools/test-app-ui.sh
```

## 変更時に確認するソース

- [Takupoke/MappingIDTokenVerification.swift](../../Takupoke/MappingIDTokenVerification.swift)
- [Takupoke/MappingModel.swift](../../Takupoke/MappingModel.swift)
- [Takupoke/MappingModels.swift](../../Takupoke/MappingModels.swift)
- [Takupoke/MappingOIDC.swift](../../Takupoke/MappingOIDC.swift)
- [Takupoke/MappingRules+Changes.swift](../../Takupoke/MappingRules+Changes.swift)
- [Takupoke/MappingRules.swift](../../Takupoke/MappingRules.swift)
- [Takupoke/MappingService.swift](../../Takupoke/MappingService.swift)
- [Takupoke/RoomLegend.swift](../../Takupoke/RoomLegend.swift)
- [Takupoke/SchoolNames.swift](../../Takupoke/SchoolNames.swift)

## [tests/BoundedHTTPResponseTests.swift](../../tests/BoundedHTTPResponseTests.swift)

- `testRejectsExcessiveDeclaredLengthBeforeReadingAnyBytes`
- `testUnknownAndUnderstatedLengthsBothStopAtFirstExcessByte`
- `testExactLimitAndEmptyRevisionResponsesRemainUsable`
- `testCancelledReaderDoesNotConsumeAnyPartOfTheResponse`
- `testAccountCommunicationBudgetCountsRequestsAndExcludesTimeBetweenThem`
- `testDeadlineEndsAnIntermittentTransferBeforeItsLateCompletion`
- `testExplicitCancellationRemainsDistinctFromDeadlineAndAllowsAnotherRead`

## [tests/MappingRuleApplicationTests.swift](../../tests/MappingRuleApplicationTests.swift)

- `testRulesApplyExactlyWithoutChangingSourceNames`
- `testInternationalStudentMarkerAlsoMatchesUnmarkedSubjectInMappedClass`
- `testChangeFieldSeparatesOnlyMappedTrailingTeacherAndRoom`
- `testChangePresentationSeparatesBothSidesAndKeepsSourceFields`
- `testContextualTeacherSplitsOnlyMatchingYearClassAndSubject`
- `testChangeShortSubjectUsesOnlyOneAliasFromSameClass`
- `testScopedInternationalRuleSurvivesGenericExactAliasBeforeLessonReplacement`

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

## [tests/SchoolNamesTests.swift](../../tests/SchoolNamesTests.swift)

- `testAbbreviationsBecomeTheOnlyMatchingFullNames`
- `testAmbiguousAndUnknownNamesKeepTheFileSpelling`
- `testATeacherIsNamedOnlyFromTheSubjectsOwnTeachers`
- `testOnlyTheGeneralSeminarNameMeansTheClasssOwnSeminar`
- `testThreeRoomsAreTheElectivesOnlyWhereTheyNameThem`
- `testReturnTimetableUsesItsOwnNotesWhenTheyDiffer`
- `testChangeRowsAreSeparatedByTheKnownNames`
- `testFirstYearSubjectsWithADepartmentSuffixAndTheElective`
- `testRevisionFollowsShownNamesAndNotTheOrderOfTheFile`
- `testDepartmentsFollowTheYearTheClassEntered`

## [tests/RoomLegendTests.swift](../../tests/RoomLegendTests.swift)

- `testNotesUnderTheTableGiveRoomsAndElectives`
- `testAMarkInsideTheTableAndASentenceAreNotNotes`
- `testRowKeepsTheDrawingOrderWithinEachRun`
- `testLimitsRejectOversizedNotes`
- `testExamNotesWithoutAMarkGiveRooms`
- `testExamRemarksNameTheRoomOfADepartmentsExam`

## [tests/TimetableModelTests.swift](../../tests/TimetableModelTests.swift)

- `testLinksModelSharesOneRequestAcrossWaiters`
- `testNamesDownloadedByEarlierVersionsAreRemoved`
- `testListSelectionResolvesExplicitAndInferredSubjectsThroughTheNames`
- `testCorruptTimeCachesCanBeReplacedAndReopened`
- `testFailedTimeDownloadsPreserveCorruptCacheAndOfferRetry`
- `testUnavailableDirectoryAndFailedSaveNeverPublishSuccess`
- `testDisjointChangeDetailsAndGridAgreeOnAffectedPeriods`

## [tests/MappingServiceTests.swift](../../tests/MappingServiceTests.swift)

- `testARefusalKeepsItsReasonOnlyWhenItIsWanted`
- `testBothRevisionEndpointsDistinguishMissingSameAndChangedData`
- `testRevisionFailureIsNotReportedAsCurrentForEitherEndpoint`
- `testNotModifiedRequiresMatchingValidatorForAllDistributedData`

## [tests/LinksTests.swift](../../tests/LinksTests.swift)

- `testRevisionWorkCoalescesForcedCallerAndCancelsOnlyItsOwnWait`
- `testCancellingTheLaterWaiterStillLetsTheFirstAcceptItsResponse`
- `testRevisionTTLForceFailureAndInstalledRevisionUseTheSameCoordinator`
- `testLastRevisionWaiterCancellationCancelsOwnerAndCannotInstallLateSuccess`
- `testRevisionResetRejectsOldGenerationWhileNewOwnerCompletes`
- `testStableLinkRowInputsIncludeEveryRenderedValueAndActionOwner`
- `testLateSearchTermsRemainMatchesWithExactPrefixAndSubstringPriority`
- `testPreparedSearchPreservesRankingOrderAndCurrentVisibilityAcrossQueries`
- `testMappingIDTokenChecksClaimsClockAndRealSignatureSeparately`
- `testMappingAccessTokenCacheKeepsScopeAndExpirySeparate`
- `testSyllabusDepartmentAddsDepartmentToDistributedLinkByID`
- `testSyllabusAdjustmentFollowsTheDistributedFieldAndOlderListsUseTheID`
- `testSourceHasNoRealShortLinkPaths`
- `testLinkOpeningModeUsesHTTPSOnlyAndKeepsOverrideTemporary`
- `testRecommendationsRespectVisibilityAndAstroOrdering`
- `testValidatesResponseBeforeAdoptingIt`
- `testAnEmptyListIsValidOnlyInTheDividedFormatAndANoteIsShort`
- `testOnlyTheServersOwnAnswerCountsAsOutsideTheSchoolNetwork`
- `testBothListsBecomeOneWithoutRepeatingALink`
- `testTheUndividedListStandsInForTheCampusOneUntilThatIsSaved`
- `testWeakETagComparisonPreservesOpaqueEmbeddedMarker`
- `test200304AndFailureKeepPreviousResult`
- `testCacheReplacementOnlyAfterValidSave`
- `testUnknownLinkColorUsesTheStandardColorAndKeepsTheExactPublishedValue`
- `testAcceptedLinkResponseWithUnescapedSlashesSurvivesReload`
- `testPreferencesFollowIDAndRetainMissingItems`
- `testDamagedLinkPreferencesRestoreEachReadableValueAndKeepTheOriginal`
- `testSearchMatchesKanaRomajiAndRanking`

## [tests/test_mapping_oidc_form.py](../../tests/test_mapping_oidc_form.py)

- `test_browser_cancellation_authentication_and_transport_are_distinct`
- `test_browser_timeout_and_cancel_reject_delayed_callbacks_from_previous_sessions`
- `test_exchange_preserves_opaque_code_in_form_body`

## [tests/ui/ApplicationChecks+Performance.swift](../../tests/ui/ApplicationChecks+Performance.swift)

- `testLargeWorkbookAcceptsInputAndClosesDuringVerification`
- `testLargeServiceStatusDecodesWhileMainActorCanLeaveAndReload`
- `testMappingLookupWeekConstructionAndMemoryForSmallAndNearLimitRules`
