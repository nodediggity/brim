import BrimCore
import XCTest

@MainActor
final class LogStreamSourceHealthTests: XCTestCase {
    func test_aDiscoveryFailure_failsTheSourceAndKeepsItsStreams() async {
        let (sut, updates, lines, _, _) = makeLogStreamSource()
        await startStreaming(sut, updates, udids: ["A"])

        updates.fail(NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "simctl hung"]))
        await updates.waitUntilTaken(2)

        let health = await sut.health
        XCTAssertEqual(health, .failed(.simulatorsNotListed(reason: "simctl hung")))
        XCTAssertEqual(lines.ended, [])
    }

    func test_theNextListAfterAFailure_clearsIt() async {
        let (sut, updates, lines, _, _) = makeLogStreamSource()
        await startStreaming(sut, updates, udids: ["A"])
        updates.fail(anyError())
        await updates.waitUntilTaken(2)

        updates.send([makeDevice(udid: "A", state: "Booted")])
        await updates.waitUntilTaken(3)

        let health = await sut.health
        XCTAssertEqual(health, .running)
        XCTAssertEqual(lines.opened.count, 1)
    }

    func test_anUnrecognisedLine_degradesTheSourceWithTheCountAndTheLastLine() async {
        let (sut, updates, lines, _, _) = makeLogStreamSource()
        await startStreaming(sut, updates, udids: ["A"])

        lines.send(logLine(message: "odd"), toStream: 0)

        await assertHealthUpdates(of: sut, [.running, .degraded(.unrecognisedLogLines(count: 1, last: "odd"))])
    }

    func test_aRestart_clearsTheStreamsProblem() async {
        let (sut, updates, lines, _, _) = makeLogStreamSource(backoffsReturningAtOnce: .max)
        await startStreaming(sut, updates, udids: ["A"])
        lines.send(logLine(message: "odd"), toStream: 0)
        await assertHealthUpdates(of: sut, [.running, .degraded(.unrecognisedLogLines(count: 1, last: "odd"))])

        lines.finish(stream: 0)

        await assertHealthUpdates(of: sut, [.reconnecting(attempt: 1)])
        await lines.waitUntilOpened(2)
    }

    func test_health_putsDiscoveryFirstThenDegradedThenReconnecting() async {
        let (sut, updates, lines, _, _) = makeLogStreamSource()
        await startStreaming(sut, updates, udids: ["A", "B"])
        let a = lines.opened.firstIndex { $0.udid == "A" }!
        let b = lines.opened.firstIndex { $0.udid == "B" }!

        await assertHealthUpdates(of: sut, [.running])

        lines.finish(stream: a)
        await assertHealthUpdates(of: sut, [.reconnecting(attempt: 1)])
        lines.send(logLine(message: "odd"), toStream: b)
        await assertHealthUpdates(of: sut, [.degraded(.unrecognisedLogLines(count: 1, last: "odd"))])
        updates.fail(anyError())
        await assertHealthUpdates(of: sut, [.failed(.simulatorsNotListed(reason: anyError().localizedDescription))])
    }

    func test_aStreamNoLongerBooted_takesItsProblemWithIt() async {
        let (sut, updates, lines, _, _) = makeLogStreamSource()
        await startStreaming(sut, updates, udids: ["A", "B"])
        let a = lines.opened.firstIndex { $0.udid == "A" }!
        lines.send(logLine(message: "odd"), toStream: a)
        await assertHealthUpdates(of: sut, [.running, .degraded(.unrecognisedLogLines(count: 1, last: "odd"))])

        updates.send([makeDevice(udid: "B", state: "Booted")])

        await assertHealthUpdates(of: sut, [.running])
    }

    // MARK: - Helpers

    /// The source's next health updates, which are every change it reports, in order.
    private func assertHealthUpdates(
        of sut: LogStreamSource, _ expected: [SourceHealth], file: StaticString = #filePath, line: UInt = #line
    ) async {
        let updates = await collect(expected.count, from: sut.healthUpdates, file: file, line: line)
        XCTAssertEqual(updates, expected, file: file, line: line)
    }
}
