import AppKit
import BrimCore
import XCTest

@testable import BrimApp

@MainActor
final class InspectorWindowUIIntegrationTests: XCTestCase {
    func test_openInWindow_returnsThePopoverToItsOwnSizeAndShowsTheWindowOnTheSession() throws {
        let (sut, popover) = makeSUT()
        let tracking = try XCTUnwrap(sut.tracking)
        try open(sut)
        tracking.apply(makeSessionStarted("s1"))
        tracking.openInspector()
        XCTAssertTrue(popover.isGrown)

        popover.inspectorBar.openInWindow.performClick(nil)

        let window = try XCTUnwrap(sut.inspectorWindow?.window)
        XCTAssertFalse(popover.isGrown)
        XCTAssertEqual(sut.inspectorWindow?.isShown, true)
        XCTAssertTrue(window.title.hasPrefix("Notes — "))
        XCTAssertTrue(window.subtitle.hasSuffix("0 requests"))
        XCTAssertEqual(sut.inspectorWindow?.placeholder.isHidden, true)
    }

    func test_inspectorWindow_followsItsSessionWhileItShows() throws {
        let (sut, _) = makeSUT()
        let tracking = try XCTUnwrap(sut.tracking)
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

        XCTAssertEqual(sut.inspectorWindow?.window?.subtitle.hasSuffix("1 request"), true)
    }

    func test_toolbarItems_areNamedForTheOverflowMenu() throws {
        let (sut, _) = makeSUT()
        let tracking = try XCTUnwrap(sut.tracking)
        tracking.apply(makeSessionStarted("s1"))
        tracking.openInspector()
        tracking.inspector.moveToWindow()

        sut.showInspectorWindow()

        let items = try XCTUnwrap(sut.inspectorWindow?.window?.toolbar?.items).filter { $0.itemIdentifier != .flexibleSpace }
        XCTAssertEqual(items.map(\.label), ["Context", "View", "Compare…", "Export Session"])
    }

    func test_popover_keepsFollowingItsSessionsOnceTheWindowListensToo() throws {
        let (sut, popover) = makeSUT()
        let tracking = try XCTUnwrap(sut.tracking)
        sut.showInspectorWindow()
        try open(sut)

        tracking.apply(makeSessionStarted("s1"))

        XCTAssertTrue(tracking.inspector.canOpen)
        XCTAssertTrue(popover.menuRows.rows[0].isEnabled)
    }

    func test_inspectorWindow_withoutASessionSaysHowToInspectOne() throws {
        let (sut, _) = makeSUT()
        let tracking = try XCTUnwrap(sut.tracking)
        tracking.apply(makeSessionStarted("s1"))
        tracking.openInspector()
        tracking.inspector.moveToWindow()
        sut.showInspectorWindow()

        tracking.deleteAllData()

        let window = try XCTUnwrap(sut.inspectorWindow)
        XCTAssertEqual(window.window?.title, "Inspector")
        XCTAssertEqual(window.placeholder.isHidden, false)
        XCTAssertEqual(window.window?.toolbar?.items.allSatisfy(\.isHidden), true)
    }

    func test_toolbarsViewSwitch_choosesTheView() throws {
        let (sut, _) = makeSUT()
        let tracking = try XCTUnwrap(sut.tracking)
        tracking.apply(makeSessionStarted("s1"))
        tracking.openInspector()
        sut.showInspectorWindow()

        let viewSwitch = try XCTUnwrap(sut.inspectorWindow?.viewSwitch)
        viewSwitch.selectedSegment = 1
        viewSwitch.sendAction(viewSwitch.action, to: viewSwitch.target)

        XCTAssertEqual(tracking.inspector.view, .timing)
    }

    func test_inspectorWindow_keepsItsFrameAcrossLaunchesAndIsNoSmallerThan860By640() throws {
        let (sut, _) = makeSUT()
        sut.showInspectorWindow()

        let window = try XCTUnwrap(sut.inspectorWindow?.window)
        XCTAssertEqual(window.frameAutosaveName, "Inspector")
        XCTAssertEqual(window.contentMinSize, NSSize(width: 860, height: 640))
    }

    func test_showInspectorWindow_reopensWhereItWasLeft() throws {
        let (sut, _) = makeSUT()
        sut.showInspectorWindow()
        let window = try XCTUnwrap(sut.inspectorWindow?.window)
        // Smaller than its minimum, tested above, so the frame fits on a screen as small as 1024 × 768.
        window.contentMinSize = NSSize(width: 400, height: 300)
        let moved = try onScreen(NSRect(x: 120, y: 20, width: 700, height: 500))
        window.setFrame(moved, display: false)

        window.close()
        window.setFrame(NSRect(x: 0, y: 0, width: 860, height: 640), display: false)
        sut.showInspectorWindow()

        XCTAssertEqual(window.frame, moved)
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
            sut?.inspectorWindow?.close()
            sut?.compareWindow?.close()
            sut?.panel?.close()
            NSStatusBar.offScreen.removeStatusItem(statusItem)
        }
        return (sut, popover)
    }

    private func open(_ sut: AppDelegate) throws {
        let button = try XCTUnwrap(sut.statusItem?.button)
        if sut.panel?.isShown == false { sut.panel?.show(under: button) }
    }

    private func event(_ payload: Event.Payload) -> Event {
        Event(timestamp: Date().timeIntervalSince1970 * 1000, source: .probe, origin: Event.Origin(pid: 4242, process: "Notes"), payload: payload)
    }
}
