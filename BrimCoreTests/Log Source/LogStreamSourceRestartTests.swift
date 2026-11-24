import XCTest
import BrimCore

@MainActor
final class LogStreamSourceRestartTests: XCTestCase {
    func test_anEndedStream_startsAgainAfterTheFirstBackoff() async {
        let (sut, updates, lines, backoff, _) = makeSUT()
        await startStreaming(sut, updates, lines, udids: ["A"])

        lines.finish(stream: 0)

        await assertEventually { lines.opened.count == 2 }
        XCTAssertEqual(lines.opened.map(\.udid), ["A", "A"])
        XCTAssertEqual(backoff.recorded, [.seconds(1)])
    }

    func test_aFailedStream_startsAgainTheSameWay() async {
        let (sut, updates, lines, backoff, _) = makeSUT()
        await startStreaming(sut, updates, lines, udids: ["A"])

        lines.finish(stream: 0, throwing: anyError())

        await assertEventually { lines.opened.count == 2 }
        XCTAssertEqual(backoff.recorded, [.seconds(1)])
    }

    func test_shortRuns_backOffLongerEachTimeAndReportTheirAttempt() async {
        let (sut, updates, lines, backoff, _) = makeSUT()
        await startStreaming(sut, updates, lines, udids: ["A"])

        for index in 0..<3 {
            lines.finish(stream: index)
            await assertEventually { lines.opened.count == index + 2 }
        }

        XCTAssertEqual(backoff.recorded, [.seconds(1), .seconds(2), .seconds(4)])
        let health = await collect(4, from: sut.healthUpdates, timeout: .milliseconds(100))
        XCTAssertEqual(health, [.running, .reconnecting(attempt: 1), .reconnecting(attempt: 2), .reconnecting(attempt: 3)])
    }

    func test_aRestartedStream_staysReconnectingUntilItsFirstLine() async {
        let (sut, updates, lines, _, _) = makeSUT()
        await startStreaming(sut, updates, lines, udids: ["A"])

        lines.finish(stream: 0)
        await assertEventually { lines.opened.count == 2 }
        var health = await sut.health
        XCTAssertEqual(health, .reconnecting(attempt: 1))

        lines.send(logLine(subsystem: "com.example", message: "anything"), toStream: 1)
        await assertEventually { await sut.health == .running }
        health = await sut.health
        XCTAssertEqual(health, .running)
    }

    func test_aRunOf10SecondsOrMore_startsTheAttemptsAgain() async {
        let (sut, updates, lines, backoff, clock) = makeSUT()
        await startStreaming(sut, updates, lines, udids: ["A"])
        lines.finish(stream: 0)
        await assertEventually { lines.opened.count == 2 }

        clock.advance(by: .seconds(10))
        lines.finish(stream: 1)
        await assertEventually { lines.opened.count == 3 }

        XCTAssertEqual(backoff.recorded, [.seconds(1), .seconds(1)])
    }

    func test_eachAttempt_parsesWithANewParser() async {
        let (sut, updates, lines, _, _) = makeSUT()
        await startStreaming(sut, updates, lines, udids: ["A"])
        lines.send(instrumentLine("request_start", at: 0), toStream: 0)
        _ = await collect(1, from: sut.events)

        lines.finish(stream: 0)
        await assertEventually { lines.opened.count == 2 }
        lines.send(instrumentLine("response_complete", at: 500), toStream: 1)

        let completed = completedRequests(await collect(1, from: sut.events))
        XCTAssertEqual(completed.count, 1)
        XCTAssertNil(completed.first?.timing?.durationMs, "the first attempt's start was carried over")
    }

    func test_aSimulatorShutDownWhileItsStreamWaits_isNotStreamedAgain() async throws {
        let (sut, updates, lines, backoff, _) = makeSUT(backoffsReturningAtOnce: 0)
        await startStreaming(sut, updates, lines, udids: ["A"])
        lines.finish(stream: 0)
        await assertEventually { backoff.recorded.count == 1 }

        updates.send([])
        try await Task.sleep(for: .milliseconds(50))

        XCTAssertEqual(lines.opened.count, 1)
        let health = await sut.health
        XCTAssertEqual(health, .running)
    }

    func test_health_isTheHighestAttemptAmongTheStreams() async {
        let (sut, updates, lines, backoff, _) = makeSUT(backoffsReturningAtOnce: 1)
        await startStreaming(sut, updates, lines, udids: ["A", "B"])
        let a = lines.opened.firstIndex { $0.udid == "A" }!
        let b = lines.opened.firstIndex { $0.udid == "B" }!

        lines.finish(stream: b)
        await assertEventually { lines.opened.count == 3 }
        lines.finish(stream: 2)
        await assertEventually { backoff.recorded.count == 2 }
        lines.finish(stream: a)
        await assertEventually { backoff.recorded.count == 3 }

        XCTAssertEqual(backoff.recorded, [.seconds(1), .seconds(2), .seconds(1)])
        let health = await sut.health
        XCTAssertEqual(health, .reconnecting(attempt: 2))
    }

    func test_stop_whileAStreamWaits_reportsIdleAndOpensNothingMore() async throws {
        let (sut, updates, lines, backoff, _) = makeSUT(backoffsReturningAtOnce: 0)
        await startStreaming(sut, updates, lines, udids: ["A"])
        lines.finish(stream: 0)
        await assertEventually { backoff.recorded.count == 1 }

        await sut.stop()
        try await Task.sleep(for: .milliseconds(50))

        XCTAssertEqual(lines.opened.count, 1)
        let health = await sut.health
        XCTAssertEqual(health, .idle)
    }

    // MARK: - Helpers

    private func makeSUT(backoffsReturningAtOnce: Int = .max) -> (LogStreamSource, DeviceUpdatesStub, LogLinesStub, BackoffRecorder, ClockStub) {
        let updates = DeviceUpdatesStub()
        let lines = LogLinesStub()
        let backoff = BackoffRecorder(returningAtOnce: backoffsReturningAtOnce)
        let clock = ClockStub()
        let sut = makeLogStreamSource(updates: updates, lines: lines, backoff: backoff, clock: clock)
        trackForMemoryLeaks(sut)
        return (sut, updates, lines, backoff, clock)
    }

    private func startStreaming(_ sut: LogStreamSource, _ updates: DeviceUpdatesStub, _ lines: LogLinesStub, udids: [String]) async {
        await sut.start()
        updates.send(udids.map { makeDevice(udid: $0, state: "Booted") })
        await assertEventually { lines.opened.count == udids.count }
    }

    private func assertEventually(_ condition: @Sendable () -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
        let met = await eventually(condition)
        XCTAssertTrue(met, "condition not met within a second", file: file, line: line)
    }

    private func assertEventually(_ condition: () async -> Bool, file: StaticString = #filePath, line: UInt = #line) async {
        let deadline = ContinuousClock.now + .seconds(1)
        while await !condition(), ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(5))
        }
    }
}
