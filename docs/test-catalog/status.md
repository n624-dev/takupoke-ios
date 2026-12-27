# ステータス・公開監視情報・取消表示

対応関係・宣言名・実行方法のSHA-256：
`7f2b5dd2620314802f000fdffbf9eada95b3366078ee6fd5d71fe5dfd2a5f31b`

環境：Linux Swift（状態判定）／Apple iOS26/27（画面・通信）

```bash
bash tools/test-parsing.sh
bash tools/test-app-ui.sh
TKPK_UI_RELAUNCH_PROBE=1 TKPK_UI_PROBE_CASE=status-performance bash tools/test-app-ui.sh
```

## 変更時に確認するソース

- [Takupoke/AppStatusView.swift](../../Takupoke/AppStatusView.swift)
- [Takupoke/ServiceStatus.swift](../../Takupoke/ServiceStatus.swift)
- [Takupoke/ServiceStatusModel.swift](../../Takupoke/ServiceStatusModel.swift)
- [Takupoke/ServiceStatusView.swift](../../Takupoke/ServiceStatusView.swift)
- [Takupoke/StatusPresentation.swift](../../Takupoke/StatusPresentation.swift)
- [Takupoke/StatusRow.swift](../../Takupoke/StatusRow.swift)
- [Takupoke/FileCheckRun.swift](../../Takupoke/FileCheckRun.swift)
- [Takupoke/FileCheckCenter.swift](../../Takupoke/FileCheckCenter.swift)

## [tests/ServiceStatusTests.swift](../../tests/ServiceStatusTests.swift)

- `testFunctionalStatusSeparatesFreshFeaturesAndEventEvidence`
- `testUsesLinkedIDsAndIgnoresUnrelatedOutageAndNames`
- `testUnlinkedMissingDuplicateWrongTypeAndUnknownStateNeverBecomeHealthy`
- `testHistoryKeepsUnmonitoredRecoveryAndUnknownDaysWithoutInventingDates`
- `testResolvedIncidentWithNullEndAndUnsortedUpdatesUsesRelationships`
- `testLargePublicPageRetainsUniqueReferencesAndRejectsAmbiguity`
- `testCacheFailureExpiryAndClockRollbackRetainEvidenceButNotCurrentNormal`
- `testMissingResourcesKeepTheirPreviousHistoryWithoutRevalidatingThem`
- `testInvalidEnvelopeAndOversizedResponseAreRejected`
- `testMonitorStalenessFieldAndPageMetadataAreNotProbeDates`
- `testAHistoryTapChoosesTheDayItLiesInOrTheNearestAcrossTheSpace`
- `testPastDaysUsePastTenseAndAutomaticReportsArePlain`

## [tests/StatusPresentationTests.swift](../../tests/StatusPresentationTests.swift)

- `testSourceDifferenceIsPublisherUpdateWaitingEvenDuringRecheck`
- `testCancellationIsNeutralAndKeepsTheSavedResult`
- `testWorkbookStatusDistinguishesUnknownPreviousTargetsFromConfirmedZero`
- `testUnknownAndUnselectedDoNotBecomeFailuresOrAllNormal`
- `testUsingOnlyConfirmedDataReachesGreenAndNamesAffectedData`
- `testSavedFileNeedsAnActualCheckAndKeepsItAcrossCancellation`
- `testAccountAcquisitionDoesNotAssertLatestOrAuthentication`
- `testRevisionObservationDistinguishesUnchangedNewerAndFailedWithSavedData`
- `testRevisionConfirmationRestoresOnlyForTheSameInstallationAndCorruptionIsIndependent`
- `testSummaryCountsAttentionWithoutCountingNeutralCancellation`
- `testOnlyCancellationErrorsAreNeutral`
- `testExplicitResumeIsInSessionAndDoesNotReplayDiscardedRequests`
- `testDeviceStatesUseTheAgreedColors`
- `testBackgroundRefreshUsesTheIdentifierTheInstalledAppMaySchedule`

