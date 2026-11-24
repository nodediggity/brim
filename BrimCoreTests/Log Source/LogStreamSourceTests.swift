import XCTest
import BrimCore

@MainActor
final class LogStreamSourceTests: XCTestCase {
    func test_init_isIdleAndOpensNothing() async {
        let (sut, updates, lines) = makeSUT()

        let health = await sut.health
        XCTAssertEqual(health, .idle)
        XCTAssertEqual(sut.kind, .log)
        XCTAssertEqual(updates.subscriptions, 0)
        XCTAssertTrue(lines.opened.isEmpty)
    }

    func test_start_reportsRunningAndFollowsTheDeviceUpdates() async {
        let (sut, updates, _) = makeSUT()

        await sut.start()

        let health = await sut.health
        XCTAssertEqual(health, .running)
        XCTAssertEqual(updates.subscriptions, 1)
    }

    func test_start_streamsEachBootedSimulatorsLogThroughThePredicate() async {
        let (sut, updates, lines) = makeSUT()
        await sut.start()

        updates.send([makeDevice(udid: "A", state: "Booted"), makeDevice(udid: "B", state: "Shutdown"), makeDevice(udid: "C", state: "Booted")])

        await assertEventually { lines.opened.count == 2 }
        XCTAssertEqual(lines.opened.map(\.udid).sorted(), ["A", "C"])
        XCTAssertEqual(Set(lines.opened.map(\.predicate)), [LogStreamCommand.defaultPredicate])
    }

    func test_start_usesThePredicateInEffect() async {
        let (sut, updates, lines) = makeSUT(predicate: " category == \"x\" ")
        await sut.start()

        updates.send([makeDevice(udid: "A", state: "Booted")])

        await assertEventually { lines.opened.count == 1 }
        XCTAssertEqual(lines.opened.first?.predicate, "category == \"x\"")
    }

    func test_deviceUpdates_openOneStreamPerSimulatorWhileItStaysBooted() async throws {
        let (sut, updates, lines) = makeSUT()
        await sut.start()

        updates.send([makeDevice(udid: "A", state: "Booted"), makeDevice(udid: "A", state: "Booted")])
        await assertEventually { lines.opened.count == 1 }
        updates.send([makeDevice(udid: "A", state: "Booted"), makeDevice(udid: "B", state: "Booted")])
        await assertEventually { lines.opened.count == 2 }
        try await Task.sleep(for: .milliseconds(50))

        XCTAssertEqual(lines.opened.map(\.udid), ["A", "B"])
        XCTAssertEqual(lines.ended, [])
    }

    func test_deviceUpdates_stopTheStreamOfASimulatorNoLongerBooted() async throws {
        let (sut, updates, lines) = makeSUT()
        await sut.start()
        updates.send([makeDevice(udid: "A", state: "Booted"), makeDevice(udid: "B", state: "Booted")])
        await assertEventually { lines.opened.count == 2 }
        let a = try XCTUnwrap(lines.opened.firstIndex { $0.udid == "A" })

        updates.send([makeDevice(udid: "B", state: "Booted")])

        await assertEventually { lines.ended == [a] }
    }

    func test_deviceUpdates_openAStreamAgainForASimulatorBootedAgain() async {
        let (sut, updates, lines) = makeSUT()
        await sut.start()
        updates.send([makeDevice(udid: "A", state: "Booted")])
        await assertEventually { lines.opened.count == 1 }
        updates.send([])
        await assertEventually { lines.ended == [0] }

        updates.send([makeDevice(udid: "A", state: "Booted")])

        await assertEventually { lines.opened.count == 2 }
        XCTAssertEqual(lines.opened.last?.udid, "A")
    }

    func test_events_areTheParsedLinesOfEachSimulatorInOrder() async {
        let (sut, updates, lines) = makeSUT()
        await sut.start()
        updates.send([makeDevice(udid: "A", state: "Booted")])
        await assertEventually { lines.opened.count == 1 }

        lines.send(instrumentLine("request_start", request: "R1", at: 0), toStream: 0)
        lines.send("not json", toStream: 0)
        lines.send(instrumentLine("request_start", request: "R2", at: 10), toStream: 0)

        let events = await collect(2, from: sut.events)
        XCTAssertEqual(events.map(\.origin.udid), ["A", "A"])
        XCTAssertEqual(events.map(\.source), [.log, .log])
        XCTAssertEqual(events.map(\.timestamp), [logBaseTime, logBaseTime + 10])
    }

    func test_stop_endsEveryStreamAndReportsIdle() async {
        let (sut, updates, lines) = makeSUT()
        await sut.start()
        updates.send([makeDevice(udid: "A", state: "Booted"), makeDevice(udid: "B", state: "Booted")])
        await assertEventually { lines.opened.count == 2 }

        await sut.stop()

        await assertEventually { lines.ended == [0, 1] }
        let health = await sut.health
        XCTAssertEqual(health, .idle)
    }

    func test_stop_deliversNothingMore() async throws {
        let (sut, updates, lines) = makeSUT()
        await sut.start()
        updates.send([makeDevice(udid: "A", state: "Booted")])
        await assertEventually { lines.opened.count == 1 }

        await sut.stop()
        lines.send(instrumentLine("request_start"), toStream: 0)
        updates.send([makeDevice(udid: "B", state: "Booted")])
        try await Task.sleep(for: .milliseconds(50))

        let events = await collect(1, from: sut.events, timeout: .milliseconds(50))
        XCTAssertEqual(events, [])
        XCTAssertEqual(lines.opened.count, 1)
    }

    func test_start_whileRunning_reportsNoIdleInBetween() async {
        let (sut, _, _) = makeSUT()

        await sut.start()
        await sut.start()

        let health = await collect(3, from: sut.healthUpdates, timeout: .milliseconds(50))
        XCTAssertEqual(health, [.running])
    }

    func test_start_whileRunningStartsAfresh() async {
        let (sut, updates, lines) = makeSUT()
        await sut.start()
        updates.send([makeDevice(udid: "A", state: "Booted")])
        await assertEventually { lines.opened.count == 1 }

        await sut.start()

        await assertEventually { lines.ended == [0] }
        XCTAssertEqual(updates.subscriptions, 2)
        updates.send([makeDevice(udid: "A", state: "Booted")])
        await assertEventually { lines.opened.count == 2 }
    }

    // MARK: - Helpers

    private func makeSUT(predicate: String? = nil) -> (LogStreamSource, DeviceUpdatesStub, LogLinesStub) {
        let updates = DeviceUpdatesStub()
        let lines = LogLinesStub()
        let sut = makeLogStreamSource(updates: updates, lines: lines, predicate: predicate)
        trackForMemoryLeaks(sut)
        return (sut, updates, lines)
    }

    private func assertEventually(_ condition: @Sendable () -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
        let met = await eventually(condition)
        XCTAssertTrue(met, "condition not met within a second", file: file, line: line)
    }
}
