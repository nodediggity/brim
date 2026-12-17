import BrimCore
import Foundation
import XCTest

@MainActor
final class PopoverPresenterTests: XCTestCase {
    func test_present_showsEveryPart() {
        let (sut, views, parts) = makeSUT()

        sut.present(parts.state)

        XCTAssertEqual(views.headers.count, 1)
        XCTAssertEqual(views.banners, [nil])
        XCTAssertEqual(views.contents.count, 1)
        XCTAssertEqual(views.menus.count, 1)
    }

    func test_present_wordsASourcesPathFromItsHome() {
        let (sut, views, parts) = makeSUT()
        var state = parts.state
        state.sourceHealth = [.probe: .failed(.anotherBrimListening(path: "/Users/someone/Brim/probe.sock"))]

        sut.present(state)

        XCTAssertEqual(views.headers.last?.problems.map(\.text), ["Probe failed: Another Brim is already listening on ~/Brim/probe.sock."])
    }

    func test_present_showsTheSourcesOffCardWhileEverySourceIsOff() {
        let (sut, views, parts) = makeSUT()
        var state = parts.state
        state.sourcesOff = true

        sut.present(state)

        guard case .live(.empty(let cards), _)? = views.contents.last, case .sourcesOff = cards.last else {
            return XCTFail("Got \(String(describing: views.contents.last))")
        }
    }

    func test_present_showsNothingAgainWhenNothingChanged() {
        let (sut, views, parts) = makeSUT()

        sut.present(parts.state)
        sut.present(parts.state)

        XCTAssertEqual([views.headers.count, views.banners.count, views.contents.count, views.menus.count], [1, 1, 1, 1])
    }

    func test_present_saysWhetherItShowedAnything() {
        let (sut, _, parts) = makeSUT()

        XCTAssertTrue(sut.present(parts.state))
        XCTAssertFalse(sut.present(parts.state))
        parts.pausedAt = Date()
        XCTAssertTrue(sut.present(parts.state))
    }

    func test_present_showsOnlyThePartsThatChanged() {
        let (sut, views, parts) = makeSUT()
        sut.present(parts.state)

        parts.pausedAt = Date()
        sut.present(parts.state)

        XCTAssertEqual([views.headers.count, views.banners.count, views.contents.count, views.menus.count], [2, 2, 1, 1])
        XCTAssertEqual(views.headers.last?.pauseButton.action, .resume)
        XCTAssertNotNil(views.banners.last ?? nil)
    }

    func test_present_measuresAgainstTheGivenBudget() throws {
        let (sut, views, parts) = makeSUT()
        parts.budget = try XCTUnwrap(ContextBudget(warning: 0.1, critical: 0.2))
        let usage = Event.TokenUsage(input: 700, output: 300, total: 1_000, exactness: .exact)
        parts.tracker.apply(makeEvent(makeRequestCompleted("s1", "r1", usage: usage, contextSize: 4096), timestamp: nowMs))

        sut.present(parts.state)

        guard case .live(.overview(let overview), _) = views.contents.last else { return XCTFail("Got \(String(describing: views.contents.last))") }
        XCTAssertEqual(overview.groups.flatMap(\.apps).flatMap(\.sessions).map(\.level), [.critical])
    }

    func test_present_keepsThePopoverAtItsOwnSizeWhileNothingIsInspected() {
        let (sut, views, parts) = makeSUT()

        sut.present(parts.state)

        XCTAssertEqual(views.panes, [nil])
    }

    func test_present_growsThePopoverToInspectTheSessionInItsView() throws {
        let (sut, views, parts) = makeSUT()
        parts.tracker.apply(makeEvent(makeRequestCompleted("s1", "r1", usage: usage(1_277), contextSize: 4096), timestamp: nowMs))
        let session = try XCTUnwrap(parts.tracker.aggregator.sessionsByRecentActivity.first)
        parts.inspected = InspectedSession(session: session, view: .timing)

        sut.present(parts.state)

        let inputs = parts.inputs
        let header = InspectorHeaderPresenter.map(
            session: session, number: inputs.numbers[session.key], name: nil, simulators: [], host: inputs.host, budget: .default,
            locale: inputs.locale, calendar: inputs.calendar)
        let content = InspectorContentPresenter.map(
            session: session, view: .timing, captureText: false, budget: .default, locale: Locale(identifier: "en_GB"))
        XCTAssertEqual(views.panes, [.inspector(InspectorPaneViewModel(header: header, view: .timing, content: content, canCompare: false))])
    }