## [tests/ui/ApplicationChecks+ServiceWarnings.swift](../../tests/ui/ApplicationChecks+ServiceWarnings.swift)

- `testTimetableTimesRevisionFailureKeepsSavedTimes`
- `testSchoolEventsFirstFetchFailureAndRecovery`
- `testSchoolEventsCachedFetchFailurePreservesResult`
- `testSchoolEventsCancellationKeepsRetryAvailable`
- `testSchoolEventsSaveFailureAllowsRetry`
- `testSchoolEventsSourceUnverifiedPreservesResult`
- `testStatusShowsDeviceNetworkAndStorageFailures`
- `testStatusShowsExpiredFunctionWithFreshSibling`
- `testStatusShowsActiveAndResolvedIncidents`
- `testStatusMonitoringFailureRetainsPreviousResult`
- `testStatusShowsPublisherUpdateWaiting`

## [tests/ui/ApplicationChecks+Performance.swift](../../tests/ui/ApplicationChecks+Performance.swift)

- `testLargeWorkbookAcceptsInputAndClosesDuringVerification`
- `testLargeServiceStatusDecodesWhileMainActorCanLeaveAndReload`
- `testMappingLookupWeekConstructionAndMemoryForSmallAndNearLimitRules`

## [tests/ui/ApplicationChecks+Settings.swift](../../tests/ui/ApplicationChecks+Settings.swift)

- `testRetentionMarkerRecoversAutomaticallyAndPreservesOriginals`
- `testSettingsAccountDataAndFileDetails`
- `testUsageHelpIsOrganizedByTask`
- `testSettingsGroupsAndCompactDataOverviews`
- `testStatusDayDetailsSwitchDaysAndUseASheetForLargeText`
- `testStatusScreenUsesPublicResourcesAndDataRoutes`
- `testEmptyDataCanBeConfigured`
- `testChangedAccountDataNoticeOpensSharedAcquisition`
- `testFileFailuresKeepResultsAndStayInTheirOwnDetails`
- `testSettingsClassSelectionSharesTimetablePreference`
- `testLinkPreferencesSurviveRelaunch`
- `testLegalDocumentsAndIndividualLicenses`
- `testSetupCanBeSkippedAndOffersAllFiles`
- `testDistributedFailuresKeepSavedDataAndClearAfterRetry`
- `testAuthenticationFailureIsVisibleInSettingsAndSetup`
- `testUnopenableSavedPDFShowsRecoveryGuidance`
- `testLinksCacheAndPreferencesWarningsRemainDistinct`
- `testUnhandledLinkAndBundleErrorsShowTheirOwnMessages`
- `testFileDetailWarningsDistinguishParseAndAcquisitionFailures`
- `testMaterialsStoreReadFailureDoesNotBecomeUnselected`
- `testFirstAcquisitionFailureOpensRecoveryFromListAndSetup`
- `testCampusLinksAppearAtSchoolAndStayAwayFromIt`
- `testSetupOpensTheFileListAndContinuesWhereItWasLeft`
- `testArtElectiveChoiceNarrowsTheTimetable`
- `testFileOperationShowsCancellationAndSaveFailure`
- `testSetupAndMaterialsCancelTheNativeFilePicker`
- `testRetentionShowsStoreReadFailureAndPeriodChangeConfirmation`
- `testPreviouslySavedScopeAndLegacyTimetableWarningsAreReadable`
- `testFirstTimetableAcquisitionFailureExplainsReselection`
- `testMaterialsExplainPartialRecoveryAndKeepTheHealthyDocument`
- `testWeekChangeRoutesKeepUnresolvedTimesInTheirDetails`

## [tests/test_application_ui_runner.py](../../tests/test_application_ui_runner.py)

