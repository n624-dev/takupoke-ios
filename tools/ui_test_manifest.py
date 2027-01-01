"""Partition the full app suite and require every selected XCTest to complete."""
import argparse
import json
from collections import Counter
from pathlib import Path
import os
import re
import uuid

ROOT = Path(__file__).resolve().parents[1]
CHECK_SOURCES = (
    "ApplicationChecks.swift",
    "ApplicationChecks+Navigation.swift",
    "ApplicationChecks+Localization.swift",
    "ApplicationChecks+NotificationAcceptance.swift",
    "NativeTabActivation.swift",
    "NativeTestContacts.swift",
    "ApplicationChecks+Changes.swift",
    "ApplicationChecks+Recovery.swift",
    "ApplicationChecks+Timetable.swift",
    "ApplicationChecks+Settings.swift",
    "ApplicationChecks+Events.swift",
    "ApplicationChecks+Notifications.swift",
    "ApplicationChecks+CountdownWarnings.swift",
    "ApplicationChecks+ServiceWarnings.swift",
    "ApplicationChecks+WeekAppearance.swift",
    "ApplicationChecks+Performance.swift",
    "ApplicationFixture+WeekHandoff.swift",
)
FIXTURE_SOURCES = (
    "ApplicationFixture.swift",
    "ApplicationFixture+CITrace.swift",
    "ApplicationFixture+Changes.swift",
    "ApplicationFixture+Events.swift",
    "ApplicationFixture+Grid.swift",
    "ApplicationFixture+DistributedData.swift",
    "ApplicationFixture+MaterialWarnings.swift",
    "ApplicationFixture+PersonalEvents.swift",
    "ApplicationFixture+ServiceWarnings.swift",
    "ApplicationFixture+Selection.swift",
    "ApplicationFixture+Recovery.swift",
    "ApplicationFixture+OCR.swift",
    "ApplicationFixture+NotificationPermission.swift",
    "ApplicationFixture+NotificationAcceptance.swift",
    "ApplicationFixture+WeekMotion.swift",
    "ApplicationFixture+Performance.swift",
    "ApplicationFixture+WeekHandoff.swift",
)

MANUAL_CHECK_SOURCES = (
    "ManualAssistanceChecks.swift",
    "ManualAssistanceGeometry.swift",
    "NativeTabActivation.swift",
    "NativeTestContacts.swift",
    "ManualAssistanceChecks+Navigation.swift",
    "ManualAssistanceChecks+Review.swift",
    "ManualAssistanceChecks+Input.swift",
    "ManualAssistanceChecks+Lifecycle.swift",
    "ManualAssistanceChecks+Cases.swift",
    "ManualAssistanceChecks+OneCorrection.swift",
)


def manual_check_source(root=ROOT):
    folder = root / "tests/ui"
    actual = {path.name for path in folder.glob("ManualAssistanceChecks*.swift")}
    expected = set(MANUAL_CHECK_SOURCES) - {"ManualAssistanceGeometry.swift", "NativeTabActivation.swift", "NativeTestContacts.swift"}
    if actual != expected:
        raise ValueError("Manual UI test files differ from registered sources")
    return "\n".join((folder / name).read_text(encoding="utf-8")
                     for name in MANUAL_CHECK_SOURCES)


def check_source(root=ROOT):
    folder = root / "tests/ui"
    actual = {path.name for path in folder.glob("ApplicationChecks*.swift")}
    if actual != set(CHECK_SOURCES) - {"NativeTabActivation.swift", "NativeTestContacts.swift", "ApplicationFixture+WeekHandoff.swift"}:
        raise ValueError("UI test files differ from registered sources")
    return "\n".join((folder / name).read_text(encoding="utf-8")
                     for name in CHECK_SOURCES)


SYSTEM_SIZE_TEST = "testTimetableUsesSystemTextSize"
VOICEOVER_TEST = "testVoiceOverReadsTimetableCard"
SETTINGS_TEST = "testSettingsAccountDataAndFileDetails"
WEEK_MOTION_TEST = "testPreparedWeeksMoveContinuouslyAndKeepTheirHeadersStable"
INPUT_PHASES = ("week-motion", "before-settings", "settings", "after-settings", "voiceover", "notifications")
RELAUNCH_PROBE_TESTS = ("testChangedAccountDataNoticeOpensSharedAcquisition",
                        "testChangedDataProducesOneLocalNotification",
                        "testHomeAndTimetableDetailsCloseForSavedUpdatesButRemainDuringBusyWork",
                        "testLinkPreferencesSurviveRelaunch",
                        "testNotificationControlsAndAppearance",
                        "testSettingsAccountDataAndFileDetails")