    func test_present_namesTheInspectedSessionByTheNameItCarries() throws {
        let (sut, views, parts) = makeSUT()
        parts.tracker.apply(makeEvent(makeRequestCompleted("s1", "r1", usage: usage(1_277), contextSize: 4096), timestamp: nowMs))
        let session = try XCTUnwrap(parts.tracker.aggregator.sessionsByRecentActivity.first)
        parts.inspected = InspectedSession(session: session, view: .tokens, name: "Trip planner")

        sut.present(parts.state)

        guard case .inspector(let pane)?? = views.panes.last else {
            return XCTFail("Expected the inspector, got \(String(describing: views.panes.last))")
        }
        XCTAssertTrue(pane.header.title.hasSuffix("— Trip planner"), pane.header.title)
    }

    func test_present_showsThePaneAgainOnlyWhenItChanges() throws {
        let (sut, views, parts) = makeSUT()
        parts.tracker.apply(makeEvent(makeRequestCompleted("s1", "r1", usage: usage(1_277), contextSize: 4096), timestamp: nowMs))
        parts.inspected = InspectedSession(session: try XCTUnwrap(parts.tracker.aggregator.sessionsByRecentActivity.first), view: .tokens)
        sut.present(parts.state)
        sut.present(parts.state)

        parts.tracker.apply(makeEvent(makeRequestCompleted("s1", "r2", usage: usage(1_520), contextSize: 4096), timestamp: nowMs))
        parts.inspected?.session = try XCTUnwrap(parts.tracker.aggregator.sessionsByRecentActivity.first)
        sut.present(parts.state)

        XCTAssertEqual(views.panes.count, 2)
    }

    func test_present_growsThePopoverToCompareTheRuns() throws {
        let (sut, views, parts) = makeSUT()
        let compared = try compareTwoRuns(in: parts)

        sut.present(parts.state)

        let inputs = parts.inputs
        XCTAssertEqual(
            views.panes,
            [
                .compare(
                    ComparePaneViewModel(
                        bar: CompareBarViewModel(
                            title: "Compare Runs", subtitle: "A is the baseline, B the change", backTitle: "Back",
                            backToolTip: "Back to the sessions",
                            openInWindowTitle: "Open in Window",
                            openInWindowToolTip: "Open Compare in its own window, which stays open while you use the Simulator"),
                        content: CompareContentPresenter.map(
                            compared, numbers: inputs.numbers, simulators: [], budget: .default, locale: inputs.locale, calendar: inputs.calendar)))
            ])
    }

    func test_present_showsCompareOverTheInspectorWithBackToTheInspector() throws {
        let (sut, views, parts) = makeSUT()
        let compared = try compareTwoRuns(in: parts)
        parts.inspected = InspectedSession(session: try XCTUnwrap(compared.b), view: .tokens)

        sut.present(parts.state)

        guard case .compare(let pane)?? = views.panes.last else { return XCTFail("Expected Compare, got \(String(describing: views.panes.last))") }
        XCTAssertEqual(pane.bar.backToolTip, "Back to the inspector")
    }

    func test_present_showsCompareOverASessionWithBackToTheSession() throws {
        let (sut, views, parts) = makeSUT()
        let compared = try compareTwoRuns(in: parts)
        parts.popover.select(try XCTUnwrap(compared.b).key)

        sut.present(parts.state)

        guard case .compare(let pane)?? = views.panes.last else { return XCTFail("Expected Compare, got \(String(describing: views.panes.last))") }
        XCTAssertEqual(pane.bar.backToolTip, "Back to the session")
    }

    func test_present_offersCompareInTheMenuAndTheInspector() throws {
        let (sut, views, parts) = makeSUT()
        parts.tracker.apply(makeEvent(makeRequestCompleted("s1", "r1", usage: usage(1_277), contextSize: 4096), timestamp: nowMs))
        parts.inspected = InspectedSession(session: try XCTUnwrap(parts.tracker.aggregator.sessionsByRecentActivity.first), view: .tokens)
        parts.canCompare = true

        sut.present(parts.state)

        XCTAssertEqual(views.menus.last?.canCompare, true)
        guard case .inspector(let pane)?? = views.panes.last else {
            return XCTFail("Expected the inspector, got \(String(describing: views.panes.last))")
        }
        XCTAssertTrue(pane.canCompare)
    }

