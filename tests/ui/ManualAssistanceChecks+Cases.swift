import XCTest
import UIKit

enum ManualEvidenceAnchor {
    case text(label: String, id: String = "")
    case button(label: String, id: String)
}

extension ManualAssistanceChecks {
    func captureWarningEvidence(_ id: String, anchor: ManualEvidenceAnchor) {
        var observed: (frame: CGRect, label: String)?
        switch anchor {
        case let .text(label, targetID):
            let text = recoveryList.staticTexts[targetID.isEmpty ? label : targetID]
            _ = visible(text, towardTop: true, knownID: targetID,
                        textTarget: (label, { observed = ($0, $1) }))
        case let .button(label, targetID):
            let button = recoveryList.buttons[targetID]
            _ = visible(button, towardTop: true, knownID: targetID, buttonLabel: label) {
                observed = ($0.frame, $0.label)
            }
        }
        guard let observed, app.state == .runningForeground,
              ManualScrollNavigation.usable(observed.frame), app.frame.contains(observed.frame) else {
            XCTFail("The manual recovery screenshot state is not visible: " + id)
            return
        }
        saveWarningEvidence(id, screenshot: app.screenshot(), label: observed.label)
    }

    func testOneCorrectionRequiresUncheckedAcknowledgementAndSurvivesBackground() {
        launch()
        guard let key=fieldIDs(expectedCount:1)?.first else { return }
        let input=input(key), value="架空手確認科目"
        measuredStep("input-and-display") { prepareOneCorrection(key,input,value) }
        guard let processBefore=uniqueLabel("manual-process-launch",in:observation) else { return }
        XCTAssertFalse(processBefore.isEmpty)
        guard measuredStep("editor-background", {
            requireEditorSurvivesBackground(key,input,value,processBefore:processBefore)
        }) else { return }
        acknowledge(key);tapSubmit()
        guard measuredStep("review-background", {
            requireReviewSurvivesBackground(value,processBefore:processBefore)
        }) else { return }
        measuredStep("reedit-and-review") { reeditAndReviewCorrection(key,input,value) }
        openReviewPreview(); requirePreview()
        guard measuredStep("preview-background", {
            guard let revalidations = observedPreviewRevalidations() else { return false }
            guard enterBackground() else { return false }
            app.activate()
            guard app.wait(for: .runningForeground, timeout: 10) else {
                XCTFail("App did not return to the existing recovery screen")
                return false
            }
            XCTAssertEqual(uniqueLabel("manual-process-launch", in: observation), processBefore)
            requirePreview(revalidatedAfter: revalidations)
            XCTAssertTrue(recoveryList.staticTexts[ui("原本を確認して入力した1項目を含みます。", "Includes 1 entry that was checked against the original.")].exists)
            return true
        }) else { return }
        measuredStep("save-and-relaunch") {
            persistAndRequireProof([key:value+"再確認"], adoptionEvidence: "recovery-manual-adopted")
        }
    }
    func testChangedOriginalCannotSubmitOrReplaceLastGood() {
        launch()
        guard let key=fieldIDs(expectedCount:1)?.first else { return }
        let message = ui(
            "原本または入力内容を確認できませんでした。前回の正常結果を保持しています。",
            "Unable to verify the original or your entries. The last successful result is still available."
        )
        let unchanged = recoveryList.staticTexts[message]
        edit(input(key),"架空変更前確認",id:key);acknowledge(key)
        chooseFixtureMenuAction(ui("架空原本のハッシュを変更", "Change Test Source Hash"))
        XCTAssertTrue(observation.staticTexts["manual-mutation-complete"].waitForExistence(timeout:10),app.debugDescription)
        tapSubmit()
        XCTAssertTrue(unchanged.waitForExistence(timeout:20),app.debugDescription)
        captureWarningEvidence("recovery-manual-source-changed-before-submit", anchor: .text(label: message))
        requireLastGood(in:observation)
        XCTAssertFalse(recoveryList.buttons[ui("この資料全体の結果を使用", "Use Results for This Entire Document")].exists)
        guard terminateCurrentFixture() else { return };launch()
        guard let second=fieldIDs(expectedCount:1)?.first else { return }
        edit(input(second),"架空再照合",id:second);acknowledge(second);tapSubmit()
        requireReview(["架空再照合"],comparable:false)
        chooseFixtureMenuAction(ui("架空原本のハッシュを変更", "Change Test Source Hash"))
        XCTAssertTrue(observation.staticTexts["manual-mutation-complete"].waitForExistence(timeout:10),app.debugDescription)
        openReviewPreview()
        XCTAssertTrue(unchanged.waitForExistence(timeout:20),app.debugDescription)
        captureWarningEvidence("recovery-manual-source-changed-before-preview", anchor: .text(label: message))
        requireLastGood(in:observation)
        XCTAssertFalse(recoveryList.buttons[ui("この資料全体の結果を使用", "Use Results for This Entire Document")].exists)
    }
    func testThreeFieldsRequireEachAcknowledgementAndFourRefuses() {
        launch(["--manual-three","--manual-comparable-prior"])
        guard let ids=fieldIDs(expectedCount:3) else { return }
        for i in 0..<3 {
            let input=input(ids[i]);edit(input,"架空手確認\(i)",id:ids[i])
            acknowledge(ids[i])
            assertSubmitEnabled(i==2)
        }
        tapSubmit();requireReview((0..<3).map { "架空手確認\($0)" },comparable:true)
        openReviewPreview();requirePreview()
        XCTAssertTrue(recoveryList.staticTexts[ui("原本を確認して入力した3項目を含みます。", "Includes 3 entries that were checked against the original.")].exists)
        let navigation = app.navigationBars[recoveryBarTitle]
        let close = navigation.buttons[ui("閉じる", "Close")]
        XCTAssertTrue(close.waitForExistence(timeout:nativeStateTimeout),app.debugDescription)
        let barFrame=navigation.frame,closeFrame=close.frame
        XCTAssertTrue(ManualScrollNavigation.usable(barFrame) && ManualScrollNavigation.usable(closeFrame) &&
                      barFrame.contains(closeFrame) && close.isEnabled && close.isHittable,app.debugDescription)
        close.tap();XCTAssertTrue(navigation.waitForNonExistence(timeout:nativeStateTimeout),app.debugDescription)
        requireLastGood(in:rootObservation)
        guard terminateCurrentFixture() else { return };launch(["--manual-four"])
        let message = ui(
            "確認が必要な項目が上限の3件を超えています。元のPDFを確認してください。前回の正常結果を保持しています。",
            "More than 3 fields need review, exceeding the limit. Check the original PDF. The last successful result is still available."
        )
        let warning = recoveryList.staticTexts[message]
        XCTAssertTrue(warning.waitForExistence(timeout:20),app.debugDescription)
        captureWarningEvidence("recovery-manual-too-many-fields", anchor: .text(label: message))
        XCTAssertFalse(submit.exists);XCTAssertFalse(observation.staticTexts["manual-field-ids"].exists)
        requireLastGood(in:observation)
    }

