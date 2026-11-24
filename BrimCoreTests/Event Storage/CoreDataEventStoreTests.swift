import XCTest
import BrimCore

final class CoreDataEventStoreTests: XCTestCase, EventStoreSpecs {
    func test_retrieve_deliversNothingOnEmptyStore() throws {
        try assertThatRetrieveDeliversNothingOnEmptyStore(on: makeSUT())
    }

    func test_retrieve_hasNoSideEffectsOnEmptyStore() throws {
        try assertThatRetrieveHasNoSideEffectsOnEmptyStore(on: makeSUT())
    }

    func test_retrieve_deliversInsertedEventsIdenticallyInArrivalOrder() throws {
        try assertThatRetrieveDeliversInsertedEventsIdenticallyInArrivalOrder(on: makeSUT())
    }

    func test_retrieve_deliversOnlyEventsAtOrAfterTheGivenTime() throws {
        try assertThatRetrieveDeliversOnlyEventsAtOrAfterTheGivenTime(on: makeSUT())
    }

    func test_retrieve_hasNoSideEffectsOnNonEmptyStore() throws {
        try assertThatRetrieveHasNoSideEffectsOnNonEmptyStore(on: makeSUT())
    }

    func test_insert_keepsEventsAfterThoseAlreadyStored() throws {
        try assertThatInsertKeepsEventsAfterThoseAlreadyStored(on: makeSUT())
    }

    func test_deleteEventsBefore_hasNoEffectOnEmptyStore() throws {
        try assertThatDeleteEventsBeforeHasNoEffectOnEmptyStore(on: makeSUT())
    }

    func test_deleteEventsBefore_deletesOnlyEventsBeforeTheGivenTime() throws {
        try assertThatDeleteEventsBeforeDeletesOnlyEventsBeforeTheGivenTime(on: makeSUT())
    }

    func test_deleteAll_hasNoEffectOnEmptyStore() throws {
        try assertThatDeleteAllHasNoEffectOnEmptyStore(on: makeSUT())
    }

    func test_deleteAll_leavesTheStoreEmptyAndUsable() throws {
        try assertThatDeleteAllLeavesTheStoreEmptyAndUsable(on: makeSUT())
    }

    func test_retrieve_deliversEventsStoredByAnotherInstanceOnTheSameFile() throws {
        let url = try makeStoreURL()
        let first = makeEvent(makeSessionStarted("4242-1"), timestamp: 2_000)
        let second = makeEvent(makeSessionStarted("4242-2"), timestamp: 1_000)
        try makeSUT(storeURL: url).insert([first])

        let sut = try makeSUT(storeURL: url)
        try sut.insert([second])

        XCTAssertEqual(try sut.retrieve(since: 0), StoredEvents(events: [first, second]))
    }

    func test_retrieve_skipsAndCountsRecordsThatDontDecode() throws {
        let sut = try makeSUT()
        let before = makeEvent(makeSessionStarted("4242-1"), timestamp: 1_000)
        // A negative count encodes but is rejected when read back.
        let unreadable = makeEvent(.contextExceeded(.init(tokenCount: -1, contextSize: 4096)), timestamp: 1_001)
        let after = makeEvent(makeSessionStarted("4242-2"), timestamp: 1_002)

        try sut.insert([before, unreadable, unreadable, after])

        XCTAssertEqual(try sut.retrieve(since: 0), StoredEvents(events: [before, after], unreadable: 2))
    }

    // MARK: - Helpers

    private func makeSUT(storeURL: URL = URL(fileURLWithPath: "/dev/null"), file: StaticString = #filePath, line: UInt = #line) throws -> CoreDataEventStore {
        let sut = try CoreDataEventStore(storeURL: storeURL)
        addTeardownBlock { [weak sut] in
            XCTAssertNil(sut, "Instance should have been deallocated. Potential memory leak.", file: file, line: line)
        }
        return sut
    }

    /// A store file in its own temporary directory, removed when the test ends.
    private func makeStoreURL() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("event-store-\(UUID().uuidString)")
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return directory.appendingPathComponent("events.sqlite")
    }
}