    func test_present_offersTheInspectorWhenThereIsASession() {
        let (sut, views, parts) = makeSUT()
        parts.canOpenInspector = true

        sut.present(parts.state)

        XCTAssertEqual(views.menus.last?.canOpenInspector, true)
    }

    func test_present_showsTheScreenWithItsSessionNumbersAtTheTrackersTime() {
        let (sut, views, parts) = makeSUT()
        parts.tracker.apply(makeEvent(makeSessionStarted("s1"), origin: Event.Origin(pid: 4242, process: "Notes"), timestamp: nowMs - 180_000))
        parts.tracker.tick()
        parts.popover.select(parts.tracker.aggregator.sessionsByRecentActivity[0].key)

        sut.present(parts.state)

        guard case .session(_, let focus) = views.contents.last else { return XCTFail("Got \(String(describing: views.contents.last))") }
        XCTAssertEqual(focus.session.header.title, "Session 1 · 7:57")
        XCTAssertEqual(focus.session.header.status, .text("3m ago"))
    }

    func test_present_showsTheNamesTheUserGaveTheSessionsShown() {
        let (sut, views, parts) = makeSUT()
        parts.tracker.apply(makeEvent(makeSessionStarted("s1"), timestamp: nowMs))
        parts.popover.rename(parts.tracker.aggregator.sessionsByRecentActivity[0].key, to: "Checkout")
        parts.popover.select(parts.tracker.aggregator.sessionsByRecentActivity[0].key)

        sut.present(parts.state)

        guard case .session(_, let focus) = views.contents.last else { return XCTFail("Got \(String(describing: views.contents.last))") }
        XCTAssertEqual(focus.session.header.title, "Checkout")
    }

    func test_present_showsTheSessionBeingRenamed() {
        let (sut, views, parts) = makeSUT()
        parts.tracker.apply(makeEvent(makeSessionStarted("s1"), timestamp: nowMs))
        parts.popover.startRenaming(parts.tracker.aggregator.sessionsByRecentActivity[0].key)

        sut.present(parts.state)

        guard case .session(_, let focus) = views.contents.last else { return XCTFail("Got \(String(describing: views.contents.last))") }
        XCTAssertTrue(focus.session.header.isRenaming)
    }

    func test_present_listsTheSessionsTheFilterKeeps() {
        let (sut, views, parts) = makeSUT()
        parts.tracker.apply(makeEvent(makeSessionStarted("s1"), timestamp: nowMs))
        parts.popover.filter(.critical)

        sut.present(parts.state)

        guard case .live(.overview(let overview), _) = views.contents.last else { return XCTFail("Got \(String(describing: views.contents.last))") }
        XCTAssertEqual(overview.groups, [])
        XCTAssertEqual(overview.tiles.map(\.isChosen), [false, true, false])
    }

    func test_present_showsTheAppsRelaunches() throws {
        let (sut, views, parts) = makeSUT()
        parts.tracker.apply(makeEvent(makeSessionStarted("s1"), timestamp: nowMs))
        parts.tracker.apply(makeEvent(makeSessionStarted("s2"), timestamp: nowMs))
        let process = parts.tracker.aggregator.sessionsByRecentActivity[0].key.processID
        parts.relaunches = AppRelaunches(states: [process: .failed(ProbeLauncher.Failure.probeMissing)])

        sut.present(parts.state)

        guard case .live(.overview(let overview), _) = views.contents.last else { return XCTFail("Got \(String(describing: views.contents.last))") }
        let app = try XCTUnwrap(overview.groups.first?.apps.first)
        XCTAssertEqual(app.relaunch.failure, "Relaunch failed: libBrimProbe.dylib isn't in Brim's bundle")
    }

    func test_present_readsTheHostModelEachTime() {
        let host = HostStub()
        let (sut, views, parts) = makeSUT(host: { host.model })
        sut.present(parts.state)

        host.model = HostModel(majorVersion: 27, minorVersion: 1, availability: .unavailable(.modelNotReady))
        sut.present(parts.state)

        XCTAssertEqual(views.headers.count, 2)
        guard case .live(.empty(let cards), _) = views.contents.last, case .modelUnavailable = cards.first else {
            return XCTFail("Got \(String(describing: views.contents.last))")
        }
    }

