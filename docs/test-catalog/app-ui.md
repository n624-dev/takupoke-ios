# 通常画面・設定・実Switch・UI fixture・登録一覧

対応関係・宣言名・実行方法のSHA-256：
`49b56f90cb3a9411b33d90a0644664870e451a9ef01bb9ce2f9fa2c486e1c603`

環境：Apple iOS26/27。LinuxはPython契約検査と生成Swiftの構文検査

```bash
python3 -B tools/check_ui_fixture_sources.py app
bash tools/test-app-ui.sh
TKPK_UI_RELAUNCH_PROBE=1 TKPK_UI_PROBE_CASE=workbook-performance bash tools/test-app-ui.sh
TKPK_UI_RELAUNCH_PROBE=1 TKPK_UI_PROBE_CASE=status-performance bash tools/test-app-ui.sh
TKPK_UI_RELAUNCH_PROBE=1 TKPK_UI_PROBE_CASE=mapping-performance bash tools/test-app-ui.sh
```

## 変更時に確認するソース

- [.github/workflows/application-relaunch-native-probe.yml](../../.github/workflows/application-relaunch-native-probe.yml)
- [.github/workflows/ordered-row-proof-native.yml](../../.github/workflows/ordered-row-proof-native.yml)
- [Takupoke/AboutView.swift](../../Takupoke/AboutView.swift)
- [Takupoke/AccountDataModel.swift](../../Takupoke/AccountDataModel.swift)
- [Takupoke/AccountDataSettingsView.swift](../../Takupoke/AccountDataSettingsView.swift)
- [Takupoke/AppIcon.icon/icon.json](../../Takupoke/AppIcon.icon/icon.json)
- [Takupoke/ApplicationData.swift](../../Takupoke/ApplicationData.swift)
- [Takupoke/Assets.xcassets/AppIcon.appiconset/Contents.json](../../Takupoke/Assets.xcassets/AppIcon.appiconset/Contents.json)
- [Takupoke/Assets.xcassets/Contents.json](../../Takupoke/Assets.xcassets/Contents.json)
- [Takupoke/ContentView.swift](../../Takupoke/ContentView.swift)
- [Takupoke/HomeLessonRow.swift](../../Takupoke/HomeLessonRow.swift)
- [Takupoke/HomeTodayView.swift](../../Takupoke/HomeTodayView.swift)
- [Takupoke/HomeView.swift](../../Takupoke/HomeView.swift)
- [Takupoke/Info.plist](../../Takupoke/Info.plist)
- [Takupoke/LegalDocumentView.swift](../../Takupoke/LegalDocumentView.swift)
- [Takupoke/LinkRow.swift](../../Takupoke/LinkRow.swift)
- [Takupoke/LoadingRow.swift](../../Takupoke/LoadingRow.swift)
- [Takupoke/MainColor.swift](../../Takupoke/MainColor.swift)
- [Takupoke/OpenSourceLicensesView.swift](../../Takupoke/OpenSourceLicensesView.swift)
- [Takupoke/PrivacyInfo.xcprivacy](../../Takupoke/PrivacyInfo.xcprivacy)
- [Takupoke/SafariLinkView.swift](../../Takupoke/SafariLinkView.swift)
- [Takupoke/SavedPDFView.swift](../../Takupoke/SavedPDFView.swift)
- [Takupoke/SettingsView.swift](../../Takupoke/SettingsView.swift)
- [Takupoke/SetupView.swift](../../Takupoke/SetupView.swift)
- [Takupoke/TakupokeApp.swift](../../Takupoke/TakupokeApp.swift)
- [Takupoke/TimetableClassSelection.swift](../../Takupoke/TimetableClassSelection.swift)
- [Takupoke/TimetableView+Cards.swift](../../Takupoke/TimetableView+Cards.swift)
- [Takupoke/TimetableView+Changes.swift](../../Takupoke/TimetableView+Changes.swift)
- [Takupoke/TimetableView+DayColumns.swift](../../Takupoke/TimetableView+DayColumns.swift)
- [Takupoke/TimetableView+Details.swift](../../Takupoke/TimetableView+Details.swift)
- [Takupoke/TimetableView+Grid.swift](../../Takupoke/TimetableView+Grid.swift)
- [Takupoke/TimetableView+GridHeaders.swift](../../Takupoke/TimetableView+GridHeaders.swift)
- [Takupoke/TimetableView+Layout.swift](../../Takupoke/TimetableView+Layout.swift)
- [Takupoke/TimetableView+Navigation.swift](../../Takupoke/TimetableView+Navigation.swift)
- [Takupoke/TimetableView+Times.swift](../../Takupoke/TimetableView+Times.swift)
- [Takupoke/TimetableView+WeekSection.swift](../../Takupoke/TimetableView+WeekSection.swift)
- [Takupoke/TimetableView.swift](../../Takupoke/TimetableView.swift)
- [Takupoke/UsageHelpView.swift](../../Takupoke/UsageHelpView.swift)
- [tests/Support/ObservedScreenGeometry.swift](../../tests/Support/ObservedScreenGeometry.swift)
- [tests/ui/NativeTabActivation.swift](../../tests/ui/NativeTabActivation.swift)
- [tests/ui/NativeTestContacts.swift](../../tests/ui/NativeTestContacts.swift)
- [tests/ui/ApplicationChecks+Navigation.swift](../../tests/ui/ApplicationChecks+Navigation.swift)
- [tests/ui/ApplicationChecks.swift](../../tests/ui/ApplicationChecks.swift)
- [tests/ui/ApplicationFixture+CITrace.swift](../../tests/ui/ApplicationFixture+CITrace.swift)
- [tests/ui/ApplicationFixture+WeekHandoff.swift](../../tests/ui/ApplicationFixture+WeekHandoff.swift)
- [tests/ui/ApplicationFixture+Changes.swift](../../tests/ui/ApplicationFixture+Changes.swift)
- [tests/ui/ApplicationFixture+Events.swift](../../tests/ui/ApplicationFixture+Events.swift)
- [tests/ui/ApplicationFixture+Grid.swift](../../tests/ui/ApplicationFixture+Grid.swift)
- [tests/ui/ApplicationFixture+NotificationPermission.swift](../../tests/ui/ApplicationFixture+NotificationPermission.swift)
- [tests/ui/ApplicationFixture+OCR.swift](../../tests/ui/ApplicationFixture+OCR.swift)
- [tests/ui/ApplicationFixture+PersonalEvents.swift](../../tests/ui/ApplicationFixture+PersonalEvents.swift)
- [tests/ui/ApplicationFixture+Recovery.swift](../../tests/ui/ApplicationFixture+Recovery.swift)
- [tests/ui/ApplicationFixture+Selection.swift](../../tests/ui/ApplicationFixture+Selection.swift)
- [tests/ui/ApplicationFixture.swift](../../tests/ui/ApplicationFixture.swift)
- [tools/app_test_project.py](../../tools/app_test_project.py)
- [tools/check_ui_fixture_sources.py](../../tools/check_ui_fixture_sources.py)
- [tools/notification_service_trace.py](../../tools/notification_service_trace.py)
- [tools/watch_app_hang.py](../../tools/watch_app_hang.py)
- [tools/watch_silent_log.py](../../tools/watch_silent_log.py)
- [tools/ci_failure_summary.py](../../tools/ci_failure_summary.py)
- [tools/prepare-ios26-runtime.py](../../tools/prepare-ios26-runtime.py)
- [tools/test-app-ui.sh](../../tools/test-app-ui.sh)
- [tools/ui_test_manifest.py](../../tools/ui_test_manifest.py)
- [tools/prepare-ios27-runtime.py](../../tools/prepare-ios27-runtime.py)
- [tools/boot-simulator-ui.sh](../../tools/boot-simulator-ui.sh)
- [tools/simulator-ci-trace.sh](../../tools/simulator-ci-trace.sh)
- [tools/runner_load_log.py](../../tools/runner_load_log.py)
- [tools/simulator_ci_trace.py](../../tools/simulator_ci_trace.py)
- [tests/Support/SimulatorIdentityTestCase.swift](../../tests/Support/SimulatorIdentityTestCase.swift)
- [tools/select-ci-xcode.py](../../tools/select-ci-xcode.py)
- [.github/workflows/week-appearance-probe.yml](../../.github/workflows/week-appearance-probe.yml)
- [tests/ui/ApplicationFixture+WeekMotion.swift](../../tests/ui/ApplicationFixture+WeekMotion.swift)
- [tests/ui/ApplicationFixture+DistributedData.swift](../../tests/ui/ApplicationFixture+DistributedData.swift)
- [tests/ui/ApplicationFixture+MaterialWarnings.swift](../../tests/ui/ApplicationFixture+MaterialWarnings.swift)
- [tests/ui/ApplicationFixture+ServiceWarnings.swift](../../tests/ui/ApplicationFixture+ServiceWarnings.swift)
- [tools/recovery_warning_fixture.py](../../tools/recovery_warning_fixture.py)
- [tests/ui/ApplicationFixture+Performance.swift](../../tests/ui/ApplicationFixture+Performance.swift)
- [tools/ui_retry.py](../../tools/ui_retry.py)