- `test_actual_shutdown_helper_only_accepts_verified_target_state_after_exit_149`
- `test_diagnosis_defaults_to_27_without_adding_26_matrix_rows`
- `test_alternate_toolchain_preflight_requires_requested_sdk_and_same_runtime`
- `test_app_language_probes_prepare_only_the_owned_device_before_boot`
- `test_notification_permission_probe_waits_for_the_simulator_to_settle`
- `test_english_voiceover_uses_a_fresh_device_after_screen_checks`
- `test_week_warning_se_branch_requires_the_created_device_to_match_its_profile`
- `test_optional_hang_observer_preserves_phase_results_and_owned_cleanup`
- `test_input_probe_runs_each_original_case_once_on_the_same_owned_device`
- `test_year_input_probe_keeps_preceding_case_and_reads_keyboard_settings_without_writes`
- `test_successful_notification_probe_observes_os_before_deleting_simulator`
- `test_headless_runner_keeps_all_selected_ui_cases_and_actual_size_commands`
- `test_passing_ui_completions_without_native_case_identities_fail_closed`
- `test_all_shards_on_both_os_preserve_selection_and_os_size_checks`
- `test_missing_xctest_completion_fails_shell_and_cleans_up`
- `test_warm_launch_is_opt_in_and_runs_once_before_the_first_test`
- `test_failed_ui_build_does_not_boot_or_run_tests_and_still_cleans_up`
- `test_failed_frontend_launch_does_not_run_ui_and_cleans_owned_device`
- `test_owned_failure_before_xctest_uses_the_artifact_without_printing_the_png`
- `test_missing_selected_xcode_frontend_fails_without_running_ui`
- `test_failed_owned_device_window_does_not_run_ui_and_cleans_up`
- `test_failed_or_duplicate_batches_run_each_remaining_phase_once_and_fail`
- `test_bundled_parts_share_one_build_and_device_with_a_clean_install_between_them`
- `test_a_failed_bundled_part_fails_the_job_after_the_later_parts_ran`
- `test_a_failed_case_is_retried_once_at_the_end_and_rescues_the_job`
- `test_a_phase_whose_every_case_needed_its_retry_still_prints_the_first_spindump`
- `test_an_unanswered_permission_request_restarts_the_device_before_the_retry`
- `test_an_unanswered_permission_request_in_a_later_part_also_restarts_the_device`
- `test_a_case_that_fails_its_retry_keeps_the_job_failed`
- `test_failed_final_notification_batch_is_not_rescued_by_passed_scenarios`
- `test_failed_fresh_notification_device_boot_stops_and_cleans_both_devices`

## [tests/FileCheckRunTests.swift](../../tests/FileCheckRunTests.swift)

- `testProgressCountsFinishedFilesAndNamesTheCurrentStep`
- `testAllUnchangedStillReportsTheCompletedCheck`
- `testUpdatedReanalyzedAndUnchangedAreDistinguished`
- `testPartialFailureNamesTheFileAndIsNotReportedAsAllGood`
- `testCancellationReportsHowManyFilesFinished`
- `testOlderOrAutomaticStatusesAreNotThisRunsAnswer`
- `testRetryInProgressAndDeferredFilesKeepWaiting`
- `testFilesWithoutAnyAnswerAreReportedAsNotChecked`
- `testEmptyRunIsFinishedWithoutAMessage`
- `testFailedFilesDoNotCountAsCheckedWhenCancelled`
- `testCancellingAModelEndsFilesThatNeverStartedAsCancelled`
- `testRetryWaitAndWorkerWaitAreNotShownAsSaving`
- `testSelectingTheFileAgainEndsItsCheckWithoutReusingTheOldAnswer`
- `testOnlyTheRunsOwnCheckOperationsAnswerAndAreStopped`
- `testALaterCheckDoesNotHideTheAnswerOfAnEarlierOne`
- `testAnAutomaticCheckRightAfterwardsDoesNotTakeTheAnswerAway`
- `testTheFirstEndedCheckStaysTheAnswer`
- `testTheCancellationMadeByASelectionIsReportedAsTheSelection`
- `testAFileSelectedBeforeAQueuedCheckBeganIsReportedAsTheSelection`
- `testAQueuedCheckWaitsForTheEndOfASelection`
- `testACancelledRunDoesNotWaitForAReadingThatHangs`
