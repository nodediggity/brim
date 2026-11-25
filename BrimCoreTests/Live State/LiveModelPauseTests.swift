import BrimCore
import Foundation
import XCTest

@MainActor
final class LiveModelPauseTests: XCTestCase {
    func test_setPaused_recordsWhenItPausedAndShowsThePausedGlyph() {
        let (sut, view, _, time) = makeSUT()
        sut.start()
        time.advance(by: .seconds(30))

        sut.setPaused(true)

        XCTAssertTrue(sut.isPaused)
        XCTAssertEqual(sut.pausedAt, time.now())
        XCTAssertEqual(view.glyphs.last?.style, .paused)
    }

    func test_setPaused_whenAlreadyPausedKeepsWhenItPaused() {
        let (sut, view, _, time) = makeSUT()
        sut.start()
        sut.setPaused(true)
        let pausedAt = sut.pausedAt

        time.advance(by: .seconds(30))
        sut.setPaused(true)

        XCTAssertEqual(sut.pausedAt, pausedAt)
        XCTAssertEqual(view.glyphs.map(\.style), [.idle, .paused])
    }

    func test_setPaused_falseClearsThePauseAndItsTime() {
        let (sut, view, _, _) = makeSUT()
        sut.start()
        sut.setPaused(true)

        sut.setPaused(false)

        XCTAssertFalse(sut.isPaused)
        XCTAssertNil(sut.pausedAt)
        XCTAssertEqual(view.glyphs.map(\.style), [.idle, .paused, .idle])
    }

    func test_consume_whilePausedDropsEventsWithoutApplyingOrSavingThem() async throws {
        let (sut, _, store, _) = makeSUT()
        let source = EventSourceSpy()
        let dropped = makeEvent(makeSessionStarted("s1"), timestamp: nowMs)
        let kept = makeEvent(makeSessionStarted("s2"), timestamp: nowMs)
        sut.consume(source)

        sut.setPaused(true)
        source.send(dropped)
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertTrue(sut.aggregator.sessionsByRecentActivity.isEmpty)
        sut.setPaused(false)
        source.send(kept)

        await assertEventually { store.insertedEvents == [kept] }
        XCTAssertEqual(sut.aggregator.sessionsByRecentActivity.map(\.key.session), ["s2"])
    }

    func test_consume_whilePausedStillKeepsTheSourcesHealth() async {
        let (sut, _, _, _) = makeSUT()
        let source = EventSourceSpy()
        sut.consume(source)

        sut.setPaused(true)
        source.send(.reconnecting(attempt: 1))

        await assertEventually { sut.sourceHealth[.probe] == .reconnecting(attempt: 1) }
    }

    func test_tick_whilePausedStillMovesTheTimeOn() {
        let (sut, view, _, time) = makeSUT()
        sut.apply(makeEvent(makeSessionStarted("s1"), timestamp: nowMs))
        sut.setPaused(true)

        time.advance(by: .seconds(660))
        sut.tick()
        sut.setPaused(false)

        XCTAssertEqual(view.glyphs.last?.style, .idle, "Expected the session gone idle while paused")
    }

    // MARK: - Helpers

    private let nowMs: Double = 1_800_000_000_000

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> (sut: LiveModel, view: MenuBarGlyphViewSpy, store: EventStoreSpy, time: TimeSpy) {
        let view = MenuBarGlyphViewSpy()
        let store = EventStoreSpy()
        let time = TimeSpy(now: Date(timeIntervalSince1970: nowMs / 1000))
        let history = EventHistory(store: store, now: { time.now() })
        let sut = LiveModel(menuBar: view, history: history, now: { time.now() })
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(history, file: file, line: line)
        trackForMemoryLeaks(store, file: file, line: line)
        return (sut, view, store, time)
    }
}