## [tests/MainColorTests.swift](../../tests/MainColorTests.swift)

- `testDefaultAndChoiceOrder`
- `testUnsetPreferenceDoesNotCreateAStoredColor`
- `testAllSavedColorsSurviveReadAndDefaultRemovesOnlyColor`
- `testWeekControlsUseTheSharedTintInBothAppearances`
- `testLightYellowControlsUseTheThemeAndDarkYellowRemainsSystemTint`
- `testSharedSelectionPublishesImmediatelyAndDefaultRemovesOnlyItsPreference`
- `testDefaultHasNoTintOverrideAndExplicitBlueIsKept`

## [tests/test_ui_test_manifest.py](../../tests/test_ui_test_manifest.py)

- `test_generated_source_preflight_parses_final_manual_sources_and_reports_compiler_failure`
- `test_native_file_picker_cancel_uses_the_observed_remote_button`
- `test_voiceover_observes_the_focused_card_after_the_startup_deadline`
- `test_material_section_order_uses_overlapping_native_scroll_search`
- `test_both_countdown_edit_routes_typecheck_with_the_current_initializer`
- `test_localized_pdf_recovery_title_compiles_with_the_real_document_kind`
- `test_countdown_progress_fixture_uses_matching_confirmed_source_evidence`
- `test_change_workbook_checks_one_completed_analysis_both_before_and_after_relaunch`
- `test_notification_navigation_can_reset_timetable_details_from_its_own_file`
- `test_countdown_os_trace_adds_only_fixed_stage_observation`
- `test_countdown_reservation_observer_forwards_exact_requests_and_only_safe_stages`
- `test_week_motion_observation_keeps_real_release_layout_and_animation_unchanged`
- `test_week_layout_fixture_selects_final_lessons_before_the_normal_analysis_save`
- `test_enlarged_week_warning_uses_native_warning_and_date_scroll_anchors`
- `test_pending_notice_scope_cannot_infer_a_sql_literal`
- `test_collapsed_week_captures_a_visible_single_period_lesson_before_scrolling`
- `test_motion_fixture_leaves_detailed_geometry_to_the_sizing_checks`
- `test_prepared_week_content_is_lazy_and_expires_with_its_window_or_revision`
- `test_week_column_placement_reuses_only_the_matching_size_measurement`
- `test_native_motion_only_invalidates_the_footer_for_horizontal_changes`
- `test_week_height_changes_reuse_equal_positioned_pages`
- `test_generated_week_selection_initialization_respects_actor_isolation`
- `test_phases_partition_every_shard_and_focused_selection_without_duplicates`
- `test_merged_card_probe_starts_with_only_the_original_case`
- `test_week_card_contact_uses_one_observed_enabled_button_and_requires_the_real_detail`
- `test_both_suites_use_the_same_native_tab_contact`
- `test_an_opened_notification_goes_to_the_window_that_ios_chose`
- `test_retained_row_checks_the_current_visible_screen_before_and_after_relaunch`
- `test_row_apply_uses_the_current_toolbar_and_still_requires_the_real_confirmation`
- `test_toolbar_tap_checks_one_current_native_button`
- `test_split_sources_are_registered_in_the_selected_target_only`
- `test_unregistered_split_file_is_rejected`
- `test_manual_split_registers_all_helpers_and_refuses_unknown_files`
- `test_network_rewrite_preserves_standard_xlsx_identifiers_only`
- `test_network_rewrite_keeps_a_scheme_named_in_a_sentence`
- `test_service_status_fixture_changes_only_the_network_endpoint`
- `test_only_focused_diagnostics_select_performance_probes`
- `test_performance_probe_rewrites_require_an_explicit_diagnostic`
- `test_status_fixture_and_worker_typecheck_for_ordinary_and_diagnostic_projects`
- `test_generated_performance_probes_preserve_worker_and_acceptance_boundaries`
- `test_status_launch_does_not_inherit_a_previous_events_fixture`
- `test_ai_switch_probe_preserves_production_setter_and_rejects_marker_drift`
- `test_notification_switch_trace_preserves_setters_and_rejects_marker_drift`
- `test_notification_background_fixture_only_changes_the_worker_input`
- `test_pending_countdown_evidence_shows_the_real_event_card_with_diagnostics_hidden`
- `test_notification_readiness_probe_observes_os_without_granting_or_saving`
- `test_actual_loopback_browser_input_serves_only_fictional_page_and_closes`
- `test_browser_fixture_changes_only_native_network_input_and_rejects_other_urls`
- `test_link_menu_observes_one_press_before_diagnostics_and_never_accepts_timeout`
- `test_fixture_ready_marker_is_accessible_without_visible_text`
- `test_status_day_observation_preserves_the_view`
- `test_retention_observation_preserves_the_real_automatic_recovery`
- `test_owned_launch_trace_filters_other_content_and_refuses_symlinks_and_large_files`
- `test_picker_completion_rejects_missing_failed_skipped_duplicate_and_unknown_cases`
- `test_event_cache_probe_changes_only_automatic_startup_in_isolated_copy`
- `test_native_ocr_probe_preserves_actual_multiline_confidence_guard`
- `test_countdown_waits_for_the_native_string_even_when_the_field_should_be_empty`
- `test_all_source_tests_are_assigned_once_and_both_os_checks_are_required`
- `test_missing_obsolete_or_duplicate_source_tests_fail`
- `test_overlapping_manifest_is_rejected`
- `test_passed_results_with_only_the_declared_voiceover_exception`
- `test_empty_missing_extra_and_duplicate_results_fail`
- `test_failure_and_unexpected_skip_fail`
- `test_workflow_matrix_matches_gate_and_publish_follows_gate`
- `test_apple_validation_lanes_can_start_after_distribution_checks`
- `test_manual_matrix_requires_every_unchanged_case_on_both_os_separately`
- `test_cli_selects_the_complete_shard_and_rejects_invalid_shard`
- `test_cli_reads_japanese_source_with_non_utf8_default_encoding`
- `test_relaunch_diagnosis_cannot_replace_the_full_shard_gate`
- `test_diagnostic_selection_requires_exact_completion_and_cannot_select_full_shards`
- `test_outer_runner_log_rejects_no_tests_and_missing_os_size_runs`
- `test_auto_rerun_reruns_only_failed_jobs_once_and_never_publishing`

