# リンク・検索・設定保持

対応関係・宣言名・実行方法のSHA-256：
`1b67c31300f758d304738d56d2dcc4d53f7c6ab0602c6f51f923d5b06276a572`

環境：Linux Swift／Apple Native（PDFKit・VisionはApple限定）

```bash
bash tools/test-parsing.sh
python3 -B -m unittest discover -s tests -p test_links_model_lifecycle.py
```

## 変更時に確認するソース

- [Takupoke/BoundedHTTPResponse.swift](../../Takupoke/BoundedHTTPResponse.swift)
- [Takupoke/LinkSearch.swift](../../Takupoke/LinkSearch.swift)
- [Takupoke/LinksAPI.swift](../../Takupoke/LinksAPI.swift)
- [Takupoke/LinksModel.swift](../../Takupoke/LinksModel.swift)
- [Takupoke/LinksStore.swift](../../Takupoke/LinksStore.swift)
- [Takupoke/LinksView.swift](../../Takupoke/LinksView.swift)
- [tests/support_swift_http.py](../../tests/support_swift_http.py)

## [tests/BoundedHTTPResponseTests.swift](../../tests/BoundedHTTPResponseTests.swift)

- `testRejectsExcessiveDeclaredLengthBeforeReadingAnyBytes`
- `testUnknownAndUnderstatedLengthsBothStopAtFirstExcessByte`
- `testExactLimitAndEmptyRevisionResponsesRemainUsable`
- `testCancelledReaderDoesNotConsumeAnyPartOfTheResponse`
- `testAccountCommunicationBudgetCountsRequestsAndExcludesTimeBetweenThem`
- `testDeadlineEndsAnIntermittentTransferBeforeItsLateCompletion`
- `testExplicitCancellationRemainsDistinctFromDeadlineAndAllowsAnotherRead`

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

## [tests/test_links_model_lifecycle.py](../../tests/test_links_model_lifecycle.py)

- `test_lists_update_without_a_login_and_corrupt_preferences_stay_visible`
