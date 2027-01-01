import XCTest
import UIKit
import CryptoKit

final class ApplicationChecks: SimulatorIdentityTestCase {
    var app: XCUIApplication!
    private(set) var browserFixture: LoopbackBrowserFixture?
    /// Created by the check to let the held file worker return.
    let fileRelease = FileManager.default.temporaryDirectory.appendingPathComponent("file-release-" + UUID().uuidString)
    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--reset-fixture"] + NativeUILanguage.launchArguments
        let initialConditions: [String: [String]] = [
            "testMainColorUpdatesAlreadyOpenedTimetableWithoutRelaunch": [
                "--theme-probe", "--light-theme-probe", "--normal-only", "--fixture-input-trace",
            ],
            "testPreparedWeeksMoveContinuouslyAndKeepTheirHeadersStable": [
                "--grid-probe", "--normal-only", "--events-only", "--week-motion-probe", "--fixture-input-trace",
            ],
            "testConsecutiveWeekPullsTrackOverlappingContactsWithoutRepeating": [
                "--grid-probe", "--normal-only", "--events-only", "--week-sequence-probe", "--fixture-input-trace",
            ],
            "testHomeClockSettingChangesAcrossBoundariesUpdateTheActualInProgressLabel": ["--home-clock-boundary", "--normal-only"],
            "testLinkPreferencesSurviveRelaunch": ["--fixture-input-trace", "--fixture-link-press-trace", "--loopback-browser-fixture"],
            "testLessonSyllabusStaysOpenAndReturnsToTheLesson": [
                "--normal-only", "--loopback-browser-fixture", "--syllabus-browser-fixture",
            ],
            "testLearningTabShowsTheSyllabusAndSearchesSubjectsAndLinks": ["--normal-only", "--syllabus-pages"],
            "testLearningTabAsksForTheClassUntilTheDepartmentIsKnown": ["--only-distributed-data", "--syllabus-pages"],
            "testLearningTabDoesNotAskForTheClassWithoutADistributedSyllabus": ["--only-distributed-data"],
            "testWithoutADistributedSyllabusOnlyTheLinksAndThePlainLessonRemain": ["--normal-only"],
            "testAFailedSyllabusIsShownInSettingsAndByTheStatusCheck": ["--syllabus-pages-unavailable"],
            "testMainTabsStayReadableInPortraitAndLandscape": ["--syllabus-pages"],
            "testSettingsAccountDataAndFileDetails": ["--ai-feature-probe", "--fixture-input-trace"],
            "testDistributedFailuresKeepSavedDataAndClearAfterRetry": ["--warning-network-failure"],
            "testAuthenticationFailureIsVisibleInSettingsAndSetup": ["--warning-authentication-failure"],
            "testUnopenableSavedPDFShowsRecoveryGuidance": ["--warning-corrupt-original"],
            "testLinksCacheAndPreferencesWarningsRemainDistinct": [
                "--warning-links-cache-unreadable", "--warning-links-preferences-unreadable", "--warning-network-failure",
            ],
            "testUnhandledLinkAndBundleErrorsShowTheirOwnMessages": [
                "--warning-unhandled-link", "--warning-bundle-unreadable",
            ],
            "testFileDetailWarningsDistinguishParseAndAcquisitionFailures": ["--warning-material-parse-failures"],
            "testPreviouslySavedScopeAndLegacyTimetableWarningsAreReadable": [
                "--warning-legacy-timetable", "--normal-only", "--auxiliary-store-day",
            ],
            "testFirstTimetableAcquisitionFailureExplainsReselection": ["--warning-first-timetable-acquisition"],
            "testWeekChangeRoutesKeepUnresolvedTimesInTheirDetails": ["--warning-unresolved-change-time"],
            "testIPadShowsTheTimetableSidePaneAndLinkColumns": ["--link-columns"],
            "testMaterialsStoreReadFailureDoesNotBecomeUnselected": ["--warning-material-store-unreadable"],
            "testFileOperationShowsCancellationAndSaveFailure": ["--warning-file-waiting"],
            "testMaterialsExplainPartialRecoveryAndKeepTheHealthyDocument": ["--warning-partial-special-store"],
            "testFirstAcquisitionFailureOpensRecoveryFromListAndSetup": ["--empty-fixture", "--warning-network-failure"],
            "testCampusLinksAppearAtSchoolAndStayAwayFromIt": ["--outside-school"],
            "testArtElectiveChoiceNarrowsTheTimetable": ["--art-elective", "--normal-only", "--widget-snapshot"],
            "testSetupAndMaterialsCancelTheNativeFilePicker": ["--empty-fixture"],
            "testSetupCanBeSkippedAndOffersAllFiles": ["--setup-file-list"],
            "testNativeLocalizedSupportAndSetupRoutes": ["--setup-file-list"],
            "testSetupOpensTheFileListAndContinuesWhereItWasLeft": [
                "--setup", "--empty-fixture", "--setup-file-list", "--loopback-browser-fixture",
            ],
            "testTimetableTimesRevisionFailureKeepsSavedTimes": [
                "--warning-times-revision", "--only-distributed-data", "--fixture-input-trace",
            ],
            "testSchoolEventsFirstFetchFailureAndRecovery": [
                "--warning-events-first", "--only-distributed-data", "--fixture-input-trace",
            ],
            "testSchoolEventsCachedFetchFailurePreservesResult": [
                "--warning-events-cached", "--only-distributed-data", "--fixture-input-trace",
            ],
            "testSchoolEventsCancellationKeepsRetryAvailable": [
                "--warning-events-cancelled", "--only-distributed-data", "--fixture-input-trace",
            ],
            "testSchoolEventsSaveFailureAllowsRetry": [
                "--warning-events-save", "--only-distributed-data", "--fixture-input-trace",
            ],
            "testSchoolEventsSourceUnverifiedPreservesResult": [
                "--warning-events-source", "--only-distributed-data", "--fixture-input-trace",
            ],
            "testStatusShowsDeviceNetworkAndStorageFailures": [
                "--warning-device-offline", "--only-distributed-data", "--fixture-input-trace", "--auxiliary-store-failures",
            ],
            "testStatusShowsExpiredFunctionWithFreshSibling": [
                "--warning-functional-stale", "--only-distributed-data", "--fixture-input-trace",
            ],
            "testStatusShowsActiveAndResolvedIncidents": [
                "--warning-service-incidents", "--only-distributed-data", "--fixture-input-trace",
            ],
            "testStatusMonitoringFailureRetainsPreviousResult": [
                "--warning-service-monitoring", "--only-distributed-data", "--fixture-input-trace",
            ],
            "testStatusShowsPublisherUpdateWaiting": [
                "--warning-event-publisher", "--only-distributed-data", "--fixture-input-trace",
            ],
            "testSettingsGroupsAndCompactDataOverviews": ["--fixture-input-trace"],
            "testStatusScreenUsesPublicResourcesAndDataRoutes": ["--fixture-input-trace", "--only-distributed-data"],
            "testStatusDayDetailsSwitchDaysAndUseASheetForLargeText": ["--only-distributed-data", "--type-size-control"],
            "testLateMakeUpLessonsAddPeriodRowsOnlyToTheirWeek": ["--grid-probe", "--late-periods"],
            "testRetentionMarkerRecoversAutomaticallyAndPreservesOriginals": ["--retention-corrupt"],
            "testRetentionShowsStoreReadFailureAndPeriodChangeConfirmation": ["--warning-retention-unreadable"],
            "testSharedTimetableRectanglesFollowVisibleOverlap": [
                "--grid-probe", "--normal-only", "--week-overlap-layout", "--fixture-input-trace",
            ],
            "testTimetableWeekWarningsStackAboveACompactHeaderAndClearAfterSavedRecovery": [
                "--grid-probe", "--first-failed-special", "--week-warning-layout", "--fixture-input-trace",
            ],
            "testTimetableDynamicTypeScalesAndRestoresStandardLayout": ["--grid-probe"],
            "testTimetableUsesSystemTextSize": ["--grid-probe", "--system-text-size", "--fixture-input-trace"],
            "testMergedCardsFromAllSources": ["--fixture-input-trace", "--grid-probe", "--multi-source-week-evidence"],
            "testTimetableCommonClocksAndEventOnlyWeekScale": ["--grid-probe", "--normal-only"],
            "testEmptyDataCanBeConfigured": ["--empty-fixture"],
            "testChangedAccountDataNoticeOpensSharedAcquisition": ["--updated-revisions"],
            "testFileFailuresKeepResultsAndStayInTheirOwnDetails": ["--failed-refresh"],
            "testFirstFailedSpecialDocumentsWarnOnHomeAndWeekAndOpenTheirDetails": ["--first-failed-special"],
            "testVoiceOverReadsTimetableCard": ["--mapped-names"],
            "testNotificationControlsAndAppearance": ["--theme-probe", "--notification-permission-probe", "--fixture-input-trace"],
            "testChangedDataProducesOneLocalNotification": ["--notification-permission-probe", "--fixture-input-trace"],
            "testNativeLocalizedBackgroundUpdateDeliversOneAndMultipleChanges": [
                "--localized-background-notifications", "--notification-permission-probe", "--fixture-input-trace",
            ],
            "testNativeSettingsLanguageChangeDeliversExistingCountdownOnce": [
                "--notification-permission-probe", "--fixture-input-trace",
            ],
            "testRecoveryPreviewOriginalBlankFieldsAndExplicitAdoption": ["--recovery-preview"],
            "testParallelRecoveryKeepsBothLessonsInPreviewAndFormalAnalysis": [
                "--recovery-preview", "--recovery-parallel",
            ],
            "testRecoveryClosingKeepsFormalAndModelManagementIsAccessible": ["--recovery-preview"],
            "testSpecialRecoveryShowsMergedAndDifferentDayClocksBeforeAdoption": [
                "--recovery-preview", "--recovery-exam", "--fixture-input-trace",
            ],
            "testRecoveryImageOnlyPDFUsesNativeOCRAndTopLeftRaster": ["--recovery-ocr-probe"],
            "testRecoveryOCRTimesAndCancellationAreRecorded": ["--recovery-timing-probe"],
            "testHomeAndTimetableDetailsCloseForSavedUpdatesButRemainDuringBusyWork": [
                "--selection-snapshot", "--normal-only",
            ],
            "testAuxiliaryReadFailuresKeepLessonsAndWarnUntilFilesRecover": ["--auxiliary-store-failures", "--auxiliary-store-day", "--normal-only"],
            "testEventCacheCorruptionKeepsHealthyYearAndAllowsExplicitRepair": ["--events-cache-corrupt", "--fixture-input-trace", "--fixture-year-input-trace"],
            "testEventAvailabilityUsesCurrentDayAndAllSevenWeekDates": [
                "--events-year-coverage", "--normal-only",
            ],
            "testChangedRoomInHomeWeekAndList": ["--comparison", "--widget-snapshot"],
            "testPersonalEventsFollowTheLinkTheCalendarsAndEachLayer": ["--widget-snapshot"],
            "testLargeWorkbookAcceptsInputAndClosesDuringVerification": ["--workbook-performance", "--fixture-input-trace"],
            "testLargeServiceStatusDecodesWhileMainActorCanLeaveAndReload": ["--status-performance", "--only-distributed-data", "--fixture-input-trace"],
            "testMappingLookupWeekConstructionAndMemoryForSmallAndNearLimitRules": ["--mapping-performance", "--mapping-performance-seed"],
            "testChangeRowsRequireSelectionAndConfirmationAndPersistAfterRelaunch": ["--change-row-skip", "--fixture-input-trace"],
            "testStoredChangeTargetsRecoverWithoutSelectingTheWorkbook": ["--change-target-upgrade", "--fixture-input-trace"],
            "testPartialChangeReviewKeepsConfirmedDraftAndNamesUnresolvedScope": ["--change-target-upgrade", "--fixture-input-trace"],
            "testUpdatedWeekdayExclusionsCarryOverAndResolveInGroups": ["--change-weekday-carryover", "--fixture-input-trace"],
            "testScheduledCountdownReservationsUseNativeCenterAndCancelOnlyTheirOwnAfterRelaunch": ["--countdown-notifications"],
            "testSchoolCountdownReservesBothLaterPeriodsWhileCurrentPeriodIsDisplayed": ["--countdown-school-notices", "--events-v2"],
            "testCountdownReminderDayUsesSingleLineAndPersistsInBothEditors": ["--countdown-reminder-layout", "--fixture-input-trace"],
            "testCountdownShowsProgressFromAnnouncementAndRestoresEditedLabel": ["--countdown-progress", "--fixture-input-trace"],
            "testCountdownCorruptStorageAllowsConfirmedRecoveryAndNewRegistration": ["--countdown-storage-corrupt"],
            "testCountdownEditorWarningsMatchNativeInputsAndFailedWrite": [
                "--countdown-editor-warnings", "--notification-authorization-failure", "--fixture-input-trace",
            ],
            "testCountdownRecoveryFailuresKeepOriginalStorage": [
                "--countdown-storage-corrupt", "--countdown-notice-read-failure", "--countdown-reset-write-failure",
            ],
            "testCountdownLegacyMigrationFailurePreservesSavedOrigin": ["--countdown-migration-warning"],
            "testCountdownSourceFetchAndOriginWarnings": ["--countdown-source-warnings", "--events-v2", "--fixture-input-trace"],
            "testCountdownClassOriginReadFailure": ["--countdown-class-origin-warning"],
            "testNotificationWarningAfterAuthorizationErrors": ["--notification-authorization-failure", "--fixture-input-trace"],
            "testNotificationPermissionPromptAndDenial": ["--fixture-input-trace"],
            "testCountdownDeleteWriteFailureKeepsDetailAndCanRetry": ["--countdown-delete-write-failure"],
            "testCountdownNotificationRouteOpensCurrentDetailAndMissingTargetList": ["--countdown-notification-route"],
            "testCountdownRegistersFollowsCalendarAndKeepsSourceWarningsConsistent": [
                "--events-v2", "--countdown-calendar", "--countdown-source-checking", "--fixture-input-trace",
            ],
            "testRecoveryWarningsShowMissingSourceAndFailedOCR": [
                "--recovery-warning", "--recovery-warning-missing-source", "--fixture-input-trace",
            ],
            "testRecoveryWarningsShowCancellationAndRestart": [
                "--recovery-warning", "--recovery-warning-cancel", "--fixture-input-trace",
            ],
            "testRecoveryOffersToContinueAndReportsWorkThatDoesNotEnd": [
                "--recovery-warning", "--recovery-warning-ignores-cancel", "--fixture-input-trace",
            ],
            "testRecoveryModelAvailabilityAndReadFailureShowGuidance": [
                "--recovery-warning", "--recovery-warning-model", "--fixture-input-trace",
            ],
            "testRecoveryModelRuntimeFailureCanRetry": [
                "--recovery-warning", "--recovery-warning-model-runtime", "--fixture-input-trace",
            ],
            "testRecoveryAdoptionWriteFailureKeepsPreviewAndCanRetry": [
                "--recovery-preview", "--recovery-warning-adoption-write", "--fixture-input-trace",
            ],
            "testChangeReviewShowsInvalidItemAndPreviewFailure": ["--change-row-skip"],
            "testChangeReviewShowsUnusablePreviousEdit": ["--change-review-warning-conflict"],
            "testChangeReviewWriteFailureKeepsEditsAndCanRetry": ["--change-review-warning-save"],
        ]
        for (method, arguments) in initialConditions where name.contains(method) {
            app.launchArguments += arguments
        }
        if app.launchArguments.contains("--warning-file-waiting") {
            app.launchEnvironment["TKPK_FILE_RELEASE"] = fileRelease.path
        }
        if app.launchArguments.contains("--loopback-browser-fixture") {
            do {
                let fixture = try LoopbackBrowserFixture()
                browserFixture = fixture
                app.launchEnvironment["TKPK_BROWSER_FIXTURE_URL"] = fixture.url.absoluteString
            } catch {
                XCTFail("Could not start the owned loopback browser input: \(error)")
                return
            }
        }
        #if !TAKUPOKE_VOICEOVER_AUTOMATION
            if name.contains("testVoiceOverReadsTimetableCard") { return }
        #endif
        if name.contains("testRetentionMarkerRecoversAutomaticallyAndPreservesOriginals") {
            // The test first checks and dismisses the automatic recovery alert.
            launchReady(waitForReadyMarker: false)
            return
        }
        // Setup covers the ready marker at the first launch.
        if name.contains("testRetentionShowsStoreReadFailureAndPeriodChangeConfirmation")
            || name.contains("testSetupOpensTheFileListAndContinuesWhereItWasLeft") {
            launchReady(waitForReadyMarker: false)
            return
        }
        // #252: the opened inner display, or the closed phone's outer display.
        if name.contains("testDuoInner"), !setHinge(.pi) { return }
        if name.contains("testDuoOuter"), !setHinge(0) { return }
        launchReady()
        if name.contains("testNativePseudolanguageExpandsRealTabLabels") { return }
        // #252: iPad and the iPhone Duo inner display show the tabs at the top, not in a tab bar.
        XCTAssertTrue(waitForNativeTab(ui("ホーム", "Home"), in: app, timeout: 30), app.debugDescription)
    }
    override func tearDown() {
        browserFixture?.stop()
        browserFixture = nil
        try? FileManager.default.removeItem(at: fileRelease)
        super.tearDown()
    }
    /// Folds the iPhone Duo to `target` radians (0 closed, .pi flat), with XCUIDevice.hinge and XCUIHinge.angle
    /// (public in Xcode 27.3). Read by name, because the other jobs build these checks with Xcode 27.2 and 26.6.
    func setHinge(_ target: Double) -> Bool {
        let device = XCUIDevice.shared as NSObject
        guard device.responds(to: NSSelectorFromString("hinge")), let hinge = device.value(forKey: "hinge") as? NSObject else {
            XCTFail("This Xcode or device has no hinge; the iPhone Duo check needs Xcode and iOS 27.3")
            return false
        }
        func angle() -> Double { (hinge.value(forKey: "angle") as? NSNumber)?.doubleValue ?? -1 }
        let before = angle()
        hinge.setValue(NSNumber(value: target), forKey: "angle")
        let moved = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in abs(angle() - target) < 0.05 }, object: nil)
        let result = XCTWaiter.wait(for: [moved], timeout: 60)
        print("TAKUPOKE_HINGE before=\(before) target=\(target) after=\(angle())")
        guard result == .completed else {
            XCTFail("The iPhone Duo hinge did not reach \(target): \(angle())")
            return false
        }
        return true
    }

    /// The window's frame. On the opened iPhone Duo the application element keeps the portrait size
    /// (669×951) while its window and elements use the landscape one (951×669).
    var windowFrame: CGRect {
        let window = app.windows.firstMatch
        let frame = window.exists ? window.frame : .null
        return usesElementTaps && usable(frame) ? frame : app.frame
    }

    private func prepareSystemUI() -> Bool {
        // U43: a successful initial process did not prove input readiness after
        // relaunch. Observe the system surface for each single cold launch.
        let deadline = Date().addingTimeInterval(45)
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        // A terminated target can already leave SpringBoard in the foreground.
        // Do not send a redundant hardware command into a ready system surface.
        let needsHome = system.state != .runningForeground
        print("UI_AUTOMATION_PREPARATION home-if-needed;sent=\(needsHome ? 1:0);scope=cold-launch;target-not-prelaunched")
        if needsHome { XCUIDevice.shared.press(.home) }
        var observedFrame = CGRect.null
        var observedState = -1
        let ready = expectation(for: NSPredicate { _, _ in
            guard Date() <= deadline else { return false }
            let state = system.state
            observedState = Int(state.rawValue)
            guard state == .runningForeground else { return false }
            observedFrame = system.frame
            return self.usable(observedFrame) && Date() <= deadline
        }, evaluatedWith: system)
        let remaining = deadline.timeIntervalSinceNow
        guard remaining > 0, XCTWaiter.wait(for: [ready], timeout: remaining) == .completed,
            Date() <= deadline else {
            print("UI_AUTOMATION_PREPARATION failed;state=\(observedState);frame=\(observedFrame)")
            XCTFail("System UI did not respond before this cold target launch")
            return false
        }
        print("UI_AUTOMATION_READY state=\(observedState);frame=\(observedFrame)")
        return true
    }
    func launchReady(waitForReadyMarker: Bool = true) {
        // One launch after confirmed process termination. A persistence check
        // must not overlap the previous process or be rescued by a relaunch.
        if app.state != .notRunning { app.terminate() }
        guard app.wait(for: .notRunning, timeout: 45) else {
            XCTFail("Previous fixture process did not terminate")
            return
        }
        guard prepareSystemUI() else { return }
        print("UI_LAUNCH terminated; starting one new process")
        app.launch()
        guard app.wait(for: .runningForeground, timeout: 45) else {
            XCTFail("New fixture process did not enter foreground")
            return
        }
        if waitForReadyMarker {
            confirmNativeLocale(in: app)
        }
    }
    func screen(_ title: String) {
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 10), app.debugDescription)
    }

    func observedCaptureLabel(_ anchor: XCUIElement) -> String {
        let label = anchor.label
        if !label.isEmpty { return label }
        let text = anchor.staticTexts.firstMatch
        if text.exists, !text.label.isEmpty { return text.label }
        let header = app.navigationBars.firstMatch
        if header.exists, !header.label.isEmpty { return header.label }
        return ""
    }

    func captureWarningEvidence(_ id: String, anchor: XCUIElement, viewport: CGRect? = nil,
                                textSize: String? = nil, systemScreen: Bool = false) {
        let target = viewport ?? bodyViewport()
        let foreground = app.state == .runningForeground ||
            (systemScreen && XCUIApplication(bundleIdentifier: "com.apple.springboard").state == .runningForeground)
        guard foreground, contained(anchor, in: target) else {
            print("TAKUPOKE_VIEWPORT_INPUTS anchor=\(anchor.exists ? "\(anchor.frame)" : "missing") target=\(target)")
            printViewportInputs("capture-" + id)
            XCTFail("The required warning screenshot anchor is not visible: " + id)
            return
        }
        let screenshot = systemScreen ? XCUIScreen.main.screenshot() : app.screenshot()
        saveWarningEvidence(id, screenshot: screenshot, label: observedCaptureLabel(anchor), textSize: textSize)
    }
}