## [tests/ui/ApplicationChecks+Changes.swift](../../tests/ui/ApplicationChecks+Changes.swift)

- `testStoredChangeTargetsRecoverWithoutSelectingTheWorkbook`
- `testPartialChangeReviewKeepsConfirmedDraftAndNamesUnresolvedScope`
- `testChangeReviewShowsInvalidItemAndPreviewFailure`
- `testChangeReviewShowsUnusablePreviousEdit`
- `testChangeReviewWriteFailureKeepsEditsAndCanRetry`
- `testUpdatedWeekdayExclusionsCarryOverAndResolveInGroups`
- `testChangeRowsRequireSelectionAndConfirmationAndPersistAfterRelaunch`

## [tests/ui/ApplicationChecks+Events.swift](../../tests/ui/ApplicationChecks+Events.swift)

- `testAuxiliaryReadFailuresKeepLessonsAndWarnUntilFilesRecover`
- `testEventCacheCorruptionKeepsHealthyYearAndAllowsExplicitRepair`
- `testEventAvailabilityUsesCurrentDayAndAllSevenWeekDates`
- `testCountdownShowsProgressFromAnnouncementAndRestoresEditedLabel`
- `testCountdownRegistersFollowsCalendarAndKeepsSourceWarningsConsistent`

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

