import XCTest
import BrimCore

final class EventTests: XCTestCase {
    func test_init_defaultsToTheCurrentVersion() {
        let event = makeEvent(.sessionEnded(.init(session: "4242-1")))

        XCTAssertEqual(Event.currentVersion, 1)
        XCTAssertEqual(event.version, Event.currentVersion)
    }

    func test_type_isTheWireNameOfEachKnownPayload() {
        let expected: [(Event.Payload, String)] = [
            (.sessionStarted(.init(session: "s")), "session.started"),
            (.sessionEnded(.init(session: "s")), "session.ended"),
            (.requestStarted(.init(session: "s", request: "r")), "request.started"),
            (.requestCompleted(.init(session: "s", request: "r")), "request.completed"),
            (.transcriptMeasured(.init(session: "s", tokens: 1, exactness: .counted)), "transcript.measured"),
            (.setupMeasured(.init(session: "s", exactness: .counted)), "setup.measured"),
            (.contextExceeded(.init()), "context.exceeded"),
            (.probeStatus(.init(state: .loaded)), "probe.status"),
        ]

        for (payload, type) in expected {
            XCTAssertEqual(makeEvent(payload).type, type)
        }
    }

    func test_type_isTheReceivedNameOfAnUnknownPayload() {
        XCTAssertEqual(makeEvent(.unknown(type: "session.paused")).type, "session.paused")
    }

    func test_sessionID_isTheSessionOfEachSessionBearingPayload() {
        let payloads: [Event.Payload] = [
            .sessionStarted(.init(session: "4242-1")),
            .sessionEnded(.init(session: "4242-1")),
            .requestStarted(.init(session: "4242-1", request: "4242-1-3")),
            .requestCompleted(.init(session: "4242-1", request: "4242-1-3")),
            .transcriptMeasured(.init(session: "4242-1", tokens: 1234, exactness: .counted)),
            .setupMeasured(.init(session: "4242-1", exactness: .counted)),
            .contextExceeded(.init(session: "4242-1")),
        ]

        for payload in payloads {
            XCTAssertEqual(makeEvent(payload).sessionID, "4242-1", "for \(payload)")
        }
    }

    func test_sessionID_isNilForPayloadsWithoutASession() {
        XCTAssertNil(makeEvent(.contextExceeded(.init(tokenCount: 4102))).sessionID)
        XCTAssertNil(makeEvent(.probeStatus(.init(state: .hooked))).sessionID)
        XCTAssertNil(makeEvent(.unknown(type: "session.paused")).sessionID)
    }

    // MARK: - Helpers

    private func makeEvent(_ payload: Event.Payload) -> Event {
        Event(timestamp: 1_760_178_000_123, source: .probe, origin: .init(pid: 4242), payload: payload)
    }
}