NOTIFICATION_PROBE_TESTS = (
    "testChangedDataProducesOneLocalNotification",
    "testNotificationControlsAndAppearance",
)
COUNTDOWN_NOTIFICATION_TEST = "testScheduledCountdownReservationsUseNativeCenterAndCancelOnlyTheirOwnAfterRelaunch"
COUNTDOWN_REMINDER_LAYOUT_TEST = "testCountdownReminderDayUsesSingleLineAndPersistsInBothEditors"
COUNTDOWN_PROGRESS_TEST = "testCountdownShowsProgressFromAnnouncementAndRestoresEditedLabel"
SCHOOL_COUNTDOWN_NOTIFICATION_TEST = "testSchoolCountdownReservesBothLaterPeriodsWhileCurrentPeriodIsDisplayed"
COUNTDOWN_DELETE_TEST = "testCountdownDeleteWriteFailureKeepsDetailAndCanRetry"
NATIVE_NOTIFICATION_CASES = NOTIFICATION_PROBE_TESTS + (
    COUNTDOWN_NOTIFICATION_TEST, SCHOOL_COUNTDOWN_NOTIFICATION_TEST, "testNotificationWarningAfterAuthorizationErrors",
)
CONTROL_PROBE_TESTS = NOTIFICATION_PROBE_TESTS + (
    "testLinkPreferencesSurviveRelaunch",
    "testSettingsAccountDataAndFileDetails",
    "testChangeRowsRequireSelectionAndConfirmationAndPersistAfterRelaunch",
)
STATUS_SETTINGS_SCREEN_TEST = "testStatusScreenUsesPublicResourcesAndDataRoutes"
STATUS_SETTINGS_TESTS = (
    "testSettingsGroupsAndCompactDataOverviews",
    STATUS_SETTINGS_SCREEN_TEST,
    "testEmptyDataCanBeConfigured",
    SETTINGS_TEST,
    "testSetupCanBeSkippedAndOffersAllFiles",
)
PERFORMANCE_PROBE_TESTS = (
    "testLargeWorkbookAcceptsInputAndClosesDuringVerification",
    "testLargeServiceStatusDecodesWhileMainActorCanLeaveAndReload",
    "testMappingLookupWeekConstructionAndMemoryForSmallAndNearLimitRules",
)
PERFORMANCE_PROBE_GROUPS = {
    "workbook-performance": (PERFORMANCE_PROBE_TESTS[0],),
    "status-performance": (PERFORMANCE_PROBE_TESTS[1],),
    "mapping-performance": (PERFORMANCE_PROBE_TESTS[2],),
}

WARNING_NETWORK_TESTS = (
    "testDistributedFailuresKeepSavedDataAndClearAfterRetry",
    "testAuthenticationFailureIsVisibleInSettingsAndSetup",
    "testLinksCacheAndPreferencesWarningsRemainDistinct",
    "testFirstAcquisitionFailureOpensRecoveryFromListAndSetup",
)
# The second one leaves its window narrow until its end, so its name sorts after the full-window check.
IPAD_WARNING_TESTS = (
    "testIPadShowsTheTimetableSidePaneAndLinkColumns",
    "testIPadWindowMadeNarrowKeepsDetailsInSheets",
)
# Also run on the small dark phone and the largest light phone (#243, #252).
WARNING_BOUNDARY_TESTS = (
    "testAuthenticationFailureIsVisibleInSettingsAndSetup",
    "testMainTabsStayReadableInPortraitAndLandscape",
)
# #252: the unfolded inner display of iPhone Duo, opened with XCUIHinge (Xcode and iOS 27.3).
# All run in the iPhone Duo job: the opened inner display, partly open, and the closed phone (#252).
DUO_WARNING_TESTS = (
    "testDuoInnerDisplayShowsTheTimetableSidePane",
    "testDuoInnerPartlyOpenBookSplitsTheTimetableAtTheFold",
    "testDuoInnerPartlyOpenTabletopPutsTheControlsBelowTheFold",
    "testDuoOuterDisplayKeepsDetailsInSheetsBesideVerticalBars",
)
NOTIFICATION_DENIAL_TEST = "testNotificationPermissionPromptAndDenial"
ISOLATED_WARNING_TESTS = (*IPAD_WARNING_TESTS, *DUO_WARNING_TESTS, NOTIFICATION_DENIAL_TEST)
COUNTDOWN_INPUT_WARNING_TEST = "testCountdownEditorWarningsMatchNativeInputsAndFailedWrite"
COUNTDOWN_WARNING_TESTS = (
    COUNTDOWN_INPUT_WARNING_TEST,
    "testCountdownRecoveryFailuresKeepOriginalStorage",
    "testCountdownLegacyMigrationFailurePreservesSavedOrigin",
    "testCountdownSourceFetchAndOriginWarnings",
    "testCountdownClassOriginReadFailure",
    "testNotificationWarningAfterAuthorizationErrors",
)
RECOVERY_WARNING_TESTS = (
    "testRecoveryWarningsShowMissingSourceAndFailedOCR",
    "testRecoveryWarningsShowCancellationAndRestart",
    "testRecoveryOffersToContinueAndReportsWorkThatDoesNotEnd",
    "testRecoveryModelAvailabilityAndReadFailureShowGuidance",
    "testRecoveryModelRuntimeFailureCanRetry",
    "testRecoveryAdoptionWriteFailureKeepsPreviewAndCanRetry",
    "testChangeReviewShowsInvalidItemAndPreviewFailure",
    "testChangeReviewShowsUnusablePreviousEdit",
    "testChangeReviewWriteFailureKeepsEditsAndCanRetry",
    "testPartialChangeReviewKeepsConfirmedDraftAndNamesUnresolvedScope",
)
SERVICE_WARNING_TESTS = (
    "testTimetableTimesRevisionFailureKeepsSavedTimes",
    "testSchoolEventsFirstFetchFailureAndRecovery",
    "testSchoolEventsCachedFetchFailurePreservesResult",
    "testSchoolEventsCancellationKeepsRetryAvailable",
    "testSchoolEventsSaveFailureAllowsRetry",
    "testSchoolEventsSourceUnverifiedPreservesResult",
    "testStatusShowsDeviceNetworkAndStorageFailures",
    "testStatusShowsExpiredFunctionWithFreshSibling",
    "testStatusShowsActiveAndResolvedIncidents",
    "testStatusMonitoringFailureRetainsPreviousResult",
    "testStatusShowsPublisherUpdateWaiting",
)
TIMETABLE_WARNING_TEST = "testTimetableWeekWarningsStackAboveACompactHeaderAndClearAfterSavedRecovery"
# Dark at the standard text size: the week warnings, and every tab upright and sideways (#243).
DARK_STANDARD_SIZE_TESTS = (TIMETABLE_WARNING_TEST, "testMainTabsStayReadableInPortraitAndLandscape")
LOCALIZED_HEADING_SCREENS = ("testNativeLocalizedTabRoutesKeepSchoolData", "testNativeLocalizedDataSettingsRoutes")
LOCALIZED_SCREENS = LOCALIZED_HEADING_SCREENS + (
    "testNativeLocalizedSupportAndSetupRoutes", "testNativeLocalizedClassAndDepartmentSettings")