## [tests/ui/ApplicationChecks+Timetable.swift](../../tests/ui/ApplicationChecks+Timetable.swift)

- `testHomeClockSettingChangesAcrossBoundariesUpdateTheActualInProgressLabel`
- `testFirstFailedSpecialDocumentsWarnOnHomeAndWeekAndOpenTheirDetails`
- `testMergedCardsFromAllSources`
- `testLessonSyllabusStaysOpenAndReturnsToTheLesson`
- `testLearningTabDoesNotAskForTheClassWithoutADistributedSyllabus`
- `testWithoutADistributedSyllabusOnlyTheLinksAndThePlainLessonRemain`
- `testLearningTabShowsTheSyllabusAndSearchesSubjectsAndLinks`
- `testAFailedSyllabusIsShownInSettingsAndByTheStatusCheck`
- `testLearningTabAsksForTheClassUntilTheDepartmentIsKnown`
- `testHomeAndTimetableDetailsCloseForSavedUpdatesButRemainDuringBusyWork`
- `testHomeTimetableAndWeekCalendar`
- `testChangedRoomInHomeWeekAndList`
- `testTimetableDynamicTypeScalesAndRestoresStandardLayout`
- `testTimetableUsesSystemTextSize`
- `testTimetableCommonClocksAndEventOnlyWeekScale`
- `testVoiceOverReadsTimetableCard`
- `testVoiceOverReadsTimetableCard`
- `testSharedTimetableRectanglesFollowVisibleOverlap`
- `testTimetableWeekWarningsStackAboveACompactHeaderAndClearAfterSavedRecovery`
- `testIPadShowsTheTimetableSidePaneAndLinkColumns`
- `testIPadWindowMadeNarrowKeepsDetailsInSheets`
- `testMainTabsStayReadableInPortraitAndLandscape`
- `testPersonalEventsFollowTheLinkTheCalendarsAndEachLayer`
- `testACalendarAddedByItsAddressShowsItsEventsWithoutTheLink`
- `testLateMakeUpLessonsAddPeriodRowsOnlyToTheirWeek`
- `testDuoInnerDisplayShowsTheTimetableSidePane`
- `testDuoInnerPartlyOpenBookSplitsTheTimetableAtTheFold`
- `testDuoInnerPartlyOpenTabletopPutsTheControlsBelowTheFold`
- `testDuoOuterDisplayKeepsDetailsInSheetsBesideVerticalBars`

