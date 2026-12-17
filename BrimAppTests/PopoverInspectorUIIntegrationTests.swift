import AppKit
import BrimCore
import Testing

@testable import BrimApp

@MainActor
struct PopoverInspectorUIIntegrationTests {
    @Test("Open Inspector grows the popover to 900, as it animates, on the session, and Back returns it to its own size")
    func openInspectorAndBack() async throws {
        let (sut, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        tracking.apply(makeSessionStarted("s1"))
        try open()

        popover.menuRows.rows[0].press()

        #expect(popover.isGrown)
        #expect(sut.panel.frame.width == 360)
        #expect(await eventually { sut.panel.frame.width == 900 })
        #expect(labels(in: popover.inspectorBar).contains { $0.hasPrefix("Notes — ") })

        popover.inspectorBar.back.performClick(nil)

        #expect(!popover.isGrown)
        #expect(await eventually { sut.panel.frame.width == 360 })
    }

    @Test("Escape in the grown popover goes back and leaves the panel open")
    func escapeGoesBack() throws {
        let (sut, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        tracking.apply(makeSessionStarted("s1"))
        try open()
        tracking.openInspector()

        sut.panel.cancelOperation(nil)

        #expect(!popover.isGrown)
        #expect(sut.isShown)
    }

    @Test("Closing keeps the inspector, and opening again shows it grown")
    func reopensGrown() throws {
        let (sut, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        tracking.apply(makeSessionStarted("s1"))
        try open()
        tracking.openInspector()

        sut.close()
        try open()

        #expect(popover.isGrown)
        #expect(sut.panel.frame.width == 900)
    }

    @Test("Reopened grown, the popover keeps the room its own content had once it returns to its size")
    func keepsItsRoomAfterReopeningGrown() throws {
        let (_, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        for number in 1...12 { tracking.apply(makeSessionStarted(SessionID(rawValue: "s\(number)"))) }
        try open()
        popover.releaseHeldHeight(within: 700)
        let ownHeight = popover.view.fittingSize.height

        tracking.openInspector()
        popover.releaseHeldHeight(within: 700)
        tracking.inspector.closePane()

        #expect(popover.view.fittingSize.height == ownHeight)
    }

    @Test("The grown popover follows its session as it changes")
    func followsTheSession() throws {
        let (_, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        tracking.apply(makeSessionStarted("s1"))
        try open()
        tracking.openInspector()

        tracking.apply(event(.requestStarted(.init(session: "s1", request: "r1"))))
        tracking.apply(
            event(
                .requestCompleted(
                    .init(
                        session: "s1", request: "r1", usage: .init(input: 900, output: 100, total: 1_000, exactness: .exact)))))

        #expect(labels(in: popover.inspectorBar).contains { $0.hasSuffix("1 request") })
    }

    @Test("When the inspected session is gone, the popover returns to its own size and content")
    func goneSessionFallsBack() throws {
        let (sut, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        tracking.apply(makeSessionStarted("s1"))
        try open()
        tracking.openInspector()

        tracking.deleteAllData()

        #expect(!popover.isGrown)
        #expect(sut.panel.frame.width == 360)
    }

    @Test("The overflow card's Open in Inspector inspects its own session")
    func overflowCardOpensItsSession() throws {
        let (_, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        tracking.apply(event(.requestStarted(.init(session: "s1", request: "r1"))))
        tracking.apply(event(.contextExceeded(.init(session: "s1", tokenCount: 4_308, contextSize: 4_096))))
        tracking.apply(event(.requestCompleted(.init(session: "s1", request: "r1"))))
        tracking.apply(makeSessionStarted("s2"))
        let overflowed = try #require(tracking.popoverState.sessions.screen.sessions.first { $0.key.session == "s1" }).key
        tracking.popover.select(overflowed)
        try open()

        try #require(button(titled: "Open in Inspector", in: popover.content)).performClick(nil)

        #expect(tracking.inspector.inspectedKey == overflowed)
        #expect(popover.isGrown)
    }

    @Test("The bar's view switch chooses the view")
    func viewSwitch() throws {
        let (_, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        tracking.apply(makeSessionStarted("s1"))
        try open()
        tracking.openInspector()

        let viewSwitch = popover.inspectorBar.viewSwitch
        viewSwitch.selectedSegment = 1
        viewSwitch.sendAction(viewSwitch.action, to: viewSwitch.target)

        #expect(tracking.inspector.view == .timing)
    }

    // MARK: - Helpers

    private func makeSUT() -> (
        sut: MenuBarPanelController, popover: PopoverViewController, tracking: Tracking, open: () throws -> Void, cleanup: () -> Void
    ) {
        let tracking = Tracking(
            menuBar: MenuBarGlyphViewDummy(), history: NullEventArchive(), names: NullSessionNamesStore(), settings: NullSettingsStore(),
            inspectorView: NullInspectorViewStore(), exportFiles: AtomicFileWriter(), storeFailed: { _ in })
        let sut = PopoverComposer.panel(tracking: tracking, dependencies: AppDependencies())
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

    private func event(_ payload: Event.Payload) -> Event {
        Event(timestamp: Date().timeIntervalSince1970 * 1000, source: .probe, origin: Event.Origin(pid: 4242, process: "Notes"), payload: payload)
    }
}
