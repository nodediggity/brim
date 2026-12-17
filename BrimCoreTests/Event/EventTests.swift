import BrimCore
import XCTest

final class EventTests: XCTestCase {
    func test_typeAndIDs_comeFromEachKnownPayload() {
        let expected: [(payload: Event.Payload, type: String, sessionID: SessionID?, requestID: RequestID?)] = [
            (.sessionStarted(.init(session: "4242-1")), "session.started", "4242-1", nil),
            (.sessionEnded(.init(session: "4242-1")), "session.ended", "4242-1", nil),
            (.requestStarted(.init(session: "4242-1", request: "4242-1-3")), "request.started", "4242-1", "4242-1-3"),
            (.requestCompleted(.init(session: "4242-1", request: "4242-1-3")), "request.completed", "4242-1", "4242-1-3"),
            (.transcriptMeasured(.init(session: "4242-1", tokens: 1234, exactness: .counted)), "transcript.measured", "4242-1", nil),
            (.setupMeasured(.init(session: "4242-1", exactness: .counted)), "setup.measured", "4242-1", nil),
            (.contextExceeded(.init(session: "4242-1")), "context.exceeded", "4242-1", nil),
            (.contextExceeded(.init(tokenCount: 4102)), "context.exceeded", nil, nil),
            (.probeStatus(.init(state: .hooked)), "probe.status", nil, nil),
        ]

        for (payload, type, sessionID, requestID) in expected {
            let event = makeEvent(payload)
            XCTAssertEqual(event.type, type, "for \(payload)")
            XCTAssertEqual(event.sessionID, sessionID, "for \(payload)")
            XCTAssertEqual(payload.requestID, requestID, "for \(payload)")
        }
    }

    func test_typeAndIDs_ofAnUnknownPayload_areItsReceivedNameAndNone() {
        let event = makeEvent(.unknown(type: "session.paused"))

        XCTAssertEqual(event.type, "session.paused")
        XCTAssertNil(event.sessionID)
        XCTAssertNil(event.payload.requestID)
    }
}