## [tests/ui/ApplicationChecks+Notifications.swift](../../tests/ui/ApplicationChecks+Notifications.swift)

- `testCountdownDeleteWriteFailureKeepsDetailAndCanRetry`
- `testCountdownNotificationRouteOpensCurrentDetailAndMissingTargetList`
- `testSchoolCountdownReservesBothLaterPeriodsWhileCurrentPeriodIsDisplayed`
- `testCountdownCorruptStorageAllowsConfirmedRecoveryAndNewRegistration`
- `testNotificationControlsAndAppearance`
- `testChangedDataProducesOneLocalNotification`
- `testCountdownReminderDayUsesSingleLineAndPersistsInBothEditors`
- `testScheduledCountdownReservationsUseNativeCenterAndCancelOnlyTheirOwnAfterRelaunch`

## [tests/ObservedScreenGeometryTests.swift](../../tests/ObservedScreenGeometryTests.swift)

- `testMinimumCardHeightAcceptsOnlyOneRepresentableStepBelowTheThreshold`
- `testIPadCompatibilityUsesTheWindowInTheSameCoordinatesAsItsBarsAndWarning`
- `testCoherentBodyViewportKeepsAllOccludersAndRejectsUnknownGeometry`
- `testPresentedCountdownNoticeFitsItsSheetBelowThePresentingTabBar`
- `testObservedEqualPhysicalEdgesSurviveFloatingPointArithmetic`
- `testRowHeightComparisonAllowsOnlyOnePhysicalPixel`
- `testInitialWeekViewportRequiresRenderedCardContentWithItsActualOffset`
- `testPhysicalAndFractionalPixelClippingIsStillRejectedOnEveryEdge`
- `testAdjacentWarningRowsRejectVisibleOverlapButAcceptPointRounding`
- `testEmptyNonFiniteAndInvalidScaleDoNotBecomeVisible`
- `testObservedClippedRowsUseBoundedDragTowardBodyCenter`
- `testUnusableOversizeOrAlreadyVisibleRowsNeverInventScrollGeometry`
- `testHorizontalDragRevealsAllFourEnlargedWeekCardsWithinTheObservedGrid`
- `testClippedScrollLabelOffersOnlyPointsWithBothDragEndpointsVisible`
- `testEnlargedWeekHeaderCanBeReachedFromWarningTextAndThenItsOwnVisibleArea`
- `testShortenedDragUsesTheVisibleSectionHeadingBeforeTheDayHeaderAppears`
- `testUnresolvedPresentFooterNeverMakesBodyVisible`
- `testAbsentResolvedAndCoveringFooterHaveDifferentVisibleBounds`

