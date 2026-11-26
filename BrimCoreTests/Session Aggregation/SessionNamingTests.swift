import BrimCore
import XCTest

@MainActor
final class SessionNamingTests: XCTestCase {
    func test_init_doesNotLoadTheNames() {
        let (_, store) = makeSUT()

        XCTAssertEqual(store.loadCount, 0)
    }

    func test_load_keepsTheNamesSavedSinceTheCutoffOnlyOnce() {
        let (sut, store) = makeSUT()
        let kept = Session.Key(pid: 1, session: "kept")
        let dropped = Session.Key(pid: 1, session: "dropped")
        store.stubbedNames.setName("Kept", for: kept, at: nowMs)
        store.stubbedNames.setName("Dropped", for: dropped, at: nowMs - 1)

        sut.load(since: nowMs)
        sut.load(since: nowMs)

        XCTAssertEqual(store.loadCount, 1)
        XCTAssertEqual(sut.name(for: kept), "Kept")
        XCTAssertNil(sut.name(for: dropped))
    }

    func test_rename_namesTheSessionAndSavesTheNames() {
        let (sut, store) = makeSUT()

        sut.rename(key, to: "  Checkout ", at: nowMs)

        XCTAssertEqual(sut.name(for: key), "Checkout")
        XCTAssertEqual(store.savedNames.last?.name(for: key), "Checkout")
        XCTAssertEqual(store.savedNames.last?.entries[key]?.savedAt, nowMs)
    }

    func test_rename_toABlankNameClearsItAndSaves() {
        let (sut, store) = makeSUT()
        sut.rename(key, to: "Checkout", at: nowMs)

        sut.rename(key, to: "  ", at: nowMs)

        XCTAssertNil(sut.name(for: key))
        XCTAssertEqual(store.savedNames.count, 2)
        XCTAssertEqual(store.savedNames.last, SessionNames())
    }

    func test_name_isTheNameGivenToACopyFoldedIntoTheSession() {
        let (sut, store) = makeSUT()
        store.stubbedNames.setName("Checkout", for: copy, at: nowMs)
        sut.load(since: 0)

        XCTAssertEqual(sut.name(for: key, mergedKeys: [copy]), "Checkout")
    }

    func test_rename_replacesTheNamesGivenToCopiesFoldedIntoTheSession() {
        let (sut, store) = makeSUT()
        store.stubbedNames.setName("Checkout", for: copy, at: nowMs)
        sut.load(since: 0)

        sut.rename(key, mergedKeys: [copy], to: "Payments", at: nowMs)
        XCTAssertEqual(sut.name(for: key, mergedKeys: [copy]), "Payments")

        sut.rename(key, mergedKeys: [copy], to: "", at: nowMs)
        XCTAssertNil(sut.name(for: key, mergedKeys: [copy]))
        XCTAssertEqual(store.savedNames.last, SessionNames())
    }

    func test_rename_withoutAStoreStillNamesTheSession() {
        let sut = SessionNaming(store: nil)
        trackForMemoryLeaks(sut)

        sut.rename(key, to: "Checkout", at: nowMs)

        XCTAssertEqual(sut.name(for: key), "Checkout")
    }

    // MARK: - Helpers

    private let nowMs: Double = 1_800_000_000_000
    private let key = Session.Key(pid: 1, session: "s1")
    private let copy = Session.Key(pid: 1, session: "s1-copy")

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> (sut: SessionNaming, store: SessionNamesStoreSpy) {
        let store = SessionNamesStoreSpy()
        let sut = SessionNaming(store: store)
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(store, file: file, line: line)
        return (sut, store)
    }
}
