import AppKit
import BrimCore
import Testing

@testable import BrimApp

@MainActor
struct PopoverCompareUIIntegrationTests {
    @Test(
        "Compare Runs… grows the popover to 900, as it animates, on the most recently active run and the one started before it, and Back returns it to its own size"
    )
    func compareRunsAndBack() async throws {
        let (sut, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        startComparableRun("s1", at: 1_000, in: tracking)
        startComparableRun("s2", at: 2_000, in: tracking)
        try open()

        popover.menuRows.rows[1].press()

        #expect(popover.isGrown)
        #expect(sut.panel.frame.width == 360)
        #expect(await eventually { sut.panel.frame.width == 900 })
        #expect(tracking.compare.b?.key.session == "s2")
        #expect(tracking.compare.a?.key.session == "s1")
        #expect(popover.showsCompare)
        #expect(!popover.compareContent.banner.isHidden)

        popover.compareBar.back.performClick(nil)

        #expect(!popover.isGrown)
        #expect(await eventually { sut.panel.frame.width == 360 })
    }

    @Test("Without two runs to compare, Compare Runs… leaves the popover as it is")
    func compareRunsNeedsTwoRuns() throws {
        let (_, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        startComparableRun("s1", at: 1_000, in: tracking)
        try open()

        popover.menuRows.rows[1].press()

        #expect(!popover.isGrown)
    }

    @Test("Compare opens with no picker focused, and a picker the keyboard moved to keeps its focus as the runs change")
    func focus() throws {
        let (sut, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        startComparableRun("s1", at: 1_000, in: tracking)
        startComparableRun("s2", at: 2_000, in: tracking)
        try open()

        popover.menuRows.rows[1].press()

        #expect(sut.panel.firstResponder === sut.panel)

        sut.panel.makeFirstResponder(popover.compareContent.pickers.b)
        startComparableRun("s3", at: 3_000, in: tracking)

        #expect(sut.panel.firstResponder === popover.compareContent.pickers.b)
    }

    @Test("Compare… in the inspector's bar compares the inspected run, and Escape steps back to the inspector, then the popover")
    func compareFromTheInspector() throws {
        let (sut, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        startComparableRun("s1", at: 1_000, in: tracking)
        startComparableRun("s2", at: 2_000, in: tracking)
        try open()
        tracking.inspector.open(preferring: try #require(tracking.compare.comparableSessions.last).key)
        #expect(popover.inspectorBar.compare.isEnabled)

        popover.inspectorBar.compare.performClick(nil)

        #expect(tracking.compare.b?.key.session == "s1")
        #expect(popover.showsCompare)

        sut.panel.cancelOperation(nil)
        #expect(popover.isGrown && !popover.showsCompare)

        sut.panel.cancelOperation(nil)
        #expect(!popover.isGrown)
        #expect(sut.isShown)
    }

    @Test("Without another run, Compare… in the inspector's bar is dimmed")
    func compareFromTheInspectorNeedsTwoRuns() throws {
        let (_, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        startComparableRun("s1", at: 1_000, in: tracking)
        try open()
        tracking.openInspector()

        #expect(!popover.inspectorBar.compare.isEnabled)
        #expect(popover.inspectorBar.compare.title == "Compare…")
    }

    @Test("The pickers and the swap choose the runs, and picking one run for both shows the note in place of the comparison")
    func pickersChooseTheRuns() throws {
        let (_, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        startComparableRun("s1", at: 1_000, in: tracking)
        startComparableRun("s2", at: 2_000, in: tracking)
        startComparableRun("s3", at: 3_000, in: tracking)
        try open()
        tracking.openCompare()
        let pickers = popover.compareContent.pickers

        pickers.swap.performClick(nil)
        #expect(tracking.compare.a?.key.session == "s3")

        try #require(pickers.b.menuOfRuns.items.first { $0.title.contains("Session 3") }).performAction()

        #expect(tracking.compare.b?.key.session == "s3")
        #expect(!popover.compareContent.note.isHiddenOrHasHiddenAncestor)
        #expect(popover.compareContent.banner.isHidden)
    }

    @Test("Open in Window leaves the popover and keeps the runs")
    func openInWindow() throws {
        var shown = 0
        let (_, popover, tracking, open, cleanup) = makeSUT(showCompareWindow: { shown += 1 })
        defer { cleanup() }
        startComparableRun("s1", at: 1_000, in: tracking)
        startComparableRun("s2", at: 2_000, in: tracking)
        try open()
        tracking.openCompare()

        popover.compareBar.openInWindow.performClick(nil)

        #expect(shown == 1)
        #expect(!popover.isGrown)
        #expect(tracking.compare.b?.key.session == "s2")
    }

    @Test("The bar names Compare and its buttons")
    func barWording() throws {
        let (_, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        startComparableRun("s1", at: 1_000, in: tracking)
        startComparableRun("s2", at: 2_000, in: tracking)
        try open()
        tracking.openCompare()

        #expect(labels(in: popover.compareBar) == ["Compare Runs", "A is the baseline, B the change"])
        #expect(popover.compareBar.back.accessibilityLabel() == "Back")
        #expect(popover.compareBar.openInWindow.accessibilityLabel() == "Open in Window")
    }

    // MARK: - Helpers

    private func makeSUT(showCompareWindow: @escaping () -> Void = {}) -> (
        sut: MenuBarPanelController, popover: PopoverViewController, tracking: Tracking, open: () throws -> Void, cleanup: () -> Void
    ) {
        let tracking = Tracking(
            menuBar: MenuBarGlyphViewDummy(), history: NullEventArchive(), names: NullSessionNamesStore(), settings: NullSettingsStore(),
            inspectorView: NullInspectorViewStore(), exportFiles: AtomicFileWriter(), storeFailed: { _ in })
        let sut = PopoverComposer.panel(tracking: tracking, dependencies: AppDependencies(), showCompareWindow: showCompareWindow)
        sut.motion = MotionPlayer(reduceMotion: { false })
        tracking.onChange = { [weak sut] in sut?.refresh() }
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        placeUnderTheMenuBar(statusItem)
        let open = {
            let button = try #require(statusItem.button)
            if !sut.isShown { sut.toggle(under: button) }
        }
        return (
            sut, sut.content as! PopoverViewController, tracking, open,
            {
                // The panel holds the tracking weakly, as the app delegate owns it.
                withExtendedLifetime(tracking) { sut.close() }
                NSStatusBar.system.removeStatusItem(statusItem)
            }
        )
    }
}

extension PopoverViewController {
    /// Compare's bar shows in the grown popover and the inspector's doesn't.
    fileprivate var showsCompare: Bool { isGrown && !compareBar.isHidden && inspectorBar.isHidden }
}
