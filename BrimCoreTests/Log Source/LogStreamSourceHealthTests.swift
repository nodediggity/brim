import BrimCore
import XCTest

@MainActor
final class LogStreamSourceHealthTests: XCTestCase {
    func test_aDiscoveryFailure_failsTheSourceAndKeepsItsStreams() async {
        let (sut, updates, lines, _, _) = makeLogStreamSource()
        await startStreaming(sut, updates, lines, udids: ["A"])

        updates.fail(NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "simctl hung"]))

        await assertHealth(sut, .failed(.simulatorsNotListed(reason: "simctl hung")))
        XCTAssertEqual(lines.ended, [])
    }

    func test_theNextListAfterAFailure_clearsIt() async {
        let (sut, updates, lines, _, _) = makeLogStreamSource()
        await startStreaming(sut, updates, lines, udids: ["A"])
        updates.fail(anyError())
        await assertHealth(sut, .failed(.simulatorsNotListed(reason: anyError().localizedDescription)))

        updates.send([makeDevice(udid: "A", state: "Booted")])

        await assertHealth(sut, .running)
        XCTAssertEqual(lines.opened.count, 1)
    }

    func test_anUnrecognisedLine_degradesTheSourceWithTheCountAndTheLastLine() async {
        let (sut, updates, lines, _, _) = makeLogStreamSource()
        await startStreaming(sut, updates, lines, udids: ["A"])

        lines.send(logLine(message: "odd"), toStream: 0)

        await assertHealth(sut, .degraded(.unrecognisedLogLines(count: 1, last: "odd")))
    }

    func test_aRestart_clearsTheStreamsProblem() async {
        let (sut, updates, lines, _, _) = makeLogStreamSource(backoffsReturningAtOnce: .max)
        await startStreaming(sut, updates, lines, udids: ["A"])
        lines.send(logLine(message: "odd"), toStream: 0)
        await assertHealth(sut, .degraded(.unrecognisedLogLines(count: 1, last: "odd")))

        lines.finish(stream: 0)

        await assertHealth(sut, .reconnecting(attempt: 1))
        XCTAssertEqual(lines.opened.count, 2)
    }

    func test_health_putsDiscoveryFirstThenDegradedThenReconnecting() async {
        let (sut, updates, lines, _, _) = makeLogStreamSource()
        await startStreaming(sut, updates, lines, udids: ["A", "B"])
        let a = lines.opened.firstIndex { $0.udid == "A" }!
        let b = lines.opened.firstIndex { $0.udid == "B" }!

        lines.finish(stream: a)
        await assertHealth(sut, .reconnecting(attempt: 1))
        lines.send(logLine(message: "odd"), toStream: b)
        await assertHealth(sut, .degraded(.unrecognisedLogLines(count: 1, last: "odd")))
        updates.fail(anyError())
        await assertHealth(sut, .failed(.simulatorsNotListed(reason: anyError().localizedDescription)))
    }

    func test_aStreamNoLongerBooted_takesItsProblemWithIt() async {
        let (sut, updates, lines, _, _) = makeLogStreamSource()
        await startStreaming(sut, updates, lines, udids: ["A", "B"])
        let a = lines.opened.firstIndex { $0.udid == "A" }!
        lines.send(logLine(message: "odd"), toStream: a)
        await assertHealth(sut, .degraded(.unrecognisedLogLines(count: 1, last: "odd")))

        updates.send([makeDevice(udid: "B", state: "Booted")])

        await assertHealth(sut, .running)
    }

    // MARK: - Helpers

    private func assertHealth(_ sut: LogStreamSource, _ expected: SourceHealth, file: StaticString = #filePath, line: UInt = #line) async {
        _ = await eventually { await sut.health == expected }
        let health = await sut.health
        XCTAssertEqual(health, expected, file: file, line: line)
    }
}
