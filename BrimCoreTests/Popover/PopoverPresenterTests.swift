import BrimCore
import Foundation
import XCTest

@MainActor
final class PopoverPresenterTests: XCTestCase {
    func test_present_showsEveryPart() {
        let (sut, views, model) = makeSUT()

        sut.present(model)

        XCTAssertEqual(views.headers.count, 1)
        XCTAssertEqual(views.banners, [nil])
        XCTAssertEqual(views.contents.count, 1)
        XCTAssertEqual(views.menus.count, 1)
    }

    func test_present_showsNothingAgainWhenNothingChanged() {
        let (sut, views, model) = makeSUT()

        sut.present(model)
        sut.present(model)

        XCTAssertEqual([views.headers.count, views.banners.count, views.contents.count, views.menus.count], [1, 1, 1, 1])
    }

    func test_present_saysWhetherItShowedAnything() {
        let (sut, _, model) = makeSUT()

        XCTAssertTrue(sut.present(model))
        XCTAssertFalse(sut.present(model))
        model.setPaused(true)
        XCTAssertTrue(sut.present(model))
    }

    func test_present_showsOnlyThePartsThatChanged() {
        let (sut, views, model) = makeSUT()
        sut.present(model)

        model.setPaused(true)
        sut.present(model)

        XCTAssertEqual([views.headers.count, views.banners.count, views.contents.count, views.menus.count], [2, 2, 1, 1])
        XCTAssertEqual(views.headers.last?.pauseButton.action, .resume)
        XCTAssertNotNil(views.banners.last ?? nil)
    }

    func test_present_showsTheModelsScreenWithItsSessionNumbersAtTheModelsTime() {
        let (sut, views, model) = makeSUT()
        model.apply(makeEvent(makeSessionStarted("s1"), origin: Event.Origin(pid: 4242, process: "Notes"), timestamp: nowMs - 180_000))
        model.tick()
        model.select(model.aggregator.sessionsByRecentActivity[0].key)

        sut.present(model)

        guard case let .session(_, focus) = views.contents.last else { return XCTFail("Got \(String(describing: views.contents.last))") }
        XCTAssertEqual(focus.session.header.title, "Session 1 · 7:57")
        XCTAssertEqual(focus.session.header.status, .text("3m ago"))
    }

    func test_present_showsTheNamesTheUserGaveTheSessionsShown() {
        let (sut, views, model) = makeSUT()
        model.apply(makeEvent(makeSessionStarted("s1"), timestamp: nowMs))
        model.rename(model.aggregator.sessionsByRecentActivity[0].key, to: "Checkout")
        model.select(model.aggregator.sessionsByRecentActivity[0].key)

        sut.present(model)

        guard case let .session(_, focus) = views.contents.last else { return XCTFail("Got \(String(describing: views.contents.last))") }
        XCTAssertEqual(focus.session.header.title, "Checkout")
    }

    func test_present_showsTheSessionBeingRenamed() {
        let (sut, views, model) = makeSUT()
        model.apply(makeEvent(makeSessionStarted("s1"), timestamp: nowMs))
        model.startRenaming(model.aggregator.sessionsByRecentActivity[0].key)

        sut.present(model)

        guard case let .session(_, focus) = views.contents.last else { return XCTFail("Got \(String(describing: views.contents.last))") }
        XCTAssertTrue(focus.session.header.isRenaming)
    }

    func test_present_listsTheSessionsTheModelsFilterKeeps() {
        let (sut, views, model) = makeSUT()
        model.apply(makeEvent(makeSessionStarted("s1"), timestamp: nowMs))
        model.filter(.critical)

        sut.present(model)

        guard case let .live(.overview(overview), _) = views.contents.last else { return XCTFail("Got \(String(describing: views.contents.last))") }
        XCTAssertEqual(overview.groups, [])
        XCTAssertEqual(overview.tiles.map(\.isChosen), [false, true, false])
    }

    func test_present_readsTheHostModelEachTime() {
        let host = HostStub()
        let (sut, views, model) = makeSUT(host: { host.model })
        sut.present(model)

        host.model = HostModel(majorVersion: 27, minorVersion: 1, availability: .unavailable(.modelNotReady))
        sut.present(model)

        XCTAssertEqual(views.headers.count, 2)
        guard case let .live(.empty(cards), _) = views.contents.last, case .modelUnavailable = cards.first else {
            return XCTFail("Got \(String(describing: views.contents.last))")
        }
    }

    // MARK: - Helpers

    private let nowMs: Double = 1_800_000_000_000

    @MainActor
    private final class HostStub {
        var model = HostModel(majorVersion: 27, minorVersion: 1, availability: .available)
    }

    @MainActor
    private final class ViewSpy: PopoverHeaderView, PausedBannerView, PopoverContentView, PopoverMenuView {
        private(set) var headers: [PopoverHeaderViewModel] = []
        private(set) var banners: [PausedBannerViewModel?] = []
        private(set) var contents: [PopoverContentViewModel] = []
        private(set) var menus: [PopoverMenuViewModel] = []

        func display(_ viewModel: PopoverHeaderViewModel) { headers.append(viewModel) }
        func display(_ viewModel: PausedBannerViewModel?) { banners.append(viewModel) }
        func display(_ viewModel: PopoverContentViewModel) { contents.append(viewModel) }
        func display(_ viewModel: PopoverMenuViewModel) { menus.append(viewModel) }
    }

    private func makeSUT(
        host: @escaping @MainActor () -> HostModel = { HostModel(majorVersion: 27, minorVersion: 1, availability: .available) },
        file: StaticString = #filePath, line: UInt = #line
    ) -> (PopoverPresenter, ViewSpy, LiveModel) {
        let views = ViewSpy()
        let time = TimeSpy(now: Date(timeIntervalSince1970: nowMs / 1000))
        let model = LiveModel(menuBar: MenuBarGlyphViewSpy(), now: { time.now() })
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let sut = PopoverPresenter(
            header: views, banner: views, content: views, menu: views, host: host, locale: Locale(identifier: "en_GB"), calendar: calendar)
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(model, file: file, line: line)
        return (sut, views, model)
    }
}
