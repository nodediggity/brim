import BrimCore
import Foundation
import XCTest

@MainActor
final class SessionTrackerTests: XCTestCase {
    func test_init_startsAtTheClocksTimeUnpaused() {
        let (sut, _) = makeSUT()

        XCTAssertEqual(sut.time, nowMs)
        XCTAssertFalse(sut.isPaused)
        XCTAssertTrue(sut.aggregator.sessionsByRecentActivity.isEmpty)
    }

    func test_apply_foldsTheEventIntoItsSessionAsGiven() {
        let (sut, _) = makeSUT()

        sut.apply(makeEvent(makeRequestCompleted("s1", "r1", text: .init(prompt: "kept")), timestamp: nowMs))

        XCTAssertEqual(sut.aggregator.mostRecentlyActive?.requests.first?.text?.prompt, "kept")
    }

    func test_apply_movesTheTimeOnOnlyToALaterEvent() {
        let (sut, _) = makeSUT()

        sut.apply(makeEvent(makeSessionStarted("s1"), timestamp: nowMs + 1_000))
        XCTAssertEqual(sut.time, nowMs + 1_000)

        sut.apply(makeEvent(makeSessionStarted("s2"), timestamp: nowMs))
        XCTAssertEqual(sut.time, nowMs + 1_000)
    }

    func test_tick_setsTheTimeToTheClocksEvenBackFromALaterEvent() {
        let (sut, time) = makeSUT()
        sut.apply(makeEvent(makeSessionStarted("s1"), timestamp: nowMs + elevenMinutesMs))

        sut.tick()
        XCTAssertEqual(sut.time, nowMs)

        time.advance(by: .seconds(5))
        sut.tick()
        XCTAssertEqual(sut.time, nowMs + 5_000)
    }

    func test_shownSessions_areThoseShownAtTheTrackersTimeNotTheClocks() {
        let (sut, _) = makeSUT()
        sut.apply(makeEvent(makeSessionStarted("s1"), timestamp: nowMs))
        sut.apply(makeEvent(makeSessionStarted("s2"), timestamp: nowMs + elevenMinutesMs))

        XCTAssertEqual(sut.shownSessions.map(\.key.session), ["s2"], "Expected s1 idle at the later event's time")
    }

    func test_setPaused_keepsWhenItPausedAndSaysWhetherItChanged() {
        let (sut, time) = makeSUT()
        time.advance(by: .seconds(30))

        XCTAssertTrue(sut.setPaused(true))
        let pausedAt = time.now()
        time.advance(by: .seconds(30))
        XCTAssertFalse(sut.setPaused(true))
        XCTAssertEqual(sut.pausedAt, pausedAt)

        XCTAssertTrue(sut.setPaused(false))
        XCTAssertNil(sut.pausedAt)
        XCTAssertFalse(sut.setPaused(false))
    }

    // MARK: - Helpers

    private let nowMs: Double = 1_800_000_000_000
    private let elevenMinutesMs: Double = 660_000

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> (sut: SessionTracker, time: TimeSpy) {
        let time = TimeSpy(now: Date(timeIntervalSince1970: nowMs / 1000))
        let sut = SessionTracker(now: { time.now() })
        trackForMemoryLeaks(sut, file: file, line: line)
        return (sut, time)
    }
}
