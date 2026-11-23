import XCTest
import BrimCore

extension XCTestCase {
    /// A temporary NDJSON file of the events, removed when the test ends.
    func makeReplayFile(_ events: [Event]) throws -> URL {
        try makeReplayFile(EventEncoder.encode(events))
    }

    /// A temporary file of the bytes, removed when the test ends.
    func makeReplayFile(_ data: Data) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("demo-\(UUID().uuidString).ndjson")
        try data.write(to: url)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url
    }

    /// A demo source replaying `url` on a `TimeSpy`, or on its own `sleep` when given one, tracked for leaks.
    @MainActor
    func makeDemoSource(url: URL, speed: Double = 1, oversleep: Duration = .zero, sleep: (@Sendable (Duration) async throws -> Void)? = nil, file: StaticString = #filePath, line: UInt = #line) -> (source: DemoSource, time: TimeSpy) {
        let time = TimeSpy(oversleep: oversleep)
        let source = DemoSource(url: url, speed: speed, now: time.now, sleep: sleep ?? time.sleep)
        trackForMemoryLeaks(source, file: file, line: line)
        return (source, time)
    }
}

/// A demo `session.started` recorded at `timestamp`.
func started(_ session: SessionID, at timestamp: Double) -> Event {
    makeEvent(makeSessionStarted(session), source: .demo, timestamp: timestamp)
}
