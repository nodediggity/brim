import XCTest
import BrimCore

final class SessionAggregatorRelaunchTests: XCTestCase {
    func test_apply_newProcessOfTheSameAppOnTheSameSimulatorEndsTheOldProcessSessions() {
        let sut = makeSUT(applying: [
            makeEvent(requestStarted(oldSession), origin: oldProcess, timestamp: 10),
            makeEvent(requestStarted(newSession), origin: newProcess, timestamp: 20),
        ])

        let old = sut.session(oldSession)
        XCTAssertEqual(old?.endedAt, 20)
        XCTAssertEqual(old?.lastActivity, 10)
        XCTAssertEqual(old?.requests.map(\.isCompleted), [false])
        XCTAssertEqual(old?.isResponding, false)

        let new = sut.session(newSession)
        XCTAssertEqual(new?.hasEnded, false)
        XCTAssertEqual(new?.isResponding, true)
    }

    // MARK: - Helpers

    private let oldProcess = Event.Origin(udid: "SIM-A", pid: 1, bundleID: "com.example.App")
    private let newProcess = Event.Origin(udid: "SIM-A", pid: 2, bundleID: "com.example.App")
    private let oldSession = Session.Key(udid: "SIM-A", pid: 1, session: "1-1")
    private let newSession = Session.Key(udid: "SIM-A", pid: 2, session: "2-1")

    private func makeSUT(applying events: [Event]) -> SessionAggregator {
        var sut = SessionAggregator()
        for event in events {
            _ = sut.apply(event)
        }
        return sut
    }

    private func requestStarted(_ key: Session.Key) -> Event.Payload {
        .requestStarted(.init(session: key.session, request: RequestID(rawValue: "\(key.session.rawValue)-1")))
    }
}
