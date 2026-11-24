import XCTest
import BrimCore

@MainActor
final class LogStreamSourceContextSizeTests: XCTestCase {
    func test_aSizeSetBeforeStarting_reachesEveryStreamsParser() async {
        let (sut, updates, lines) = makeSUT()
        await sut.setHostContextSize(4096)
        await startStreaming(sut, updates, lines, udids: ["A", "B"])

        lines.send(instrumentLine("response_complete"), toStream: 0)
        lines.send(instrumentLine("response_complete"), toStream: 1)

        let completed = completedRequests(await collect(2, from: sut.events))
        XCTAssertEqual(completed.map(\.contextSize), [4096, 4096])
    }

    func test_aSizeSetWhileStreaming_isUsedFromTheNextLine() async {
        let (sut, updates, lines) = makeSUT()
        await startStreaming(sut, updates, lines, udids: ["A"])
        lines.send(instrumentLine("response_complete"), toStream: 0)
        let before = completedRequests(await collect(1, from: sut.events))

        await sut.setHostContextSize(4096)
        lines.send(instrumentLine("response_complete"), toStream: 0)
        let during = completedRequests(await collect(1, from: sut.events))

        await sut.setHostContextSize(nil)
        lines.send(instrumentLine("response_complete"), toStream: 0)
        let after = completedRequests(await collect(1, from: sut.events))

        XCTAssertEqual((before + during + after).map(\.contextSize), [nil, 4096, nil])
    }

    func test_aSize_reachesTheNextAttemptsParser() async {
        let (sut, updates, lines) = makeSUT()
        await startStreaming(sut, updates, lines, udids: ["A"])
        await sut.setHostContextSize(4096)

        lines.finish(stream: 0)
        await assertEventually { lines.opened.count == 2 }
        lines.send(instrumentLine("response_complete"), toStream: 1)

        let completed = completedRequests(await collect(1, from: sut.events))
        XCTAssertEqual(completed.map(\.contextSize), [4096])
    }

    // MARK: - Helpers

    private func makeSUT() -> (LogStreamSource, DeviceUpdatesStub, LogLinesStub) {
        let updates = DeviceUpdatesStub()
        let lines = LogLinesStub()
        let sut = makeLogStreamSource(updates: updates, lines: lines, backoff: BackoffRecorder(returningAtOnce: .max))
        trackForMemoryLeaks(sut)
        return (sut, updates, lines)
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
