import XCTest
import BrimCore

final class SessionAggregatorReconciliationTests: XCTestCase {
    func test_apply_linksTheLogSessionToTheProbeSessionHoldingTheSameRequestAndKeepsTheProbes() {
        var sut = makeAggregator(applying: [
            makeEvent(requestStarted(probeSession, "7-1-1"), origin: process, source: .probe, timestamp: 1000),
        ])

        let changed = sut.apply(makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1010))

        XCTAssertEqual(changed, probeKey)
        XCTAssertEqual(sut.session(probeKey)?.key, probeKey)
        XCTAssertEqual(sut.session(logKey)?.key, probeKey)
    }

    func test_apply_keepsTheProbeSessionWhenTheLogSessionArrivedFirst() {
        var sut = makeAggregator(applying: [
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1010),
        ])

        let changed = sut.apply(makeEvent(requestStarted(probeSession, "7-1-1"), origin: process, source: .probe, timestamp: 1000))

        XCTAssertEqual(changed, probeKey)
        XCTAssertEqual(sut.session(logKey)?.key, probeKey)
    }

    func test_apply_sendsLaterRequestsOfEitherSourceToTheMatchingRequestOfTheKeptSession() {
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(probeSession, "7-1-1"), origin: process, source: .probe, timestamp: 1000),
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1010),
            makeEvent(requestCompleted(probeSession, "7-1-1", total: 100), origin: process, source: .probe, timestamp: 2000),
            makeEvent(requestCompleted(logSession, "LOG-R1", total: 100), origin: process, source: .log, timestamp: 2001),
            makeEvent(requestStarted(logSession, "LOG-R2"), origin: process, source: .log, timestamp: 5000),
            makeEvent(requestStarted(probeSession, "7-1-2"), origin: process, source: .probe, timestamp: 5004),
            makeEvent(requestCompleted(probeSession, "7-1-2", total: 180), origin: process, source: .probe, timestamp: 9000),
        ])

        let session = sut.session(logKey)
        XCTAssertEqual(session?.key, probeKey)
        XCTAssertEqual(session?.requests.map(\.sources), [[.log, .probe], [.log, .probe]])
        XCTAssertEqual(session?.requests.map(\.completedAt), [2000, 9000])
        XCTAssertEqual(session?.requests.map(\.startedAt), [1000, 5000])
    }

    func test_apply_neverLinksSessionsOfAnotherProcess() {
        let otherProcess = Event.Origin(udid: "SIM-A", pid: 8, bundleID: "com.example.App")
        let otherLogKey = Session.Key(processID: otherProcess.processID, session: logSession)
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(probeSession, "7-1-1"), origin: process, source: .probe, timestamp: 1000),
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: otherProcess, source: .log, timestamp: 1010),
        ])

        assertSeparate([probeKey, otherLogKey], in: sut)
    }

    func test_apply_neverLinksRequestsStartingMoreThanTheWindowApart() {
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(probeSession, "7-1-1"), origin: process, source: .probe, timestamp: 1000),
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1301),
        ])

        assertSeparate([probeKey, logKey], in: sut)
    }

    func test_apply_neverLinksRequestsWithDifferentTotals() {
        let sut = makeAggregator(applying: [
            makeEvent(requestCompleted(probeSession, "7-1-1", total: 128), origin: process, source: .probe, timestamp: 2000),
            makeEvent(requestCompleted(logSession, "LOG-R1", total: 300), origin: process, source: .log, timestamp: 2002),
        ])

        assertSeparate([probeKey, logKey], in: sut)
    }

    func test_apply_neverLinksSessionsWhoseSourcesOverlap() {
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1010),
            makeEvent(.contextExceeded(.init(tokenCount: 4200)), origin: process, source: .probe, timestamp: 1020),
            makeEvent(requestStarted(probeSession, "7-1-1"), origin: process, source: .probe, timestamp: 1000),
        ])

        assertSeparate([probeKey, logKey], in: sut)
    }

    func test_apply_leavesSessionsApartWhenTwoSessionsHoldTheSameRequest() {
        let secondProbeKey = Session.Key(processID: process.processID, session: "7-2")
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(probeSession, "7-1-1"), origin: process, source: .probe, timestamp: 1000),
            makeEvent(requestStarted(secondProbeKey.session, "7-2-1"), origin: process, source: .probe, timestamp: 1010),
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1005),
        ])

        assertSeparate([probeKey, secondProbeKey, logKey], in: sut)
    }

    func test_apply_leavesSessionsApartWhenTheRequestMatchesTwoRequestsOfTheOtherSession() {
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(probeSession, "7-1-1"), origin: process, source: .probe, timestamp: 1000),
            makeEvent(requestStarted(probeSession, "7-1-2"), origin: process, source: .probe, timestamp: 1200),
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1010),
        ])

        assertSeparate([probeKey, logKey], in: sut)
    }

    func test_apply_addsALinkedSourcesRequestOnItsOwnWhenItMatchesTwoRequestsOfTheSession() {
        let sut = makeAggregator(applying: linkingRequests + [
            makeEvent(requestStarted(probeSession, "7-1-2"), origin: process, source: .probe, timestamp: 5000),
            makeEvent(requestStarted(probeSession, "7-1-3"), origin: process, source: .probe, timestamp: 5200),
            makeEvent(requestStarted(logSession, "LOG-R2"), origin: process, source: .log, timestamp: 5010),
        ])

        XCTAssertEqual(sut.session(probeKey)?.requests.map(\.id), ["7-1-1", "7-1-2", "LOG-R2", "7-1-3"])
    }

    func test_apply_keepsTheProbeSessionOverOneThatIsNotImplicitAndStartedEarlier() {
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(probeSession, "7-1-1"), origin: process, source: .probe, timestamp: 1000),
            makeEvent(.sessionStarted(.init(session: logSession)), origin: process, source: .log, timestamp: 900),
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1010),
        ])

        XCTAssertEqual(sut.session(logKey)?.key, probeKey)
    }

    func test_apply_withoutAProbeKeepsTheSessionThatIsNotImplicitOverOneThatStartedEarlier() {
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1000),
            makeEvent(.sessionStarted(.init(session: traceSession)), origin: process, source: .trace, timestamp: 1005),
            makeEvent(requestStarted(traceSession, "TRACE-R1"), origin: process, source: .trace, timestamp: 1010),
        ])
        XCTAssertEqual(sut.session(logKey)?.key, traceKey)

        let reversed = makeAggregator(applying: [
            makeEvent(.sessionStarted(.init(session: traceSession)), origin: process, source: .trace, timestamp: 1005),
            makeEvent(requestStarted(traceSession, "TRACE-R1"), origin: process, source: .trace, timestamp: 1010),
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1000),
        ])
        XCTAssertEqual(reversed.session(logKey)?.key, traceKey)
    }

    func test_apply_amongImplicitSessionsWithoutAProbeKeepsTheOneThatStartedEarlier() {
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(traceSession, "TRACE-R1"), origin: process, source: .trace, timestamp: 1000),
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1010),
        ])

        XCTAssertEqual(sut.session(logKey)?.key, traceKey)
    }

    func test_apply_amongImplicitSessionsStartedTogetherWithoutAProbeKeepsTheOneWhoseKeySortsFirst() {
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1000),
            makeEvent(requestStarted(traceSession, "TRACE-R1"), origin: process, source: .trace, timestamp: 1000),
        ])

        XCTAssertLessThan(logKey.description, traceKey.description)
        XCTAssertEqual(sut.session(traceKey)?.key, logKey)
    }

    func test_apply_foldFillsWhatTheKeptSessionLacksFromTheMergedOne() {
        let probeProcess = Event.Origin(udid: "SIM-A", pid: 7, process: "ProbeApp")
        let logProcess = Event.Origin(udid: "SIM-A", pid: 7, bundleID: "com.example.App", process: "LogApp")
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(probeSession, "7-1-1"), origin: probeProcess, source: .probe, timestamp: 1000),
            makeEvent(.sessionStarted(.init(session: logSession, model: "system", contextSize: 4096, toolCount: 3, instructionsTokens: 67)), origin: logProcess, source: .log, timestamp: 800),
            makeEvent(.setupMeasured(.init(session: logSession, toolDefinitions: 286, outputFormat: 50, exactness: .counted)), origin: logProcess, source: .log, timestamp: 810),
            makeEvent(.sessionEnded(.init(session: logSession)), origin: logProcess, source: .log, timestamp: 1005),
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: logProcess, source: .log, timestamp: 1010),
        ])

        let session = sut.session(probeKey)
        XCTAssertEqual(sut.session(logKey)?.key, probeKey)
        XCTAssertEqual(session?.process, "ProbeApp")
        XCTAssertEqual(session?.bundleID, "com.example.App")
        XCTAssertEqual(session?.sources, [.log, .probe])
        XCTAssertEqual(session?.startedAt, 800)
        XCTAssertEqual(session?.lastActivity, 1010)
        XCTAssertEqual(session?.isImplicit, true)
        XCTAssertEqual(session?.model, "system")
        XCTAssertEqual(session?.contextSize, 4096)
        XCTAssertEqual(session?.toolCount, 3)
        XCTAssertEqual(session?.instructionsTokens, 67)
        XCTAssertEqual(session?.toolDefinitionsTokens, 286)
        XCTAssertEqual(session?.outputFormatTokens, 50)
        XCTAssertEqual(session?.setupMeasured, true)
        XCTAssertEqual(session?.endedAt, 1005)
    }

    func test_apply_foldKeepsWhatTheKeptSessionHas() {
        let sut = makeAggregator(applying: [
            makeEvent(.sessionStarted(.init(session: probeSession, model: "probe", contextSize: 4096, toolCount: 2, instructionsTokens: 100)), origin: process, source: .probe, timestamp: 900),
            makeEvent(.setupMeasured(.init(session: probeSession, toolDefinitions: 10, outputFormat: 5, exactness: .counted)), origin: process, source: .probe, timestamp: 905),
            makeEvent(.sessionEnded(.init(session: probeSession)), origin: process, source: .probe, timestamp: 1500),
            makeEvent(requestStarted(probeSession, "7-1-1"), origin: process, source: .probe, timestamp: 1000),
            makeEvent(.sessionStarted(.init(session: logSession, model: "log", contextSize: 8192, toolCount: 3, instructionsTokens: 67)), origin: process, source: .log, timestamp: 950),
            makeEvent(.setupMeasured(.init(session: logSession, toolDefinitions: 286, outputFormat: 50, exactness: .counted)), origin: process, source: .log, timestamp: 960),
            makeEvent(.sessionEnded(.init(session: logSession)), origin: process, source: .log, timestamp: 1400),
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1010),
        ])

        let session = sut.session(logKey)
        XCTAssertEqual(session?.key, probeKey)
        XCTAssertEqual(session?.startedAt, 900)
        XCTAssertEqual(session?.lastActivity, 1500)
        XCTAssertEqual(session?.isImplicit, false)
        XCTAssertEqual(session?.model, "probe")
        XCTAssertEqual(session?.contextSize, 4096)
        XCTAssertEqual(session?.toolCount, 2)
        XCTAssertEqual(session?.instructionsTokens, 100)
        XCTAssertEqual(session?.toolDefinitionsTokens, 10)
        XCTAssertEqual(session?.outputFormatTokens, 5)
        XCTAssertEqual(session?.endedAt, 1500)
    }

    func test_apply_foldTakesTheMergedOverflowOnlyForItsTokenCountAndFillsTheContextSize() {
        let withoutCount = makeAggregator(applying: [
            makeEvent(.contextExceeded(.init(session: probeSession, contextSize: 4096)), origin: process, source: .probe, timestamp: 1001),
            makeEvent(.contextExceeded(.init(session: logSession, tokenCount: 4102)), origin: process, source: .log, timestamp: 990),
        ] + linkingRequests)
        XCTAssertEqual(withoutCount.session(probeKey)?.overflow, Session.Overflow(tokenCount: 4102, contextSize: 4096, timestamp: 990))

        let withCount = makeAggregator(applying: [
            makeEvent(.contextExceeded(.init(session: probeSession, tokenCount: 4099)), origin: process, source: .probe, timestamp: 990),
            makeEvent(.contextExceeded(.init(session: logSession, tokenCount: 4102, contextSize: 4096)), origin: process, source: .log, timestamp: 1001),
        ] + linkingRequests)
        XCTAssertEqual(withCount.session(probeKey)?.overflow, Session.Overflow(tokenCount: 4099, contextSize: 4096, timestamp: 990))

        let neitherCount = makeAggregator(applying: [
            makeEvent(.contextExceeded(.init(session: probeSession, contextSize: 4096)), origin: process, source: .probe, timestamp: 1001),
            makeEvent(.contextExceeded(.init(session: logSession)), origin: process, source: .log, timestamp: 990),
        ] + linkingRequests)
        XCTAssertEqual(neitherCount.session(probeKey)?.overflow, Session.Overflow(contextSize: 4096, timestamp: 1001))

        let onlyMerged = makeAggregator(applying: [
            makeEvent(.contextExceeded(.init(session: logSession, contextSize: 4096)), origin: process, source: .log, timestamp: 990),
        ] + linkingRequests)
        XCTAssertEqual(onlyMerged.session(probeKey)?.overflow, Session.Overflow(contextSize: 4096, timestamp: 990))
    }

    func test_apply_foldOffersTheMergedContextWhichWinsWhenNewerOrAsNew() {
        let cases: [(probeAt: Double, logAt: Double, expected: Int)] = [
            (probeAt: 990, logAt: 995, expected: 600),
            (probeAt: 995, logAt: 995, expected: 600),
            (probeAt: 995, logAt: 990, expected: 500),
        ]

        for (probeAt, logAt, expected) in cases {
            let sut = makeAggregator(applying: [
                makeEvent(.transcriptMeasured(.init(session: probeSession, tokens: 500, exactness: .counted)), origin: process, source: .probe, timestamp: probeAt),
                makeEvent(.transcriptMeasured(.init(session: logSession, tokens: 600, exactness: .counted)), origin: process, source: .log, timestamp: logAt),
            ] + linkingRequests)

            XCTAssertEqual(sut.session(probeKey)?.contextTokens, expected, "probe at \(probeAt), log at \(logAt)")
        }
    }

    func test_apply_unattributedOverflowAfterAFoldCountsTheMergedSessionsLaterActivity() {
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(probeSession, "7-1-1"), origin: process, source: .probe, timestamp: 1000),
            makeEvent(transcriptMeasured(otherProbeSession), origin: process, source: .probe, timestamp: 2000),
            makeEvent(transcriptMeasured(logSession), origin: process, source: .log, timestamp: 2000),
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1010),
            makeEvent(.contextExceeded(.init(tokenCount: 4200)), origin: process, source: .probe, timestamp: 2100),
        ])

        XCTAssertEqual(sut.session(probeKey)?.hasOverflowed, true)
        XCTAssertEqual(sut.session(otherProbeKey)?.hasOverflowed, false)
    }

    func test_apply_unattributedOverflowAfterAFoldIgnoresTheMergedSessionsEarlierActivity() {
        let sut = makeAggregator(applying: [
            makeEvent(transcriptMeasured(probeSession), origin: process, source: .probe, timestamp: 2000),
            makeEvent(requestStarted(probeSession, "7-1-1"), origin: process, source: .probe, timestamp: 1000),
            makeEvent(transcriptMeasured(otherProbeSession), origin: process, source: .probe, timestamp: 2000),
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1010),
            makeEvent(.contextExceeded(.init(tokenCount: 4200)), origin: process, source: .probe, timestamp: 2100),
        ])

        XCTAssertEqual(sut.session(probeKey)?.hasOverflowed, false)
        XCTAssertEqual(sut.session(otherProbeKey)?.hasOverflowed, true)
    }

    func test_apply_foldMovesTheMergedSessionsRequestsIntoTheKeptOne() {
        var sut = makeAggregator(applying: [
            makeEvent(requestStarted(probeSession, "7-1-1"), origin: process, source: .probe, timestamp: 1000),
            makeEvent(requestStarted(logSession, "LOG-R0"), origin: process, source: .log, timestamp: 500),
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1010),
        ])
        XCTAssertEqual(sut.session(probeKey)?.requests.map(\.id), ["LOG-R0", "7-1-1"])
        XCTAssertEqual(sut.session(probeKey)?.requests.map(\.sources), [[.log], [.log, .probe]])

        _ = sut.apply(makeEvent(requestCompleted(logSession, "LOG-R1", total: 100), origin: process, source: .log, timestamp: 9000))

        XCTAssertEqual(sut.session(probeKey)?.requests.map(\.completedAt), [nil, 9000])
    }

    func test_apply_foldOfAFoldedSessionKeepsEveryKeyAndAliasPointingAtTheKeptSession() {
        var sut = makeAggregator(applying: [
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1000),
            makeEvent(requestStarted(traceSession, "TRACE-R1"), origin: process, source: .trace, timestamp: 1005),
        ])
        XCTAssertEqual(sut.session(traceKey)?.key, logKey)

        _ = sut.apply(makeEvent(requestStarted(probeSession, "7-1-1"), origin: process, source: .probe, timestamp: 1002))
        _ = sut.apply(makeEvent(requestCompleted(traceSession, "TRACE-R1", total: 100), origin: process, source: .trace, timestamp: 9000))

        let session = sut.session(traceKey)
        XCTAssertEqual(session?.key, probeKey)
        XCTAssertEqual(session?.requests.map(\.completedAt), [9000])
        XCTAssertEqual(session?.requests.map(\.sources), [[.log, .probe, .trace]])
        XCTAssertEqual(sut.mergedKeys(into: probeKey), [logKey, traceKey])
        XCTAssertEqual(sut.mergedKeys(into: logKey), [logKey, traceKey])
    }

    func test_apply_storesEachRequestUnderTheKeptSessionsOwnIdInEitherArrivalOrder() {
        let probeEvents = [
            makeEvent(requestStarted(probeSession, "7-1-1"), origin: process, source: .probe, timestamp: 1000),
            makeEvent(requestCompleted(probeSession, "7-1-1", total: 100), origin: process, source: .probe, timestamp: 2000),
            makeEvent(requestStarted(probeSession, "7-1-2"), origin: process, source: .probe, timestamp: 5004),
        ]
        let logEvents = [
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1010),
            makeEvent(requestCompleted(logSession, "LOG-R1", total: 100), origin: process, source: .log, timestamp: 2001),
            makeEvent(requestStarted(logSession, "LOG-R2"), origin: process, source: .log, timestamp: 5000),
        ]
        let interleaved = [probeEvents[0], logEvents[0], probeEvents[1], logEvents[1], logEvents[2], probeEvents[2]]

        for (label, events) in [("interleaved", interleaved), ("probe first", probeEvents + logEvents), ("log first", logEvents + probeEvents)] {
            let session = makeAggregator(applying: events).session(probeKey)

            XCTAssertEqual(session?.requests.map(\.id), ["7-1-1", "7-1-2"], label)
            XCTAssertEqual(session?.requestAliases, ["LOG-R1": "7-1-1", "LOG-R2": "7-1-2"], label)
        }
    }

    func test_apply_renamingAStoredRequestRepointsTheAliasesOfItsOldId() {
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1000),
            makeEvent(requestStarted(traceSession, "TRACE-R1"), origin: process, source: .trace, timestamp: 1005),
            makeEvent(requestStarted(logSession, "LOG-R2"), origin: process, source: .log, timestamp: 5000),
            makeEvent(requestStarted(traceSession, "TRACE-R2"), origin: process, source: .trace, timestamp: 5003),
            makeEvent(requestStarted(probeSession, "7-1-1"), origin: process, source: .probe, timestamp: 1002),
            makeEvent(requestStarted(probeSession, "7-1-2"), origin: process, source: .probe, timestamp: 5004),
        ])

        let session = sut.session(probeKey)
        XCTAssertEqual(session?.requests.map(\.id), ["7-1-1", "7-1-2"])
        XCTAssertEqual(session?.requestAliases, ["LOG-R1": "7-1-1", "TRACE-R1": "7-1-1", "LOG-R2": "7-1-2", "TRACE-R2": "7-1-2"])
    }

    // MARK: - Helpers

    private let otherProbeSession: SessionID = "7-2"
    private var otherProbeKey: Session.Key { Session.Key(processID: process.processID, session: otherProbeSession) }

    private func transcriptMeasured(_ session: SessionID) -> Event.Payload {
        .transcriptMeasured(.init(session: session, tokens: 100, exactness: .counted))
    }

    private var linkingRequests: [Event] {
        [
            makeEvent(requestStarted(probeSession, "7-1-1"), origin: process, source: .probe, timestamp: 1000),
            makeEvent(requestStarted(logSession, "LOG-R1"), origin: process, source: .log, timestamp: 1010),
        ]
    }

    private func assertSeparate(_ keys: [Session.Key], in sut: SessionAggregator, file: StaticString = #filePath, line: UInt = #line) {
        for key in keys {
            XCTAssertEqual(sut.session(key)?.key, key, "\(key)", file: file, line: line)
        }
    }

    private let process = Event.Origin(udid: "SIM-A", pid: 7, bundleID: "com.example.App")
    private let probeSession: SessionID = "7-1"
    private let logSession: SessionID = "LOG-S1"
    private var probeKey: Session.Key { Session.Key(processID: process.processID, session: probeSession) }
    private var logKey: Session.Key { Session.Key(processID: process.processID, session: logSession) }
    private let traceSession: SessionID = "TRACE-S1"
    private var traceKey: Session.Key { Session.Key(processID: process.processID, session: traceSession) }

    private func requestStarted(_ session: SessionID, _ request: RequestID) -> Event.Payload {
        .requestStarted(.init(session: session, request: request))
    }

    private func requestCompleted(_ session: SessionID, _ request: RequestID, total: Int) -> Event.Payload {
        .requestCompleted(.init(session: session, request: request, usage: .init(total: total, exactness: .exact)))
    }
}
