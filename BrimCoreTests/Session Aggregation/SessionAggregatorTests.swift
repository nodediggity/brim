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

    func test_apply_refreshesTheSessionFromEveryEventThatTargetsIt() {
        let payloads: [Event.Payload] = [
            .sessionStarted(.init(session: "100-1")),
            .sessionEnded(.init(session: "100-1")),
            .requestStarted(.init(session: "100-1", request: "100-1-1")),
            .requestCompleted(.init(session: "100-1", request: "100-1-1")),
            .transcriptMeasured(.init(session: "100-1", tokens: 1234, exactness: .counted)),
            .setupMeasured(.init(session: "100-1", exactness: .counted)),
            .contextExceeded(.init(session: "100-1")),
        ]

        for payload in payloads {
            var sut = SessionAggregator()
            let key = sut.apply(makeEvent(.sessionStarted(.init(session: "100-1")), origin: .init(pid: 100, bundleID: "com.example.Old", process: "Old"), timestamp: 10))

            XCTAssertEqual(sut.apply(makeEvent(payload, origin: .init(pid: 100, bundleID: "com.example.New", process: "New"), source: .log, timestamp: 20)), key, payload.type)

            let session = key.flatMap(sut.session)
            XCTAssertEqual(session?.bundleID, "com.example.New", payload.type)
            XCTAssertEqual(session?.process, "New", payload.type)
            XCTAssertEqual(session?.sources, [.probe, .log], payload.type)
            XCTAssertEqual(session?.lastActivity, 20, payload.type)
        }
    }

    func test_apply_keepsMetadataTheEventLacksAndNeverMovesLastActivityBack() {
        var sut = SessionAggregator()
        let key = sut.apply(makeEvent(.sessionStarted(.init(session: "100-1")), origin: .init(pid: 100, bundleID: "com.example.App", process: "App"), timestamp: 20))

        sut.apply(makeEvent(.sessionEnded(.init(session: "100-1")), origin: .init(pid: 100), timestamp: 10))

        let session = key.flatMap(sut.session)
        XCTAssertEqual(session?.bundleID, "com.example.App")
        XCTAssertEqual(session?.process, "App")
        XCTAssertEqual(session?.sources, [.probe])
        XCTAssertEqual(session?.lastActivity, 20)
    }

    func test_apply_createsAnImplicitSessionFromAnyOtherEventThatNamesOne() {
        let payloads: [Event.Payload] = [
            .sessionEnded(.init(session: "100-1")),
            .requestStarted(.init(session: "100-1", request: "100-1-1")),
            .requestCompleted(.init(session: "100-1", request: "100-1-1")),
            .transcriptMeasured(.init(session: "100-1", tokens: 1234, exactness: .counted)),
            .setupMeasured(.init(session: "100-1", exactness: .counted)),
            .contextExceeded(.init(session: "100-1")),
        ]
        let key = Session.Key(udid: "SIM-A", pid: 100, session: "100-1")

        for payload in payloads {
            var sut = SessionAggregator()

            XCTAssertEqual(sut.apply(makeEvent(payload, origin: .init(udid: "SIM-A", pid: 100, bundleID: "com.example.App", process: "App"), timestamp: 10)), key, payload.type)

            let session = sut.session(key)
            XCTAssertEqual(session?.isImplicit, true, payload.type)
            XCTAssertEqual(session?.startedAt, 10, payload.type)
            XCTAssertEqual(session?.lastActivity, 10, payload.type)
            XCTAssertEqual(session?.bundleID, "com.example.App", payload.type)
            XCTAssertEqual(session?.process, "App", payload.type)
            XCTAssertEqual(session?.sources, [.probe], payload.type)
        }
    }

    func test_apply_neverMovesAnImplicitStart() {
        var sut = SessionAggregator()
        let key = sut.apply(makeEvent(.requestStarted(.init(session: "100-1", request: "100-1-1")), origin: .init(pid: 100), timestamp: 20))

        sut.apply(makeEvent(.transcriptMeasured(.init(session: "100-1", tokens: 1234, exactness: .counted)), origin: .init(pid: 100), timestamp: 10))
        sut.apply(makeEvent(.sessionEnded(.init(session: "100-1")), origin: .init(pid: 100), timestamp: 30))

        XCTAssertEqual(key.flatMap(sut.session)?.startedAt, 20)
    }

    func test_apply_lateSessionStartedCompletesAnImplicitSessionAndMovesItsStartBack() {
        var sut = SessionAggregator()
        let key = sut.apply(makeEvent(.requestStarted(.init(session: "100-1", request: "100-1-1")), origin: .init(pid: 100), timestamp: 20))

        sut.apply(makeEvent(.sessionStarted(.init(session: "100-1", model: "system", contextSize: 4096, toolCount: 2, instructionsTokens: 120)), origin: .init(pid: 100), timestamp: 10))

        let session = key.flatMap(sut.session)
        XCTAssertEqual(session?.isImplicit, false)
        XCTAssertEqual(session?.startedAt, 10)
        XCTAssertEqual(session?.lastActivity, 20)
        XCTAssertEqual(session?.model, "system")
        XCTAssertEqual(session?.contextSize, 4096)
        XCTAssertEqual(session?.toolCount, 2)
        XCTAssertEqual(session?.instructionsTokens, 120)
    }

    func test_apply_lateSessionStartedKeepsAnEarlierStart() {
        var sut = SessionAggregator()
        let key = sut.apply(makeEvent(.requestStarted(.init(session: "100-1", request: "100-1-1")), origin: .init(pid: 100), timestamp: 10))

        sut.apply(makeEvent(.sessionStarted(.init(session: "100-1")), origin: .init(pid: 100), timestamp: 20))

        let session = key.flatMap(sut.session)
        XCTAssertEqual(session?.isImplicit, false)
        XCTAssertEqual(session?.startedAt, 10)
    }

    func test_apply_sessionStartedReplacesOnlyTheMetadataItHas() {
        var sut = SessionAggregator()
        let key = sut.apply(makeEvent(.sessionStarted(.init(session: "100-1", model: "system", contextSize: 4096, toolCount: 2, instructionsTokens: 120)), origin: .init(pid: 100), timestamp: 10))

        sut.apply(makeEvent(.sessionStarted(.init(session: "100-1", model: "custom")), origin: .init(pid: 100), timestamp: 20))
        sut.apply(makeEvent(.sessionStarted(.init(session: "100-1", contextSize: 8192)), origin: .init(pid: 100), timestamp: 30))

        let session = key.flatMap(sut.session)
        XCTAssertEqual(session?.model, "custom")
        XCTAssertEqual(session?.contextSize, 8192)
        XCTAssertEqual(session?.toolCount, 2)
        XCTAssertEqual(session?.instructionsTokens, 120)
    }

    func test_apply_sessionEndedEndsTheSession() {
        var sut = SessionAggregator()
        let key = sut.apply(makeEvent(.sessionStarted(.init(session: "100-1")), origin: .init(pid: 100), timestamp: 10))
        XCTAssertEqual(key.flatMap(sut.session)?.hasEnded, false)

        sut.apply(makeEvent(.sessionEnded(.init(session: "100-1")), origin: .init(pid: 100), timestamp: 20))

        let session = key.flatMap(sut.session)
        XCTAssertEqual(session?.endedAt, 20)
        XCTAssertEqual(session?.hasEnded, true)
    }

    func test_apply_sessionEndedKeepsTheLaterOfTwoEnds() {
        for (first, second) in [(20.0, 30.0), (30.0, 20.0)] {
            var sut = SessionAggregator()
            let key = sut.apply(makeEvent(.sessionEnded(.init(session: "100-1")), origin: .init(pid: 100), timestamp: first))

            sut.apply(makeEvent(.sessionEnded(.init(session: "100-1")), origin: .init(pid: 100), timestamp: second))

            XCTAssertEqual(key.flatMap(sut.session)?.endedAt, 30, "ends at \(first) then \(second)")
        }
    }

    func test_apply_keepsAnEndedSessionEndedWhileLaterEventsStillUpdateIt() {
        var sut = SessionAggregator()
        let key = sut.apply(makeEvent(.sessionEnded(.init(session: "100-1")), origin: .init(pid: 100), timestamp: 20))

        sut.apply(makeEvent(.sessionStarted(.init(session: "100-1", model: "system")), origin: .init(pid: 100), timestamp: 30))
        sut.apply(makeEvent(.requestStarted(.init(session: "100-1", request: "100-1-1")), origin: .init(pid: 100, process: "App"), timestamp: 40))

        let session = key.flatMap(sut.session)
        XCTAssertEqual(session?.endedAt, 20)
        XCTAssertEqual(session?.model, "system")
        XCTAssertEqual(session?.process, "App")
        XCTAssertEqual(session?.lastActivity, 40)
    }

    func test_apply_setupMeasuredReplacesEachPartItHas() {
        var sut = SessionAggregator()
        let key = sut.apply(makeEvent(.sessionStarted(.init(session: "100-1")), origin: .init(pid: 100), timestamp: 10))
        XCTAssertEqual(key.flatMap(sut.session)?.setupMeasured, false)

        sut.apply(makeEvent(.setupMeasured(.init(session: "100-1", instructions: 412, toolDefinitions: 300, toolCount: 3, outputFormat: 50, exactness: .counted)), origin: .init(pid: 100), timestamp: 20))
        sut.apply(makeEvent(.setupMeasured(.init(session: "100-1", toolDefinitions: 320, exactness: .counted)), origin: .init(pid: 100), timestamp: 30))

        let session = key.flatMap(sut.session)
        XCTAssertEqual(session?.instructionsTokens, 412)
        XCTAssertEqual(session?.toolDefinitionsTokens, 320)
        XCTAssertEqual(session?.toolCount, 3)
        XCTAssertEqual(session?.outputFormatTokens, 50)
        XCTAssertEqual(session?.setupMeasured, true)
    }

    func test_apply_setupMeasuredWithNoPartsStillMarksTheSetupMeasured() {
        var sut = SessionAggregator()

        let key = sut.apply(makeEvent(.setupMeasured(.init(session: "100-1", exactness: .counted)), origin: .init(pid: 100), timestamp: 10))

        XCTAssertEqual(key.flatMap(sut.session)?.setupMeasured, true)
    }

    func test_apply_takesToolCountAndInstructionsFromWhicheverEventArrivedLastWithAValue() {
        var sut = SessionAggregator()
        let key = sut.apply(makeEvent(.sessionStarted(.init(session: "100-1", toolCount: 2, instructionsTokens: 120)), origin: .init(pid: 100), timestamp: 30))

        sut.apply(makeEvent(.setupMeasured(.init(session: "100-1", instructions: 412, toolCount: 3, exactness: .counted)), origin: .init(pid: 100), timestamp: 20))
        XCTAssertEqual(key.flatMap(sut.session)?.toolCount, 3)
        XCTAssertEqual(key.flatMap(sut.session)?.instructionsTokens, 412)

        sut.apply(makeEvent(.sessionStarted(.init(session: "100-1", toolCount: 5)), origin: .init(pid: 100), timestamp: 10))
        XCTAssertEqual(key.flatMap(sut.session)?.toolCount, 5)
        XCTAssertEqual(key.flatMap(sut.session)?.instructionsTokens, 412)
    }
}
