import XCTest
import BrimCore

final class SessionAggregatorTests: XCTestCase {
    func test_apply_ignoresEventsThatTargetNoSession() {
        var sut = SessionAggregator()

        XCTAssertNil(sut.apply(makeEvent(.probeStatus(.init(state: .hooked)))))
        XCTAssertNil(sut.apply(makeEvent(.unknown(type: "session.paused"))))
    }

    func test_apply_sessionStarted_createsASessionWithItsMetadata() {
        var sut = SessionAggregator()
        let origin = Event.Origin(udid: "SIM-A", pid: 100, bundleID: "com.example.App", process: "App")
        let event = makeEvent(.sessionStarted(.init(session: "100-1", model: "system", contextSize: 4096, toolCount: 2, instructionsTokens: 120)), origin: origin)
        let key = Session.Key(udid: "SIM-A", pid: 100, session: "100-1")

        XCTAssertEqual(sut.apply(event), key)
        XCTAssertEqual(sut.session(key), Session(
            key: key,
            bundleID: "com.example.App",
            process: "App",
            sources: [.probe],
            model: "system",
            contextSize: 4096,
            toolCount: 2,
            instructionsTokens: 120,
            isImplicit: false,
            startedAt: event.timestamp,
            lastActivity: event.timestamp))
    }

    func test_apply_sessionStarted_keepsTheSameSessionIDUnderAnotherProcessApart() {
        var sut = SessionAggregator()
        let origins = [
            Event.Origin(udid: "SIM-A", pid: 100),
            Event.Origin(udid: "SIM-A", pid: 101),
            Event.Origin(udid: "SIM-B", pid: 100),
            Event.Origin(pid: 100),
        ]

        let keys = origins.enumerated().map { index, origin in
            sut.apply(makeEvent(.sessionStarted(.init(session: "100-1", model: "model-\(index)")), origin: origin))
        }

        XCTAssertEqual(keys, origins.map { Session.Key(udid: $0.udid, pid: $0.pid, session: "100-1") })
        XCTAssertEqual(keys.map { $0.flatMap(sut.session)?.model }, ["model-0", "model-1", "model-2", "model-3"])
    }
}
