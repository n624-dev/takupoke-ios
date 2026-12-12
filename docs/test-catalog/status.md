# ステータス・公開監視情報・取消表示

対応関係・宣言名・実行方法のSHA-256：
`a9352478ac59bb5d25c0f7c1518fd786757c64fd28bfd69ae7c6720fc1d21b16`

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
- `testMappingRejectsInvalidPackageAndWriteFailureThenInstallsValidUpdate`
- `testFileOperationShowsCancellationAndSaveFailure`
- `testSetupAndMaterialsCancelTheNativeFilePicker`
- `testRetentionShowsStoreReadFailureAndPeriodChangeConfirmation`
- `testPreviouslySavedScopeAndLegacyTimetableWarningsAreReadable`
- `testFirstTimetableAcquisitionFailureExplainsReselection`
- `testIPadRunsTheProductWarningInPhoneCompatibilityMode`
- `testMaterialsExplainPartialRecoveryAndKeepTheHealthyDocument`
- `testWeekChangeRoutesKeepUnresolvedTimesInTheirDetails`

## [tests/test_application_ui_runner.py](../../tests/test_application_ui_runner.py)

- `test_actual_shutdown_helper_only_accepts_verified_target_state_after_exit_149`
- `test_diagnosis_defaults_to_27_without_adding_26_matrix_rows`
- `test_alternate_toolchain_preflight_requires_requested_sdk_and_same_runtime`
- `test_app_language_probes_prepare_only_the_owned_device_before_boot`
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
- `test_english_pass_reuses_the_build_and_device_after_the_japanese_shard`
- `test_english_pass_requires_the_same_japanese_shard`
- `test_ios26_runtime_is_prepared_while_the_generic_build_runs`
- `test_warm_launch_is_opt_in_and_runs_once_before_the_first_test`
- `test_failed_ui_build_does_not_boot_or_run_tests_and_still_cleans_up`
- `test_failed_frontend_launch_does_not_run_ui_and_cleans_owned_device`
- `test_owned_failure_before_xctest_uses_the_artifact_without_printing_the_png`
- `test_missing_selected_xcode_frontend_fails_without_running_ui`
- `test_failed_owned_device_window_does_not_run_ui_and_cleans_up`
- `test_failed_or_duplicate_batches_run_each_remaining_phase_once_and_fail`
- `test_failed_final_notification_batch_is_not_rescued_by_passed_scenarios`
- `test_failed_fresh_notification_device_boot_stops_and_cleans_both_devices`
