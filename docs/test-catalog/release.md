# IPA・AltStore・公開ゲート・ビルド・一時領域

対応関係・宣言名・実行方法のSHA-256：
`5abc0ffff1c68fa84187baa7a77d9f798e0c16d2e94a57a74166a1ef01bb6982`

環境：Linux Python／Apple iPhone SDK。AltStore導入は実機限定

```bash
python3 -B -m unittest discover -s tests -v
bash tools/test-parsing.sh --filter WidgetSnapshotTests
```

## 変更時に確認するソース

- [Package.swift](../../Package.swift)
- [Takupoke.xcodeproj/project.pbxproj](../../Takupoke.xcodeproj/project.pbxproj)
- [Takupoke.xcodeproj/project.xcworkspace/contents.xcworkspacedata](../../Takupoke.xcodeproj/project.xcworkspace/contents.xcworkspacedata)
- [Takupoke/NextLessonWidgetText.swift](../../Takupoke/NextLessonWidgetText.swift)
- [Takupoke/Takupoke.entitlements](../../Takupoke/Takupoke.entitlements)
- [Takupoke/WidgetSnapshot.swift](../../Takupoke/WidgetSnapshot.swift)
- [Takupoke/WidgetSnapshotBuilder.swift](../../Takupoke/WidgetSnapshotBuilder.swift)
- [TakupokeWidget/Info.plist](../../TakupokeWidget/Info.plist)
- [TakupokeWidget/NextLessonWidget.swift](../../TakupokeWidget/NextLessonWidget.swift)
- [tests/widget/WidgetRenderCheck.swift](../../tests/widget/WidgetRenderCheck.swift)
- [tools/test-widget.sh](../../tools/test-widget.sh)
- [TakupokeWidget/TakupokeWidget.entitlements](../../TakupokeWidget/TakupokeWidget.entitlements)
- [tools/build-ios-app.sh](../../tools/build-ios-app.sh)
- [tools/build-ios.sh](../../tools/build-ios.sh)
- [tools/ci_scope.py](../../tools/ci_scope.py)
- [tools/development_publish_dispatch.py](../../tools/development_publish_dispatch.py)
- [tools/development_release.py](../../tools/development_release.py)
- [tools/parallel_build.py](../../tools/parallel_build.py)
- [tools/prepare-coreai-runtime.py](../../tools/prepare-coreai-runtime.py)
- [tools/prepare-llama-runtime.py](../../tools/prepare-llama-runtime.py)
- [tools/publish.py](../../tools/publish.py)
- [tools/release.py](../../tools/release.py)
- [tools/release_gate.py](../../tools/release_gate.py)
- [tools/release_waiver.py](../../tools/release_waiver.py)
- [tools/resolve-xcode-packages.sh](../../tools/resolve-xcode-packages.sh)
- [tools/timed_command.py](../../tools/timed_command.py)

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

## [tests/WidgetSnapshotTests.swift](../../tests/WidgetSnapshotTests.swift)

- `testPublicationReusesOnlySuccessfulRevisionsWithAnExistingFile`
- `testLateWidgetBuildCannotOverwriteNewerFileOrUndoRemoval`
- `testShowsTheCurrentOrNextLessonFollowedByTheRestAndThenTheEndOfTheDay`
- `testDaysOutsideTheSnapshotOrAnotherFormatAreStale`
- `testClassIsShownOnlyForSeveralClasses`
- `testWeekShowsMondayToFridayAndTheNextWeekOnWeekends`
- `testWeekOfThePeriodsLastDayKeepsItsLaterWeekdaysOnlyForTheWeekWidget`
- `testChangesEventsAndCountdownsFromTheDayOfTheEntry`
- `testEventsAndCountdownsGoOnAfterTheDaysUntilThePeriodEnds`
- `testTimelineEndsWithTheNextDaySoThatWidgetKitDrawsFewEntriesAtOnce`
- `testARowTriesTheShortSubjectBeforeItCutsAnything`
- `testSnapshotInAnotherLanguageIsStale`
- `testRoundTripAndAltStoreGroupIdentifier`
- `testWeekCardsCoverTheirPeriodsAndShareLanesOnlyWhileTheyOverlap`
- `testAnOlderAppsSnapshotWithoutShortNamesStillReads`
- `testShortNamesKeepTheirOtherSpellings`
- `testComingEventsLeaveOutTheYearOnlyWhenItIsClear`
- `testTodayRowsMixLessonsAndTimedEventsInTheOrderOfTheirTimes`
- `testRowsThatDoNotFitFollowTheChosenPriority`
- `testTimelineAlsoChangesWhenTodaysEventsEndButNotTooOften`
- `testWeekLayoutIsTheAppsGridMadeSmallerToFit`
- `testALessonOfTwoClassesIsFramedOnlyWhenBothHaveItsTime`
- `testAWeekWithoutLessonsAndManyEventsStillFits`
- `testThePlaceInAnEarlierFileIsNotWrittenAgain`
- `testPersonalEventsLeaveTheFileAtOnceAndAnEarlierBuildCannotBringThemBack`
- `testLateRemovalsDoNotTouchANewerFile`
- `testABreakInsideALessonIsNotTheLesson`
- `testTheLastWeekEndsWithItsPeriod`
- `testMissingDocumentsAndEarlierDaysAreNotEmptyLists`