    // MARK: - Helpers

    private let nowMs: Double = 1_800_000_000_000

    private func usage(_ total: Int) -> Event.TokenUsage {
        Event.TokenUsage(input: total - 100, output: 100, total: total, exactness: .exact)
    }

    /// Two runs in the tracker, compared with the popover grown to show them.
    private func compareTwoRuns(in parts: Parts) throws -> ComparedRuns {
        parts.tracker.apply(makeEvent(makeRequestCompleted("s1", "r1", usage: usage(1_277), contextSize: 4096), timestamp: nowMs))
        parts.tracker.apply(makeEvent(makeRequestCompleted("s2", "r1", usage: usage(1_185), contextSize: 4096), timestamp: nowMs + 1000))
        let runs = parts.tracker.aggregator.sessionsByRecentActivity
        let compared = ComparedRuns(runs: runs, a: runs.last, b: runs.first, names: [:])
        parts.compared = compared
        return compared
    }

    @MainActor
    private final class Parts {
        let tracker: SessionTracker
        let popover: PopoverModel
        var pausedAt: Date?
        var budget = ContextBudget.default
        var canOpenInspector = false
        var inspected: InspectedSession?
        var canCompare = false
        var compared: ComparedRuns?
        var relaunches = AppRelaunches()

        init(tracker: SessionTracker, popover: PopoverModel) {
            self.tracker = tracker
            self.popover = popover
        }

        var state: PopoverState {
            var state = PopoverState(
                sessions: popover.sessions, pausedAt: pausedAt, sourceHealth: [:], latency: LatencyStatistics(), simulators: [], budget: budget,
                canOpenInspector: canOpenInspector, inspected: inspected, canCompare: canCompare, compared: compared)
            state.relaunches = relaunches
            return state
        }

        /// What the presenter words the inspector's bar with.
        var inputs: PopoverInputs {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = TimeZone(identifier: "UTC")!
            return PopoverInputs(
                sessions: popover.sessions, simulators: [], host: HostModel(majorVersion: 27, minorVersion: 1, availability: .available),
                budget: budget, locale: Locale(identifier: "en_GB"), calendar: calendar)
        }
    }

    @MainActor
    private final class HostStub {
        var model = HostModel(majorVersion: 27, minorVersion: 1, availability: .available)
    }

    @MainActor
    private final class ViewSpy: PopoverHeaderView, PausedBannerView, PopoverContentView, PopoverMenuView, PopoverPaneView {
        private(set) var headers: [PopoverHeaderViewModel] = []
        private(set) var banners: [PausedBannerViewModel?] = []
        private(set) var contents: [PopoverContentViewModel] = []
        private(set) var menus: [PopoverMenuViewModel] = []
        private(set) var panes: [PopoverPaneViewModel?] = []

        func display(_ viewModel: PopoverHeaderViewModel) { headers.append(viewModel) }
        func display(_ viewModel: PausedBannerViewModel?) { banners.append(viewModel) }
        func display(_ viewModel: PopoverContentViewModel) { contents.append(viewModel) }
        func display(_ viewModel: PopoverMenuViewModel) { menus.append(viewModel) }
        func display(_ viewModel: PopoverPaneViewModel?) { panes.append(viewModel) }
    }

    private func makeSUT(
        host: @escaping @MainActor () -> HostModel = { HostModel(majorVersion: 27, minorVersion: 1, availability: .available) },
        file: StaticString = #filePath, line: UInt = #line
    ) -> (PopoverPresenter, ViewSpy, Parts) {
        let views = ViewSpy()
        let time = TimeSpy(now: Date(timeIntervalSince1970: nowMs / 1000))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let tracker = SessionTracker(now: { time.now() })
        let popover = PopoverModel(tracker: tracker, naming: SessionNaming(store: SessionNamesStoreSpy()), calendar: calendar, changed: {})
        let sut = PopoverPresenter(
            header: views, banner: views, content: views, menu: views, pane: views, host: host, locale: Locale(identifier: "en_GB"),
            calendar: calendar, home: URL(fileURLWithPath: "/Users/someone", isDirectory: true))
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(popover, file: file, line: line)
        return (sut, views, Parts(tracker: tracker, popover: popover))
    }
}
