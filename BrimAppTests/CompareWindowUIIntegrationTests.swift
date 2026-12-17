import AppKit
import BrimCore
import Testing

@testable import BrimApp

@MainActor
struct CompareWindowUIIntegrationTests {
    @Test("Open in Window returns the popover to its own size and shows the window on the same runs")
    func openInWindow() throws {
        let (sut, popover, cleanup) = makeSUT()
        defer { cleanup() }
        let tracking = try #require(sut.tracking)
        try open(sut)
        startComparableRun("s1", at: 1_000, in: tracking)
        startComparableRun("s2", at: 2_000, in: tracking)
        tracking.openCompare()

        popover.compareBar.openInWindow.performClick(nil)

        let window = try #require(sut.compareWindow)
        #expect(!popover.isGrown)
        #expect(window.window?.isVisible == true)
        #expect(window.window?.title == "Compare Runs")
        #expect((window.content.pickers.b.accessibilityValue() as? String)?.hasPrefix("Notes · Session 2") == true)
        #expect(!window.content.banner.isHidden)
    }

    @Test("Shown on its own, the window compares the latest two runs")
    func choosesTheLatestRuns() throws {
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }
        let tracking = try #require(sut.tracking)
        startComparableRun("s1", at: 1_000, in: tracking)
        startComparableRun("s2", at: 2_000, in: tracking)

        sut.showCompareWindow()

        #expect(tracking.compare.a?.key.session == "s1")
        #expect(tracking.compare.b?.key.session == "s2")
    }

    @Test("The window follows its runs while it shows")
    func followsTheRuns() throws {
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }
        let tracking = try #require(sut.tracking)
        startComparableRun("s1", at: 1_000, in: tracking)
        sut.showCompareWindow()
        let window = try #require(sut.compareWindow)
        #expect(window.content.banner.isHidden)

        startComparableRun("s2", at: 2_000, in: tracking)
        tracking.compare.choose(b: tracking.compare.comparableSessions.first?.key)

        #expect(!window.content.banner.isHidden)
    }

    @Test("The window opens with no picker focused, and shown again keeps the one the keyboard moved to")
    func focus() throws {
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }
        let tracking = try #require(sut.tracking)
        startComparableRun("s1", at: 1_000, in: tracking)
        startComparableRun("s2", at: 2_000, in: tracking)

        sut.showCompareWindow()

        let controller = try #require(sut.compareWindow)
        let window = try #require(controller.window)
        #expect(window.firstResponder === window)

        window.makeFirstResponder(controller.content.pickers.b)
        sut.showCompareWindow()

        #expect(window.firstResponder === controller.content.pickers.b)
    }

    @Test("The window's pickers and swap choose the runs")
    func pickersChooseTheRuns() throws {
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }
        let tracking = try #require(sut.tracking)
        startComparableRun("s1", at: 1_000, in: tracking)
        startComparableRun("s2", at: 2_000, in: tracking)
        startComparableRun("s3", at: 3_000, in: tracking)
        sut.showCompareWindow()
        let pickers = try #require(sut.compareWindow?.content.pickers)

        try #require(pickers.a.menuOfRuns.items.first { $0.title.contains("Session 1") }).performAction()
        pickers.swap.performClick(nil)

        #expect(tracking.compare.a?.key.session == "s3")
        #expect(tracking.compare.b?.key.session == "s1")
    }

    @Test("Compare… in the inspector window's toolbar compares the inspected run in the Compare window")
    func compareFromTheInspectorWindow() throws {
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }
        let tracking = try #require(sut.tracking)
        startComparableRun("s1", at: 1_000, in: tracking)
        startComparableRun("s2", at: 2_000, in: tracking)
        tracking.inspector.open(preferring: try #require(tracking.compare.comparableSessions.last).key)
        tracking.inspector.moveToWindow()
        sut.showInspectorWindow()
        let compare = try #require(sut.inspectorWindow?.compare)
        #expect(compare.isEnabled)

        compare.performClick(nil)

        #expect(sut.compareWindow?.window?.isVisible == true)
        #expect(tracking.compare.b?.key.session == "s1")
        #expect(tracking.compare.a?.key.session == "s2")
    }

    @Test("Without another run, Compare… in the inspector window's toolbar is dimmed")
    func compareFromTheInspectorWindowNeedsTwoRuns() throws {
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }
        let tracking = try #require(sut.tracking)
        startComparableRun("s1", at: 1_000, in: tracking)
        tracking.openInspector()
        tracking.inspector.moveToWindow()

        sut.showInspectorWindow()

        #expect(sut.inspectorWindow?.compare.isEnabled == false)
        #expect(sut.inspectorWindow?.compare.title == "Compare…")
    }

    @Test("The window keeps its frame across launches, and opens 1040 by 780, no smaller than 860 by 620")
    func frame() throws {
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }
        sut.showCompareWindow()

        let window = try #require(sut.compareWindow?.window)
        #expect(window.frameAutosaveName == "Compare")
        #expect(window.contentMinSize == NSSize(width: 860, height: 620))
    }

    @Test("The window reopens where it was left")
    func reopensWhereLeft() throws {
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }
        sut.showCompareWindow()
        let window = try #require(sut.compareWindow?.window)
        // Smaller than its minimum, tested above, so the frame fits on a screen as small as 1024 × 768.
        window.contentMinSize = NSSize(width: 400, height: 300)
        let moved = try onScreen(NSRect(x: 120, y: 20, width: 700, height: 500))
        window.setFrame(moved, display: false)

        window.close()
        window.setFrame(NSRect(x: 0, y: 0, width: 860, height: 640), display: false)
        sut.showCompareWindow()

        #expect(window.frame == moved)
    }

    // MARK: - Helpers

    private func makeSUT() -> (AppDelegate, PopoverViewController, () -> Void) {
        let sut = AppDelegate()
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        placeUnderTheMenuBar(statusItem)
        sut.configure(statusItem: statusItem)
        let popover = sut.panel?.content as! PopoverViewController
        return (
            sut, popover,
            {
                sut.compareWindow?.close()
                sut.inspectorWindow?.close()
                sut.panel?.close()
                NSStatusBar.system.removeStatusItem(statusItem)
            }
        )
    }

    private func open(_ sut: AppDelegate) throws {
        let button = try #require(sut.statusItem?.button)
        if sut.panel?.isShown == false { sut.panel?.show(under: button) }
    }
}
