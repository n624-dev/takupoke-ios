import sys
"""Compile the actual QA-only geometry state with fictional accessibility frames."""
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
from ui_test_manifest import manual_check_source



class ManualScrollNavigationTests(unittest.TestCase):
    @unittest.skipUnless(shutil.which("swiftc"), "Swift compiler required for actual geometry controls")
    def test_actual_navigation_state_on_offscreen_virtualized_and_keyboard_frames(self):
        source = manual_check_source()
        helper = source.split("// BEGIN PURE MANUAL SCROLL NAVIGATION\n", 1)[1].split(
            "// END PURE MANUAL SCROLL NAVIGATION", 1)[0]
        helper += source.split("// BEGIN PURE MANUAL PASSIVE SELECTION\n", 1)[1].split(
            "// END PURE MANUAL PASSIVE SELECTION", 1)[0]
        helper += source.split("// BEGIN PURE MANUAL VISIBLE CANDIDATE\n", 1)[1].split(
            "// END PURE MANUAL VISIBLE CANDIDATE", 1)[0]
        controls = r'''
import Foundation
import XCTest
HELPER
final class GeometryControls:XCTestCase {
 func testKnownUnhittableTargetMovesTowardCenterWithoutChangingIdentity() {
  let area=CGRect(x:0,y:141,width:393,height:699)
  for frame in [CGRect(x:32,y:194,width:96,height:20.333),CGRect(x:32,y:750,width:96,height:20.333)] {
   var state=ManualScrollNavigation()
   let delta=state.locate(target:frame,owner:nil,viewport:area,needsHitRegion:true)
   XCTAssertNotNil(delta)
   XCTAssertLessThanOrEqual(abs(delta!),min(240,area.height/3))
   XCTAssertGreaterThan(delta!*(area.midY-frame.midY),0)
   XCTAssertEqual(state.upward,delta!<0)
   XCTAssertTrue(area.contains(frame.offsetBy(dx:0,dy:delta!)))
  }
 }
 func testCenteringDoesNotInventHitRegionOrChangeUnknownSearch() {
  let area=CGRect(x:0,y:141,width:393,height:699)
  var state=ManualScrollNavigation()
  let centered=CGRect(x:32,y:area.midY-10,width:96,height:20)
  XCTAssertEqual(state.locate(target:centered,owner:nil,viewport:area,needsHitRegion:true),0)
  XCTAssertNil(state.locate(target:nil,owner:nil,viewport:area,needsHitRegion:true))
  XCTAssertNil(state.locate(target:.infinite,owner:nil,viewport:area,needsHitRegion:true))
  XCTAssertNil(state.locate(target:centered,owner:nil,viewport:area))
 }
 func testTargetCutByTheLowerEdgeMovesToTheCenterInsteadOfPastTheUpperEdge() {
  let area=CGRect(x:0,y:141,width:393,height:699)
  let cut=CGRect(x:16,y:782.667,width:361,height:74.667)
  var state=ManualScrollNavigation()
  let delta=state.locate(target:cut,owner:nil,viewport:area)
  XCTAssertNotNil(delta);XCTAssertTrue(state.upward)
  XCTAssertTrue(area.contains(cut.offsetBy(dx:0,dy:delta ?? 0)))
  XCTAssertNil(state.locate(target:.init(x:16,y:900,width:361,height:74.667),owner:nil,viewport:area))
  XCTAssertTrue(state.upward)
  XCTAssertNil(state.locate(target:cut,owner:.init(x:16,y:60,width:361,height:75),viewport:area))
  XCTAssertFalse(state.upward)
 }
 func testVisibleCandidateSkipsInViewportUnhittableFirstMatch() {
  let area=CGRect(x:0,y:141,width:393,height:699)
  let frames=[CGRect(x:32,y:215.33,width:48,height:20.33),CGRect(x:32,y:310.33,width:48,height:20.33),CGRect(x:32,y:405.33,width:48,height:20.33)]
  var framesRead=[Int](),hitTests=[Int]()
  let result=manualVisibleCandidate(candidates:[0,1,2],viewport:area,frame:{ framesRead.append($0);return frames[$0] },isHittable:{ hitTests.append($0);return $0==1 })
  XCTAssertEqual(result,1);XCTAssertEqual(framesRead,[0,1]);XCTAssertEqual(hitTests,[0,1])
 }
 func testVisibleCandidateRejectsClippedForeignInvalidAndUnhittable() {
  let area=CGRect(x:0,y:141,width:393,height:699)
  let frames:[CGRect]=[.zero,.null,.infinite,CGRect(x:-1,y:200,width:48,height:20),CGRect(x:380,y:200,width:48,height:20),CGRect(x:32,y:130,width:48,height:20),CGRect(x:32,y:830,width:48,height:20),CGRect(x:32,y:200,width:48,height:20)]
  var hitTests=[Int]()
  let result=manualVisibleCandidate(candidates:Array(frames.indices),viewport:area,frame:{ frames[$0] },isHittable:{ hitTests.append($0);return false })
  XCTAssertNil(result);XCTAssertEqual(hitTests,[7])
 }
 func testVisibleCandidateRequiresValidViewport() {
  for area in [CGRect.zero,CGRect.null,CGRect.infinite] {
   var inspected=false
   let result=manualVisibleCandidate(candidates:[0],viewport:area,frame:{ _ in inspected=true;return CGRect(x:32,y:200,width:48,height:20) },isHittable:{ _ in true })
   XCTAssertNil(result);XCTAssertFalse(inspected)
  }
 }
 func testVisibleCandidateAcceptsFullyContainedBoundary() {
  let area=CGRect(x:0,y:141,width:393,height:699)
  XCTAssertEqual(manualVisibleCandidate(candidates:[7],viewport:area,frame:{ _ in area },isHittable:{ _ in true }),7)
 }
 let viewport=CGRect(x:100,y:141,width:1,height:363)
 let inside=CGRect(x:32,y:194.33,width:329,height:23)
 let above=CGRect(x:16,y:-226,width:361,height:53)
 let below=CGRect(x:16,y:610,width:361,height:53)
 func testPassiveSelectionInspectsOnlyTheFirstSafeCandidateInEachDirection() {
  let frames=[CGRect(x:16,y:100,width:361,height:60),CGRect(x:16,y:200,width:361,height:60),CGRect(x:16,y:300,width:361,height:60)]
  let area=CGRect(x:0,y:90,width:393,height:300)
  for upward in [false,true] {
   var inspected=[Int]()
   let result=manualPassiveCell(cells:[0,1,2],viewport:area,upward:upward,frame:{ frames[$0] },isPassive:{ inspected.append($0);return $0==1 })
   XCTAssertEqual(result,1)
   XCTAssertEqual(inspected,upward ? [2,1]:[0,1])
  }
 }
 func testPassiveSelectionRejectsClippedShortForeignAndInteractiveRows() {
  let area=CGRect(x:0,y:100,width:393,height:200)
  let frames=[CGRect(x:16,y:70,width:361,height:40),CGRect(x:500,y:120,width:30,height:60),CGRect(x:16,y:120,width:361,height:35),CGRect(x:16,y:160,width:361,height:60)]
  var inspected=[Int]()
  let result=manualPassiveCell(cells:[0,1,2,3],viewport:area,upward:true,frame:{ frames[$0] },isPassive:{ inspected.append($0);return false })
  XCTAssertNil(result);XCTAssertEqual(inspected,[3])
 }
 func testAboveOwnerRoutesDownDespiteStaleInViewportChild() {
  var state=ManualScrollNavigation();state.locate(target:inside,owner:above,viewport:viewport)
  XCTAssertFalse(state.upward)
 }
 func testAboveOwnerRoutesDownWithInfiniteVirtualizedChild() {
  var state=ManualScrollNavigation();state.locate(target:.init(x:CGFloat.infinity,y:CGFloat.infinity,width:0,height:0),owner:above,viewport:viewport)
  XCTAssertFalse(state.upward)
 }
 func testBelowOwnerRoutesUpWithMissingChild() {
  var state=ManualScrollNavigation();state.locate(target:above,owner:nil,viewport:viewport)
  state.locate(target:nil,owner:below,viewport:viewport);XCTAssertTrue(state.upward)
 }
 func testFiniteOffscreenTargetAloneRoutesBothDirections() {
  var state=ManualScrollNavigation();state.locate(target:above,owner:nil,viewport:viewport);XCTAssertFalse(state.upward)
  state.locate(target:below,owner:nil,viewport:viewport);XCTAssertTrue(state.upward)
 }
 func testNavigationOccludedControlRoutesDown() {
  var state=ManualScrollNavigation();state.locate(target:.init(x:32,y:130,width:329,height:23),owner:nil,viewport:viewport)
  XCTAssertFalse(state.upward)
 }
 func testKeyboardOccludedControlRoutesUp() {
  var state=ManualScrollNavigation();state.locate(target:above,owner:nil,viewport:viewport)
  state.locate(target:.init(x:32,y:495,width:329,height:23),owner:nil,viewport:viewport);XCTAssertTrue(state.upward)
 }
 func testInViewportGeometryCannotOverridePersistentDownDirection() {
  var state=ManualScrollNavigation();state.locate(target:above,owner:nil,viewport:viewport)
  state.locate(target:inside,owner:inside,viewport:viewport);XCTAssertFalse(state.upward)
 }
 func testDegenerateAndNonfiniteFramesCannotChooseDirection() {
  for frame in [CGRect.zero,.null,.infinite,.init(x:32,y:CGFloat.nan,width:329,height:23),.init(x:32,y:1000,width:0,height:23)] {
   var state=ManualScrollNavigation();state.locate(target:above,owner:nil,viewport:viewport)
   state.locate(target:frame,owner:frame,viewport:viewport);XCTAssertFalse(state.upward)
  }
 }
 func testForeignHorizontalGeometryDoesNotChooseDirection() {
  var state=ManualScrollNavigation();state.locate(target:above,owner:nil,viewport:viewport)
  state.locate(target:.init(x:400,y:610,width:20,height:23),owner:nil,viewport:viewport);XCTAssertFalse(state.upward)
 }
 func testLargeOwnerSpanningBothEdgesDoesNotInventDirection() {
  var state=ManualScrollNavigation();state.locate(target:above,owner:nil,viewport:viewport)
  state.locate(target:nil,owner:.init(x:16,y:100,width:361,height:800),viewport:viewport);XCTAssertFalse(state.upward)
 }
 func testInvalidViewportDoesNotChooseDirection() {
  var state=ManualScrollNavigation();state.locate(target:above,owner:nil,viewport:viewport)
  state.locate(target:below,owner:below,viewport:.zero);XCTAssertFalse(state.upward)
 }
 func testOneNoProgressReversalPersistsThroughVirtualizedAndStaleInsideFrames() {
  var state=ManualScrollNavigation()
  XCTAssertTrue(state.observe(anchor:"same"));XCTAssertTrue(state.observe(anchor:"same"));XCTAssertTrue(state.observe(anchor:"same"))
  XCTAssertTrue(state.reversed);XCTAssertFalse(state.upward)
  state.locate(target:.init(x:CGFloat.infinity,y:CGFloat.infinity,width:0,height:0),owner:nil,viewport:viewport)
  state.locate(target:inside,owner:nil,viewport:viewport);XCTAssertFalse(state.upward)
 }
 func testSecondNoProgressAfterReversalStopsInsteadOfRepeatedlyToggling() {
  var state=ManualScrollNavigation()
  for _ in 0..<3 { XCTAssertTrue(state.observe(anchor:"same")) }
  XCTAssertTrue(state.observe(anchor:"same"));XCTAssertFalse(state.observe(anchor:"same"))
  XCTAssertFalse(state.upward);XCTAssertTrue(state.reversed)
 }
 func testRealAnchorMovementRestartsNoProgressCountWithoutExtraReversal() {
  var state=ManualScrollNavigation()
  XCTAssertTrue(state.observe(anchor:"a"));XCTAssertTrue(state.observe(anchor:"a"))
  XCTAssertTrue(state.observe(anchor:"b"));XCTAssertFalse(state.reversed)
  XCTAssertTrue(state.observe(anchor:"b"));XCTAssertTrue(state.observe(anchor:"b"));XCTAssertTrue(state.reversed)
  XCTAssertTrue(state.observe(anchor:"c"));XCTAssertTrue(state.observe(anchor:"c"));XCTAssertFalse(state.observe(anchor:"c"))
 }
 func testNewUsableOffscreenEvidenceMayCorrectPriorDirection() {
  var state=ManualScrollNavigation();for _ in 0..<3 { XCTAssertTrue(state.observe(anchor:"same")) }
  state.locate(target:nil,owner:below,viewport:viewport);XCTAssertTrue(state.upward);XCTAssertTrue(state.reversed)
 }
 func testVirtualizedFirstSectionPreservesExplicitTopDirection() {
  var state=ManualScrollNavigation(initiallyUpward:false)
  state.locate(target:nil,owner:nil,viewport:viewport);XCTAssertFalse(state.upward)
  state.locate(target:inside,owner:inside,viewport:viewport);XCTAssertFalse(state.upward)
 }
 func testActualBelowGeometryOverridesInitialTopDirection() {
  var state=ManualScrollNavigation(initiallyUpward:false)
  state.locate(target:below,owner:nil,viewport:viewport);XCTAssertTrue(state.upward)
 }
 func testObservedFirstRowPreventsFurtherDownwardSearch() {
  var state=ManualScrollNavigation(initiallyUpward:false)
  state.locate(target:above,owner:above,viewport:viewport)
  state.observeTopBoundary();XCTAssertTrue(state.upward)
 }
 func testObservedTopDoesNotGrantAnotherNoProgressReversal() {
  var state=ManualScrollNavigation();for _ in 0..<3 { XCTAssertTrue(state.observe(anchor:"same")) }
  XCTAssertTrue(state.reversed);state.observeTopBoundary();XCTAssertTrue(state.upward)
  XCTAssertTrue(state.observe(anchor:"same"));XCTAssertFalse(state.observe(anchor:"same"))
  XCTAssertTrue(state.reversed)
 }
 func testObservedTopOverridesAnIncompatibleSpeculativeReversal() {
  var state=ManualScrollNavigation();for _ in 0..<3 { XCTAssertTrue(state.observe(anchor:"same")) }
  XCTAssertFalse(state.upward);state.observeTopBoundary();XCTAssertTrue(state.upward)
 }
 func testUpToDownNoProgressReversalCannotDragPastObservedTop() {
  var state=ManualScrollNavigation()
  for _ in 0..<3 { XCTAssertTrue(state.observe(anchor:"same",atTop:true));XCTAssertTrue(state.upward) }
  XCTAssertTrue(state.reversed)
  XCTAssertTrue(state.observe(anchor:"same",atTop:true))
  XCTAssertFalse(state.observe(anchor:"same",atTop:true))
 }
}
'''.replace("HELPER", helper)
        cases = re.findall(r"func (test\w+)\(", controls)
        self.assertEqual(len(cases), 29)
        controls += "\nXCTMain([testCase([\n" + "".join(
            f'("{name}", GeometryControls.{name}),\n' for name in cases) + "])])\n"
        with tempfile.TemporaryDirectory(prefix="manual-scroll-controls-") as directory:
            scratch = Path(directory)
            swift = scratch / "main.swift"
            swift.write_text(controls)
            compiled = subprocess.run([shutil.which("swiftc"), "-swift-version", "5",
                "-module-cache-path", str(scratch / "modules"), str(swift), "-o", str(scratch / "controls")],
                capture_output=True, text=True, timeout=60)
            self.assertEqual(compiled.returncode, 0, compiled.stdout + compiled.stderr)
            actual = subprocess.run([str(scratch / "controls")], capture_output=True, text=True, timeout=30)
            self.assertEqual(actual.returncode, 0, actual.stdout + actual.stderr)
            self.assertIn("Executed 29 tests, with 0 failures", actual.stdout)
            print(actual.stdout)

    def test_qa_only_owner_resolution_and_existing_caps_are_preserved(self):
        source = manual_check_source()
        visible = source.split("func visible(", 1)[1].split("func tap(", 1)[0]
        self.assertLess(visible.index("guard !knownID.isEmpty || alternatives != nil || buttonLabel != nil"),
                        visible.index("for attempt in 0..<16"))
        self.assertIn("list.cells.containing(.any,identifier:targetID)", visible)
        self.assertIn("owners.count==1", visible)
        self.assertIn("for attempt in 0..<16", visible)
        # Exhaustion must fail without re-evaluating the original, potentially
        # virtualized query. Successful ordinary buttons still need a native
        # element inside their current owner's viewport before hit testing.
        self.assertIn("listQuery=app.collectionViews.matching(identifier:ownerID)", visible)
        self.assertIn("matches=query.allElementsBoundByAccessibilityElement", visible)
        self.assertIn("guard matches.count<=1", visible)
        self.assertIn("let target=matches.first ?? e", visible)
        self.assertIn("viewport.contains(targetFrame) {", visible)
        self.assertIn("guard target.label == ordinaryButton,target.isEnabled,target.isHittable", visible)
        final = visible.split("start.press(forDuration:0.1,thenDragTo:end)", 1)[1]
        self.assertRegex(final, r'^\s*\}\s*XCTFail\("No safe visible hit region[^\n]+\);return e\s*\}\s*$')
        self.assertNotIn("e.exists", final)
        self.assertNotIn("e.isHittable", final)
        self.assertNotIn("upward=e.frame", visible)
        self.assertNotIn("typeText(", visible)
        self.assertNotIn(".tap()", visible)
        self.assertEqual(source.count("func test"), 5)

    def test_alternative_rows_reach_native_binding_only_after_snapshot_geometry(self):
        source = manual_check_source()
        visible = source.split("func visible(", 1)[1].split("func tap(", 1)[0]
        alternatives = visible.split("// Read candidate geometry from one List snapshot.", 1)[1]
        alternatives = alternatives.split("let exists = !matches.isEmpty", 1)[0]
        self.assertIn("try? list.snapshot()", alternatives)
        self.assertIn("$0.elementType == .staticText && alternatives($0)", alternatives)
        self.assertLess(alternatives.index("manualVisibleCandidate"), alternatives.index(".allElementsBoundByAccessibilityElement"))
        self.assertIn("matching(identifier:candidate.identifier)", alternatives)
        self.assertIn("matching.count==1", alternatives)
        self.assertIn("bound.frame==candidate.frame", alternatives)
        self.assertIn("element.isHittable", alternatives)

    def test_manual_submit_state_is_observed_without_a_contact_lookup(self):
        source = manual_check_source()
        visible = source.split("func visible(", 1)[1].split("func tap(", 1)[0]
        state = 'let observesSubmitState = targetID == "manual-submit" && buttonLabel == nil'
        self.assertIn(state, visible)
        body = visible.split("ManualScrollNavigation.usable(targetFrame),viewport.contains(targetFrame) {", 1)[1]
        self.assertLess(body.index("if observesSubmitState { return target }"), body.index("target.isHittable"))
        self.assertIn('visible(submit,knownID:"manual-submit")', source)
        self.assertIn('predicate:NSPredicate(format:"enabled == %@",NSNumber(value:expected))', source)


if __name__ == "__main__":
    unittest.main()
