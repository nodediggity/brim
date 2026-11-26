import BrimCore
import Foundation
import XCTest

@MainActor
final class LiveModelNamesTests: XCTestCase {
    func test_init_doesNotLoadTheNames() {
        let (_, store) = makeSUT()

        XCTAssertEqual(store.loadCount, 0)
    }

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

    func test_rename_namesTheSessionSavesTheNamesAndTellsTheObserver() {
        let (sut, store) = makeSUT()
        var changes = 0
        sut.onChange = { changes += 1 }

        sut.rename(key, to: "Checkout")

        XCTAssertEqual(sut.name(for: key), "Checkout")
        XCTAssertEqual(store.savedNames.last?.name(for: key), "Checkout")
        XCTAssertEqual(store.savedNames.last?.entries[key]?.savedAt, nowMs)
        XCTAssertEqual(changes, 1)
    }

    func test_rename_trimsTheNameAndCutsItTo60Characters() {
        let (sut, _) = makeSUT()

        sut.rename(key, to: "  Checkout \n")
        XCTAssertEqual(sut.name(for: key), "Checkout")

        sut.rename(key, to: String(repeating: "a", count: 70))
        XCTAssertEqual(sut.name(for: key), String(repeating: "a", count: 60))
    }

    func test_rename_toABlankNameClearsItAndSaves() {
        let (sut, store) = makeSUT()
        sut.rename(key, to: "Checkout")

        sut.rename(key, to: "  ")

        XCTAssertNil(sut.name(for: key))
        XCTAssertEqual(store.savedNames.count, 2)
        XCTAssertEqual(store.savedNames.last, SessionNames())
    }

    func test_name_ofAMergedSessionIsTheNameGivenToACopyFoldedIntoIt() {
        let (sut, store) = makeSUT()
        let linked = makeLinkedSessions(in: Event.Origin(pid: 100))
        store.stubbedNames.setName("Checkout", for: linked.log, at: nowMs)
        sut.start()

        linked.events.forEach(sut.apply)

        XCTAssertEqual(sut.aggregator.session(linked.log)?.key, linked.probe)
        XCTAssertEqual(sut.name(for: linked.probe), "Checkout")
        XCTAssertEqual(sut.name(for: linked.log), "Checkout")
    }

    func test_rename_ofAMergedSessionReplacesTheNameGivenToACopyFoldedIntoIt() {
        let (sut, store) = makeSUT()
        let linked = makeLinkedSessions(in: Event.Origin(pid: 100))
        store.stubbedNames.setName("Checkout", for: linked.log, at: nowMs)
        sut.start()
        linked.events.forEach(sut.apply)

        sut.rename(linked.probe, to: "Payments")
        XCTAssertEqual(sut.name(for: linked.probe), "Payments")

        sut.rename(linked.probe, to: "")
        XCTAssertNil(sut.name(for: linked.probe))
        XCTAssertEqual(store.savedNames.last, SessionNames())
    }

    func test_rename_underTheKeyOfACopyFoldedIntoASessionRenamesThatSession() {
        let (sut, store) = makeSUT()
        let linked = makeLinkedSessions(in: Event.Origin(pid: 100))
        store.stubbedNames.setName("Checkout", for: linked.probe, at: nowMs)
        sut.start()
        linked.events.forEach(sut.apply)

        sut.rename(linked.log, to: "Payments")

        XCTAssertEqual(sut.name(for: linked.probe), "Payments")
    }

    func test_rename_withoutAStoreStillNamesTheSession() {
        let sut = LiveModel(menuBar: MenuBarGlyphViewSpy(), now: { Date(timeIntervalSince1970: self.nowMs / 1000) })
        trackForMemoryLeaks(sut)

        sut.rename(key, to: "Checkout")

        XCTAssertEqual(sut.name(for: key), "Checkout")
    }

    // MARK: - Helpers

    private let nowMs: Double = 1_800_000_000_000
    private let dayMs: Double = 86_400_000
    private let key = Session.Key(pid: 1, session: "s1")

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> (sut: LiveModel, store: SessionNamesStoreSpy) {
        let store = SessionNamesStoreSpy()
        let time = TimeSpy(now: Date(timeIntervalSince1970: nowMs / 1000))
        let sut = LiveModel(menuBar: MenuBarGlyphViewSpy(), names: store, now: { time.now() })
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(store, file: file, line: line)
        return (sut, store)
    }
}
