import XCTest
import UIKit

extension ManualAssistanceChecks {
    func measuredStep<T>(_ name: String, _ body: () -> T) -> T {
        let start = ProcessInfo.processInfo.systemUptime
        print("TAKUPOKE-MANUAL-STEP start=\(name)")
        defer { print("TAKUPOKE-MANUAL-STEP end=\(name);seconds=\(ProcessInfo.processInfo.systemUptime-start)") }
        return body()
    }

    func prepareOneCorrection(_ key:String,_ input:XCUIElement,_ value:String) {
        inspectSource(key)
        XCTAssertEqual(visibleAcknowledgement(key)?.isSelected,false)
        assertSubmitEnabled(false)
        edit(input,value,id:key);acknowledge(key)
        assertSubmitEnabled(true)
        XCTAssertEqual(uniqueLabel("manual-fixture-type-size",in:observation),"standard")
        chooseFixtureMenuAction(ui("表示サイズを変更", "Change Text Size"))
        XCTAssertEqual(uniqueLabel("manual-fixture-type-size",in:observation),"expanded")
        XCTAssertEqual(visible(input,knownID:"manual-value-"+key).value as? String,value);XCTAssertEqual(visibleAcknowledgement(key)?.isSelected,true)
        XCTAssertEqual(uniqueLabel("manual-fixture-revalidations",in:observation),"0")
        chooseFixtureMenuAction(ui("同じ原本の状態を再確認", "Recheck Same Original"))
        XCTAssertEqual(uniqueLabel("manual-fixture-revalidations",in:observation),"1")
        XCTAssertEqual(visible(input,knownID:"manual-value-"+key).value as? String,value);XCTAssertEqual(visibleAcknowledgement(key)?.isSelected,true)
    }

    func requireEditorSurvivesBackground(_ key:String,_ input:XCUIElement,_ value:String,processBefore:String)->Bool {
        guard enterBackground() else { return false }
        app.activate()
        print("TAKUPOKE-MANUAL-APP-STATE after-activate=\(app.state.rawValue)")
        XCTAssertTrue(app.wait(for:.runningForeground,timeout:10),"App must survive background; no relaunch or draft reset")
        print("TAKUPOKE-MANUAL-APP-STATE foreground=\(app.state.rawValue)")
        guard let observedProcess=uniqueLabel("manual-process-launch",in:observation) else { return false }
        print("TAKUPOKE-MANUAL-PROCESS expected=\(processBefore);observed=\(observedProcess)")
        XCTAssertEqual(observedProcess,processBefore,"Background must preserve the original process; relaunch is not survival")
        XCTAssertEqual(visible(input,knownID:"manual-value-"+key).value as? String,value);XCTAssertEqual(visibleAcknowledgement(key)?.isSelected,true)
        edit(input,value+"改",id:key);XCTAssertEqual(visibleAcknowledgement(key)?.isSelected,false)
        assertSubmitEnabled(false)
        XCTAssertTrue(recoveryList.images["manual-crop-"+key].exists)
        return true
    }

    func requireReviewSurvivesBackground(_ value:String,processBefore:String)->Bool {
        requireReview([value+"改"],comparable:false)
        guard enterBackground() else { return false }
        app.activate()
        XCTAssertTrue(app.wait(for:.runningForeground,timeout:10))
        XCTAssertEqual(uniqueLabel("manual-process-launch",in:observation),processBefore)
        requireReview([value+"改"],comparable:false)
        print("TAKUPOKE-MANUAL-REVIEW-BACKGROUND same-process;review-retained;preview=false")
        return true
    }

    func reeditAndReviewCorrection(_ key:String,_ input:XCUIElement,_ value:String) {
        // Reopening the editor retains literal input; a fresh edit clears ACK
        // and cannot reuse the previously validated correction review.
        tap(ui("入力を見直す", "Review Entries"))
        XCTAssertEqual(visible(input,knownID:"manual-value-"+key).value as? String,value+"改")
        edit(input,value+"再確認",id:key);XCTAssertEqual(visibleAcknowledgement(key)?.isSelected,false)
        assertSubmitEnabled(false);acknowledge(key);tapSubmit()
        requireReview([value+"再確認"],comparable:false)
        inspectSource(key)
    }

