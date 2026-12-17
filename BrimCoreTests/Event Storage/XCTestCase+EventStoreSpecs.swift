import BrimCore
import XCTest

extension EventStoreSpecs where Self: XCTestCase {
    func assertThatRetrieveDeliversNothingOnEmptyStore(on sut: EventStore, file: StaticString = #filePath, line: UInt = #line) throws {
        XCTAssertEqual(try sut.retrieve(since: 0), StoredEvents(events: []), file: file, line: line)
    }

    func assertThatRetrieveHasNoSideEffectsOnEmptyStore(on sut: EventStore, file: StaticString = #filePath, line: UInt = #line) throws {
        _ = try sut.retrieve(since: 0)

        XCTAssertEqual(try sut.retrieve(since: 0), StoredEvents(events: []), file: file, line: line)
    }

    func assertThatRetrieveDeliversInsertedEventsIdenticallyInArrivalOrder(on sut: EventStore, file: StaticString = #filePath, line: UInt = #line)
        throws
    {
        let events = storedEventsOfEveryKind()

        try sut.insert(Array(events.prefix(4)))
        try sut.insert(Array(events.dropFirst(4)))

        XCTAssertEqual(try sut.retrieve(since: 0), StoredEvents(events: events), file: file, line: line)
    }

    func assertThatRetrieveDeliversOnlyEventsAtOrAfterTheGivenTime(on sut: EventStore, file: StaticString = #filePath, line: UInt = #line) throws {
        let early = makeEvent(makeSessionStarted("4242-1"), timestamp: 999.5)
        let atTime = makeEvent(makeRequestStarted("4242-1", "4242-1-1"), timestamp: 1_000)
        let late = makeEvent(makeSessionStarted("4242-2"), timestamp: 1_000.5)

        try sut.insert([late, early, atTime])

        XCTAssertEqual(try sut.retrieve(since: 1_000), StoredEvents(events: [late, atTime]), file: file, line: line)
    }

    func assertThatRetrieveHasNoSideEffectsOnNonEmptyStore(on sut: EventStore, file: StaticString = #filePath, line: UInt = #line) throws {
        let events = storedEventsOfEveryKind()
        try sut.insert(events)

        _ = try sut.retrieve(since: 0)

        XCTAssertEqual(try sut.retrieve(since: 0), StoredEvents(events: events), file: file, line: line)
    }

    func assertThatInsertKeepsEventsAfterThoseAlreadyStored(on sut: EventStore, file: StaticString = #filePath, line: UInt = #line) throws {
        let first = makeEvent(makeSessionStarted("4242-1"), timestamp: 2_000)
        let second = makeEvent(makeSessionStarted("4242-2"), timestamp: 1_000)
        let third = makeEvent(makeSessionStarted("4242-3"), timestamp: 1_500)

        try sut.insert([first])
        try sut.insert([second])
        try sut.insert([third])

        XCTAssertEqual(try sut.retrieve(since: 0), StoredEvents(events: [first, second, third]), file: file, line: line)
    }

    func assertThatDeleteEventsBeforeHasNoEffectOnEmptyStore(on sut: EventStore, file: StaticString = #filePath, line: UInt = #line) throws {
        try sut.deleteEvents(before: 1_000)

        XCTAssertEqual(try sut.retrieve(since: 0), StoredEvents(events: []), file: file, line: line)
    }

    func assertThatDeleteEventsBeforeDeletesOnlyEventsBeforeTheGivenTime(on sut: EventStore, file: StaticString = #filePath, line: UInt = #line)
        throws
    {
        let late = makeEvent(makeSessionStarted("4242-1"), timestamp: 1_000.5)
        let early = makeEvent(makeRequestCompleted("4242-1", "4242-1-1", text: .init(prompt: "Hi")), timestamp: 999.5)
        let atTime = makeEvent(makeRequestCompleted("4242-1", "4242-1-2", text: .init(prompt: "Hello")), timestamp: 1_000)
        try sut.insert([late, early, atTime])

        try sut.deleteEvents(before: 1_000)

        XCTAssertEqual(try sut.retrieve(since: 0), StoredEvents(events: [late, atTime]), file: file, line: line)
    }

    func assertThatDeleteAllHasNoEffectOnEmptyStore(on sut: EventStore, file: StaticString = #filePath, line: UInt = #line) throws {
        try sut.deleteAll()

        XCTAssertEqual(try sut.retrieve(since: 0), StoredEvents(events: []), file: file, line: line)
    }

    func assertThatDeleteAllLeavesTheStoreEmptyAndUsable(on sut: EventStore, file: StaticString = #filePath, line: UInt = #line) throws {
        try sut.insert(storedEventsOfEveryKind())

        try sut.deleteAll()
        XCTAssertEqual(try sut.retrieve(since: 0), StoredEvents(events: []), "after deleting", file: file, line: line)

        let first = makeEvent(makeSessionStarted("4242-2"), timestamp: 2_000)
        let second = makeEvent(makeSessionStarted("4242-3"), timestamp: 1_000)
        try sut.insert([first])
        try sut.insert([second])
        XCTAssertEqual(try sut.retrieve(since: 0), StoredEvents(events: [first, second]), "after inserting again", file: file, line: line)
    }

    func assertThatRemoveCapturedTextHasNoEffectOnEmptyStore(on sut: EventStore, file: StaticString = #filePath, line: UInt = #line) throws {
        XCTAssertEqual(try sut.removeCapturedText(), 0, file: file, line: line)

        XCTAssertEqual(try sut.retrieve(since: 0), StoredEvents(events: []), file: file, line: line)
    }

    func assertThatRemoveCapturedTextRemovesOnlyTheTextAndCountsTheEventsThatHadIt(
        on sut: EventStore, file: StaticString = #filePath, line: UInt = #line
    ) throws {
        let events = storedEventsOfEveryKind()
        try sut.insert(events)

        XCTAssertEqual(try sut.removeCapturedText(), 2, file: file, line: line)

        XCTAssertEqual(
            try sut.retrieve(since: 0), StoredEvents(events: events.compactMap(StoragePolicy(captureText: false).storable)), file: file, line: line)
    }

    func assertThatRemoveCapturedTextChangesNothingTheSecondTime(on sut: EventStore, file: StaticString = #filePath, line: UInt = #line) throws {
        let events = storedEventsOfEveryKind()
        try sut.insert(events)
        _ = try sut.removeCapturedText()

        XCTAssertEqual(try sut.removeCapturedText(), 0, file: file, line: line)

        XCTAssertEqual(
            try sut.retrieve(since: 0), StoredEvents(events: events.compactMap(StoragePolicy(captureText: false).storable)), file: file, line: line)
    }
}

/// Events of every known type, out of timestamp order, with and without captured text, from more than one source and process.
func storedEventsOfEveryKind() -> [Event] {
    let simulator = Event.Origin(udid: "8A1F0C3E-0000-4000-8000-000000000001", pid: 4242, bundleID: "com.example.Sample", process: "SignalSample")
    return [
        makeEvent(.sessionStarted(.init(session: "4242-1", model: "system", contextSize: 4096)), origin: simulator, timestamp: 1_760_178_000_123.5),
        makeEvent(.setupMeasured(.init(session: "4242-1", instructions: 412, exactness: .counted)), origin: simulator, timestamp: 1_760_178_000_100),
        makeEvent(makeRequestStarted("4242-1", "4242-1-1"), origin: simulator, timestamp: 1_760_178_000_200),
        makeEvent(
            makeRequestCompleted("4242-1", "4242-1-1", usage: exact(812, 140), text: .init(prompt: "Hi", response: "Hello", truncated: true)),
            origin: simulator, timestamp: 1_760_178_000_300),
        makeEvent(makeRequestCompleted("4242-1", "4242-1-2", text: .init(truncated: true)), source: .log, timestamp: 1_760_178_000_300),
        makeEvent(makeRequestCompleted("4242-1", "4242-1-3", usage: total(90)), source: .log, timestamp: 1_760_178_000_250),
        makeEvent(makeTranscriptMeasured("4242-1", tokens: 1234), origin: simulator, timestamp: 1_760_178_000_400),
        makeEvent(.contextExceeded(.init(tokenCount: 4102, contextSize: 4096)), origin: Event.Origin(pid: 7), timestamp: 1_760_178_000_050),
        makeEvent(.probeStatus(.init(state: .hooked)), origin: simulator, timestamp: 1_760_178_000_000),
        makeEvent(.sessionEnded(.init(session: "4242-1")), origin: simulator, timestamp: 1_760_178_000_500),
    ]
}
