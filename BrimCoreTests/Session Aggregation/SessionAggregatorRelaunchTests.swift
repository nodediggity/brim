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

    func test_apply_newProcessEndsNothingOnAnotherSimulatorForAnotherAppOrWithoutABundleID() {
        let cases: [(label: String, origin: Event.Origin)] = [
            ("another simulator", Event.Origin(udid: "SIM-B", pid: 2, bundleID: "com.example.App")),
            ("the Mac", Event.Origin(pid: 2, bundleID: "com.example.App")),
            ("another app", Event.Origin(udid: "SIM-A", pid: 2, bundleID: "com.example.Other")),
            ("no bundle id", Event.Origin(udid: "SIM-A", pid: 2)),
        ]

        for (label, origin) in cases {
            let sut = makeSUT(applying: [
                makeEvent(requestStarted(oldSession), origin: oldProcess, timestamp: 10),
                makeEvent(requestStarted(Session.Key(processID: origin.processID, session: "2-1")), origin: origin, timestamp: 20),
            ])

            XCTAssertEqual(sut.session(oldSession)?.hasEnded, false, label)
        }
    }

    func test_apply_newProcessOfTheSameAppOnTheMacEndsNothing() {
        let firstMacProcess = Event.Origin(pid: 1, bundleID: "com.example.App")
        let secondMacProcess = Event.Origin(pid: 2, bundleID: "com.example.App")
        let firstMacSession = Session.Key(pid: 1, session: "1-1")

        let sut = makeSUT(applying: [
            makeEvent(requestStarted(firstMacSession), origin: firstMacProcess, timestamp: 10),
            makeEvent(requestStarted(Session.Key(pid: 2, session: "2-1")), origin: secondMacProcess, timestamp: 20),
        ])

        XCTAssertEqual(sut.session(firstMacSession)?.hasEnded, false)
    }

    func test_apply_runsTheRuleForEveryNewSessionButNotForLaterEventsOfOne() {
        let laterOldSession = Session.Key(udid: "SIM-A", pid: 1, session: "1-2")
        var sut = makeSUT(applying: [
            makeEvent(requestStarted(oldSession), origin: oldProcess, timestamp: 10),
            makeEvent(requestStarted(newSession), origin: newProcess, timestamp: 20),
            makeEvent(requestStarted(laterOldSession), origin: oldProcess, timestamp: 25),
            makeEvent(requestStarted(newSession), origin: newProcess, timestamp: 30),
        ])
        XCTAssertEqual(sut.session(oldSession)?.endedAt, 20)
        XCTAssertEqual(sut.session(laterOldSession)?.hasEnded, false)

        _ = sut.apply(makeEvent(requestStarted(Session.Key(udid: "SIM-A", pid: 2, session: "2-2")), origin: newProcess, timestamp: 40))

        XCTAssertEqual(sut.session(oldSession)?.endedAt, 20)
        XCTAssertEqual(sut.session(laterOldSession)?.endedAt, 40)
    }

    func test_apply_newSessionOfAReusedPIDEndsTheProcessItReplaced() {
        let reusedSession = Session.Key(udid: "SIM-A", pid: 1, session: "run-c")
        let sut = makeSUT(applying: [
            makeEvent(requestStarted(oldSession), origin: oldProcess, timestamp: 10),
            makeEvent(requestStarted(newSession), origin: newProcess, timestamp: 20),
            makeEvent(requestStarted(reusedSession), origin: oldProcess, timestamp: 30),
        ])

        XCTAssertEqual(sut.session(newSession)?.endedAt, 30)
        XCTAssertEqual(sut.session(reusedSession)?.hasEnded, false)
    }

    func test_apply_newProcessKeepsAnEarlierEndAndLeavesSessionsActiveAfterIt() {
        let laterOldSession = Session.Key(udid: "SIM-A", pid: 1, session: "1-2")
        let sut = makeSUT(applying: [
            makeEvent(requestStarted(oldSession), origin: oldProcess, timestamp: 10),
            makeEvent(.sessionEnded(.init(session: oldSession.session)), origin: oldProcess, timestamp: 15),
            makeEvent(requestStarted(laterOldSession), origin: oldProcess, timestamp: 30),
            makeEvent(requestStarted(newSession), origin: newProcess, timestamp: 20),
        ])

        XCTAssertEqual(sut.session(oldSession)?.endedAt, 15)
        XCTAssertEqual(sut.session(laterOldSession)?.hasEnded, false)
    }

    func test_apply_newProcessEndsAnOldSessionLastActiveAtTheSameTime() {
        let sut = makeSUT(applying: [
            makeEvent(requestStarted(oldSession), origin: oldProcess, timestamp: 20),
            makeEvent(requestStarted(newSession), origin: newProcess, timestamp: 20),
        ])

        XCTAssertEqual(sut.session(oldSession)?.endedAt, 20)
    }

    func test_apply_newProcessWhoseFirstEventNamesNoSessionStillEndsTheOldProcessSessions() {
        let sut = makeSUT(applying: [
            makeEvent(requestStarted(oldSession), origin: oldProcess, timestamp: 10),
            makeEvent(.contextExceeded(.init(tokenCount: 4200, contextSize: 4096)), origin: newProcess, timestamp: 20),
        ])

        XCTAssertEqual(sut.session(oldSession)?.endedAt, 20)
        XCTAssertEqual(sut.session(Session.Key(udid: "SIM-A", pid: 2, session: "2-implicit"))?.hasOverflowed, true)
    }

    func test_apply_newProcessNeverEndsASessionWithoutABundleID() {
        let sut = makeSUT(applying: [
            makeEvent(requestStarted(oldSession), origin: .init(udid: "SIM-A", pid: 1), timestamp: 10),
            makeEvent(requestStarted(newSession), origin: newProcess, timestamp: 20),
        ])

        XCTAssertEqual(sut.session(oldSession)?.hasEnded, false)
    }

    func test_apply_newProcessEndsASessionWhoseBundleIDArrivedOnALaterEvent() {
        let sut = makeSUT(applying: [
            makeEvent(requestStarted(oldSession), origin: .init(udid: "SIM-A", pid: 1), timestamp: 10),
            makeEvent(.transcriptMeasured(.init(session: oldSession.session, tokens: 100, exactness: .counted)), origin: oldProcess, timestamp: 15),
            makeEvent(requestStarted(newSession), origin: newProcess, timestamp: 20),
        ])

        XCTAssertEqual(sut.session(oldSession)?.endedAt, 20)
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
