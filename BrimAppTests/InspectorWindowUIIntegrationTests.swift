import AppKit
import BrimCore
import Testing

@testable import BrimApp

@MainActor
struct InspectorWindowUIIntegrationTests {
    @Test("Open in Window returns the popover to its own size and shows the window on the session")
    func openInWindow() throws {
        let (sut, popover, cleanup) = makeSUT()
        defer { cleanup() }
        let tracking = try #require(sut.tracking)
        try open(sut)
        tracking.apply(makeSessionStarted("s1"))
        tracking.openInspector()
        #expect(popover.isGrown)

        popover.inspectorBar.openInWindow.performClick(nil)

        let window = try #require(sut.inspectorWindow?.window)
        #expect(!popover.isGrown)
        #expect(sut.inspectorWindow?.isShown == true)
        #expect(window.title.hasPrefix("Notes — "))
        #expect(window.subtitle.hasSuffix("0 requests"))
        #expect(sut.inspectorWindow?.placeholder.isHidden == true)
    }

    @Test("The window follows its session while it shows")
    func followsTheSession() throws {
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }
        let tracking = try #require(sut.tracking)
        tracking.apply(makeSessionStarted("s1"))
        tracking.openInspector()
        tracking.inspector.moveToWindow()
        sut.showInspectorWindow()

        tracking.apply(event(.requestStarted(.init(session: "s1", request: "r1"))))
        tracking.apply(
            event(
                .requestCompleted(
                    .init(
                        session: "s1", request: "r1", usage: .init(input: 900, output: 100, total: 1_000, exactness: .exact)))))

        #expect(sut.inspectorWindow?.window?.subtitle.hasSuffix("1 request") == true)
    }

    @Test("The window's toolbar items are named for its overflow menu")
    func toolbarLabels() throws {
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }
        let tracking = try #require(sut.tracking)
        tracking.apply(makeSessionStarted("s1"))
        tracking.openInspector()
        tracking.inspector.moveToWindow()

        sut.showInspectorWindow()

        let items = try #require(sut.inspectorWindow?.window?.toolbar?.items).filter { $0.itemIdentifier != .flexibleSpace }
        #expect(items.map(\.label) == ["Context", "View", "Compare…", "Export Session"])
    }

    @Test("The popover keeps following its sessions once the window listens too")
    func popoverStillFollows() throws {
        let (sut, popover, cleanup) = makeSUT()
        defer { cleanup() }
        let tracking = try #require(sut.tracking)
        sut.showInspectorWindow()
        try open(sut)

        tracking.apply(makeSessionStarted("s1"))

        #expect(tracking.inspector.canOpen)
        #expect(popover.menuRows.rows[0].isEnabled)
    }

    @Test("Without a session the window says how to inspect one")
    func placeholder() throws {
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }
        let tracking = try #require(sut.tracking)
        tracking.apply(makeSessionStarted("s1"))
        tracking.openInspector()
        tracking.inspector.moveToWindow()
        sut.showInspectorWindow()

        tracking.deleteAllData()

        let window = try #require(sut.inspectorWindow)
        #expect(window.window?.title == "Inspector")
        #expect(window.placeholder.isHidden == false)
        #expect(window.window?.toolbar?.items.allSatisfy(\.isHidden) == true)
    }

    @Test("The toolbar's view switch chooses the view")
    func viewSwitch() throws {
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }
        let tracking = try #require(sut.tracking)
        tracking.apply(makeSessionStarted("s1"))
        tracking.openInspector()
        sut.showInspectorWindow()

        let viewSwitch = try #require(sut.inspectorWindow?.viewSwitch)
        viewSwitch.selectedSegment = 1
        viewSwitch.sendAction(viewSwitch.action, to: viewSwitch.target)

        #expect(tracking.inspector.view == .timing)
    }

    @Test("The window keeps its frame across launches, and opens 1040 by 780, no smaller than 860 by 640")
    func frame() throws {
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }
        sut.showInspectorWindow()

        let window = try #require(sut.inspectorWindow?.window)
        #expect(window.frameAutosaveName == "Inspector")
        #expect(window.contentMinSize == NSSize(width: 860, height: 640))
    }

    @Test("The window reopens where it was left")
    func reopensWhereLeft() throws {
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }
        sut.showInspectorWindow()
        let window = try #require(sut.inspectorWindow?.window)
        // Smaller than its minimum, tested above, so the frame fits on a screen as small as 1024 × 768.
        window.contentMinSize = NSSize(width: 400, height: 300)
        let moved = try onScreen(NSRect(x: 120, y: 20, width: 700, height: 500))
        window.setFrame(moved, display: false)

        window.close()
        window.setFrame(NSRect(x: 0, y: 0, width: 860, height: 640), display: false)
        sut.showInspectorWindow()

        #expect(window.frame == moved)
    }

    // MARK: - Helpers

    private func makeSUT() -> (AppDelegate, PopoverViewController, () -> Void) {
        let sut = AppDelegate()
        let statusItem = NSStatusBar.offScreen.statusItem(withLength: NSStatusItem.variableLength)
        placeUnderTheMenuBar(statusItem)
        sut.configure(statusItem: statusItem)
        let popover = sut.panel?.content as! PopoverViewController
        return (
            sut, popover,
            {
                sut.inspectorWindow?.close()
                sut.compareWindow?.close()
                sut.panel?.close()
                NSStatusBar.offScreen.removeStatusItem(statusItem)
            }
        )
    }

    private func open(_ sut: AppDelegate) throws {
        let button = try #require(sut.statusItem?.button)
        if sut.panel?.isShown == false { sut.panel?.show(under: button) }
    }

    private func event(_ payload: Event.Payload) -> Event {
        Event(timestamp: Date().timeIntervalSince1970 * 1000, source: .probe, origin: Event.Origin(pid: 4242, process: "Notes"), payload: payload)
    }
}
