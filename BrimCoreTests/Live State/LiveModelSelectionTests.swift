import BrimCore
import Foundation
import XCTest

@MainActor
final class LiveModelSelectionTests: XCTestCase {
    func test_select_showsTheSessionAndGoingBackReturnsToLive() {
        let sut = makeSUT()
        sut.apply(makeEvent(makeSessionStarted("s1"), timestamp: nowMs))
        sut.apply(makeEvent(makeSessionStarted("s2"), timestamp: nowMs))
        let selected = sut.aggregator.sessionsByRecentActivity[1]

        sut.select(selected.key)
        XCTAssertEqual(sut.screen, .session(selected, back: .live))
        sut.goBack()

        XCTAssertNil(sut.selectedSession)
        guard case .live(.overview, _) = sut.screen else { return XCTFail("Got \(sut.screen)") }
    }

    func test_goBack_fromASessionOpenedFromTheEndedScreenReturnsThereThenToLive() {
        let sut = makeSUT()
        sut.apply(makeEvent(makeSessionStarted("s1"), timestamp: startOfDayMs + 1))
        let ended = sut.aggregator.sessionsByRecentActivity[0]

        sut.showEndedSessions()
        XCTAssertEqual(sut.screen, .ended([ended]))
        sut.select(ended.key)
        XCTAssertEqual(sut.screen, .session(ended, back: .ended))
        sut.goBack()
        XCTAssertEqual(sut.screen, .ended([ended]))
        sut.goBack()

        XCTAssertFalse(sut.isShowingEndedSessions)
        XCTAssertEqual(sut.screen, .live(.empty, endedToday: 1))
    }

    func test_goBack_saysWhetherItMovedAndOnLiveDoesNothing() {
        let sut = makeSUT()
        sut.apply(makeEvent(makeSessionStarted("s1"), timestamp: nowMs))
        var changes = 0
        sut.onChange = { changes += 1 }

        XCTAssertFalse(sut.goBack())
        XCTAssertEqual(changes, 0)

        sut.select(sut.aggregator.sessionsByRecentActivity[0].key)
        XCTAssertTrue(sut.goBack())
        sut.showEndedSessions()
        XCTAssertTrue(sut.goBack())
        XCTAssertFalse(sut.goBack())
    }

    func test_goBack_withASelectionWhoseSessionHasGoneLeavesTheEndedScreen() {
        let sut = makeSUT()
        sut.showEndedSessions()
        sut.select(Session.Key(processID: ProcessID(pid: 1), session: "gone"))

        sut.goBack()

        XCTAssertNil(sut.selectedSession)
        XCTAssertFalse(sut.isShowingEndedSessions)
    }

    func test_screen_countsAsEndedTodayOnlyWhatWentIdleSinceTheCalendarsMidnight() {
        let sut = makeSUT()
        sut.apply(makeEvent(makeSessionStarted("yesterday"), timestamp: startOfDayMs - 1))
        sut.apply(makeEvent(makeSessionStarted("today"), timestamp: startOfDayMs))

        XCTAssertEqual(sut.screen, .live(.empty, endedToday: 1))
    }

    func test_stopDemo_clearsASelectionWhoseSessionItRemoved() {
        let demo = EventSourceSpy(kind: .demo)
        let sut = makeSUT(makeDemo: { demo })
        sut.startDemo()
        sut.apply(makeEvent(makeSessionStarted("s1"), source: .demo, timestamp: nowMs))
        sut.select(sut.aggregator.sessionsByRecentActivity[0].key)

        sut.stopDemo()

        XCTAssertNil(sut.selectedSession)
    }

    func test_stopDemo_keepsASelectionWhoseSessionStays() {
        let demo = EventSourceSpy(kind: .demo)
        let sut = makeSUT(makeDemo: { demo })
        sut.startDemo()
        sut.apply(makeEvent(makeSessionStarted("s1"), source: .log, timestamp: nowMs))
        let key = sut.aggregator.sessionsByRecentActivity[0].key
        sut.select(key)

        sut.stopDemo()

        XCTAssertEqual(sut.selectedSession, key)
    }

    // MARK: - Helpers

    /// 08:00 UTC.
    private let nowMs: Double = 1_800_000_000_000
    private var startOfDayMs: Double { nowMs - 8 * 3_600_000 }

    private func makeSUT(makeDemo: @escaping @MainActor () -> any EventSource = { EventSourceSpy(kind: .demo) }, file: StaticString = #filePath, line: UInt = #line) -> LiveModel {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let time = TimeSpy(now: Date(timeIntervalSince1970: nowMs / 1000))
        let sut = LiveModel(menuBar: MenuBarGlyphViewSpy(), now: { time.now() }, calendar: calendar, makeDemo: makeDemo)
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }
}