    func selectCorrectionFromPreview(cell:String,lesson:String,role:String) {
        let menuID = "recovery-correction-menu-"+cell+"-"+lesson
        // Hold the center of the verified, visible native text.
        let owner = visible(recoveryList.staticTexts[menuID], knownID: menuID)
        owner.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 2)
        let names = [
            "subject": ui("科目を訂正", "Correct Subject"),
            "teacher": ui("教員を訂正", "Correct Teacher"),
            "room": ui("教室を訂正", "Correct Room"),
        ]
        guard let name = names[role] else { XCTFail("Unknown correction role: " + role); return }
        // Require a real unique action with the visible label and native frame.
        tapPopupAction(name)
    }

    func selectHighConfidenceFieldsAndRequireThreeFieldLimit(_ subjectKey:String,subject:String) {
        let parts = subjectKey.split(separator:":",omittingEmptySubsequences:false)
        XCTAssertGreaterThanOrEqual(parts.count,3)
        guard parts.count >= 3 else { return }
        XCTAssertEqual(parts.last,"subject")
        let cell = parts.dropLast(2).joined(separator:":"), lesson = String(parts[parts.count-2])
        let teacherKey = cell+":"+lesson+":teacher", roomKey = cell+":"+lesson+":room"
        let teacher = "架空選択教員", room = "架空選択室R7"
        openReviewPreview();requirePreview()
        selectCorrectionFromPreview(cell:cell,lesson:lesson,role:"teacher")
        guard let ids=fieldIDs(expectedCount:2) else { return }
        XCTAssertEqual(Set(ids),Set([subjectKey,teacherKey]))
        XCTAssertEqual(visible(input(subjectKey),knownID:"manual-value-"+subjectKey).value as? String,subject)
        for key in [subjectKey,teacherKey] { XCTAssertEqual(visibleAcknowledgement(key)?.isSelected,false) }
        assertSubmitEnabled(false)
        inspectSource(teacherKey);edit(input(teacherKey),teacher,id:teacherKey)
        acknowledge(subjectKey,towardTop:true);assertSubmitEnabled(false);acknowledge(teacherKey,towardTop:true);assertSubmitEnabled(true)
        tapSubmit();requireReview([subject,teacher],comparable:false)
        openReviewPreview();requirePreview()
        selectCorrectionFromPreview(cell:cell,lesson:lesson,role:"room")
        guard let threeIDs=fieldIDs(expectedCount:3) else { return }
        XCTAssertEqual(Set(threeIDs),Set([subjectKey,teacherKey,roomKey]))
        XCTAssertEqual(visible(input(subjectKey),knownID:"manual-value-"+subjectKey).value as? String,subject)
        XCTAssertEqual(visibleAcknowledgement(subjectKey)?.isSelected,false)
        XCTAssertEqual(visible(input(teacherKey),knownID:"manual-value-"+teacherKey).value as? String,teacher)
        XCTAssertEqual(visibleAcknowledgement(teacherKey)?.isSelected,false)
        XCTAssertEqual(visibleAcknowledgement(roomKey,towardTop:true)?.isSelected,false)
        inspectSource(roomKey);edit(input(roomKey),room,id:roomKey)
        // Draft fields are ordered by ID, so the subject follows the room.
        acknowledge(subjectKey);assertSubmitEnabled(false)
        acknowledge(teacherKey,towardTop:true);assertSubmitEnabled(false)
        acknowledge(roomKey,towardTop:true);assertSubmitEnabled(true)
        tapSubmit();requireReview([room,subject,teacher],comparable:false)
        openReviewPreview();requirePreview()
        guard requireFourthCorrectionRefused(cell:cell,lesson:lesson, captureLimit:true) != nil else { return }
        persistAndRequireProof([subjectKey:subject,teacherKey:teacher,roomKey:room])
    }

    func requireFourthCorrectionRefused(cell: String, lesson: String,
                                        captureLimit: Bool = false) -> (cell: String, lesson: String)? {
        let current = "recovery-correction-menu-"+cell+"-"+lesson
        // Preview starts at its header; offscreen lesson rows are virtualized.
        // Reveal an actual other lesson before inspecting or operating its menu.
        let otherMenus = recoveryList.staticTexts.matching(NSPredicate(
            format:"identifier BEGINSWITH %@ AND identifier != %@","recovery-correction-menu-",current))
        let next = visible(otherMenus.firstMatch,alternatives:{
            $0.identifier.hasPrefix("recovery-correction-menu-") && $0.identifier != current
        })
        let nextID = next.identifier
        XCTAssertTrue(nextID.hasPrefix("recovery-correction-menu-"),app.debugDescription)
        XCTAssertNotEqual(nextID,current,app.debugDescription)
        let suffix = String(nextID.dropFirst("recovery-correction-menu-".count))
        let divide = suffix.lastIndex(of:"-")
        XCTAssertNotNil(divide)
        guard let divide else { return nil }
        let nextCell = String(suffix[..<divide]), nextLesson = String(suffix[suffix.index(after:divide)...])
        selectCorrectionFromPreview(cell:nextCell,lesson:nextLesson,role:"room")
        // The menu was in a lesson row; the status is at the top of the List.
        // Reveal it with the existing bounded native navigation before checking.
        let status=app.collectionViews["manual-recovery-list"].staticTexts["manual-status"]
        let message = ui(
            "訂正できる本文は、確認が必要な項目を含め合計3項目までです。",
            "You can correct up to three fields, including those that need review."
        )
        XCTAssertEqual(visible(status,towardTop:true,knownID:"manual-status").label, message)
        XCTAssertTrue(recoveryList.staticTexts[message].waitForExistence(timeout:nativeStateTimeout),app.debugDescription)
        if captureLimit {
            captureWarningEvidence("recovery-manual-explicit-limit", anchor: .text(label: message, id: "manual-status"))
        }
        requirePreview()
        XCTAssertTrue(recoveryList.staticTexts[ui("元のPDFを確認して入力した3項目を含みます。", "Includes 3 entries that were checked against the original.")].exists)
        XCTAssertFalse(observation.staticTexts["manual-field-ids"].exists)
        return (nextCell, nextLesson)
    }

    func persistAndRequireProof(_ expected:[String:String], adoptionEvidence: String? = nil) {
        requireLastGood(in:observation)
        let values=expected.sorted { $0.key < $1.key }.map { $0.key+"="+$0.value }.joined(separator:"|")
        let proof="adopted=\(expected.count);valid=true;values="+values
        tap(ui("この資料全体の結果を使用", "Use Results for This Entire Document"))
        let message = ui("復旧結果を採用しました。", "The recovery result was applied.")
        let adopted = recoveryList.staticTexts[message]
        XCTAssertTrue(adopted.waitForExistence(timeout:20),app.debugDescription)
        XCTAssertEqual(uniqueLabel("manual-persisted-proof",in:observation),proof)
        if let adoptionEvidence {
            captureWarningEvidence(adoptionEvidence, anchor: .text(label: message, id: "manual-status"))
        }
        guard terminateCurrentFixture() else { return };app.launchArguments=["--manual-ui"] + NativeUILanguage.launchArguments
        guard launchApplicationOnce() else { return }
        let root=rootObservation
        XCTAssertTrue(root.staticTexts["manual-persisted-proof"].waitForExistence(timeout:10),app.debugDescription)
        XCTAssertEqual(uniqueLabel("manual-persisted-proof",in:root),proof)
    }
}
