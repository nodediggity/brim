import XCTest
import BrimCore

@MainActor
final class LogStreamSourcePredicateTests: XCTestCase {
    func test_setPredicateOverride_whileRunning_restartsEveryStreamWithTheNewPredicate() async {
        let (sut, updates, lines, _) = makeSUT()
        await startStreaming(sut, updates, lines, udids: ["A", "B"])

        await sut.setPredicateOverride("category == \"x\"")

        await assertEventually { lines.opened.count == 4 && lines.ended == [0, 1] }
        XCTAssertEqual(lines.opened.suffix(2).map(\.udid).sorted(), ["A", "B"])
        XCTAssertEqual(lines.opened.suffix(2).map(\.predicate), ["category == \"x\"", "category == \"x\""])
    }

    func test_setPredicateOverride_startsAWaitingStreamAtOnceWithItsAttemptsFromOne() async {
        let (sut, updates, lines, backoff) = makeSUT(backoffsReturningAtOnce: 0)
        await startStreaming(sut, updates, lines, udids: ["A"])
        lines.finish(stream: 0)
        await assertEventually { backoff.recorded.count == 1 }

        await sut.setPredicateOverride("category == \"x\"")
        await assertEventually { lines.opened.count == 2 }
        let health = await sut.health
        XCTAssertEqual(health, .running)

        lines.finish(stream: 1)
        await assertEventually { backoff.recorded.count == 2 }
        XCTAssertEqual(backoff.recorded, [.seconds(1), .seconds(1)])
    }

    func test_setPredicateOverride_withThePredicateInEffect_changesNothing() async throws {
        let (sut, updates, lines, _) = makeSUT()
        await startStreaming(sut, updates, lines, udids: ["A"])

        await sut.setPredicateOverride(nil)
        await sut.setPredicateOverride("  ")
        await sut.setPredicateOverride(LogStreamCommand.defaultPredicate)
        try await Task.sleep(for: .milliseconds(50))

        XCTAssertEqual(lines.opened.count, 1)
        XCTAssertEqual(lines.ended, [])
    }

    func test_setPredicateOverride_whileIdle_isUsedOnStart() async {
        let (sut, updates, lines, _) = makeSUT()

        await sut.setPredicateOverride(" category == \"x\" ")
        let health = await sut.health
        XCTAssertEqual(health, .idle)
        await startStreaming(sut, updates, lines, udids: ["A"])

        XCTAssertEqual(lines.opened.map(\.predicate), ["category == \"x\""])
    }

    func test_setPredicateOverride_backToNone_usesTheDefault() async {
        let (sut, updates, lines, _) = makeSUT()
        await sut.setPredicateOverride("category == \"x\"")
        await startStreaming(sut, updates, lines, udids: ["A"])

        await sut.setPredicateOverride(nil)

        await assertEventually { lines.opened.count == 2 }
        XCTAssertEqual(lines.opened.last?.predicate, LogStreamCommand.defaultPredicate)
    }

    // MARK: - Helpers

    private func makeSUT(backoffsReturningAtOnce: Int = .max) -> (LogStreamSource, DeviceUpdatesStub, LogLinesStub, BackoffRecorder) {
        let updates = DeviceUpdatesStub()
        let lines = LogLinesStub()
        let backoff = BackoffRecorder(returningAtOnce: backoffsReturningAtOnce)
        let sut = makeLogStreamSource(updates: updates, lines: lines, backoff: backoff)
        trackForMemoryLeaks(sut)
        return (sut, updates, lines, backoff)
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
}
