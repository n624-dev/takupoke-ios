import XCTest
import UIKit
import CryptoKit

final class ApplicationChecks: SimulatorIdentityTestCase {
    var app: XCUIApplication!
    private var browserFixture: LoopbackBrowserFixture?
    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["--reset-fixture", "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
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
            "testSettingsAccountDataAndFileDetails": ["--ai-feature-probe", "--fixture-input-trace"],
            "testSettingsGroupsAndCompactDataOverviews": ["--fixture-input-trace"],
            "testStatusScreenUsesPublicResourcesAndDataRoutes": ["--fixture-input-trace", "--only-distributed-data"],
            "testRetentionMarkerRecoversAutomaticallyAndPreservesOriginals": ["--retention-corrupt"],
            "testTimetableDynamicTypeScalesAndRestoresStandardLayout": ["--grid-probe"],
            "testSharedTimetableRectanglesFollowVisibleOverlap": [
                "--grid-probe", "--normal-only", "--week-overlap-layout", "--fixture-input-trace",
            ],
            "testTimetableWeekWarningsStackAboveACompactHeaderAndClearAfterSavedRecovery": [
                "--grid-probe", "--first-failed-special", "--week-warning-layout", "--fixture-input-trace",
            ],
            "testTimetableUsesSystemTextSize": ["--grid-probe", "--system-text-size", "--fixture-input-trace"],
            "testMergedCardsFromAllSources": ["--fixture-input-trace"],
            "testTimetableCommonClocksAndEventOnlyWeekScale": ["--grid-probe", "--normal-only"],
            "testEmptyDataCanBeConfigured": ["--empty-fixture"],
            "testChangedAccountDataNoticeOpensSharedAcquisition": ["--updated-revisions"],
            "testFileFailuresKeepResultsAndStayInTheirOwnDetails": ["--failed-refresh"],
            "testFirstFailedSpecialDocumentsWarnOnHomeAndWeekAndOpenTheirDetails": ["--first-failed-special"],
            "testVoiceOverReadsTimetableCard": ["--mapped-names"],
            "testNotificationControlsAndAppearance": ["--theme-probe", "--notification-permission-probe", "--fixture-input-trace"],
            "testChangedDataProducesOneLocalNotification": ["--notification-permission-probe", "--fixture-input-trace"],
            "testRecoveryPreviewOriginalBlankFieldsAndExplicitAdoption": ["--recovery-preview"],
            "testParallelRecoveryKeepsBothLessonsInPreviewAndFormalAnalysis": [
                "--recovery-preview", "--recovery-parallel",
            ],
            "testRecoveryClosingKeepsFormalAndModelManagementIsAccessible": ["--recovery-preview"],
            "testSpecialRecoveryShowsMergedAndDifferentDayClocksBeforeAdoption": [
                "--recovery-preview", "--recovery-exam",
            ],
            "testRecoveryImageOnlyPDFUsesNativeOCRAndTopLeftRaster": ["--recovery-ocr-probe"],
            "testHomeAndTimetableDetailsCloseForSavedUpdatesButRemainDuringBusyWork": [
                "--selection-snapshot", "--normal-only",
            ],
            "testAuxiliaryReadFailuresKeepLessonsAndWarnUntilFilesRecover": ["--auxiliary-store-failures", "--auxiliary-store-day", "--normal-only"],
            "testEventCacheCorruptionKeepsHealthyYearAndAllowsExplicitRepair": ["--events-cache-corrupt", "--fixture-input-trace", "--fixture-year-input-trace"],
            "testEventAvailabilityUsesCurrentDayAndAllSevenWeekDates": [
                "--events-year-coverage", "--normal-only",
            ],
            "testChangedRoomInHomeWeekAndList": ["--comparison"],
            "testChangeRowsRequireSelectionAndConfirmationAndPersistAfterRelaunch": ["--change-row-skip", "--fixture-input-trace"],
            "testStoredChangeTargetsRecoverWithoutSelectingTheWorkbook": ["--change-target-upgrade", "--fixture-input-trace"],
            "testUpdatedWeekdayExclusionsCarryOverAndResolveInGroups": ["--change-weekday-carryover", "--fixture-input-trace"],
            "testScheduledCountdownReservationsUseNativeCenterAndCancelOnlyTheirOwnAfterRelaunch": ["--countdown-notifications"],
            "testSchoolCountdownReservesBothLaterPeriodsWhileCurrentPeriodIsDisplayed": ["--countdown-school-notices", "--events-v2"],
            "testCountdownReminderDayUsesSingleLineAndPersistsInBothEditors": ["--countdown-reminder-layout", "--fixture-input-trace"],
            "testCountdownShowsProgressFromAnnouncementAndRestoresEditedLabel": ["--countdown-progress", "--fixture-input-trace"],
            "testCountdownCorruptStorageAllowsConfirmedRecoveryAndNewRegistration": ["--countdown-storage-corrupt"],
            "testCountdownDeleteWriteFailureKeepsDetailAndCanRetry": ["--countdown-delete-write-failure"],
            "testCountdownNotificationRouteOpensCurrentDetailAndMissingTargetList": ["--countdown-notification-route"],
            "testCountdownRegistersFollowsCalendarAndKeepsSourceWarningsConsistent": [
                "--events-v2", "--countdown-calendar", "--countdown-source-checking", "--fixture-input-trace",
            ],
        ]
        for (method, arguments) in initialConditions where name.contains(method) {
            app.launchArguments += arguments
        }
        if name.contains("testLinkPreferencesSurviveRelaunch") {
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
        launchReady()
        XCTAssertTrue(app.tabBars.buttons["ホーム"].waitForExistence(timeout: 30), app.debugDescription)
    }
    override func tearDown() {
        browserFixture?.stop()
        browserFixture = nil
        super.tearDown()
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
            XCTAssertTrue(app.staticTexts["fixture-ready"].waitForExistence(timeout: 45), app.debugDescription)
        }
    }
    func screen(_ title: String) {
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 10), app.debugDescription)
    }
}
