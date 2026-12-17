import BrimCore
import Foundation
import XCTest

/// Stores keep each event as a line in this form, so a build that writes or reads it differently can't read what an
/// earlier build kept. Change the fixture only with a migration.
final class StoredFormatTests: XCTestCase {
    func test_eachStoredEvent_isWrittenAsTheFixturesLineByteForByte() throws {
        let lines = try storedLines()

        XCTAssertEqual(lines.count, storedEvents.count)
        for (event, line) in zip(storedEvents, lines) {
            XCTAssertEqual(String(decoding: try EventEncoder.encode(event), as: UTF8.self), line, "For \(event.type)")
        }
    }

    func test_eachFixtureLine_readsBackAsItsEvent() throws {
        for (event, line) in zip(storedEvents, try storedLines()) {
            XCTAssertEqual(try EventMapper.map(Data(line.utf8)), event, "For \(event.type)")
        }
    }

    // MARK: - Helpers

    private let storedEvents: [Event] = {
        let origin = Event.Origin(udid: "8A1F0C3E-0000-4000-8000-000000000001", pid: 4242, bundleID: "com.example.Sample", process: "SignalSample")
        let payloads: [(Event.SourceKind, Event.Payload)] = [
            (.probe, .sessionStarted(.init(session: "4242-1", model: "system", contextSize: 4096, toolCount: 1, instructionsTokens: 118))),
            (.log, .sessionEnded(.init(session: "4242-1"))),
            (.log, .requestStarted(.init(session: "4242-1", request: "4242-1-3"))),
            (
                .probe,
                .requestCompleted(
                    .init(
                        session: "4242-1", request: "4242-1-3", usage: .init(input: 812, cached: 512, output: 140, total: 952, exactness: .exact),
                        timing: .init(durationMs: 1830, ttftMs: 420), contextSize: 4096))
            ),
            (.probe, .transcriptMeasured(.init(session: "4242-1", tokens: 1234, entries: 7, exactness: .counted))),
            (
                .probe,
                .setupMeasured(
                    .init(session: "4242-1", instructions: 412, toolDefinitions: 286, toolCount: 1, outputFormat: 341, exactness: .counted))
            ),
            (.log, .contextExceeded(.init(session: "4242-1", tokenCount: 4102, contextSize: 4096))),
            (.probe, .probeStatus(.init(state: .hooked, detail: "symbol not found", runtime: "iOS 27.1", dropped: 2))),
        ]
        return payloads.enumerated().map { index, payload in
            Event(timestamp: 1_760_178_000_123 + Double(index), source: payload.0, origin: origin, payload: payload.1)
        }
    }()

    private func storedLines() throws -> [String] {
        String(decoding: try fixture("stored-events"), as: UTF8.self).split(separator: "\n").map(String.init)
    }
}