## [tests/test_ci_scope.py](../../tests/test_ci_scope.py)

- `test_documentation_runs_no_simulator_job`
- `test_test_body_selects_only_that_test`
- `test_helper_change_selects_its_direct_and_indirect_callers`
- `test_setup_and_tests_no_release_job_runs_need_the_full_suite`
- `test_tests_no_release_job_runs_need_the_full_suite`
- `test_braces_in_strings_and_comments_keep_function_spans`
- `test_deleting_an_attribute_touches_the_following_function`
- `test_change_outside_any_function_needs_the_full_suite`
- `test_shared_and_unknown_files_need_the_full_suite`
- `test_missing_base_and_manual_dispatch_run_everything`
- `test_auto_dispatch_chooses_from_the_diff`
- `test_dispatch_tests_run_only_the_named_tests_and_areas`
- `test_dispatch_can_build_the_widget_alone_or_beside_named_tests`
- `test_dispatch_tests_refuse_unknown_names_and_the_shared_area`
- `test_every_app_entry_belongs_to_exactly_one_area`
- `test_every_area_runs_release_tests_from_existing_check_files`
- `test_a_screen_change_runs_its_area_on_both_os`
- `test_pdf_and_recovery_also_run_the_manual_cases`
- `test_an_area_without_its_check_file_needs_the_full_suite`
- `test_jobs_follow_the_selected_tests_on_both_os`
- `test_matrix_lists_cover_every_evidence_profile_and_probe`
- `test_runner_filter_keeps_only_chosen_tests_and_refuses_an_empty_job`
- `test_localization_matrix_keeps_only_jobs_running_a_chosen_test`
- `test_outputs_are_single_line_github_values`

## [tests/test_coreai_runtime_packaging.py](../../tests/test_coreai_runtime_packaging.py)

- `test_host_manifest_sdk_and_resources_survive_temporary_build`

## [tests/test_development_publish_dispatch.py](../../tests/test_development_publish_dispatch.py)

- `test_trusted_checkout_uses_prior_source_without_current_run_credit`
- `test_foreign_context_injected_inputs_and_current_run_are_refused`
- `test_prior_owned_stage_publishes_exact_three_and_records_cleanup_identity`
- `test_prior_failure_cannot_claim_current_success_or_record_ownership`
- `test_owned_id_change_refuses_upload_and_preserves_replacement`
- `test_changed_latest_or_main_is_reported_without_deleting_public_release`
- `test_upload_failure_records_prior_owned_id_and_preserves_other_draft`
- `test_retired_development_publisher_is_not_invoked_by_actions`

## [tests/test_development_release.py](../../tests/test_development_release.py)

- `test_exact_successful_run_including_device_build_is_required`
- `test_all_nine_checks_preserve_original_jobs_and_require_every_manual_group`
- `test_wrong_identity_attempt_or_skipped_failure_never_qualifies`
- `test_queued_aggregate_with_executing_exact_build_can_stage_but_never_publish`
- `test_staging_rejects_nonexecuting_foreign_or_duplicate_build_job`
- `test_staging_rejects_terminal_run_wrong_attempt_or_wrong_job_key`
- `test_queued_aggregate_stages_privately_and_refused_build_never_creates_draft`
- `test_original_unsigned_device_metadata_and_bytes_are_inspected`
- `test_staging_is_private_exact_source_and_never_finalizes`
- `test_wrong_stage_context_and_collision_do_not_mutate_preexisting_release`
- `test_stage_failed_upload_cleans_only_recorded_owned_draft`
- `test_each_other_job_failure_keeps_draft_private_and_blocks_prepare`
- `test_cleanup_refuses_foreign_body_source_attempt_or_published_release`
- `test_tampered_asset_or_foreign_inventory_never_prepares`
- `test_prepare_rerun_during_download_preserves_caller_directory`
- `test_completed_thirteen_prepare_and_finalize_same_owned_three_assets_with_public_readback`
- `test_final_upload_failure_or_gate_change_deletes_only_owned_private_draft`
- `test_workflow_retains_only_fictional_screenshots_and_only_formal_release_can_write`
- `test_conditionally_skipped_nonfeature_build_has_distinct_name_not_duplicate_credit`

