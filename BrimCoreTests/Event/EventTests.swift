import XCTest
import BrimCore

final class EventTests: XCTestCase {
    func test_init_defaultsToTheCurrentVersion() {
        let event = makeEvent(.sessionEnded(.init(session: "4242-1")))

        XCTAssertEqual(Event.currentVersion, 1)
        XCTAssertEqual(event.version, Event.currentVersion)
    }

    func test_typeAndSessionID_comeFromEachKnownPayload() {
        let expected: [(payload: Event.Payload, type: String, sessionID: SessionID?)] = [
            (.sessionStarted(.init(session: "4242-1")), "session.started", "4242-1"),
            (.sessionEnded(.init(session: "4242-1")), "session.ended", "4242-1"),
            (.requestStarted(.init(session: "4242-1", request: "4242-1-3")), "request.started", "4242-1"),
            (.requestCompleted(.init(session: "4242-1", request: "4242-1-3")), "request.completed", "4242-1"),
            (.transcriptMeasured(.init(session: "4242-1", tokens: 1234, exactness: .counted)), "transcript.measured", "4242-1"),
            (.setupMeasured(.init(session: "4242-1", exactness: .counted)), "setup.measured", "4242-1"),
            (.contextExceeded(.init(session: "4242-1")), "context.exceeded", "4242-1"),
            (.contextExceeded(.init(tokenCount: 4102)), "context.exceeded", nil),
            (.probeStatus(.init(state: .hooked)), "probe.status", nil),
        ]

        for (payload, type, sessionID) in expected {
            let event = makeEvent(payload)
            XCTAssertEqual(event.type, type, "for \(payload)")
            XCTAssertEqual(event.sessionID, sessionID, "for \(payload)")
        }
    }

    func test_typeAndSessionID_ofAnUnknownPayload_areItsReceivedNameAndNone() {
        let event = makeEvent(.unknown(type: "session.paused"))

        XCTAssertEqual(event.type, "session.paused")
        XCTAssertNil(event.sessionID)
    }

    // MARK: - Helpers

    private func makeEvent(_ payload: Event.Payload) -> Event {
        Event(timestamp: 1_760_178_000_123, source: .probe, origin: .init(pid: 4242), payload: payload)
    }
}
