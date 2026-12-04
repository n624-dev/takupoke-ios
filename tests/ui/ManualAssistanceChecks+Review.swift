import XCTest
import UIKit

extension ManualAssistanceChecks {
    var recoveryList:XCUIElement { app.collectionViews["manual-recovery-list"] }
    var observation:XCUIElement { app.otherElements["manual-observation"] }
    var rootObservation:XCUIElement { app.otherElements["manual-root-observation"] }

    func uniqueLabel(_ id:String,in owner:XCUIElement)->String? {
        let matches=owner.staticTexts.matching(identifier:id).allElementsBoundByAccessibilityElement
        guard matches.count==1 else {
            XCTFail("Expected one observation for \(id), got \(matches.count)");return nil
        }
        return matches[0].label
    }
    private func diagnosticLabel(_ id:String)->String {
        let matches=observation.staticTexts.matching(identifier:id).allElementsBoundByAccessibilityElement
        return matches.count==1 ? matches[0].label : "matches=\(matches.count)"
    }
    func emitDiagnostic() {
        print("TAKUPOKE-MANUAL-QA "+diagnosticLabel("manual-qa-diagnostic"))
    }
    func emitEvents() {
        print("TAKUPOKE-MANUAL-BINDINGS "+diagnosticLabel("manual-binding-events"))
    }
    func requireLastGood(in owner:XCUIElement) {
        XCTAssertEqual(uniqueLabel("manual-persisted-proof",in:owner),"lastgood-preserved")
    }
    func openReviewPreview() {
        contactRecoveryButton(ui("訂正と変更を確認して資料全体へ", "Review Corrections and Changes, Then View Full Document"),id:"manual-review-submit")
    }
    private func coordinatorState(ambiguous:inout Bool)->String? {
        guard let root=try? app.snapshot(),let nodes=snapshotNodes(in:root) else { return nil }
        let owners=nodes.filter { $0.elementType == .other && $0.identifier == "manual-observation" }
        if owners.count>1 { ambiguous=true;return nil }
        guard let owner=owners.first,let children=snapshotNodes(in:owner) else { return nil }
        let states=children.filter { $0.elementType == .staticText && $0.identifier == "manual-coordinator-state" }
        if states.count>1 { ambiguous=true;return nil }
        return states.first?.label
    }
    func requireReview(_ expected:[String],comparable:Bool) {
        var observedState="",ambiguousState=false
        let ready=XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in
            guard let label=self.coordinatorState(ambiguous:&ambiguousState) else { return ambiguousState }
            observedState=label
            return label.contains("review=true") && label.contains("preview=false")
        },object:app)
        let outcome=XCTWaiter.wait(for:[ready],timeout:20)
        XCTAssertFalse(ambiguousState,"The review state must remain unique")
        XCTAssertEqual(outcome,.completed,app.debugDescription)
        print("TAKUPOKE-MANUAL-REVIEW " + observedState)
        XCTAssertFalse(recoveryList.buttons[ui("この資料全体の結果を使用", "Use Results for This Entire Document")].exists)
        requireLastGood(in:observation)
        // This is the first review section, above the retained editor scroll
        // position. A virtualized header has no usable frame; start toward the
        // top until actual offscreen geometry can determine a direction.
        let list=app.collectionViews["manual-recovery-list"]
        let reviewHeaderID = "manual-review-header"
        let reviewHeader = ui(
            "この段階では採用しません。入力した本文と、比較できる前回の結果からの変更を確認してください。",
            "Nothing is applied yet. Review your entries and changes from any comparable previous results."
        )
        let header = visible(list.staticTexts[reviewHeaderID].firstMatch, towardTop:true, alternatives: {
            $0.identifier == reviewHeaderID && $0.label == reviewHeader
        })
        XCTAssertEqual(header.label, reviewHeader)
        for value in expected {
            let reviewed=list.staticTexts.matching(NSPredicate(
                format:"identifier BEGINSWITH %@ AND label == %@","manual-reviewed-",value))
            _=visible(reviewed.firstMatch,alternatives:{
                $0.identifier.hasPrefix("manual-reviewed-") && $0.label==value
            })
        }
        if comparable {
            let count = visible(list.staticTexts["manual-comparison-available"].firstMatch, knownID:"manual-comparison-available")
            XCTAssertEqual(count.label, ui("本文の変更: 1箇所", "1 change to text"))
            let before = visible(list.staticTexts["manual-change-before"].firstMatch, knownID:"manual-change-before").label
            let after = visible(list.staticTexts["manual-change-after"].firstMatch, knownID:"manual-change-after").label
            XCTAssertTrue(before.hasPrefix(ui("前回: ", "Previous: ")))
            XCTAssertTrue(before.contains("架空科"))
            XCTAssertTrue(before.contains(ui(" / 1-1限", " / Period 1")))
            XCTAssertTrue(after.hasPrefix(ui("今回: ", "Current: ")))
            XCTAssertTrue(after.contains(expected[0]))
            XCTAssertTrue(after.contains(ui(" / 1-1限", " / Period 1")))
        } else {
            let comparison = visible(list.staticTexts["manual-comparison-unavailable"].firstMatch,
                                     knownID:"manual-comparison-unavailable")
            XCTAssertEqual(comparison.label, ui(
                "前回の結果とは比較できません。年度・対象・本文の範囲を一致させて確認できないため、変更箇所は推測しません。",
                "The previous results can’t be compared because the school year, target, and text range can’t be matched. Changes aren’t inferred."
            ))
        }
    }
    func inspectSource(_ id:String) {
        let zoomID="manual-zoom-"+id
        visible(recoveryList.buttons[zoomID],knownID:zoomID,buttonLabel:ui("対象セルを拡大して確認", "Zoom In on This Cell")).tap()
        // Resolve the open sheet's scroll view in the same snapshot as its image
        // and highlight, including after the slider changes scale.
        var ambiguous = false
        var observation = "snapshot unavailable"
        func observedHighlight() -> CGRect? {
            guard !ambiguous else { return nil }
            observation = "snapshot unavailable"
            guard let root = try? app.snapshot(), let nodes = snapshotNodes(in: root) else { return nil }
            let scrolls = nodes.filter { $0.elementType == .scrollView && $0.identifier == "manual-source-scroll" }
            observation = "scrolls=\(scrolls.count)"
            if scrolls.count > 1 { ambiguous = true; return nil }
            guard let scroll = scrolls.first, let source = snapshotNodes(in: scroll) else { return nil }
            let images = source.filter { $0.identifier == "manual-source-context" }
            observation += ";images=\(images.count)"
            if images.count > 1 { ambiguous = true; return nil }
            guard let image = images.first, let descendants = snapshotNodes(in: image) else { return nil }
            let matches = descendants.filter { $0.identifier == "manual-source-highlight" }
            observation += ";highlights=\(matches.count)"
            if matches.count > 1 { ambiguous = true; return nil }
            guard let box = matches.first?.frame else { return nil }
            let bounds = image.frame
            observation += ";image=\(bounds);highlight=\(box)"
            guard ManualScrollNavigation.usable(bounds), ManualScrollNavigation.usable(box), bounds.contains(box) else { return nil }
            return box
        }
        var initial: CGRect?
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            initial = observedHighlight()
            return ambiguous || initial != nil
        }, object: app)
        let result=XCTWaiter.wait(for:[ready],timeout:10)
        guard !ambiguous,result == .completed,let highlightBefore=initial else {
            XCTFail("The source must have one real image containing its unique highlight: " + observation);return
        }
        let controls=app.otherElements["manual-source-controls"]
        guard let scale=uniqueLabel("manual-source-scale",in:controls) else { return }
        let sliders=controls.sliders.matching(identifier:"manual-source-zoom").allElementsBoundByAccessibilityElement
        guard sliders.count==1 else { XCTFail("Expected one source zoom slider");return }
        let slider=sliders[0],sliderFrame=slider.frame
        guard ManualScrollNavigation.usable(sliderFrame),app.frame.contains(sliderFrame),
              slider.isEnabled,slider.isHittable else { XCTFail("The source zoom slider must be operable");return }
        slider.adjust(toNormalizedSliderPosition:0.67)
        guard let zoomedScale=uniqueLabel("manual-source-scale",in:controls) else { return }
        XCTAssertNotEqual(zoomedScale,scale)
        guard let box = observedHighlight(), !ambiguous else {
            XCTFail("The zoomed source must have one real image containing its unique highlight: " + observation); return
        }
        XCTAssertGreaterThan(box.width,highlightBefore.width)
        controls.buttons[ui("等倍", "Actual Size")].tap();XCTAssertEqual(uniqueLabel("manual-source-scale",in:controls),scale)
        app.navigationBars[ui("原画像の確認", "Review Original Image")].buttons[ui("確認を終える", "Finish Review")].tap()
    }
    func observedPreviewRevalidations() -> Int? {
        var ambiguous = false
        let prefix = "revalidations="
        let values = coordinatorState(ambiguous: &ambiguous)?.split(separator: ";").filter { $0.hasPrefix(prefix) }
        guard !ambiguous, let values, values.count == 1, let value = values.first,
              let count = Int(value.dropFirst(prefix.count)), count >= 0 else {
            XCTFail("Expected one preview revalidation counter for the current process"); return nil
        }
        return count
    }

    func requirePreview(revalidatedAfter: Int? = nil) {
        var ambiguous=false
        let ready=XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in
            guard let state=self.coordinatorState(ambiguous:&ambiguous) else { return ambiguous }
            let fields = state.split(separator: ";")
            guard fields.contains("preview=true") else { return false }
            guard let before = revalidatedAfter else { return true }
            return fields.contains("running=false") && fields.contains("revalidation=false") &&
                fields.contains { $0 == "revalidations=\(before + 1)" }
        },object:app)
        let outcome=XCTWaiter.wait(for:[ready],timeout:20)
        print("TAKUPOKE-MANUAL-COORDINATOR wait-outcome=\(outcome.rawValue)")
        if ambiguous || outcome != .completed { emitDiagnostic();emitEvents() }
        XCTAssertFalse(ambiguous,"Preview must have a unique coordinator state")
        XCTAssertEqual(outcome,.completed,app.debugDescription)
        let header=visible(app.collectionViews["manual-recovery-list"].staticTexts["manual-preview-header"].firstMatch,towardTop:true,knownID:"manual-preview-header")
        XCTAssertEqual(header.label,ui("採用する資料全体", "Full Document to Apply"),app.debugDescription)
    }
    func fieldIDs(expectedCount:Int)->[String]? {
        var observed:[String]?,ambiguous=false
        let ready=XCTNSPredicateExpectation(predicate:NSPredicate { _,_ in
            let matches=self.observation.staticTexts.matching(identifier:"manual-field-ids").allElementsBoundByAccessibilityElement
            if matches.count>1 { ambiguous=true;return true }
            guard let current=matches.first else { return false }
            let ids=current.label.split(separator:"|",omittingEmptySubsequences:false).map(String.init)
            observed=ids
            return ids.count==expectedCount
        },object:app)
        let result=XCTWaiter.wait(for:[ready],timeout:15)
        guard !ambiguous,result == .completed,let ids=observed,ids.count==expectedCount,
              !ids.contains(""),Set(ids).count==ids.count else {
            XCTFail("Expected \(expectedCount) distinct field IDs; observed \(String(describing:observed)), ambiguous=\(ambiguous)")
            emitDiagnostic();return nil
        }
        return ids
    }
}
