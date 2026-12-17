import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class PopoverContentSnapshotTests: XCTestCase {
    override func setUpWithError() throws {
        try skipUnlessTheMainDisplayIs2x()
    }

    func test_emptyLiveWithTheEndedTodayRow() {
        assert(content(.live(.empty(cards()), endedToday: endedToday)), width: 340, named: "content-empty-live")
    }

    func test_overview() {
        assert(content(.live(.overview(PopoverSamples.overview()), endedToday: endedToday)), width: 340, named: "content-overview")
    }

    func test_overviewFilteredToTheCriticalSessions() {
        assert(
            content(.live(.overview(PopoverSamples.overview(filter: .critical)), endedToday: endedToday)), width: 340,
            named: "content-overview-filtered")
    }

    func test_endedScreen() {
        assert(content(.ended(back: "Active sessions", groups: PopoverSamples.ended(), emptyText: nil)), width: 340, named: "content-ended")
    }

    func test_endedScreenWithNoSessions() {
        assert(content(.ended(back: "Active sessions", groups: [], emptyText: "No sessions")), width: 340, named: "content-ended-empty")
    }

    func test_appCardsReadyToRelaunch() {
        assert(ended(PopoverSamples.probeReady), width: 340, named: "content-relaunch-ready")
    }

    func test_appCardRelaunching() {
        assert(ended(PopoverSamples.relaunchRunning), width: 340, named: "content-relaunch-running")
    }

    func test_appCardWhoseRelaunchFailed() {
        assert(ended(PopoverSamples.relaunchFailed), width: 340, named: "content-relaunch-failed")
    }

    func test_menuRows() {
        let menu = PopoverMenuRows()
        menu.display(
            PopoverMenuPresenter.map(latency: LatencyStatistics(), canOpenInspector: true, canCompare: true, locale: Locale(identifier: "en_US")))
        assert(menu, width: 360, named: "menu-rows")
    }

    // MARK: - Helpers

    private let endedToday = EndedTodayRowViewModel(
        title: "Ended today", count: "3 sessions", accessibilityLabel: "Ended today, 3 sessions", accessibilityHint: "Lists today's ended sessions")

    private func ended(_ relaunches: AppRelaunches) -> NSView {
        content(.ended(back: "Active sessions", groups: PopoverSamples.ended(relaunches: relaunches), emptyText: nil))
    }

    private func content(_ viewModel: PopoverContentViewModel) -> NSView {
        let content = PopoverContentStack()
        content.display(viewModel)
        return content
    }

    private func assert(
        _ view: @autoclosure () -> NSView, width: CGFloat, named name: String, record: Bool = false, file: StaticString = #filePath,
        line: UInt = #line
    ) {
        assertSnapshots(of: view, width: width, named: name, record: record, file: file, line: line)
    }
}
