# 日本語・英語の文言、OS言語選択、実画面と配布リソース

対応関係・宣言名・実行方法のSHA-256：
`56d6165a1f626eb298135456ee56b7f9b144426195ddbc3bbcfd59461ad0efd5`

環境：Linuxでカタログ・ソース・撮影契約。iOS 26.5／27.0 Simulatorと配布SDKで描画・言語・リソースを検証。

```bash
python3 -B tools/check_localization.py
python3 -B -m unittest discover -s tests -p test_localization.py -v
bash tools/test-app-ui.sh
bash tools/test-manual-ui.sh
```

## 変更時に確認するソース

- [.github/workflows/ios-localization.yml](../../.github/workflows/ios-localization.yml)
- [tools/check_localization.py](../../tools/check_localization.py)
- [tools/localization_source_checks.py](../../tools/localization_source_checks.py)
- [tools/localization_source_exclusions.json](../../tools/localization_source_exclusions.json)
- [tools/localization_test_matrix.py](../../tools/localization_test_matrix.py)
- [tests/ui/ApplicationFixture+NotificationAcceptance.swift](../../tests/ui/ApplicationFixture+NotificationAcceptance.swift)

## [tests/test_localization.py](../../tests/test_localization.py)

- `test_school_countdown_fixture_saves_the_exact_notification_day`
- `test_placeholder_roles_types_and_positions_are_preserved`
- `test_plural_forms_require_singular_plural_and_original_numeric_types`
- `test_multiple_plural_variables_have_distinct_correct_positions`
- `test_english_glossary_american_spelling_and_missing_localizations`
- `test_labels_quoted_from_the_public_syllabus_keep_its_words`
- `test_duplicate_json_keys_are_rejected`
- `test_literal_audit_covers_localizable_verbatim_and_state_inputs`
- `test_compiled_resources_require_native_fallback_identity_and_both_languages`
- `test_empty_settings_and_live_loading_have_bilingual_release_checkpoints`
- `test_native_matrix_selects_each_registered_evidence_owner_in_english`
- `test_bundled_parts_share_one_device_setup_and_need_nothing_else_before_boot`
- `test_notification_and_language_switch_own_required_gui_artifacts`

## [tests/test_ui_warning_evidence.py](../../tests/test_ui_warning_evidence.py)

- `test_only_the_registered_synthetic_png_is_exported`
- `test_a_case_attested_by_its_deferred_retry_is_skipped_not_rejected`
- `test_native_attachment_suffix_preserves_the_checkpoint_owner_and_text_size`
- `test_native_attachment_suffix_rejects_non_index_uuid_forms`
- `test_unknown_checkpoint_unselected_test_and_unsafe_paths_fail_closed`
- `test_duplicate_checkpoint_fails`
- `test_default_checkpoints_reject_an_unexpected_text_size_override`
- `test_bad_png_never_becomes_evidence`
- `test_middle_corruption_is_rejected_even_with_an_intact_header_and_end`
- `test_real_sized_notice_crop_passes_collection_and_archive_review`
- `test_switched_notifications_bind_each_native_locale_png_and_exact_probe`
- `test_screen_catalog_uses_known_cases_and_keeps_pending_routes_explicit`
- `test_every_literal_capture_in_the_ui_tests_is_registered`
- `test_positive_week_evidence_keeps_distinct_viewports_and_text_sizes`
- `test_scrolled_se_lesson_collection_and_review_require_the_exact_language_profile`
- `test_scrolled_se_lesson_is_required_in_both_small_language_groups_only`
- `test_dark_standard_size_tabs_are_required_from_the_japanese_small_job_only`
- `test_coverage_omits_only_screens_of_waived_tests`
- `test_coverage_excuses_only_ios27_screens_of_tests_covered_by_ios26`
- `test_special_recovery_preview_evidence_is_required_in_both_languages_on_both_os_versions`
- `test_waived_failed_phase_is_accepted_only_for_the_waived_tests_missing_screens`
- `test_waiver_admits_a_failed_review_run_and_reports_unreviewed_screens`
- `test_review_digest_admits_a_failed_run_only_through_the_release_gate`
- `test_rerunning_failed_jobs_keeps_the_carried_jobs_screenshots`
- `test_review_checks_exact_commit_attempt_and_file_bytes`
- `test_missing_native_label_receipt_or_language_is_rejected`
- `test_unsupported_french_accepts_negotiated_japanese_with_actual_french_region`
- `test_missing_required_route_prevents_review`
- `test_diagnostic_case_is_bound_to_the_captured_image_in_a_multi_case_phase`
- `test_passing_xctest_without_its_required_capture_fails_collection`
- `test_timed_out_attachment_export_uses_a_clean_directory_once`
- `test_required_both_explicit_distinct_receipts`

## [tests/ui/ApplicationChecks+Localization.swift](../../tests/ui/ApplicationChecks+Localization.swift)

- `testNativeLocalizedTabRoutesKeepSchoolData`
- `testNativeLocalizedDataSettingsRoutes`
- `testNativeLocalizedClassAndDepartmentSettings`
- `testNativeLocalizedSupportAndSetupRoutes`
- `testNativeUnsupportedLanguageFallsBackToJapanese`
- `testNativePseudolanguageExpandsRealTabLabels`
- `testNativeSettingsLanguageChangeKeepsSavedClass`
- `testNativeIPadInBothOrientations`

## [tests/ui/ApplicationChecks+NotificationAcceptance.swift](../../tests/ui/ApplicationChecks+NotificationAcceptance.swift)

- `testNativeLocalizedBackgroundUpdateDeliversOneAndMultipleChanges`
- `testNativeSettingsLanguageChangeDeliversExistingCountdownOnce`

## [tests/ui/ApplicationChecks+Notifications.swift](../../tests/ui/ApplicationChecks+Notifications.swift)

- `testCountdownDeleteWriteFailureKeepsDetailAndCanRetry`
- `testCountdownNotificationRouteOpensCurrentDetailAndMissingTargetList`
- `testSchoolCountdownReservesBothLaterPeriodsWhileCurrentPeriodIsDisplayed`
- `testCountdownCorruptStorageAllowsConfirmedRecoveryAndNewRegistration`
- `testNotificationControlsAndAppearance`
- `testChangedDataProducesOneLocalNotification`
- `testCountdownReminderDayUsesSingleLineAndPersistsInBothEditors`
- `testScheduledCountdownReservationsUseNativeCenterAndCancelOnlyTheirOwnAfterRelaunch`

## [tests/ui/ApplicationChecks+Recovery.swift](../../tests/ui/ApplicationChecks+Recovery.swift)

- `testRecoveryWarningsShowMissingSourceAndFailedOCR`
- `testRecoveryWarningsShowCancellationAndRestart`
- `testRecoveryOffersToContinueAndReportsWorkThatDoesNotEnd`
- `testRecoveryModelAvailabilityAndReadFailureShowGuidance`
- `testRecoveryModelRuntimeFailureCanRetry`
- `testRecoveryAdoptionWriteFailureKeepsPreviewAndCanRetry`
- `testRecoveryPreviewOriginalBlankFieldsAndExplicitAdoption`
- `testSpecialRecoveryShowsMergedAndDifferentDayClocksBeforeAdoption`
- `testParallelRecoveryKeepsBothLessonsInPreviewAndFormalAnalysis`
- `testRecoveryClosingKeepsFormalAndModelManagementIsAccessible`
- `testRecoveryOCRTimesAndCancellationAreRecorded`
- `testRecoveryImageOnlyPDFUsesNativeOCRAndTopLeftRaster`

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
