import BrimCore
import Foundation
import XCTest

@MainActor
final class LiveModelLatencyTests: XCTestCase {
    func test_consume_recordsEachLiveEventsLatencyFromItsTimestamp() async {
        let (sut, _) = makeSUT()
        let source = EventSourceSpy(kind: .log)

        sut.consume(source)
        source.send(makeEvent(makeSessionStarted("s1"), source: .log, timestamp: nowMs - 120))

        await assertEventually { sut.latency.count == 1 }
        XCTAssertEqual(sut.latency.percentile(50), 120)
    }

    // MARK: - Helpers

    private let nowMs: Double = 1_800_000_000_000

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> (sut: LiveModel, time: TimeSpy) {
        let time = TimeSpy(now: Date(timeIntervalSince1970: nowMs / 1000))
        let sut = LiveModel(menuBar: MenuBarGlyphViewSpy(), now: { time.now() })
        trackForMemoryLeaks(sut, file: file, line: line)
        return (sut, time)
    }
}
