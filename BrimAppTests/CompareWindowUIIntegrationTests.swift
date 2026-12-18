import AppKit
import BrimCore
import XCTest

@testable import BrimApp

@MainActor
final class CompareWindowUIIntegrationTests: XCTestCase {
    func test_openInWindow_returnsThePopoverToItsOwnSizeAndShowsTheWindowOnTheSameRuns() throws {
        let (sut, popover) = makeSUT()
        let tracking = try XCTUnwrap(sut.tracking)
        try open(sut)
        startComparableRun("s1", at: 1_000, in: tracking)
        startComparableRun("s2", at: 2_000, in: tracking)
        tracking.openCompare()

        popover.compareBar.openInWindow.performClick(nil)

        let window = try XCTUnwrap(sut.compareWindow)
        XCTAssertFalse(popover.isGrown)
        XCTAssertTrue(window.isShown)
        XCTAssertEqual(window.window?.title, "Compare Runs")
        XCTAssertEqual((window.content.pickers.b.accessibilityValue() as? String)?.hasPrefix("Notes · Session 2"), true)
        XCTAssertFalse(window.content.banner.isHidden)
    }

    func test_showCompareWindow_onItsOwnComparesTheLatestTwoRuns() throws {
        let (sut, _) = makeSUT()
        let tracking = try XCTUnwrap(sut.tracking)
        startComparableRun("s1", at: 1_000, in: tracking)
        startComparableRun("s2", at: 2_000, in: tracking)

        sut.showCompareWindow()

        XCTAssertEqual(tracking.compare.a?.key.session, "s1")
        XCTAssertEqual(tracking.compare.b?.key.session, "s2")
    }

    func test_compareWindow_followsItsRunsWhileItShows() throws {
        let (sut, _) = makeSUT()
        let tracking = try XCTUnwrap(sut.tracking)
        startComparableRun("s1", at: 1_000, in: tracking)
        sut.showCompareWindow()
        let window = try XCTUnwrap(sut.compareWindow)
        XCTAssertTrue(window.content.banner.isHidden)

        startComparableRun("s2", at: 2_000, in: tracking)
        tracking.compare.choose(b: tracking.compare.comparableSessions.first?.key)

        XCTAssertFalse(window.content.banner.isHidden)
    }

    func test_showCompareWindow_opensWithNoPickerFocusedAndShownAgainKeepsTheOneTheKeyboardMovedTo() throws {
        let (sut, _) = makeSUT()
        let tracking = try XCTUnwrap(sut.tracking)
        startComparableRun("s1", at: 1_000, in: tracking)
        startComparableRun("s2", at: 2_000, in: tracking)

        sut.showCompareWindow()

        let controller = try XCTUnwrap(sut.compareWindow)
        let window = try XCTUnwrap(controller.window)
        XCTAssertTrue(window.firstResponder === window)

        window.makeFirstResponder(controller.content.pickers.b)
        sut.showCompareWindow()

        XCTAssertTrue(window.firstResponder === controller.content.pickers.b)
    }

    func test_compareWindowsPickersAndSwap_chooseTheRuns() throws {
        let (sut, _) = makeSUT()
        let tracking = try XCTUnwrap(sut.tracking)
        startComparableRun("s1", at: 1_000, in: tracking)
        startComparableRun("s2", at: 2_000, in: tracking)
        startComparableRun("s3", at: 3_000, in: tracking)
        sut.showCompareWindow()
        let pickers = try XCTUnwrap(sut.compareWindow?.content.pickers)

        try XCTUnwrap(pickers.a.menuOfRuns.items.first { $0.title.contains("Session 1") }).performAction()
        pickers.swap.performClick(nil)

        XCTAssertEqual(tracking.compare.a?.key.session, "s3")
        XCTAssertEqual(tracking.compare.b?.key.session, "s1")
    }

    func test_inspectorWindowsCompare_comparesTheInspectedRunInTheCompareWindow() throws {
        let (sut, _) = makeSUT()
        let tracking = try XCTUnwrap(sut.tracking)
        startComparableRun("s1", at: 1_000, in: tracking)
        startComparableRun("s2", at: 2_000, in: tracking)
        tracking.inspector.open(preferring: try XCTUnwrap(tracking.compare.comparableSessions.last).key)
        tracking.inspector.moveToWindow()
        sut.showInspectorWindow()
        let compare = try XCTUnwrap(sut.inspectorWindow?.compare)
        XCTAssertTrue(compare.isEnabled)

        compare.performClick(nil)

        XCTAssertEqual(sut.compareWindow?.isShown, true)
        XCTAssertEqual(tracking.compare.b?.key.session, "s1")
        XCTAssertEqual(tracking.compare.a?.key.session, "s2")
    }

    func test_inspectorWindowsCompare_withoutAnotherRunIsDimmed() throws {
        let (sut, _) = makeSUT()
        let tracking = try XCTUnwrap(sut.tracking)
        startComparableRun("s1", at: 1_000, in: tracking)
        tracking.openInspector()
        tracking.inspector.moveToWindow()

        sut.showInspectorWindow()

        XCTAssertEqual(sut.inspectorWindow?.compare.isEnabled, false)
        XCTAssertEqual(sut.inspectorWindow?.compare.title, "Compare…")
    }

    func test_compareWindow_keepsItsFrameAcrossLaunchesAndIsNoSmallerThan860By620() throws {
        let (sut, _) = makeSUT()
        sut.showCompareWindow()

        let window = try XCTUnwrap(sut.compareWindow?.window)
        XCTAssertEqual(window.frameAutosaveName, "Compare")
        XCTAssertEqual(window.contentMinSize, NSSize(width: 860, height: 620))
    }

    // MARK: - Helpers

    /// The app's delegate configured on an off-screen status item, its windows and panel closed after the test.
    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> (AppDelegate, PopoverViewController) {
        let sut = AppDelegate()
        let statusItem = NSStatusBar.offScreen.statusItem(withLength: NSStatusItem.variableLength)
        placeUnderTheMenuBar(statusItem)
        sut.configure(statusItem: statusItem)
        let popover = sut.panel?.content as! PopoverViewController
        trackForMemoryLeaks(sut, file: file, line: line)
        addTeardownBlock { @MainActor [weak sut] in
            sut?.compareWindow?.close()
            sut?.inspectorWindow?.close()
            sut?.panel?.close()
            NSStatusBar.offScreen.removeStatusItem(statusItem)
        }
        return (sut, popover)
    }

    private func open(_ sut: AppDelegate) throws {
        let button = try XCTUnwrap(sut.statusItem?.button)
        if sut.panel?.isShown == false { sut.panel?.show(under: button) }
    }
}
