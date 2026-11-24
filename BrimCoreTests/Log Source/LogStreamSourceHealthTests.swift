import XCTest
import BrimCore

@MainActor
final class LogStreamSourceHealthTests: XCTestCase {
    func test_aDiscoveryFailure_failsTheSourceAndKeepsItsStreams() async {
        let (sut, updates, lines) = makeSUT()
        await startStreaming(sut, updates, lines, udids: ["A"])

        updates.fail(NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "simctl hung"]))

        await assertHealth(sut, .failed(.simulatorsNotListed(reason: "simctl hung")))
        XCTAssertEqual(lines.ended, [])
    }

    func test_theNextListAfterAFailure_clearsIt() async {
        let (sut, updates, lines) = makeSUT()
        await startStreaming(sut, updates, lines, udids: ["A"])
        updates.fail(anyError())
        await assertHealth(sut, .failed(.simulatorsNotListed(reason: anyError().localizedDescription)))

        updates.send([makeDevice(udid: "A", state: "Booted")])

        await assertHealth(sut, .running)
        XCTAssertEqual(lines.opened.count, 1)
    }

    func test_anUnrecognisedLine_degradesTheSourceWithTheCountAndTheLastLine() async {
        let (sut, updates, lines) = makeSUT()
        await startStreaming(sut, updates, lines, udids: ["A"])

        lines.send(logLine(message: "first odd"), toStream: 0)
        await assertHealth(sut, .degraded(.unrecognisedLogLines(count: 1, last: "first odd")))
        lines.send(logLine(message: "second odd"), toStream: 0)

        await assertHealth(sut, .degraded(.unrecognisedLogLines(count: 2, last: "second odd")))
    }

    func test_aDegradedStream_recoversWhenItNextGivesAnEvent() async {
        let (sut, updates, lines) = makeSUT()
        await startStreaming(sut, updates, lines, udids: ["A"])
        lines.send(logLine(message: "odd"), toStream: 0)
        await assertHealth(sut, .degraded(.unrecognisedLogLines(count: 1, last: "odd")))

        lines.send(instrumentLine("response_start"), toStream: 0)
        lines.send(contextSizeLine("Fetched context size: 4096"), toStream: 0)
        lines.send(instrumentLine("request_start"), toStream: 0)

        await assertHealth(sut, .running)
    }

    func test_linesTheParserIgnores_doNotDegradeTheSource() async throws {
        let (sut, updates, lines) = makeSUT()
        await startStreaming(sut, updates, lines, udids: ["A"])

        lines.send("Filtering the log data using \"subsystem == \\\"x\\\"\"", toStream: 0)
        lines.send("not json", toStream: 0)
        lines.send(instrumentLine("tool_call_start"), toStream: 0)
        try await Task.sleep(for: .milliseconds(50))

        let health = await sut.health
        XCTAssertEqual(health, .running)
    }

    func test_20ModelLinesWithoutAnEvent_degradeTheSourceAsAFormatNotUnderstood() async throws {
        let (sut, updates, lines) = makeSUT()
        await startStreaming(sut, updates, lines, udids: ["A"])
        let undecodable = instrumentLine("request_start").replacingOccurrences(of: "\"processID\"", with: "\"pid\"")

        for _ in 0..<19 {
            lines.send(undecodable, toStream: 0)
        }
        try await Task.sleep(for: .milliseconds(50))
        var health = await sut.health
        XCTAssertEqual(health, .running)

        lines.send(undecodable, toStream: 0)
        await assertHealth(sut, .degraded(.logFormatNotUnderstood))

        lines.send(instrumentLine("request_start"), toStream: 0)
        await assertHealth(sut, .running)
        for _ in 0..<20 {
            lines.send(undecodable, toStream: 0)
        }
        try await Task.sleep(for: .milliseconds(50))
        health = await sut.health
        XCTAssertEqual(health, .running, "the stream has given an event, so its format is understood")
    }

    func test_contextSizeLines_doNotCountTowardsAFormatNotUnderstood() async throws {
        let (sut, updates, lines) = makeSUT()
        await startStreaming(sut, updates, lines, udids: ["A"])

        for _ in 0..<25 {
            lines.send(contextSizeLine("Fetched context size: 4096"), toStream: 0)
        }
        try await Task.sleep(for: .milliseconds(50))

        let health = await sut.health
        XCTAssertEqual(health, .running)
    }

    func test_aRestart_clearsTheStreamsProblem() async {
        let (sut, updates, lines) = makeSUT(backoffsReturningAtOnce: .max)
        await startStreaming(sut, updates, lines, udids: ["A"])
        lines.send(logLine(message: "odd"), toStream: 0)
        await assertHealth(sut, .degraded(.unrecognisedLogLines(count: 1, last: "odd")))

        lines.finish(stream: 0)

        await assertHealth(sut, .running)
        XCTAssertEqual(lines.opened.count, 2)
    }

    func test_health_putsDiscoveryFirstThenDegradedThenReconnecting() async {
        let (sut, updates, lines) = makeSUT()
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
        let (sut, updates, lines) = makeSUT()
        await startStreaming(sut, updates, lines, udids: ["A", "B"])
        let a = lines.opened.firstIndex { $0.udid == "A" }!
        lines.send(logLine(message: "odd"), toStream: a)
        await assertHealth(sut, .degraded(.unrecognisedLogLines(count: 1, last: "odd")))

        updates.send([makeDevice(udid: "B", state: "Booted")])

        await assertHealth(sut, .running)
    }

    // MARK: - Helpers

    private func makeSUT(backoffsReturningAtOnce: Int = 0) -> (LogStreamSource, DeviceUpdatesStub, LogLinesStub) {
        let updates = DeviceUpdatesStub()
        let lines = LogLinesStub()
        let sut = makeLogStreamSource(updates: updates, lines: lines, backoff: BackoffRecorder(returningAtOnce: backoffsReturningAtOnce))
        trackForMemoryLeaks(sut)
        return (sut, updates, lines)
    }

    private func startStreaming(_ sut: LogStreamSource, _ updates: DeviceUpdatesStub, _ lines: LogLinesStub, udids: [String]) async {
        await sut.start()
        updates.send(udids.map { makeDevice(udid: $0, state: "Booted") })
        let opened = await eventually { lines.opened.count == udids.count }
        XCTAssertTrue(opened)
    }

    private func assertHealth(_ sut: LogStreamSource, _ expected: SourceHealth, file: StaticString = #filePath, line: UInt = #line) async {
        let deadline = ContinuousClock.now + .seconds(1)
        var health = await sut.health
        while health != expected, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(5))
            health = await sut.health
        }
        XCTAssertEqual(health, expected, file: file, line: line)
    }
}