LOCALIZATION_PROBES = {
    "localization-screens": LOCALIZED_SCREENS,
    "localization-fallback": ("testNativeUnsupportedLanguageFallsBackToJapanese",),
    "localization-pseudolanguage": ("testNativePseudolanguageExpandsRealTabLabels",),
    "localization-settings": ("testNativeSettingsLanguageChangeKeepsSavedClass",),
    "localization-notification-background": ("testNativeLocalizedBackgroundUpdateDeliversOneAndMultipleChanges",),
    "localization-notification-language-change": ("testNativeSettingsLanguageChangeDeliversExistingCountdownOnce",),
    "localization-ipad": ("testNativeIPadInBothOrientations",),
}
PROBE_GROUPS = {
    **PERFORMANCE_PROBE_GROUPS,
    **LOCALIZATION_PROBES,
    "localization-screens-and-voiceover": LOCALIZED_SCREENS + (VOICEOVER_TEST,),
    "voiceover-card": (VOICEOVER_TEST,),
    "localization-english-headings": LOCALIZED_HEADING_SCREENS,
    "warning-network": WARNING_NETWORK_TESTS,
    "warning-original": ("testUnopenableSavedPDFShowsRecoveryGuidance",),
    "warning-materials": ("testFileDetailWarningsDistinguishParseAndAcquisitionFailures",
                          "testMaterialsStoreReadFailureDoesNotBecomeUnselected",
                          "testFileOperationShowsCancellationAndSaveFailure",
                          "testMaterialsExplainPartialRecoveryAndKeepTheHealthyDocument",
                          "testPreviouslySavedScopeAndLegacyTimetableWarningsAreReadable"),
    "warning-support": ("testUnhandledLinkAndBundleErrorsShowTheirOwnMessages",),
    "warning-ipad-native": IPAD_WARNING_TESTS,
    "warning-duo-inner": DUO_WARNING_TESTS,
    "warning-notification-denial": (NOTIFICATION_DENIAL_TEST,),
    "warning-countdown": COUNTDOWN_WARNING_TESTS,
    "warning-countdown-input": (COUNTDOWN_INPUT_WARNING_TEST,),
    "warning-recovery": RECOVERY_WARNING_TESTS,
    "warning-service": SERVICE_WARNING_TESTS,
    "warning-picker": ("testSetupAndMaterialsCancelTheNativeFilePicker",),
    "campus-links": ("testCampusLinksAppearAtSchoolAndStayAwayFromIt",),
    "art-elective": ("testArtElectiveChoiceNarrowsTheTimetable",),
    "setup-continuation": ("testSetupOpensTheFileListAndContinuesWhereItWasLeft",),
    "warning-boundaries": WARNING_BOUNDARY_TESTS,
    "warning-timetable-boundary": (TIMETABLE_WARNING_TEST,),
    "warning-dark-standard-size": DARK_STANDARD_SIZE_TESTS,
    "status-settings": STATUS_SETTINGS_TESTS,
    "status-settings-overviews": tuple(test for test in STATUS_SETTINGS_TESTS if test not in (SETTINGS_TEST, STATUS_SETTINGS_SCREEN_TEST)),
    "status-settings-screen": (STATUS_SETTINGS_SCREEN_TEST,),
    "system-text-size": (SYSTEM_SIZE_TEST,),
    "yellow-contrast": ("testMainColorUpdatesAlreadyOpenedTimetableWithoutRelaunch",),
    "week-appearance": ("testMainColorUpdatesAlreadyOpenedTimetableWithoutRelaunch",
                        "testPreparedWeeksMoveContinuouslyAndKeepTheirHeadersStable",
                        "testTimetableCommonClocksAndEventOnlyWeekScale",
                        "testHomeTimetableAndWeekCalendar"),
    "week-motion": ("testPreparedWeeksMoveContinuouslyAndKeepTheirHeadersStable",
                    "testTimetableCommonClocksAndEventOnlyWeekScale"),
    "week-navigation-and-yellow": ("testPreparedWeeksMoveContinuouslyAndKeepTheirHeadersStable",
                                   "testConsecutiveWeekPullsTrackOverlappingContactsWithoutRepeating",
                                   "testMainColorUpdatesAlreadyOpenedTimetableWithoutRelaunch"),
    "retention": ("testRetentionMarkerRecoversAutomaticallyAndPreservesOriginals",),
    "warning-retention": ("testRetentionShowsStoreReadFailureAndPeriodChangeConfirmation",),
    "notifications": NOTIFICATION_PROBE_TESTS,
    "controls": CONTROL_PROBE_TESTS,
    "rows": ("testChangeRowsRequireSelectionAndConfirmationAndPersistAfterRelaunch",),
    "change-target-upgrade": ("testStoredChangeTargetsRecoverWithoutSelectingTheWorkbook",),
    "failed-special-details": ("testFirstFailedSpecialDocumentsWarnOnHomeAndWeekAndOpenTheirDetails",),
    "weekday-carryover": ("testUpdatedWeekdayExclusionsCarryOverAndResolveInGroups",),
    "countdown-notifications": (COUNTDOWN_NOTIFICATION_TEST,),
    "countdown-school-notices": (SCHOOL_COUNTDOWN_NOTIFICATION_TEST,),
    "countdown-storage": ("testCountdownCorruptStorageAllowsConfirmedRecoveryAndNewRegistration",),
    "countdown-delete": (COUNTDOWN_DELETE_TEST,),
    "countdown-notification-route": ("testCountdownNotificationRouteOpensCurrentDetailAndMissingTargetList",),
    "countdown-and-yellow": (COUNTDOWN_REMINDER_LAYOUT_TEST, "testMainColorUpdatesAlreadyOpenedTimetableWithoutRelaunch"),
    "countdown-notification-context": (SETTINGS_TEST, "testNotificationControlsAndAppearance", COUNTDOWN_NOTIFICATION_TEST),
    "countdown-calendar": ("testCountdownRegistersFollowsCalendarAndKeepsSourceWarningsConsistent",),
    "parallel-recovery": ("testParallelRecoveryKeepsBothLessonsInPreviewAndFormalAnalysis",),
    # 47800801613: both stopped on UI queries while the app main thread stayed busy.
    "change-review": ("testChangeReviewShowsInvalidItemAndPreviewFailure",
                      "testPartialChangeReviewKeepsConfirmedDraftAndNamesUnresolvedScope"),
    "countdown-progress": (COUNTDOWN_PROGRESS_TEST,),
    "countdown": ("testCountdownRegistersFollowsCalendarAndKeepsSourceWarningsConsistent",
                  COUNTDOWN_NOTIFICATION_TEST, COUNTDOWN_REMINDER_LAYOUT_TEST),
    "week-change-details": ("testChangedRoomInHomeWeekAndList", "testHomeTimetableAndWeekCalendar", "testMergedCardsFromAllSources"),
    "merged-lesson-cards": ("testMergedCardsFromAllSources",),
    "week-layout": ("testSharedTimetableRectanglesFollowVisibleOverlap",
                    "testTimetableWeekWarningsStackAboveACompactHeaderAndClearAfterSavedRecovery"),
    "rows-context": ("testAuxiliaryReadFailuresKeepLessonsAndWarnUntilFilesRecover",
                     "testChangeRowsRequireSelectionAndConfirmationAndPersistAfterRelaunch"),
    "input-delivery": ("testSettingsAccountDataAndFileDetails", VOICEOVER_TEST),
    "file-details": (
        "testFileFailuresKeepResultsAndStayInTheirOwnDetails",
        "testSetupCanBeSkippedAndOffersAllFiles",
    ),
    "updates": (
        "testEventCacheCorruptionKeepsHealthyYearAndAllowsExplicitRepair",
        "testHomeAndTimetableDetailsCloseForSavedUpdatesButRemainDuringBusyWork",
    ),
    "auxiliary-store": ("testAuxiliaryReadFailuresKeepLessonsAndWarnUntilFilesRecover",),
    "event-cache-input": ("testEventAvailabilityUsesCurrentDayAndAllSevenWeekDates",
                          "testEventCacheCorruptionKeepsHealthyYearAndAllowsExplicitRepair"),
    "timetable-clocks": ("testTimetableCommonClocksAndEventOnlyWeekScale",),
    "home-boundaries": ("testHomeClockSettingChangesAcrossBoundariesUpdateTheActualInProgressLabel",),
    "home-launch": ("testChangedAccountDataNoticeOpensSharedAcquisition",
                    "testHomeTimetableAndWeekCalendar"),
}
# Balanced using measured case durations, including the three OS size reruns.
WARNING_SHARDS = ("W1", "W2")
SHARDS = {
    "A": (
        "testHomeClockSettingChangesAcrossBoundariesUpdateTheActualInProgressLabel",
        "testTimetableCommonClocksAndEventOnlyWeekScale",
        "testUsageHelpIsOrganizedByTask",
        "testLegalDocumentsAndIndividualLicenses",
        "testFileFailuresKeepResultsAndStayInTheirOwnDetails",
        "testFirstFailedSpecialDocumentsWarnOnHomeAndWeekAndOpenTheirDetails",
        "testSettingsClassSelectionSharesTimetablePreference",
        "testChangedRoomInHomeWeekAndList",
        "testMergedCardsFromAllSources",
        "testEmptyDataCanBeConfigured",
        "testRetentionMarkerRecoversAutomaticallyAndPreservesOriginals",
        "testChangedDataProducesOneLocalNotification",
        SCHOOL_COUNTDOWN_NOTIFICATION_TEST,
        "testSettingsGroupsAndCompactDataOverviews",
        "testStatusScreenUsesPublicResourcesAndDataRoutes",
        "testStatusDayDetailsSwitchDaysAndUseASheetForLargeText",
        "testLateMakeUpLessonsAddPeriodRowsOnlyToTheirWeek",
        "testRecoveryClosingKeepsFormalAndModelManagementIsAccessible",
        "testHomeAndTimetableDetailsCloseForSavedUpdatesButRemainDuringBusyWork",
        "testEventCacheCorruptionKeepsHealthyYearAndAllowsExplicitRepair",
        "testEventAvailabilityUsesCurrentDayAndAllSevenWeekDates",
        "testAuxiliaryReadFailuresKeepLessonsAndWarnUntilFilesRecover",
        "testCountdownCorruptStorageAllowsConfirmedRecoveryAndNewRegistration",
        COUNTDOWN_DELETE_TEST,
        "testCountdownNotificationRouteOpensCurrentDetailAndMissingTargetList",
        "testChangeRowsRequireSelectionAndConfirmationAndPersistAfterRelaunch",
        "testChangedAccountDataNoticeOpensSharedAcquisition",
        "testConsecutiveWeekPullsTrackOverlappingContactsWithoutRepeating",
    ),
    "B": (
        "testMainColorUpdatesAlreadyOpenedTimetableWithoutRelaunch",
        WEEK_MOTION_TEST,
        "testSettingsAccountDataAndFileDetails",
        "testUpdatedWeekdayExclusionsCarryOverAndResolveInGroups",
        "testStoredChangeTargetsRecoverWithoutSelectingTheWorkbook",
        "testCountdownRegistersFollowsCalendarAndKeepsSourceWarningsConsistent",
        COUNTDOWN_REMINDER_LAYOUT_TEST,
        COUNTDOWN_PROGRESS_TEST,
        SYSTEM_SIZE_TEST,
        "testNotificationControlsAndAppearance",
        COUNTDOWN_NOTIFICATION_TEST,
        "testTimetableDynamicTypeScalesAndRestoresStandardLayout",
        "testSetupCanBeSkippedAndOffersAllFiles",
        "testLinkPreferencesSurviveRelaunch",
        "testHomeTimetableAndWeekCalendar",
        "testPersonalEventsFollowTheLinkTheCalendarsAndEachLayer",
        "testACalendarAddedByItsAddressShowsItsEventsWithoutTheLink",
        "testLessonSyllabusStaysOpenAndReturnsToTheLesson",
        "testLearningTabShowsTheSyllabusAndSearchesSubjectsAndLinks",
        "testLearningTabAsksForTheClassUntilTheDepartmentIsKnown",
        "testLearningTabDoesNotAskForTheClassWithoutADistributedSyllabus",
        "testWithoutADistributedSyllabusOnlyTheLinksAndThePlainLessonRemain",
        "testAFailedSyllabusIsShownInSettingsAndByTheStatusCheck",
        VOICEOVER_TEST,
        "testSpecialRecoveryShowsMergedAndDifferentDayClocksBeforeAdoption",
        "testRecoveryPreviewOriginalBlankFieldsAndExplicitAdoption",
        "testRecoveryImageOnlyPDFUsesNativeOCRAndTopLeftRaster",
        "testRecoveryOCRTimesAndCancellationAreRecorded",
        "testParallelRecoveryKeepsBothLessonsInPreviewAndFormalAnalysis",
    ),
    "W1": (
        "testSharedTimetableRectanglesFollowVisibleOverlap",
        TIMETABLE_WARNING_TEST,
        *SERVICE_WARNING_TESTS,
        "testWeekChangeRoutesKeepUnresolvedTimesInTheirDetails",
        "testDistributedFailuresKeepSavedDataAndClearAfterRetry",
        "testAuthenticationFailureIsVisibleInSettingsAndSetup",
        "testLinksCacheAndPreferencesWarningsRemainDistinct",
        "testFirstAcquisitionFailureOpensRecoveryFromListAndSetup",
        "testCountdownEditorWarningsMatchNativeInputsAndFailedWrite",
        "testCountdownRecoveryFailuresKeepOriginalStorage",
        "testCountdownLegacyMigrationFailurePreservesSavedOrigin",
        "testCountdownSourceFetchAndOriginWarnings",
        "testCountdownClassOriginReadFailure",
        "testNotificationWarningAfterAuthorizationErrors",
    ),
    "W2": (
        *RECOVERY_WARNING_TESTS,
        "testUnopenableSavedPDFShowsRecoveryGuidance",
        "testUnhandledLinkAndBundleErrorsShowTheirOwnMessages",
        "testFileDetailWarningsDistinguishParseAndAcquisitionFailures",
        "testMaterialsStoreReadFailureDoesNotBecomeUnselected",
        "testFileOperationShowsCancellationAndSaveFailure",
        "testMaterialsExplainPartialRecoveryAndKeepTheHealthyDocument",
        "testPreviouslySavedScopeAndLegacyTimetableWarningsAreReadable",
        "testFirstTimetableAcquisitionFailureExplainsReselection",
        "testCampusLinksAppearAtSchoolAndStayAwayFromIt",
        "testArtElectiveChoiceNarrowsTheTimetable",
        "testSetupOpensTheFileListAndContinuesWhereItWasLeft",
        "testSetupAndMaterialsCancelTheNativeFilePicker",
        "testRetentionShowsStoreReadFailureAndPeriodChangeConfirmation",
        "testMainTabsStayReadableInPortraitAndLandscape",
    ),
}