## [tests/test_manual_ui_project.py](../../tests/test_manual_ui_project.py)

- `test_missing_or_duplicate_anchor_fails_closed`
- `test_binding_diagnostics_are_opt_in_hashed_and_explicitly_truncated`
- `test_editor_uses_physical_clear_and_checks_full_replacement`
- `test_manual_case_filter_is_exact_and_default_keeps_whole_suite`
- `test_completion_guard_rejects_missing_duplicate_skipped_failed_or_other_case`
- `test_coordinator_preserves_actual_submit_adopt_and_source_guards`
- `test_view_identifiers_do_not_precheck_or_bypass_existing_disabled_gate`
- `test_manual_screenshots_use_typed_visible_anchors`
- `test_review_readiness_measures_actual_coordinator_state`
- `test_background_revalidation_proof_is_generated_after_the_real_file_and_identity_checks`
- `test_composed_recovery_fixtures_write_only_the_generated_failure_property`
- `test_manual_submit_sends_one_contact_to_the_observed_button`
- `test_manual_snapshots_require_unique_visible_enabled_native_buttons`
- `test_comparable_prior_defers_actual_builder_until_qa_window_exists`
- `test_review_uses_production_japan_timestamp_without_device_timezone`
- `test_existing_app_generator_raster_anchor_matches_current_acquisition`
- `test_generated_host_preserves_production_background_task_registration`
- `test_fixture_dimensions_respect_native_capture_limit_and_uniform_rule_scale`
- `test_actual_qa_failure_stage_and_bitmap_extent_are_observable_in_accessibility_tree`
- `test_raster_ab_preserves_old_rendering_and_uses_same_physical_predicate`
- `test_fixture_uses_current_period_and_actual_builder_proof`
- `test_manual_controls_are_scrolled_and_acknowledged_with_the_selection_button`

## [tests/test_notification_service_trace.py](../../tests/test_notification_service_trace.py)

- `test_shutdown_confirmation_requires_exact_owned_runtime_and_one_stopped_device`
- `test_runtime_health_filters_owned_device_and_bounds_failed_observations`
- `test_boot_failure_observation_is_bounded_read_only_and_excludes_other_devices_and_private_fields`
- `test_launch_observation_keeps_nested_codes_without_private_error_details`
- `test_launch_error_codes_are_bounded_and_reject_unknown_domains_and_large_values`
- `test_accessibility_observation_has_only_known_services_and_fixed_words_in_order`
- `test_accessibility_failure_limits_do_not_emit_raw_text_or_mutate_os_state`
- `test_accessibility_service_report_rejects_oversized_health_output`
- `test_spooled_observation_bounds_real_stdout_stderr_and_keeps_exit_status`
- `test_notification_log_collection_bounds_memory_before_reporting_limit`
- `test_notification_evidence_survives_later_accessibility_noise_in_original_order`
- `test_notification_observation_failures_preserve_the_other_readonly_phases`
- `test_notification_window_uses_unanswered_request_even_when_failure_finishes_later`
- `test_notification_window_collects_only_bounded_owned_trace_and_request_interval`
- `test_notification_service_trace_keeps_only_known_processes_and_fixed_words`
- `test_notification_service_trace_is_bounded_without_permission_mutation`

## [tests/test_watch_app_hang.py](../../tests/test_watch_app_hang.py)

- `test_main_thread_export_rejects_headers_paths_body_unknown_libraries_and_other_threads`
- `test_process_mismatch_never_samples_or_exports_private_command_output`
- `test_exact_owned_app_is_sampled_once_and_owned_raw_file_is_removed`
- `test_owned_installed_app_is_identified_when_simctl_cannot_answer`
- `test_change_review_cases_are_observed`
- `test_quiet_snapshot_samples_once_and_stop_marker_ends_observer`
- `test_only_rows_case_and_at_most_two_owned_processes_are_observed`
- `test_query_retry_samples_latest_process_in_any_case_at_most_twice`
- `test_no_snapshot_or_finished_phase_does_not_sample`
- `test_normal_runner_collects_current_input_format_without_unrelated_body`

## [tests/test_simulator_runtime_selection.py](../../tests/test_simulator_runtime_selection.py)

