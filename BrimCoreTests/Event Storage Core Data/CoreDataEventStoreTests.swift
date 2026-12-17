import BrimCore
import XCTest

@MainActor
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

    func test_removeCapturedText_hasNoEffectOnEmptyStore() throws {
        try assertThatRemoveCapturedTextHasNoEffectOnEmptyStore(on: makeSUT())
    }

    func test_removeCapturedText_removesOnlyTheTextAndCountsTheEventsThatHadIt() throws {
        try assertThatRemoveCapturedTextRemovesOnlyTheTextAndCountsTheEventsThatHadIt(on: makeSUT())
    }

    func test_removeCapturedText_changesNothingTheSecondTime() throws {
        try assertThatRemoveCapturedTextChangesNothingTheSecondTime(on: makeSUT())
    }

    func test_removeCapturedText_leavesNoTextInTheStoresFiles() throws {
        let url = try makeStoreURL()
        let sut = try makeSUT(storeURL: url)
        let deleted = "deleted-\(UUID().uuidString)"
        let removed = "removed-\(UUID().uuidString)"
        try sut.insert([
            makeEvent(makeRequestCompleted("4242-1", "4242-1-1", text: .init(prompt: deleted)), timestamp: 500),
            makeEvent(makeRequestCompleted("4242-1", "4242-1-2", text: .init(response: removed)), timestamp: 2_000),
        ])
        XCTAssertEqual(try textsInFiles(of: url, among: [deleted, removed]), [deleted, removed], "before removing")

        try sut.deleteEvents(before: 1_000)
        XCTAssertEqual(try sut.removeCapturedText(), 1, "the deleted event's text went with it")

        XCTAssertEqual(try textsInFiles(of: url, among: [deleted, removed]), [], "after removing")
    }

    func test_deleteAll_leavesNoTextInTheStoresFiles() throws {
        let url = try makeStoreURL()
        let sut = try makeSUT(storeURL: url)
        let prompt = "prompt-\(UUID().uuidString)"
        let response = "response-\(UUID().uuidString)"
        try sut.insert([
            makeEvent(makeRequestCompleted("4242-1", "4242-1-1", text: .init(prompt: prompt)), timestamp: 500),
            makeEvent(makeRequestCompleted("4242-1", "4242-1-2", text: .init(response: response)), timestamp: 2_000),
        ])

        try sut.deleteAll()

        XCTAssertEqual(try sut.removeCapturedText(), 0, "the events' text went with them")
        XCTAssertEqual(try textsInFiles(of: url, among: [prompt, response]), [])
    }

    func test_init_createsTheStoresDirectoryPrivateToTheUser() throws {
        let url = try makeStoreURL()

        _ = try makeSUT(storeURL: url)

        let attributes = try FileManager.default.attributesOfItem(atPath: url.deletingLastPathComponent().path)
        XCTAssertEqual(attributes[.posixPermissions] as? Int, 0o700)
    }

    func test_init_makesAnExistingDirectoryPrivateToTheUser() throws {
        let url = try makeStoreURL()
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])

        _ = try makeSUT(storeURL: url)

        let attributes = try FileManager.default.attributesOfItem(atPath: url.deletingLastPathComponent().path)
        XCTAssertEqual(attributes[.posixPermissions] as? Int, 0o700)
    }

    func test_insert_keepsArrivalOrderAcrossTwoStoresOpenOnTheSameFile() throws {
        let url = try makeStoreURL()
        let first = try makeSUT(storeURL: url)
        let second = try makeSUT(storeURL: url)
        let events = (1...4).map { makeEvent(makeSessionStarted(SessionID(rawValue: "4242-\($0)")), timestamp: Double(1_000 - $0)) }

        try first.insert([events[0], events[1]])
        try second.insert([events[2]])
        try first.insert([events[3]])

        XCTAssertEqual(try first.retrieve(since: 0), StoredEvents(events: events))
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

    private func makeSUT(storeURL: URL = URL(fileURLWithPath: "/dev/null"), file: StaticString = #filePath, line: UInt = #line) throws
        -> CoreDataEventStore
    {
        let sut = try CoreDataEventStore(storeURL: storeURL)
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }

    /// A store file in a directory not yet created, inside a temporary one removed when the test ends.
    private func makeStoreURL() throws -> URL {
        try makeTemporaryDirectory().appendingPathComponent("store/events.sqlite")
    }

    /// Those of `texts` found, as UTF-8, in any file beside the store at `url`, in the order given.
    private func textsInFiles(of url: URL, among texts: [String]) throws -> [String] {
        let directory = url.deletingLastPathComponent()
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        let contents = try files.map { try Data(contentsOf: $0) }
        return texts.filter { text in contents.contains { $0.range(of: Data(text.utf8)) != nil } }
    }
}