def probe_groups():
    # Importing the shared execution-identity validator is independent of
    # selecting the localization evidence checkpoints.
    owners = json.loads((ROOT / "tests/ui-warning-evidence.json").read_text(encoding="utf-8"))["captures"]
    native_delivery = {"testChangedDataProducesOneLocalNotification", COUNTDOWN_NOTIFICATION_TEST,
                       SCHOOL_COUNTDOWN_NOTIFICATION_TEST}
    return PROBE_GROUPS | {f"localization-errors-{shard}": tuple(test for test in tests if test in owners or test in native_delivery)
                           for shard, tests in SHARDS.items()}


REQUIRED_JOBS = frozenset(
    f"Application iOS {ios} UI {shard}" for ios in (26, 27) for shard in SHARDS
)
WARNING_ROUTE_JOBS = frozenset(f"Application iOS {ios} UI {shard}" for ios in (26, 27) for shard in WARNING_SHARDS)
MANUAL_CASES = (
    "testOneCorrectionRequiresUncheckedAcknowledgementAndSurvivesBackground",
    "testChangedOriginalCannotSubmitOrReplaceLastGood",
    "testThreeFieldsRequireEachAcknowledgementAndFourRefuses",
    "testSelectedHighConfidenceFieldsRetainInputsRejectFourthAndSurviveRelaunch",
    "testWithdrawnOptionalCorrectionFreesSlotAndStaysOutOfAdoption",
)
# 2026-12-20 (CI stage 2): each job runs one group of cases on one build and simulator.
# Two groups of about 30 minutes each (run 50563866445) became one group of about 60 minutes
# (user decision, 2026-12-20), so a run boots one simulator per OS and language for these cases.
# Each case still uploads its own evidence artifact (case1..case5 in the workflows).
MANUAL_GROUPS = {
    "group-1": ("testWithdrawnOptionalCorrectionFreesSlotAndStaysOutOfAdoption",
                "testThreeFieldsRequireEachAcknowledgementAndFourRefuses",
                "testChangedOriginalCannotSubmitOrReplaceLastGood",
                "testOneCorrectionRequiresUncheckedAcknowledgementAndSurvivesBackground",
                "testSelectedHighConfidenceFieldsRetainInputsRejectFourthAndSurviveRelaunch"),
}
MANUAL_UPLOAD_SLOTS = 5
assert sorted(case for cases in MANUAL_GROUPS.values() for case in cases) == sorted(MANUAL_CASES)
assert all(len(cases) <= MANUAL_UPLOAD_SLOTS for cases in MANUAL_GROUPS.values())


