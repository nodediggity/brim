import BrimCore
import XCTest

@MainActor
final class LogStreamSourceTests: XCTestCase {
    func test_init_isIdleAndOpensNothing() async {
        let (sut, updates, lines, _, _) = makeLogStreamSource()

        let health = await sut.health
        XCTAssertEqual(health, .idle)
        XCTAssertEqual(sut.kind, .log)
        XCTAssertEqual(updates.subscriptions, 0)
        XCTAssertTrue(lines.opened.isEmpty)
    }

    func test_start_reportsRunningAndFollowsTheDeviceUpdates() async {
        let (sut, updates, _, _, _) = makeLogStreamSource()

        await sut.start()

        let health = await sut.health
        XCTAssertEqual(health, .running)
        XCTAssertEqual(updates.subscriptions, 1)
    }

    func test_start_streamsEachBootedSimulatorsLogThroughThePredicate() async {
        let (sut, updates, lines, _, _) = makeLogStreamSource()
        await sut.start()

        updates.send([makeDevice(udid: "A", state: "Booted"), makeDevice(udid: "B", state: "Shutdown"), makeDevice(udid: "C", state: "Booted")])
        await updates.waitUntilTaken(1)

        XCTAssertEqual(lines.opened.map(\.udid).sorted(), ["A", "C"])
        XCTAssertEqual(Set(lines.opened.map(\.predicate)), [LogStreamCommand.defaultPredicate])
    }

    func test_start_usesThePredicateInEffect() async {
        let (sut, updates, lines, _, _) = makeLogStreamSource()
        await sut.setPredicateOverride(" category == \"x\" ")
        await sut.start()

        updates.send([makeDevice(udid: "A", state: "Booted")])
        await updates.waitUntilTaken(1)

        XCTAssertEqual(lines.opened.map(\.predicate), ["category == \"x\""])
    }

    func test_deviceUpdates_openTheStreamsOfAListBeforeTakingTheNext() async {
        let (sut, updates, lines, _, _) = makeLogStreamSource()
        await sut.start()

        updates.send([makeDevice(udid: "A", state: "Booted"), makeDevice(udid: "B", state: "Booted")])
        await updates.waitUntilTaken(1)

        XCTAssertEqual(lines.opened.count, 2)
    }

    func test_deviceUpdates_openOneStreamPerSimulatorWhileItStaysBooted() async {
        let (sut, updates, lines, _, _) = makeLogStreamSource()
        await sut.start()

        updates.send([makeDevice(udid: "A", state: "Booted"), makeDevice(udid: "A", state: "Booted")])
        await updates.waitUntilTaken(1)
        updates.send([makeDevice(udid: "A", state: "Booted"), makeDevice(udid: "B", state: "Booted")])
        await updates.waitUntilTaken(2)

        XCTAssertEqual(lines.opened.map(\.udid), ["A", "B"])
        XCTAssertEqual(lines.ended, [])
    }

    func test_deviceUpdates_stopTheStreamOfASimulatorNoLongerBooted() async throws {
        let (sut, updates, lines, _, _) = makeLogStreamSource()
        await startStreaming(sut, updates, udids: ["A", "B"])
        let a = try XCTUnwrap(lines.opened.firstIndex { $0.udid == "A" })

        updates.send([makeDevice(udid: "B", state: "Booted")])

        await lines.waitUntilEnded([a])
        await updates.waitUntilTaken(2)
        XCTAssertEqual(lines.ended, [a])
    }

    func test_deviceUpdates_openAStreamAgainForASimulatorBootedAgain() async {
        let (sut, updates, lines, _, _) = makeLogStreamSource()
        await startStreaming(sut, updates, udids: ["A"])
        updates.send([])
        await lines.waitUntilEnded([0])

        updates.send([makeDevice(udid: "A", state: "Booted")])
        await updates.waitUntilTaken(3)

        XCTAssertEqual(lines.opened.map(\.udid), ["A", "A"])
    }

    func test_events_areTheParsedLinesOfEachSimulatorInOrder() async {
        let (sut, updates, lines, _, _) = makeLogStreamSource()
        await startStreaming(sut, updates, udids: ["A"])

        lines.send(instrumentLine("request_start", request: "R1", at: 0), toStream: 0)
        lines.send("not json", toStream: 0)
        lines.send(instrumentLine("request_start", request: "R2", at: 10), toStream: 0)

        let events = await collect(2, from: sut.events)
        XCTAssertEqual(events.map(\.origin.udid), ["A", "A"])
        XCTAssertEqual(events.map(\.source), [.log, .log])
        XCTAssertEqual(events.map(\.timestamp), [logBaseTime, logBaseTime + 10])
    }

    func test_stop_endsEveryStreamAndReportsIdle() async {
        let (sut, updates, lines, _, _) = makeLogStreamSource()
        await startStreaming(sut, updates, udids: ["A", "B"])

        await sut.stop()

        await lines.waitUntilEnded([0, 1])
        let health = await sut.health
        XCTAssertEqual(health, .idle)
    }

    func test_stop_stopsTakingLinesAndLists() async {
        let (sut, updates, lines, _, _) = makeLogStreamSource()
        await startStreaming(sut, updates, udids: ["A"])

        await sut.stop()
        await lines.waitUntilEnded([0])
        await updates.waitUntilCancelled()

        XCTAssertFalse(lines.send(instrumentLine("request_start"), toStream: 0), "Expected the line dropped")
        updates.send([makeDevice(udid: "B", state: "Booted")])
        XCTAssertEqual(lines.opened.count, 1)
    }

    func test_start_whileRunning_reportsNoIdleInBetween() async {
        let healthUpdates: AsyncStream<SourceHealth>
        do {
            let (sut, _, _, _, _) = makeLogStreamSource()
            healthUpdates = sut.healthUpdates

            await sut.start()
            await sut.start()
        }

        let health = await allElements(of: healthUpdates)
        XCTAssertEqual(health, [.running], "Expected every update, the stream finishing as the source goes")
    }

    func test_start_whileRunningStartsAfresh() async {
        let (sut, updates, lines, _, _) = makeLogStreamSource()
        await startStreaming(sut, updates, udids: ["A"])

        await sut.start()

        await lines.waitUntilEnded([0])
        XCTAssertEqual(updates.subscriptions, 2)
        updates.send([makeDevice(udid: "A", state: "Booted")])
        await updates.waitUntilTaken(1)
        XCTAssertEqual(lines.opened.count, 2)
    }
}
