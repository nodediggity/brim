import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

/// The whole popover with nothing to watch, listening on a simulator, listing sessions, showing one, paused, and grown
/// into the inspector, so its parts are seen together.
@MainActor
final class PopoverSnapshotTests: XCTestCase {
    override func setUpWithError() throws {
        try skipUnlessTheMainDisplayIs2x()
    }

    func test_nothingToWatch() {
        assert(popover(cards: cards()), named: "popover-nothing-to-watch")
    }

    func test_listening() {
        assert(popover(cards: cards(simulators: [device("iPhone 17 Pro")])), named: "popover-listening")
    }

    func test_paused() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let sut = popover(content: .live(.overview(PopoverSamples.overview()), endedToday: nil), isPaused: true)
        sut.banner.display(PausedBannerPresenter.map(pausedAt: Date(timeIntervalSince1970: 29_940), locale: locale, calendar: calendar))
        assert(sut, named: "popover-paused")
    }

    func test_session() {
        assert(
            popover(content: .session(back: "All sessions", session: PopoverSamples.focus(.tripPlanner, name: "Trip planner chat")), isPaused: false),
            named: "popover-session")
    }

    func test_overviewWithAFailingSource() {
        let sut = popover(content: .live(.overview(PopoverSamples.overview()), endedToday: nil), isPaused: false)
        sut.header.display(
            PopoverHeaderPresenter.map(
                host: HostModel(majorVersion: 27, minorVersion: 0, availability: .available),
                sourceHealth: [.log: .running, .probe: .failed(.unreadableFile(name: "counts.jsonl", reason: "The file doesn't exist."))],
                isPaused: false, locale: locale, home: URL(fileURLWithPath: "/Users/someone", isDirectory: true)))
        assert(sut, named: "popover-overview")
    }

    func test_overflow() {
        assert(
            popover(content: .session(back: "All sessions", session: PopoverSamples.focus(.overflowed)), isPaused: false), named: "popover-overflow")
    }

    func test_grownIntoTheInspector() {
        let sut = popover(content: .live(.overview(PopoverSamples.overview()), endedToday: nil), isPaused: false)
        let session = PopoverSamples.aggregator([.tripPlanner]).sessionsByRecentActivity[0]
        let inputs = PopoverSamples.inputs(numbers: [:])
        sut.display(
            .inspector(
                InspectorPaneViewModel(
                    header: InspectorHeaderPresenter.map(
                        session: session, number: 1, name: "Trip planner chat", simulators: inputs.simulators, host: inputs.host, budget: .default,
                        locale: inputs.locale, calendar: inputs.calendar),
                    view: .tokens,
                    content: InspectorContentPresenter.map(session: session, view: .tokens, captureText: false, budget: .default, locale: locale),
                    canCompare: true)))
        assert(sut, width: 900, named: "popover-inspector")
    }

    func test_grownIntoCompare() {
        let sut = popover(content: .live(.overview(PopoverSamples.overview()), endedToday: nil), isPaused: false)
        sut.display(
            .compare(
                ComparePaneViewModel(
                    bar: CompareContentPresenter.bar(backTo: .sessions, locale: locale), content: PopoverSamples.compareContent(locale: locale))))
        assert(sut, width: 900, named: "popover-compare")
    }

    // MARK: - Helpers

    private let locale = Locale(identifier: "en_US")

    private func popover(cards: [EmptyStateCard]) -> PopoverViewController {
        popover(content: .live(.empty(cards), endedToday: nil), isPaused: false)
    }

    private func popover(content: PopoverContentViewModel, isPaused: Bool) -> PopoverViewController {
        let sut = PopoverViewController()
        _ = sut.view
        sut.header.display(
            PopoverHeaderPresenter.map(
                host: HostModel(majorVersion: 27, minorVersion: 0, availability: .available), sourceHealth: [:], isPaused: isPaused, locale: locale,
                home: URL(fileURLWithPath: "/Users/someone", isDirectory: true)))
        sut.banner.display(nil)
        sut.content.display(content)
        sut.menuRows.display(PopoverMenuPresenter.map(latency: LatencyStatistics(), canOpenInspector: true, canCompare: true, locale: locale))
        sut.fitContent()
        return sut
    }

    private func assert(
        _ popover: PopoverViewController, width: CGFloat = 360, named name: String, record: Bool = false, file: StaticString = #filePath,
        line: UInt = #line
    ) {
        popover.fitContent()
        assertSnapshots(of: { popover.view }, width: width, named: name, record: record, file: file, line: line)
    }
}