def manual_selection(name):
    """The cases one manual job runs: a single case (older runs) or a group."""
    if name in MANUAL_GROUPS:
        return MANUAL_GROUPS[name]
    if name in MANUAL_CASES:
        return (name,)
    raise ValueError("Invalid manual UI case selection")


def manual_matrix_entry(group):
    """Workflow matrix fields of a grouped manual job; case1..case5 name its evidence uploads."""
    cases = MANUAL_GROUPS[group]
    return {"group": group, **{f"case{index}": (cases[index - 1] if index <= len(cases) else "")
                               for index in range(1, MANUAL_UPLOAD_SLOTS + 1)}}


MANUAL_REQUIRED_JOBS = frozenset(
    f"Manual correction iOS {ios} / {group}" for ios in (26, 27) for group in MANUAL_GROUPS
)
ALL_UI_REQUIRED_JOBS = REQUIRED_JOBS | MANUAL_REQUIRED_JOBS
RESULT = re.compile(
    r"Test Case '-\[PickerTapChecks\.ApplicationChecks (test\w+)\]' "
    r"(passed|skipped|failed) \([\d.]+ seconds\)\."
)


def validate_source(source):
    fixtures = re.search(r"(?ms)^ +let initialConditions: \[String: \[String\]\] = \[\n(.*?)^ +\]$", source)
    if fixtures is None:
        raise ValueError("UI launch fixture declarations are missing")
    fixture_keys = Counter(re.findall(r'(?m)^ +"(test\w+)":\s*\[', fixtures[1]))
    duplicates = sorted(key for key, count in fixture_keys.items() if count > 1)
    if duplicates:
        raise ValueError(f"Duplicate UI launch fixture keys: {duplicates}")
    declared = Counter(re.findall(r"\bfunc\s+(test\w+)\s*\(", source))
    if unknown := sorted(fixture_keys.keys() - declared.keys()):
        raise ValueError(f"Unknown UI launch fixture keys: {unknown}")
    # Explicit performance diagnoses are selectable on both iOS runtimes.
    # Their environment-dependent measurements do not form a release gate.
    selected = Counter(test for tests in (*SHARDS.values(), ISOLATED_WARNING_TESTS, *LOCALIZATION_PROBES.values(),
                                           PERFORMANCE_PROBE_TESTS)
                       for test in tests)
    if any(count != 1 for count in selected.values()):
        raise ValueError("UI manifest contains duplicate tests")
    # VoiceOver has one implementation per conditional compilation branch.
    if any(count != (2 if test == VOICEOVER_TEST else 1)
           for test, count in declared.items()):
        raise ValueError("Unexpected duplicate XCTest declaration")
    if set(declared) != set(selected):
        raise ValueError(f"UI manifest differs from source: "
                         f"missing={sorted(set(declared) - set(selected))}, "
                         f"obsolete={sorted(set(selected) - set(declared))}")


