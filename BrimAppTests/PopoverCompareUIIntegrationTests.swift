import AppKit
import BrimCore
import XCTest

@testable import BrimApp

@MainActor
final class PopoverCompareUIIntegrationTests: XCTestCase {
    func test_compareRuns_growsThePopoverTo900AsItAnimatesOnTheLatestRunAndTheOneBeforeAndBackReturnsItToItsOwnSize() {
        let (sut, popover, tracking, time) = makeSUT()
        startComparableRun("s1", at: 1_000, in: tracking)
        startComparableRun("s2", at: 2_000, in: tracking)
        sut.open()

        popover.menuRows.rows[1].press()

        XCTAssertTrue(popover.isGrown)
        XCTAssertEqual(sut.panel.frame.width, 360)
        time.advance(by: 1)
        XCTAssertEqual(sut.panel.frame.width, 900)
        XCTAssertEqual(tracking.compare.b?.key.session, "s2")
        XCTAssertEqual(tracking.compare.a?.key.session, "s1")
        XCTAssertTrue(popover.showsCompare)
        XCTAssertFalse(popover.compareContent.banner.isHidden)

        popover.compareBar.back.performClick(nil)

        XCTAssertFalse(popover.isGrown)
        XCTAssertEqual(sut.panel.frame.width, 900)
        time.advance(by: 1)
        XCTAssertEqual(sut.panel.frame.width, 360)
    }

    func test_compareRuns_withoutTwoRunsToCompareLeavesThePopoverAsItIs() {
        let (sut, popover, tracking, _) = makeSUT()
        startComparableRun("s1", at: 1_000, in: tracking)
        sut.open()

        popover.menuRows.rows[1].press()

        XCTAssertFalse(popover.isGrown)
    }

    func test_compare_opensWithNoPickerFocusedAndAPickerTheKeyboardMovedToKeepsItsFocusAsTheRunsChange() {
        let (sut, popover, tracking, _) = makeSUT()
        startComparableRun("s1", at: 1_000, in: tracking)
        startComparableRun("s2", at: 2_000, in: tracking)
        sut.open()

        popover.menuRows.rows[1].press()

        XCTAssertTrue(sut.panel.firstResponder === sut.panel)

        sut.panel.makeFirstResponder(popover.compareContent.pickers.b)
        startComparableRun("s3", at: 3_000, in: tracking)

        XCTAssertTrue(sut.panel.firstResponder === popover.compareContent.pickers.b)
    }

    func test_inspectorBarsCompare_comparesTheInspectedRunAndEscapeStepsBackToTheInspectorThenThePopover() throws {
        let (sut, popover, tracking, _) = makeSUT()
        startComparableRun("s1", at: 1_000, in: tracking)
        startComparableRun("s2", at: 2_000, in: tracking)
        sut.open()
        tracking.inspector.open(preferring: try XCTUnwrap(tracking.compare.comparableSessions.last).key)
        XCTAssertTrue(popover.inspectorBar.compare.isEnabled)

        popover.inspectorBar.compare.performClick(nil)

        XCTAssertEqual(tracking.compare.b?.key.session, "s1")
        XCTAssertTrue(popover.showsCompare)

        sut.panel.cancelOperation(nil)
        XCTAssertTrue(popover.isGrown && !popover.showsCompare)

        sut.panel.cancelOperation(nil)
        XCTAssertFalse(popover.isGrown)
        XCTAssertTrue(sut.isShown)
    }

    func test_inspectorBarsCompare_withoutAnotherRunIsDimmed() {
        let (sut, popover, tracking, _) = makeSUT()
        startComparableRun("s1", at: 1_000, in: tracking)
        sut.open()
        tracking.openInspector()

        XCTAssertFalse(popover.inspectorBar.compare.isEnabled)
        XCTAssertEqual(popover.inspectorBar.compare.title, "Compare…")
    }

    func test_pickersAndTheSwap_chooseTheRunsAndOneRunForBothShowsTheNoteInPlaceOfTheComparison() throws {
        let (sut, popover, tracking, _) = makeSUT()
        startComparableRun("s1", at: 1_000, in: tracking)
        startComparableRun("s2", at: 2_000, in: tracking)
        startComparableRun("s3", at: 3_000, in: tracking)
        sut.open()
        tracking.openCompare()
        let pickers = popover.compareContent.pickers

        pickers.swap.performClick(nil)
        XCTAssertEqual(tracking.compare.a?.key.session, "s3")

        try XCTUnwrap(pickers.b.menuOfRuns.items.first { $0.title.contains("Session 3") }).performAction()

        XCTAssertEqual(tracking.compare.b?.key.session, "s3")
        XCTAssertFalse(popover.compareContent.note.isHiddenOrHasHiddenAncestor)
        XCTAssertTrue(popover.compareContent.banner.isHidden)
    }

    func test_openInWindow_leavesThePopoverAndKeepsTheRuns() {
        var shown = 0
        let (sut, popover, tracking, _) = makeSUT(showCompareWindow: { shown += 1 })
        startComparableRun("s1", at: 1_000, in: tracking)
        startComparableRun("s2", at: 2_000, in: tracking)
        sut.open()
        tracking.openCompare()

        popover.compareBar.openInWindow.performClick(nil)

        XCTAssertEqual(shown, 1)
        XCTAssertFalse(popover.isGrown)
        XCTAssertEqual(tracking.compare.b?.key.session, "s2")
    }

    func test_bar_namesCompareAndItsButtons() {
        let (sut, popover, tracking, _) = makeSUT()
        startComparableRun("s1", at: 1_000, in: tracking)
        startComparableRun("s2", at: 2_000, in: tracking)
        sut.open()
        tracking.openCompare()

        XCTAssertEqual(labels(in: popover.compareBar), ["Compare Runs", "A is the baseline, B the change"])
        XCTAssertEqual(popover.compareBar.back.accessibilityLabel(), "Back")
        XCTAssertEqual(popover.compareBar.openInWindow.accessibilityLabel(), "Open in Window")
    }

    // MARK: - Helpers

    private func makeSUT(
        showCompareWindow: @escaping () -> Void = {}, file: StaticString = #filePath, line: UInt = #line
    ) -> (sut: MenuBarPanelController, popover: PopoverViewController, tracking: Tracking, time: ManualAnimationClock) {
        let (sut, popover, tracking, time) = makePopoverPanel(showCompareWindow: showCompareWindow, file: file, line: line)
        trackForMemoryLeaks(tracking, file: file, line: line)
        return (sut, popover, tracking, time)
    }
}

extension PopoverViewController {
    /// Compare's bar shows in the grown popover and the inspector's doesn't.
    fileprivate var showsCompare: Bool { isGrown && !compareBar.isHidden && inspectorBar.isHidden }
}
