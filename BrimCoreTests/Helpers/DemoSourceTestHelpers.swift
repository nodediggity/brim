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
}

/// A demo `session.started` recorded at `timestamp`.
func started(_ session: SessionID, at timestamp: Double) -> Event {
    makeEvent(makeSessionStarted(session), source: .demo, timestamp: timestamp)
}
