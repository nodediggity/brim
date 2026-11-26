import BrimCore
import Foundation
import XCTest

@MainActor
final class LiveModelNamesTests: XCTestCase {
    func test_start_loadsTheNamesDroppingThoseSavedBeforeTheRetentionWindow() {
        let (sut, store) = makeSUT()
        let kept = Session.Key(pid: 1, session: "kept")
        let dropped = Session.Key(pid: 1, session: "dropped")
        store.stubbedNames.setName("Kept", for: kept, at: nowMs - 7 * dayMs)
        store.stubbedNames.setName("Dropped", for: dropped, at: nowMs - 7 * dayMs - 1)

        sut.start()
        sut.start()

        XCTAssertEqual(store.loadCount, 1)
        XCTAssertEqual(sut.name(for: kept), "Kept")
        XCTAssertNil(sut.name(for: dropped))
    }

    func test_start_keepsAtLeastADayOfNames_asTheHistoryKeepsADayOfEvents() {
        let (sut, store) = makeSUT()
        sut.retentionDays = 0
        let kept = Session.Key(pid: 1, session: "kept")
        store.stubbedNames.setName("Kept", for: kept, at: nowMs - dayMs / 2)

        sut.start()

        XCTAssertEqual(sut.name(for: kept), "Kept")
    }

    // MARK: - Helpers

    private let nowMs: Double = 1_800_000_000_000
    private let dayMs: Double = 86_400_000

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> (sut: LiveModel, store: SessionNamesStoreSpy) {
        let store = SessionNamesStoreSpy()
        let time = TimeSpy(now: Date(timeIntervalSince1970: nowMs / 1000))
        let sut = LiveModel(menuBar: MenuBarGlyphViewSpy(), names: store, now: { time.now() })
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(store, file: file, line: line)
        return (sut, store)
    }
}