## [tests/test_distribution.py](../../tests/test_distribution.py)

- `test_native_and_iphone_build_run_the_package_material_checks`
- `test_application_target_compiles_every_production_swift_file`
- `test_widget_target_is_embedded_with_exactly_the_shared_sources_and_entitlements`
- `test_ui_check_projects_build_the_app_without_the_widget`
- `test_ui_check_fixtures_go_to_the_app_resources_not_the_widget`
- `test_source_matches_ipa_and_immutable_download`
- `test_notes_are_snapshotted_and_must_match_source`
- `test_repository_release_notes_are_valid`
- `test_missing_or_empty_notes_stop_generation`
- `test_metadata_mismatches_fail_before_source_generation`
- `test_app_and_widget_names_are_valid_app_id_names`
- `test_the_app_and_widget_app_ids_have_different_names`
- `test_background_update_keys_are_required`
- `test_undeclared_permissions_and_profiles_fail`
- `test_source_declares_exactly_the_permissions_of_the_app`
- `test_widget_extension_and_app_group_entitlements_are_exactly_declared`
- `test_public_release_excludes_diagnostics_and_requires_bundled_policies`
- `test_numeric_return_positions_does_not_enable_internal_exports`
- `test_fixed_refresh_trace_does_not_enable_full_text_exports`
- `test_modified_ipa_and_source_fail_validation`
- `test_unexpected_release_files_are_rejected`
- `test_versions_increment_on_push_and_retry`
- `test_previous_versions_cannot_replace_newer_release`
- `test_publish_only_after_uploaded_bytes_match`
- `test_failed_visual_review_stops_before_release_mutation`
- `test_unpublished_draft_is_verified_by_id_not_tag`
- `test_new_draft_is_not_rediscovered_through_stale_listing`
- `test_missing_draft_stops_before_publication`
- `test_unexpected_draft_is_not_modified`
- `test_incomplete_assets_stop_publication`
- `test_asset_download_failure_stops_publication`
- `test_binary_download_preserves_bytes`
- `test_upload_failure_does_not_publish`
- `test_corrupt_uploaded_asset_does_not_publish`
- `test_stale_main_does_not_create_release`
- `test_main_changing_during_upload_leaves_draft`
- `test_pull_requests_cannot_publish`
- `test_existing_draft_can_be_retried_without_replacing_public_release`
- `test_older_retry_does_not_overwrite_latest`
- `test_cannot_read_previous_release_fails_closed`
- `test_new_version_can_follow_previous_release`

## [tests/test_github_api_response.py](../../tests/test_github_api_response.py)

- `test_successful_empty_delete_does_not_fail_after_remote_mutation`
- `test_empty_json_reads_and_writes_are_still_rejected`
- `test_failed_delete_propagates_and_valid_json_is_parsed`

## [tests/test_parallel_build.py](../../tests/test_parallel_build.py)

- `test_exited_leader_cannot_leave_a_term_ignoring_descendant`
- `test_timeout_stops_the_command_and_reports_124`
- `test_picker_waiver_needs_the_exact_text_for_this_commit`
- `test_picker_skip_needs_the_exact_text_for_this_commit`
- `test_child_logs_keep_their_labels`
- `test_both_commands_start_before_either_finishes`
- `test_failure_stops_peer_and_propagates_status`

## [tests/test_release_gate.py](../../tests/test_release_gate.py)