- `test_device_specific_build_of_the_same_version_is_skipped`
- `test_no_supporting_runtime_stops_with_the_listed_devices`
- `test_listing_without_supported_devices_keeps_the_previous_choice`

## [tests/test_watch_silent_log.py](../../tests/test_watch_silent_log.py)

- `test_process_report_keeps_only_watched_executable_names`
- `test_missing_tools_are_reported_without_raising`
- `test_reports_once_per_quiet_period_and_resets_when_the_log_grows`
- `test_stop_request_is_answered_within_one_poll_step`
- `test_existing_stop_file_returns_without_reporting`

## [tests/test_ci_failure_summary.py](../../tests/test_ci_failure_summary.py)

- `test_python_tests_in_ci_cannot_write_the_real_job_summary`
- `test_failed_case_reports_first_assertion_without_accessibility_tree`
- `test_runner_error_before_results_is_classified_and_annotated`
- `test_cancelled_run_names_the_unfinished_case`
- `test_runner_deadline_marker_is_reported`
- `test_annotation_and_table_text_are_escaped`
- `test_summary_errors_never_change_the_exit_status`
- `test_app_summary_hook_accepts_no_logs_and_cannot_abort_cleanup`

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

## [tests/test_timetable_change_names.py](../../tests/test_timetable_change_names.py)

- `test_home_subject_rendering_uses_formal_name_for_all_content_kinds_without_changing_cell_names`
- `test_list_rows_open_from_their_blank_space`
- `test_list_uses_formal_names_for_explicit_and_inferred_subjects_with_source_fallback`

## [tests/SchoolDataRecoveryTests.swift](../../tests/SchoolDataRecoveryTests.swift)

- `testMalformedMarkersRemainBlockedUntilExplicitQuarantineAndCleanup`
- `testReadFailureAndNonFileMarkerNeverOfferDestructiveRecovery`
- `testQuarantineFailureDoesNotDeleteMarkerOrPrivateData`
- `testInterruptedRecoveryAndDeletionFailureRetainEvidenceUntilRetryCommits`
- `testMarkerWriteFailureKeepsQuarantineAndNeverCommitsAPeriod`

## [tests/SpecialAvailabilityTests.swift](../../tests/SpecialAvailabilityTests.swift)

- `testHomeKeepsLoadedLessonsWhenIndependentStoresAreUnavailable`
- `testHomeWarningsUseTheRetainedResultForEachSelectedMaterial`
- `testFirstAcquisitionFailureWithNoSelectionIsDistinctFromCancellation`
- `testLoadingFailureAndUnselectedAreDistinctForBothKinds`
- `testFirstFailedAnalysisAndPreviousSuccessUseDifferentWarnings`
- `testOnlyResultsOfAnEarlierParserAreReadAgain`
- `testPreviousPendingOnlyChangeNoticeDoesNotClaimConfirmedEmptyResult`

## [tests/test_prepare_ios27_runtime.py](../../tests/test_prepare_ios27_runtime.py)

- `test_ios26_export_lives_until_explicit_job_cleanup_including_preparation_failures`
- `test_ios26_on_xcode_26_6_only_requires_the_preinstalled_runtime`
- `test_ios26_export_cleanup_rejects_unknown_directories_and_symlinks`
- `test_exact_installed_download_import_and_failures`
- `test_new_toolchain_requires_exact_sdk_without_changing_either_runtime`
- `test_focused_comparison_selects_only_an_allowed_installed_ios27_runtime`
- `test_the_duo_job_downloads_and_imports_the_missing_27_3_runtime`

## [tests/test_simulator_frontend.py](../../tests/test_simulator_frontend.py)

- `test_device_specific_runtimes_boot_and_other_identifiers_are_refused`
- `test_widget_check_ignores_a_runtime_for_another_device`
- `test_selected_xcode_frontends_and_owned_window_preserve_boot_order`
- `test_boot_frontend_window_errors_fail_without_retry`
- `test_headless_bootstatus_is_not_reported_as_completed_ui_execution`

## [tests/test_ui_execution_identity.py](../../tests/test_ui_execution_identity.py)

- `test_every_selected_case_requires_one_actual_owned_runner_identity`
- `test_a_device_specific_runtime_binds_its_own_version`
- `test_missing_duplicated_foreign_host_and_malformed_proofs_fail_closed`
- `test_real_swift_identity_cannot_certify_a_host_process_as_a_simulator`

