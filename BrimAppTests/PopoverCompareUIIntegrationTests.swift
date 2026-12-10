@testable import BrimApp
import AppKit
import BrimCore
import Testing

@MainActor
struct PopoverCompareUIIntegrationTests {
    @Test("Compare Runs… grows the popover to 900 on the selected run and the run before it, and Back returns it to its own size")
    func compareRunsAndBack() throws {
        let (sut, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        run("s1", at: 1_000, in: tracking)
        run("s2", at: 2_000, in: tracking)
        try open()

        popover.menuRows.rows[1].press()

        #expect(popover.isGrown)
        #expect(sut.panel.frame.width == 900)
        #expect(tracking.compare.b?.key.session == "s2")
        #expect(tracking.compare.a?.key.session == "s1")
        #expect(popover.showsCompare)
        #expect(!popover.compareContent.banner.isHidden)

        popover.compareBar.back.performClick(nil)

        #expect(!popover.isGrown)
        #expect(sut.panel.frame.width == 360)
    }

    @Test("Without two runs to compare, Compare Runs… leaves the popover as it is")
    func compareRunsNeedsTwoRuns() throws {
        let (_, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        run("s1", at: 1_000, in: tracking)
        try open()

        popover.menuRows.rows[1].press()

        #expect(!popover.isGrown)
    }

    @Test("Compare… in the inspector's bar compares the inspected run, and Escape steps back to the inspector, then the popover")
    func compareFromTheInspector() throws {
        let (sut, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        run("s1", at: 1_000, in: tracking)
        run("s2", at: 2_000, in: tracking)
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
        run("s1", at: 1_000, in: tracking)
        try open()
        tracking.openInspector()

        #expect(!popover.inspectorBar.compare.isEnabled)
        #expect(popover.inspectorBar.compare.title == "Compare…")
    }

    @Test("The pickers and the swap choose the runs, and the comparison follows them")
    func pickersChooseTheRuns() throws {
        let (_, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        run("s1", at: 1_000, in: tracking)
        run("s2", at: 2_000, in: tracking)
        run("s3", at: 3_000, in: tracking)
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
        run("s1", at: 1_000, in: tracking)
        run("s2", at: 2_000, in: tracking)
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
        run("s1", at: 1_000, in: tracking)
        run("s2", at: 2_000, in: tracking)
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
            inspectorView: NullInspectorViewStore(), storeFailed: { _ in })
        let sut = PopoverComposer.panel(tracking: tracking, dependencies: AppDependencies(), showCompareWindow: showCompareWindow)
        tracking.onChange = { [weak sut] in sut?.refresh() }
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        placeUnderTheMenuBar(statusItem)
        let open = {
            let button = try #require(statusItem.button)
            if !sut.isShown { sut.toggle(under: button) }
        }
        return (sut, sut.content as! PopoverViewController, tracking, open, {
            // The panel holds the tracking weakly, as the app delegate owns it.
            withExtendedLifetime(tracking) { sut.close() }
            NSStatusBar.system.removeStatusItem(statusItem)
        })
    }

    /// A session started `offset` milliseconds into the last ten seconds, with one completed request that has a token total.
    private func run(_ id: SessionID, at offset: Double, in tracking: Tracking) {
        let timestamp = Date().timeIntervalSince1970 * 1000 - 10_000 + offset
        tracking.apply(event(.sessionStarted(.init(session: id)), at: timestamp))
        tracking.apply(event(.requestStarted(.init(session: id, request: RequestID(rawValue: "\(id.rawValue)-r1"))), at: timestamp))
        tracking.apply(event(.requestCompleted(.init(
            session: id, request: RequestID(rawValue: "\(id.rawValue)-r1"), usage: .init(input: 900, output: 100, total: 1_000, exactness: .exact))),
            at: timestamp))
    }

    private func event(_ payload: Event.Payload, at timestamp: Double) -> Event {
        Event(timestamp: timestamp, source: .probe, origin: Event.Origin(pid: 4242, process: "Notes"), payload: payload)
    }

    private func labels(in view: NSView) -> [String] {
        descendants(of: view).compactMap { ($0 as? NSTextField)?.stringValue }
    }
}

private extension PopoverViewController {
    /// Compare's bar shows in the grown popover and the inspector's doesn't.
    var showsCompare: Bool { isGrown && !compareBar.isHidden && inspectorBar.isHidden }
}