def selected_tests(shard):
    if shard == "all":
        return tuple(test for tests in SHARDS.values() for test in tests)
    return SHARDS[shard]


def only_selected(tests, value=None):
    """Keep only the tests a selected CI run chose (tools/ci_scope.py); empty means every test."""
    value = os.environ.get("TKPK_UI_ONLY_TESTS", "") if value is None else value
    if not value:
        return tuple(tests)
    chosen = set(value.split(","))
    kept = tuple(test for test in tests if test in chosen)
    if not kept:
        raise SystemExit("No selected UI test belongs to this job")
    return kept


def phase_tests(tests, phase):
    if phase == "all":
        return tuple(tests)
    if phase == "notifications":
        return tuple(test for test in tests if test in NATIVE_NOTIFICATION_CASES)
    ordinary = tuple(test for test in tests if test not in NATIVE_NOTIFICATION_CASES)
    if phase == "remaining":
        return ordinary
    if phase == "week-motion":
        return tuple(test for test in ordinary if test == WEEK_MOTION_TEST)
    if phase == "settings":
        return tuple(test for test in ordinary if test == SETTINGS_TEST)
    if phase == "voiceover":
        return tuple(test for test in ordinary if test == VOICEOVER_TEST)
    if phase in ("before-settings", "after-settings"):
        return tuple(test for test in ordinary if test not in (SETTINGS_TEST, VOICEOVER_TEST, WEEK_MOTION_TEST)
                     and (test < SETTINGS_TEST) == (phase == "before-settings"))
    raise ValueError("Unknown UI runner phase")