- `test_all_required_jobs_succeed_while_release_itself_is_running`
- `test_every_manual_group_check_rejects_borrowed_source_or_attempt`
- `test_missing_and_running_jobs_wait`
- `test_each_required_job_is_individually_required`
- `test_unsuccessful_completion_is_never_accepted`
- `test_run_commit_attempt_branch_repository_and_event_are_checked`
- `test_job_metadata_must_match_the_same_attempt_and_commit`
- `test_duplicate_job_is_rejected`
- `test_manual_main_run_is_allowed`
- `test_reviewed_run_is_read_once_with_its_attempt_jobs_and_all_pages`
- `test_reviewed_run_must_be_a_completed_run_of_the_release_workflow`
- `test_reviewed_run_never_waits_for_missing_or_unfinished_checks`
- `test_reviewed_run_failure_needs_the_exact_waiver`
- `test_api_failure_aborts_instead_of_allowing_publication`
- `test_job_log_allows_escape_sequences_and_falls_back_for_older_gh`
- `test_job_log_failure_is_raised`
- `test_cli_rejects_untrusted_context_without_api_calls`
- `test_failed_checks_are_reported_but_accepted_for_a_tooling_only_descendant`
- `test_text_must_name_the_exact_tested_commit_run_and_attempt`
- `test_run_must_be_the_completed_latest_main_attempt_of_the_release_workflow`
- `test_app_source_changes_after_the_tested_run_are_refused`
- `test_cli_uses_the_override_instead_of_the_checks_and_refuses_a_waiver_with_it`

## [tests/test_release_ios27_twin_and_retry.py](../../tests/test_release_ios27_twin_and_retry.py)

- `test_a_failure_followed_by_its_retry_is_one_run`
- `test_missing_extra_and_unexpected_runs_are_rejected`
- `test_repeated_selection_keeps_each_run_and_its_retry`
- `test_verification_reports_retries_and_rejects_a_second_failure`
- `test_a_deferred_retry_at_the_end_of_the_job_is_paired_with_its_failure`
- `test_waiver_parsing_counts_a_passed_retry_as_passed`
- `test_twins_and_manifest_selections`
- `test_only_tests_passed_by_a_successful_twin_are_covered`
- `test_a_skipped_ios26_result_never_covers`
- `test_manual_twins_read_their_own_suite`
- `test_localized_manual_jobs_use_the_manual_suite_and_step`
- `test_ios27_failures_covered_by_ios26_need_no_waiver`
- `test_uncovered_ios27_failures_still_need_the_user_waiver`
- `test_ios27_only_tests_are_never_covered`
- `test_a_step_failure_with_all_tests_passed_is_not_covered`
- `test_cancelled_crashed_or_truncated_ios27_jobs_are_not_covered`
- `test_each_failed_run_must_fail_its_own_retry`
- `test_a_twin_from_another_attempt_is_rejected`
- `test_ios26_failures_are_never_covered`
- `test_manual_ios27_failures_are_covered_only_after_a_complete_run`

## [tests/test_release_waiver.py](../../tests/test_release_waiver.py)

- `test_empty_request_is_no_waiver`
- `test_exact_user_approval_is_required_for_allowed_tests_only`
- `test_only_waived_failures_with_every_other_selected_test_passing`
- `test_tolerated_warm_launch_timeout_does_not_block_a_waiver`
- `test_unwaivable_shapes_are_rejected`
- `test_job_must_fail_only_in_its_ui_test_step`
- `test_unanswered_request_with_ios26_pass_is_waivable`
- `test_answered_request_missing_or_failed_ios26_and_ios26_jobs_are_rejected`
- `test_ios27_only_language_change_uses_the_japanese_ios26_delivery_result`
- `test_gate_reads_the_ios26_counterpart_from_the_same_attempt`
- `test_unanswered_pending_read_with_ios26_pass_is_waivable`
- `test_answered_or_absent_reads_and_missing_ios26_evidence_are_rejected`
- `test_storage_case_still_requires_the_users_exact_approval`
- `test_japanese_warning_is_accepted`
- `test_waived_job_and_skipped_localization_are_accepted_from_their_logs`
- `test_any_unwaivable_failure_still_blocks`
- `test_without_waiver_a_failed_check_is_rejected_immediately`

## [tests/test_timed_command.py](../../tests/test_timed_command.py)

- `test_deadline_fails_and_reclaims_term_ignoring_child_without_touching_other_groups`
- `test_second_signal_during_cleanup_does_not_abandon_the_owned_child`
- `test_exited_leader_does_not_leave_term_ignoring_descendant_running`
- `test_child_output_and_exit_status_are_preserved`
- `test_cancellation_reaches_child_and_allows_its_cleanup`

## [tests/test_workflow_keys.py](../../tests/test_workflow_keys.py)

- `test_detector_finds_a_repeated_input_type`
- `test_no_workflow_repeats_a_key`
- `test_unit_tests_never_inherit_the_job_simulator_runtime`

## [tests/test_xcode_package_resolution.py](../../tests/test_xcode_package_resolution.py)

- `test_transient_dependency_failure_is_bounded_and_can_recover`
- `test_exhausted_resolution_preserves_failure_status`
- `test_cancellation_status_is_never_retried`
