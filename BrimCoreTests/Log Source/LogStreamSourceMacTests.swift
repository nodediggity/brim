import BrimCore
import XCTest

@MainActor
final class LogStreamSourceMacTests: XCTestCase {
    func test_start_streamsTheMacsLogThroughThePredicateWithoutWaitingForSimulators() async {
        let (sut, _, mac) = makeSUT()

        await sut.start()

        await mac.waitUntilOpened(1)
        XCTAssertEqual(mac.opened.map(\.predicate), [LogStreamCommand.defaultPredicate])
    }

    func test_events_fromTheMacHaveNoSimulator() async {
        let (sut, updates, mac) = makeSUT()
        await startStreaming(sut, updates, udids: ["A"])
        await mac.waitUntilOpened(1)

        mac.send(instrumentLine("request_start"), toStream: 0)

        let events = await collect(1, from: sut.events)
        XCTAssertEqual(events.map(\.origin.udid), [nil])
    }

    func test_simulators_comeAndGoWithoutTouchingTheMacsStream() async {
        let (sut, updates, mac) = makeSUT()
        await startStreaming(sut, updates, udids: ["A"])
        await mac.waitUntilOpened(1)

        updates.send([])
        await updates.waitUntilTaken(2)

        XCTAssertTrue(mac.send(instrumentLine("request_start"), toStream: 0), "Expected the Mac's stream still open")
        XCTAssertEqual(mac.opened.count, 1)
    }

    func test_predicateOverride_restartsTheMacsStream() async {
        let (sut, _, mac) = makeSUT()
        await sut.start()
        await mac.waitUntilOpened(1)

        await sut.setPredicateOverride(#"category == "x""#)

        await mac.waitUntilEnded([0])
        XCTAssertEqual(mac.opened.map(\.predicate), [LogStreamCommand.defaultPredicate, #"category == "x""#])
    }

    func test_stop_endsTheMacsStream() async {
        let (sut, _, mac) = makeSUT()
        await sut.start()
        await mac.waitUntilOpened(1)

        await sut.stop()

        await mac.waitUntilEnded([0])
    }

    // MARK: - Helpers

    private func makeSUT(
        file: StaticString = #filePath, line: UInt = #line
    ) -> (sut: LogStreamSource, updates: DeviceUpdatesStub, mac: LogLinesStub) {
        let updates = DeviceUpdatesStub()
        let mac = LogLinesStub()
        let backoff = BackoffSpy(returningAtOnce: 0)
        let sut = LogStreamSource(
            deviceUpdates: updates.updates, lines: LogLinesStub().lines, macLines: { mac.lines(udid: "", predicate: $0) },
            bundleIdentifier: { _ in nil }, wait: backoff.wait)
        trackForMemoryLeaks(sut, file: file, line: line)
        return (sut, updates, mac)
    }
}