def runner_phases(tests):
    # Run the timing-sensitive motion before recovery/OCR and use distinct
    # XCTest Runner sessions for the relaunch switch and VoiceOver scenarios.
    phases = INPUT_PHASES if SETTINGS_TEST in tests or VOICEOVER_TEST in tests else (
        "remaining", "notifications")
    return tuple(phase for phase in phases if phase_tests(tests, phase))


def validate_execution_identities(log, expected, simulator, runtime, suite):
    """Bind every selected UI case to its actual guest Runner, never a preflight."""
    version = re.fullmatch(r"com\.apple\.CoreSimulator\.SimRuntime\.iOS-(26|27)-(\d{1,2})(?:-iPhone\d{1,3}-\d{1,3})?", runtime)
    if not expected or version is None or suite not in ("ApplicationChecks", "ManualAssistanceChecks", "MaterialPickerTapChecks"):
        raise ValueError("Invalid UI execution identity scope")
    target = uuid.UUID(simulator)
    records = re.findall(r"(?m)^[ \t]*TAKUPOKE_UI_EXECUTION_IDENTITY ([^\r\n]+)$", log)
    # One identity per run: a case retried once at the end of the job (ui_retry.py) has two.
    results = re.findall(r"Test Case '-\[PickerTapChecks\." + re.escape(suite)
                         + r" (test\w+)\]' (passed|failed|skipped) \(", log)
    runs = Counter(expected)
    if results:
        retry_results(results, list(expected))
        runs = Counter(test for test, _ in results)
    if len(records) != sum(runs.values()):
        raise ValueError("Each UI case run requires exactly one native identity")
    cases = []
    def unique_object(pairs):
        value = dict(pairs)
        if len(value) != len(pairs):
            raise ValueError("Duplicate identity fields")
        return value
    for raw in records:
        try:
            if len(raw.encode()) > 4096:
                raise ValueError("Oversized identity")
            value = json.loads(raw, object_pairs_hook=unique_object)
            if set(value) != {"case", "udid", "runtime", "simulatorCompileTarget", "pid"}:
                raise ValueError("Invalid identity fields")
            case = re.fullmatch(r"-\[PickerTapChecks\." + re.escape(suite) + r" (test\w+)\]", value["case"])
            actual_version = re.fullmatch(r"(\d{1,2})\.(\d{1,2})\.(\d{1,3})", value["runtime"])
            if (case is None or not isinstance(value["udid"], str) or uuid.UUID(value["udid"]) != target
                    or value["simulatorCompileTarget"] is not True or type(value["pid"]) is not int
                    or not 0 < value["pid"] < 2**31 or actual_version is None
                    or tuple(map(int, actual_version.groups()[:2])) != tuple(map(int, version.groups()))):
                raise ValueError("UI execution identity differs from the owned target")
            cases.append(case.group(1))
        except (ValueError, TypeError, KeyError, AttributeError):
            raise ValueError("Invalid native UI execution identity") from None
    if Counter(cases) != runs:
        raise ValueError("Native UI identities differ from selected cases")