    func testSelectedHighConfidenceFieldsRetainInputsRejectFourthAndSurviveRelaunch() {
        // Independent source and XCTest completion; the original three cases
        // remain mandatory on both OS versions with their original controls.
        measuredStep("select-high-confidence-fields") {
            launch(["--fixture-link-press-trace"])
            guard let selectedKey=fieldIDs(expectedCount:1)?.first else { return }
            let selectedSubject = "架空選択科目"
            inspectSource(selectedKey)
            edit(self.input(selectedKey),selectedSubject,id:selectedKey)
            acknowledge(selectedKey);assertSubmitEnabled(true);tapSubmit()
            requireReview([selectedSubject],comparable:false)
            selectHighConfidenceFieldsAndRequireThreeFieldLimit(selectedKey,subject:selectedSubject)
        }
    }

    func testWithdrawnOptionalCorrectionFreesSlotAndStaysOutOfAdoption() {
        launch(["--manual-two", "--fixture-link-press-trace"])
        guard let required = fieldIDs(expectedCount: 2),
              let subjectKey = required.first(where: { $0.hasSuffix(":subject") }) else {
            XCTFail("Expected the fictional low-confidence subject and teacher"); return
        }
        let components = subjectKey.split(separator:":", omittingEmptySubsequences:false)
        guard components.count >= 3 else { XCTFail("Unexpected subject identifier"); return }
        let cell = components.dropLast(2).joined(separator:":")
        let lesson = String(components[components.count-2])
        let teacherKey = cell + ":" + lesson + ":teacher"
        let roomKey = cell + ":" + lesson + ":room"
        XCTAssertEqual(Set(required), Set([subjectKey, teacherKey]))
        let subject = "架空選択科目", teacher = "架空選択教員", room = "架空選択室R7"
        let retained = [(subjectKey, subject), (teacherKey, teacher)]

        for (key, value) in retained {
            edit(input(key), value, id:key)
            acknowledge(key)
        }
        tapSubmit(); requireReview([subject, teacher], comparable:false)
        openReviewPreview(); requirePreview()
        selectCorrectionFromPreview(cell:cell, lesson:lesson, role:"room")
        guard let selected = fieldIDs(expectedCount: 3) else { return }
        XCTAssertEqual(Set(selected), Set([subjectKey, teacherKey, roomKey]))
        guard let originalRoom = visible(input(roomKey), knownID:"manual-value-"+roomKey).value as? String,
              !originalRoom.isEmpty, originalRoom != room else {
            XCTFail("The fixture room must have a distinct original OCR value"); return
        }
        edit(input(roomKey), room, id:roomKey)
        acknowledge(roomKey)
        acknowledge(subjectKey)
        acknowledge(teacherKey)
        tapSubmit(); requireReview([room, subject, teacher], comparable:false)
        openReviewPreview(); requirePreview()
        guard let rejected = requireFourthCorrectionRefused(cell:cell, lesson:lesson) else { return }

        measuredStep("withdraw-and-replace-optional-correction") {
            selectCorrectionFromPreview(cell:cell, lesson:lesson, role:"room")
            guard let reopened = fieldIDs(expectedCount: 3) else { return }
            XCTAssertEqual(Set(reopened), Set(selected))
            XCTAssertEqual(visible(input(roomKey), knownID:"manual-value-"+roomKey).value as? String, room)
            acknowledge(subjectKey)
            XCTAssertTrue(recoveryList.buttons.matching(identifier:"manual-remove-"+subjectKey)
                .allElementsBoundByAccessibilityElement.isEmpty)
            acknowledge(teacherKey)
            XCTAssertTrue(recoveryList.buttons.matching(identifier:"manual-remove-"+teacherKey)
                .allElementsBoundByAccessibilityElement.isEmpty)
            assertSubmitEnabled(false)

            let removeID = "manual-remove-" + roomKey
            contactRecoveryButton(ui("訂正対象から外す", "Remove from Corrections"), id:removeID, towardTop:true)
            guard let remaining = fieldIDs(expectedCount: 2) else { return }
            XCTAssertEqual(Set(remaining), Set(required))
            for (key, value) in retained {
                XCTAssertEqual(visible(input(key), knownID:"manual-value-"+key).value as? String, value)
                XCTAssertEqual(visibleAcknowledgement(key)?.isSelected, true)
            }
            XCTAssertFalse(recoveryList.buttons[removeID].exists)
            captureWarningEvidence("recovery-manual-withdrawn-slot",
                                   anchor: .button(label: ui("原本と一致することを確認", "Matches Original"), id: "manual-ack-" + teacherKey))
            assertSubmitEnabled(true)
            tapSubmit(); requireReview([subject, teacher], comparable:false)
            openReviewPreview(); requirePreview()
            XCTAssertTrue(recoveryList.staticTexts[ui("原本を確認して入力した2項目を含みます。", "Includes 2 entries that were checked against the original.")].exists)
            let detailsID = "recovery-preview-details-" + cell + "-" + lesson
            let restoredDetails = ui("教員: \(teacher) / 教室: \(originalRoom)", "Teacher: \(teacher) / Room: \(originalRoom)")
            let restoredRoom = visible(recoveryList.staticTexts[detailsID], knownID:detailsID)
            XCTAssertEqual(restoredRoom.label, restoredDetails)
            captureWarningEvidence("recovery-manual-withdrawn-original-preview",
                                   anchor: .text(label: restoredDetails, id: detailsID))

            selectCorrectionFromPreview(cell:rejected.cell, lesson:rejected.lesson, role:"room")
            let replacementKey = rejected.cell + ":" + rejected.lesson + ":room"
            let replacement = "架空差替室R8"
            guard let replacements = fieldIDs(expectedCount: 3) else { return }
            XCTAssertEqual(Set(replacements), Set([subjectKey, teacherKey, replacementKey]))
            edit(input(replacementKey), replacement, id:replacementKey)
            acknowledge(replacementKey)
            acknowledge(subjectKey, towardTop:true)
            acknowledge(teacherKey)
            tapSubmit(); requireReview([subject, teacher, replacement], comparable:false)
            openReviewPreview(); requirePreview()
            persistAndRequireProof([subjectKey:subject, teacherKey:teacher, replacementKey:replacement],
                                   adoptionEvidence: "recovery-manual-replacement-adopted")
        }
    }
}
