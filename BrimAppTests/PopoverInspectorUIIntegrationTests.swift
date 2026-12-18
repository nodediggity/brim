import AppKit
import BrimCore
import XCTest

@testable import BrimApp

@MainActor
final class PopoverInspectorUIIntegrationTests: XCTestCase {
    func test_openInspector_growsThePopoverTo900AsItAnimatesOnTheSessionAndBackReturnsItToItsOwnSize() {
        let (sut, popover, tracking, time) = makeSUT()
        tracking.apply(makeSessionStarted("s1"))
        sut.open()

        popover.menuRows.rows[0].press()

        XCTAssertTrue(popover.isGrown)
        XCTAssertEqual(sut.panel.frame.width, 360)
        time.advance(by: 1)
        XCTAssertEqual(sut.panel.frame.width, 900)
        XCTAssertTrue(labels(in: popover.inspectorBar).contains { $0.hasPrefix("Notes — ") })

        popover.inspectorBar.back.performClick(nil)

        XCTAssertFalse(popover.isGrown)
        XCTAssertEqual(sut.panel.frame.width, 900)
        time.advance(by: 1)
        XCTAssertEqual(sut.panel.frame.width, 360)
    }

    func test_escape_inTheGrownPopoverGoesBackAndLeavesThePanelOpen() {
        let (sut, popover, tracking, _) = makeSUT()
        tracking.apply(makeSessionStarted("s1"))
        sut.open()
        tracking.openInspector()

        sut.panel.cancelOperation(nil)

        XCTAssertFalse(popover.isGrown)
        XCTAssertTrue(sut.isShown)
    }

    func test_open_afterClosingKeepsTheInspectorAndShowsItGrown() {
        let (sut, popover, tracking, _) = makeSUT()
        tracking.apply(makeSessionStarted("s1"))
        sut.open()
        tracking.openInspector()

        sut.close()
        sut.open()

        XCTAssertTrue(popover.isGrown)
        XCTAssertEqual(sut.panel.frame.width, 900)
    }

    func test_closePane_afterReopeningGrownKeepsTheRoomThePopoversOwnContentHad() {
        let (sut, popover, tracking, _) = makeSUT()
        for number in 1...12 { tracking.apply(makeSessionStarted(SessionID(rawValue: "s\(number)"))) }
        sut.open()
        popover.releaseHeldHeight(within: 700)
        let ownHeight = popover.view.fittingSize.height

        tracking.openInspector()
        popover.releaseHeldHeight(within: 700)
        tracking.inspector.closePane()

        XCTAssertEqual(popover.view.fittingSize.height, ownHeight)
    }

    func test_grownPopover_followsItsSessionAsItChanges() {
        let (sut, popover, tracking, _) = makeSUT()
        tracking.apply(makeSessionStarted("s1"))
        sut.open()
        tracking.openInspector()

        tracking.apply(event(.requestStarted(.init(session: "s1", request: "r1"))))
        tracking.apply(
            event(.requestCompleted(.init(session: "s1", request: "r1", usage: .init(input: 900, output: 100, total: 1_000, exactness: .exact)))))

        XCTAssertTrue(labels(in: popover.inspectorBar).contains { $0.hasSuffix("1 request") })
    }

    func test_inspectedSessionGone_returnsThePopoverToItsOwnSizeAndContent() {
        let (sut, popover, tracking, time) = makeSUT()
        tracking.apply(makeSessionStarted("s1"))
        sut.open()
        tracking.openInspector()
        time.advance(by: 1)
        XCTAssertEqual(sut.panel.frame.width, 900, "Expected the popover grown first")

        tracking.deleteAllData()
        time.advance(by: 1)

        XCTAssertFalse(popover.isGrown)
        XCTAssertEqual(sut.panel.frame.width, 360)
    }

    func test_overflowCardsOpenInInspector_inspectsItsOwnSession() throws {
        let (sut, popover, tracking, _) = makeSUT()
        tracking.apply(event(.requestStarted(.init(session: "s1", request: "r1"))))
        tracking.apply(event(.contextExceeded(.init(session: "s1", tokenCount: 4_308, contextSize: 4_096))))
        tracking.apply(event(.requestCompleted(.init(session: "s1", request: "r1"))))
        tracking.apply(makeSessionStarted("s2"))
        let overflowed = try XCTUnwrap(tracking.popoverState.sessions.screen.sessions.first { $0.key.session == "s1" }).key
        tracking.popover.select(overflowed)
        sut.open()

        try XCTUnwrap(button(titled: "Open in Inspector", in: popover.content)).performClick(nil)

        XCTAssertEqual(tracking.inspector.inspectedKey, overflowed)
        XCTAssertTrue(popover.isGrown)
    }

    func test_viewSwitch_inTheBarChoosesTheView() {
        let (sut, popover, tracking, _) = makeSUT()
        tracking.apply(makeSessionStarted("s1"))
        sut.open()
        tracking.openInspector()

        let viewSwitch = popover.inspectorBar.viewSwitch
        viewSwitch.selectedSegment = 1
        viewSwitch.sendAction(viewSwitch.action, to: viewSwitch.target)

        XCTAssertEqual(tracking.inspector.view, .timing)
    }

    // MARK: - Helpers

    private func makeSUT(
        file: StaticString = #filePath, line: UInt = #line
    ) -> (sut: MenuBarPanelController, popover: PopoverViewController, tracking: Tracking, time: ManualAnimationClock) {
        let (sut, popover, tracking, time) = makePopoverPanel(file: file, line: line)
        trackForMemoryLeaks(tracking, file: file, line: line)
        return (sut, popover, tracking, time)
    }

    private func event(_ payload: Event.Payload) -> Event {
        Event(timestamp: Date().timeIntervalSince1970 * 1000, source: .probe, origin: Event.Origin(pid: 4242, process: "Notes"), payload: payload)
    }
}