# 2026-12-15 (user decision): a failed case is retried once at the end of its job
# (tools/ui_retry.py). A case therefore has one result, or a failure followed later in the log by
# its single retry. Every retry is reported (TAKUPOKE_UI_RETRIED) and never hidden.


def retry_results(results, expected):
    """Map each expected case to the outcomes of its runs and list the retried cases.

    `results` are (test, status) pairs in log order and `expected` lists each selected run (a case
    may be selected more than once). Every first run precedes every deferred retry
    (tools/ui_retry.py runs them at the end of the job), so a case's first len(selected) results
    are its runs and any later results are the single retries of its failed runs, in order. A
    retry of a passed run, a partial retry, or a missing or unexpected case is rejected.
    """
    wanted = Counter(expected)
    runs = {}
    for test, status in results:
        runs.setdefault(test, []).append(status)
    if set(runs) != set(wanted):
        raise ValueError(f"XCTest completion differs from selection: { {t: len(r) for t, r in runs.items()} }")
    final, retried = {}, []
    for test, statuses in runs.items():
        count = wanted[test]
        originals, retries = statuses[:count], statuses[count:]
        failures = [index for index, status in enumerate(originals) if status == "failed"]
        if len(originals) != count or (retries and len(retries) != len(failures)):
            raise ValueError(f"XCTest completion differs from selection: {test} {statuses}")
        outcomes = list(originals)
        for index, status in zip(failures, retries):
            outcomes[index] = status
        if retries:
            retried.append(test)
        final[test] = outcomes
    return final, sorted(retried)


def validate_results(log, expected, ios):
    final, retried = retry_results(RESULT.findall(log), expected)
    for test in retried:
        print(f"TAKUPOKE_UI_RETRIED {test} outcomes={','.join(final[test])}", flush=True)
    for test, outcomes in final.items():
        required = "skipped" if test == VOICEOVER_TEST and ios == 26 else "passed"
        for status in outcomes:
            if status != required:
                raise ValueError(f"Unexpected XCTest result: {test} {status}, expected {required}")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--shard", choices=(*SHARDS, "all"), default="all")
    parser.add_argument("--mode", choices=("selectors", "system-size", "verify", "phases"), required=True)
    parser.add_argument("--phase", choices=("all", "remaining", *INPUT_PHASES), default="all")
    parser.add_argument("--log", type=Path)
    parser.add_argument("--ios", type=int, choices=(26, 27))
    parser.add_argument("--system-size-only", action="store_true")
    parser.add_argument("--relaunch-probe", action="store_true")
    groups = probe_groups()
    parser.add_argument("--probe-case", choices=(*RELAUNCH_PROBE_TESTS, *groups))
    parser.add_argument("--runner-log", action="store_true")
    args = parser.parse_args()
    validate_source(check_source())
    if args.relaunch_probe and (args.shard != "all" or args.system_size_only):
        parser.error("Relaunch probe is separate from full shards and system-size checks")
    if args.probe_case and not args.relaunch_probe:
        parser.error("A focused case is only allowed in the diagnostic probe")
    if args.runner_log and args.system_size_only:
        parser.error("A complete runner log is separate from a single system-size check")
    tests = RELAUNCH_PROBE_TESTS if args.relaunch_probe else selected_tests(args.shard)
    if args.probe_case:
        tests = groups.get(args.probe_case, (args.probe_case,))
    tests = only_selected(tests)
    if args.phase != "all" and (args.runner_log or args.system_size_only):
        parser.error("Runner and OS size verification require the full selection")
    if args.mode == "phases" and args.phase != "all":
        parser.error("Runner phases require the full selection")
    tests = phase_tests(tests, args.phase)
    if args.mode == "phases":
        for phase in runner_phases(tests):
            print(phase)
    elif args.mode == "selectors":
        for test in tests:
            print("-only-testing:PickerTapChecks/ApplicationChecks/" + test)
    elif args.mode == "system-size":
        print("1" if SYSTEM_SIZE_TEST in tests else "0")
    else:
        if args.log is None or args.ios is None:
            parser.error("verify requires --log and --ios")
        if args.system_size_only:
            if SYSTEM_SIZE_TEST not in tests:
                parser.error("OS size check is not assigned to this shard")
            tests = (SYSTEM_SIZE_TEST,)
        if args.runner_log and SYSTEM_SIZE_TEST in tests:
            tests += (SYSTEM_SIZE_TEST,) * 3
        validate_results(args.log.read_text(encoding="utf-8", errors="replace"), tests, args.ios)
        print(f"Verified {len(tests)} XCTest completions on iOS {args.ios}.")


if __name__ == "__main__":
    main()