## [tests/test_runner_load_log.py](../../tests/test_runner_load_log.py)

- `test_sample_reports_load_memory_swap_and_process_count`
- `test_missing_tools_still_print_one_line`
- `test_runners_start_and_stop_it_with_the_simulator_trace`

## [tests/test_simulator_ci_trace.py](../../tests/test_simulator_ci_trace.py)

- `test_height_handoff_imports_core_foundation_in_swift`
- `test_fixture_output_compiles_with_escaping_log_interpolation`
- `test_parses_fixed_fields_and_rejects_unrelated_or_unstructured_output`
- `test_streams_over_128_events_while_owned_command_runs_and_stops_it`

## [tests/test_manual_ui_runner.py](../../tests/test_manual_ui_runner.py)

- `test_workflow_budget_includes_runtime_preparation_and_stops_before_ui_on_failure`
- `test_whole_suite_uses_one_successful_owned_build`
- `test_selected_case_uses_the_same_build_without_retesting_others`
- `test_group_runs_its_cases_in_one_test_run_on_one_build_and_simulator`
- `test_group_evidence_is_collected_per_case_without_the_other_cases`
- `test_a_passing_retry_prints_the_first_runs_spindump_once`
- `test_single_case_evidence_keeps_its_original_location`
- `test_unknown_group_is_refused_before_any_build`
- `test_shipping_27_uses_exact_27_0_when_newer_minor_is_available`
- `test_failed_build_never_starts_tests_or_becomes_success`
- `test_missing_completion_refuses_even_after_successful_build`
- `test_passing_completions_without_native_identities_are_rejected`

## [tests/test_picker_ui_runner.py](../../tests/test_picker_ui_runner.py)

- `test_picker_viewport_uses_one_complete_current_snapshot`
- `test_picker_lease_typechecks_with_only_picker_dependencies`
- `test_preparation_order_exact_completions_failures_and_owned_cleanup`

## [tests/test_xcode_selection.py](../../tests/test_xcode_selection.py)

- `test_actual_system_selection_is_verified_without_the_environment_override`
- `test_untrusted_context_or_missing_selection_is_rejected_before_mutation`
- `test_switch_errors_query_errors_and_a_mismatched_system_path_fail_without_retry`
- `test_every_shipping_ui_and_probe_selects_before_preparing_apple_resources`

## [tests/ui/ApplicationChecks+WeekAppearance.swift](../../tests/ui/ApplicationChecks+WeekAppearance.swift)

- `testMainColorUpdatesAlreadyOpenedTimetableWithoutRelaunch`
- `testConsecutiveWeekPullsTrackOverlappingContactsWithoutRepeating`
- `testPreparedWeeksMoveContinuouslyAndKeepTheirHeadersStable`

## [tests/ui/ApplicationChecks+CountdownWarnings.swift](../../tests/ui/ApplicationChecks+CountdownWarnings.swift)

- `testCountdownEditorWarningsMatchNativeInputsAndFailedWrite`
- `testCountdownRecoveryFailuresKeepOriginalStorage`
- `testCountdownLegacyMigrationFailurePreservesSavedOrigin`
- `testCountdownSourceFetchAndOriginWarnings`
- `testCountdownClassOriginReadFailure`
- `testNotificationWarningAfterAuthorizationErrors`
- `testNotificationPermissionPromptAndDenial`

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

## [tests/test_ui_retry.py](../../tests/test_ui_retry.py)

- `test_only_failed_cases_of_a_complete_phase_are_retried`
- `test_incomplete_or_runner_failures_are_not_retried`
- `test_the_ios26_voiceover_skip_is_expected`
- `test_the_cli_reads_selectors_and_manual_suite`
- `test_only_a_process_without_an_answer_leaves_a_prompt`
- `test_waits_until_ten_minutes_after_the_simulator_was_ready`
- `test_too_many_cases_or_a_close_deadline_skip_the_retry`
- `test_retried_results_verify_as_one_run`
- `test_app_runner_defers_failed_cases_to_the_end`
- `test_manual_runner_defers_its_retry`
- `test_the_earliest_deadline_applies`
- `test_every_ui_job_records_its_own_deadline`
- `test_skips_name_their_cases_and_probes_bound_or_disable_the_retry`
- `test_release_runners_receive_their_deadline`
