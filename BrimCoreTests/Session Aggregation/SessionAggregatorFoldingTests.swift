import BrimCore
import XCTest

final class SessionAggregatorFoldingTests: XCTestCase {
    func test_apply_linksTheLogSessionToTheProbeSessionHoldingTheSameRequestAndKeepsTheProbes() {
        var sut = makeAggregator(applying: [
            probe(makeRequestStarted(probeSession, "7-1-1"), at: 1000)
        ])

        let changed = sut.apply(log(makeRequestStarted(logSession, "LOG-R1"), at: 1010))

        XCTAssertEqual(changed, probeKey)
        XCTAssertEqual(sut.session(probeKey)?.key, probeKey)
        XCTAssertEqual(sut.session(logKey)?.key, probeKey)
    }

    func test_apply_marksARequestFailedWhenEitherSourceSaysSo() {
        for (first, second) in [(false, true), (true, false)] {
            let sut = makeAggregator(applying: [
                probe(makeRequestStarted(probeSession, "7-1-1"), at: 1000),
                log(makeRequestStarted(logSession, "LOG-R1"), at: 1010),
                probe(makeRequestCompleted(probeSession, "7-1-1", failed: first), at: 2000),
                log(makeRequestCompleted(logSession, "LOG-R1", failed: second), at: 2001),
            ])

            XCTAssertEqual(sut.session(probeKey)?.requests.map(\.failed), [true])
        }
        let succeeded = makeAggregator(applying: [probe(makeRequestCompleted(probeSession, "7-1-1", usage: total(100)), at: 2000)])
        XCTAssertEqual(succeeded.session(probeKey)?.requests.map(\.failed), [false])
    }

    func test_apply_keepsTheProbeSessionWhenTheLogSessionArrivedFirst() {
        var sut = makeAggregator(applying: [
            log(makeRequestStarted(logSession, "LOG-R1"), at: 1010)
        ])

        let changed = sut.apply(probe(makeRequestStarted(probeSession, "7-1-1"), at: 1000))

        XCTAssertEqual(changed, probeKey)
        XCTAssertEqual(sut.session(logKey)?.key, probeKey)
    }

    func test_apply_sendsLaterRequestsOfEitherSourceToTheMatchingRequestOfTheKeptSession() {
        let sut = makeAggregator(applying: [
            probe(makeRequestStarted(probeSession, "7-1-1"), at: 1000),
            log(makeRequestStarted(logSession, "LOG-R1"), at: 1010),
            probe(makeRequestCompleted(probeSession, "7-1-1", usage: total(100)), at: 2000),
            log(makeRequestCompleted(logSession, "LOG-R1", usage: total(100)), at: 2001),
            log(makeRequestStarted(logSession, "LOG-R2"), at: 5000),
            probe(makeRequestStarted(probeSession, "7-1-2"), at: 5004),
            probe(makeRequestCompleted(probeSession, "7-1-2", usage: total(180)), at: 9000),
        ])

        let session = sut.session(logKey)
        XCTAssertEqual(session?.key, probeKey)
        XCTAssertEqual(session?.requests.map(\.sources), [[.log, .probe], [.log, .probe]])
        XCTAssertEqual(session?.requests.map(\.completedAt), [2001, 9000])
        XCTAssertEqual(session?.requests.map(\.startedAt), [1000, 5000])
    }

    func test_apply_foldOffersTheCopysRequestMeasurementThroughTheKeptRequest() {
        let sut = makeAggregator(applying: [
            log(makeRequestStarted(logSession, "LOG-R1"), at: 1010),
            log(makeRequestCompleted(logSession, "LOG-R1", usage: total(481)), at: 2000),
            probe(makeRequestStarted(probeSession, "7-1-1"), at: 1000),
        ])

        XCTAssertEqual(
            sut.session(probeKey)?.contextMeasurement,
            Session.ContextMeasurement(tokens: 481, exactness: .exact, basis: .request("7-1-1"), timestamp: 2000))
    }

    func test_apply_foldOffersTheCopysRequestMeasurementAsOfTheKeptRequestsLatestCompletion() {
        let sut = makeAggregator(applying: [
            log(makeRequestStarted(logSession, "LOG-R1"), at: 1010),
            log(makeRequestCompleted(logSession, "LOG-R1", usage: total(481)), at: 2000),
            probe(makeRequestCompleted(probeSession, "7-1-1", timing: .init(durationMs: 1005)), at: 2005),
        ])

        XCTAssertEqual(
            sut.session(probeKey)?.contextMeasurement,
            Session.ContextMeasurement(tokens: 481, exactness: .exact, basis: .request("7-1-1"), timestamp: 2005))
    }

    func test_apply_neverLinksSessionsOfAnotherProcess() {
        let otherProcess = Event.Origin(udid: "SIM-A", pid: 8, bundleID: "com.example.App")
        let otherLogKey = Session.Key(processID: otherProcess.processID, session: logSession)
        let sut = makeAggregator(applying: [
            probe(makeRequestStarted(probeSession, "7-1-1"), at: 1000),
            makeEvent(makeRequestStarted(logSession, "LOG-R1"), origin: otherProcess, source: .log, timestamp: 1010),
        ])

        assertSeparate([probeKey, otherLogKey], in: sut)
    }

    func test_apply_neverLinksRequestsWithDifferentTotals() {
        let sut = makeAggregator(applying: [
            probe(makeRequestCompleted(probeSession, "7-1-1", usage: total(128)), at: 2000),
            log(makeRequestCompleted(logSession, "LOG-R1", usage: total(300)), at: 2002),
        ])

        assertSeparate([probeKey, logKey], in: sut)
    }

    func test_apply_neverLinksSessionsWhoseSourcesOverlap() {
        let sut = makeAggregator(applying: [
            log(makeRequestStarted(logSession, "LOG-R1"), at: 1010),
            probe(.contextExceeded(.init(tokenCount: 4200)), at: 1020),
            probe(makeRequestStarted(probeSession, "7-1-1"), at: 1000),
        ])

        assertSeparate([probeKey, logKey], in: sut)
    }

    func test_apply_leavesSessionsApartWhenTwoSessionsHoldTheSameRequest() {
        let sut = makeAggregator(applying: [
            probe(makeRequestStarted(probeSession, "7-1-1"), at: 1000),
            probe(makeRequestStarted(otherProbeSession, "7-2-1"), at: 1010),
            log(makeRequestStarted(logSession, "LOG-R1"), at: 1005),
        ])

        assertSeparate([probeKey, otherProbeKey, logKey], in: sut)
    }

    func test_apply_leavesSessionsApartWhenTheRequestMatchesTwoRequestsOfTheOtherSession() {
        let sut = makeAggregator(applying: [
            probe(makeRequestStarted(probeSession, "7-1-1"), at: 1000),
            probe(makeRequestStarted(probeSession, "7-1-2"), at: 1200),
            log(makeRequestStarted(logSession, "LOG-R1"), at: 1010),
        ])

        assertSeparate([probeKey, logKey], in: sut)
    }

    func test_apply_matchesALinkedSourcesLateReportOfARequestStillRunning() {
        let sut = makeAggregator(
            applying: finishedLinkingRequests + [
                probe(makeRequestStarted(probeSession, "7-1-2"), at: 5000),
                log(makeRequestStarted(logSession, "LOG-R2"), at: 5420),
                log(makeRequestCompleted(logSession, "LOG-R2", usage: total(178)), at: 9300),
                probe(makeRequestCompleted(probeSession, "7-1-2", usage: total(178)), at: 9630),
            ])

        XCTAssertEqual(sut.session(probeKey)?.requests.map(\.id), ["7-1-1", "7-1-2"])
        XCTAssertEqual(sut.session(probeKey)?.requests.map(\.sources), [[.log, .probe], [.log, .probe]])
    }

    func test_apply_doesNotMatchALinkedSourcesRequestThatRanAtAnotherTime() {
        let sut = makeAggregator(
            applying: finishedLinkingRequests + [
                probe(makeRequestStarted(probeSession, "7-1-2"), at: 5000),
                probe(makeRequestCompleted(probeSession, "7-1-2", usage: total(178)), at: 6000),
                log(makeRequestStarted(logSession, "LOG-R3"), at: 7000),
            ])

        XCTAssertEqual(sut.session(probeKey)?.requests.map(\.id), ["7-1-1", "7-1-2", "LOG-R3"])
    }

    func test_apply_doesNotMatchALinkedSourcesOverlappingRequestWithAnotherTotal() {
        let sut = makeAggregator(
            applying: finishedLinkingRequests + [
                probe(makeRequestStarted(probeSession, "7-1-2"), at: 5000),
                probe(makeRequestCompleted(probeSession, "7-1-2", usage: total(178)), at: 9000),
                log(makeRequestCompleted(logSession, "LOG-R2", usage: total(90), timing: .init(durationMs: 1000)), at: 7000),
            ])

        XCTAssertEqual(sut.session(probeKey)?.requests.count, 3)
    }

    func test_apply_addsALinkedSourcesRequestOnItsOwnWhenItMatchesTwoRequestsOfTheSession() {
        let sut = makeAggregator(
            applying: linkingRequests + [
                probe(makeRequestStarted(probeSession, "7-1-2"), at: 5000),
                probe(makeRequestStarted(probeSession, "7-1-3"), at: 5200),
                log(makeRequestStarted(logSession, "LOG-R2"), at: 5010),
            ])

        XCTAssertEqual(sut.session(probeKey)?.requests.map(\.id), ["7-1-1", "7-1-2", "LOG-R2", "7-1-3"])
    }

    func test_apply_keepsTheProbeSessionOverOneThatIsNotImplicitAndStartedEarlier() {
        let sut = makeAggregator(applying: [
            probe(makeRequestStarted(probeSession, "7-1-1"), at: 1000),
            log(.sessionStarted(.init(session: logSession)), at: 900),
            log(makeRequestStarted(logSession, "LOG-R1"), at: 1010),
        ])

        XCTAssertEqual(sut.session(logKey)?.key, probeKey)
    }

    func test_apply_withoutAProbeKeepsTheSessionThatIsNotImplicitOverOneThatStartedEarlier() {
        let logEvent = log(makeRequestStarted(logSession, "LOG-R1"), at: 1000)
        let traceEvents = [
            trace(.sessionStarted(.init(session: traceSession)), at: 1005),
            trace(makeRequestStarted(traceSession, "TRACE-R1"), at: 1010),
        ]

        for (label, events) in [("log first", [logEvent] + traceEvents), ("trace first", traceEvents + [logEvent])] {
            XCTAssertEqual(makeAggregator(applying: events).session(logKey)?.key, traceKey, label)
        }
    }

    func test_apply_amongImplicitSessionsWithoutAProbeKeepsTheOneThatStartedEarlier() {
        let sut = makeAggregator(applying: [
            trace(makeRequestStarted(traceSession, "TRACE-R1"), at: 1000),
            log(makeRequestStarted(logSession, "LOG-R1"), at: 1010),
        ])

        XCTAssertEqual(sut.session(logKey)?.key, traceKey)
    }

    func test_apply_amongImplicitSessionsStartedTogetherWithoutAProbeKeepsTheOneWhoseKeySortsFirst() {
        let sut = makeAggregator(applying: [
            log(makeRequestStarted(logSession, "LOG-R1"), at: 1000),
            trace(makeRequestStarted(traceSession, "TRACE-R1"), at: 1000),
        ])

        XCTAssertLessThan(logKey.description, traceKey.description)
        XCTAssertEqual(sut.session(traceKey)?.key, logKey)
    }

    func test_apply_foldFillsWhatTheKeptSessionLacksFromTheFoldedCopy() {
        let probeProcess = Event.Origin(udid: "SIM-A", pid: 7, process: "ProbeApp")
        let logProcess = Event.Origin(udid: "SIM-A", pid: 7, bundleID: "com.example.App", process: "LogApp")
        let sut = makeAggregator(applying: [
            makeEvent(makeRequestStarted(probeSession, "7-1-1"), origin: probeProcess, source: .probe, timestamp: 1000),
            makeEvent(
                .sessionStarted(.init(session: logSession, model: "system", contextSize: 4096, toolCount: 3, instructionsTokens: 67)),
                origin: logProcess, source: .log, timestamp: 800),
            makeEvent(
                .setupMeasured(.init(session: logSession, toolDefinitions: 286, outputFormat: 50, exactness: .counted)), origin: logProcess,
                source: .log, timestamp: 810),
            makeEvent(.sessionEnded(.init(session: logSession)), origin: logProcess, source: .log, timestamp: 1005),
            makeEvent(makeRequestStarted(logSession, "LOG-R1"), origin: logProcess, source: .log, timestamp: 1010),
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
            probe(.sessionStarted(.init(session: probeSession, model: "probe", contextSize: 4096, toolCount: 2, instructionsTokens: 100)), at: 900),
            probe(.setupMeasured(.init(session: probeSession, toolDefinitions: 10, outputFormat: 5, exactness: .counted)), at: 905),
            probe(.sessionEnded(.init(session: probeSession)), at: 1500),
            probe(makeRequestStarted(probeSession, "7-1-1"), at: 1000),
            log(.sessionStarted(.init(session: logSession, model: "log", contextSize: 8192, toolCount: 3, instructionsTokens: 67)), at: 950),
            log(.setupMeasured(.init(session: logSession, toolDefinitions: 286, outputFormat: 50, exactness: .counted)), at: 960),
            log(.sessionEnded(.init(session: logSession)), at: 1400),
            log(makeRequestStarted(logSession, "LOG-R1"), at: 1010),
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

    func test_apply_foldTakesTheCopysOverflowOnlyForItsTokenCountAndFillsTheContextSize() {
        let withoutCount = makeAggregator(
            applying: [
                probe(.contextExceeded(.init(session: probeSession, contextSize: 4096)), at: 1001),
                log(.contextExceeded(.init(session: logSession, tokenCount: 4102)), at: 990),
            ] + linkingRequests)
        XCTAssertEqual(withoutCount.session(probeKey)?.overflow, Session.Overflow(tokenCount: 4102, contextSize: 4096, timestamp: 990))

        let withCount = makeAggregator(
            applying: [
                probe(.contextExceeded(.init(session: probeSession, tokenCount: 4099)), at: 990),
                log(.contextExceeded(.init(session: logSession, tokenCount: 4102, contextSize: 4096)), at: 1001),
            ] + linkingRequests)
        XCTAssertEqual(withCount.session(probeKey)?.overflow, Session.Overflow(tokenCount: 4099, contextSize: 4096, timestamp: 990))

        let neitherCount = makeAggregator(
            applying: [
                probe(.contextExceeded(.init(session: probeSession, contextSize: 4096)), at: 1001),
                log(.contextExceeded(.init(session: logSession)), at: 990),
            ] + linkingRequests)
        XCTAssertEqual(neitherCount.session(probeKey)?.overflow, Session.Overflow(contextSize: 4096, timestamp: 1001))

        let onlyMerged = makeAggregator(
            applying: [
                log(.contextExceeded(.init(session: logSession, contextSize: 4096)), at: 990)
            ] + linkingRequests)
        XCTAssertEqual(onlyMerged.session(probeKey)?.overflow, Session.Overflow(contextSize: 4096, timestamp: 990))
    }

    func test_apply_foldOffersTheCopysContextWhichWinsWhenNewerOrAsNew() {
        let cases: [(probeAt: Double, logAt: Double, expected: Int)] = [
            (probeAt: 990, logAt: 995, expected: 600),
            (probeAt: 995, logAt: 995, expected: 600),
            (probeAt: 995, logAt: 990, expected: 500),
        ]

        for (probeAt, logAt, expected) in cases {
            let sut = makeAggregator(
                applying: [
                    probe(makeTranscriptMeasured(probeSession, tokens: 500), at: probeAt),
                    log(makeTranscriptMeasured(logSession, tokens: 600), at: logAt),
                ] + linkingRequests)

            XCTAssertEqual(sut.session(probeKey)?.contextTokens, expected, "probe at \(probeAt), log at \(logAt)")
        }
    }

    func test_apply_unattributedOverflowAfterAFoldCountsTheCopysLaterActivity() {
        let sut = makeAggregator(applying: [
            probe(makeRequestStarted(probeSession, "7-1-1"), at: 1000),
            probe(makeTranscriptMeasured(otherProbeSession), at: 2000),
            log(makeTranscriptMeasured(logSession), at: 2000),
            log(makeRequestStarted(logSession, "LOG-R1"), at: 1010),
            probe(.contextExceeded(.init(tokenCount: 4200)), at: 2100),
        ])

        XCTAssertEqual(sut.session(probeKey)?.hasOverflowed, true)
        XCTAssertEqual(sut.session(otherProbeKey)?.hasOverflowed, false)
    }

    func test_apply_unattributedOverflowAfterAFoldIgnoresTheCopysEarlierActivity() {
        let sut = makeAggregator(applying: [
            probe(makeTranscriptMeasured(probeSession), at: 2000),
            probe(makeRequestStarted(probeSession, "7-1-1"), at: 1000),
            probe(makeTranscriptMeasured(otherProbeSession), at: 2000),
            log(makeRequestStarted(logSession, "LOG-R1"), at: 1010),
            probe(.contextExceeded(.init(tokenCount: 4200)), at: 2100),
        ])

        XCTAssertEqual(sut.session(probeKey)?.hasOverflowed, false)
        XCTAssertEqual(sut.session(otherProbeKey)?.hasOverflowed, true)
    }

    func test_apply_foldMovesTheCopysRequestsIntoTheKeptOne() {
        var sut = makeAggregator(applying: [
            probe(makeRequestStarted(probeSession, "7-1-1"), at: 1000),
            log(makeRequestStarted(logSession, "LOG-R0"), at: 500),
            log(makeRequestStarted(logSession, "LOG-R1"), at: 1010),
        ])
        XCTAssertEqual(sut.session(probeKey)?.requests.map(\.id), ["LOG-R0", "7-1-1"])
        XCTAssertEqual(sut.session(probeKey)?.requests.map(\.sources), [[.log], [.log, .probe]])

        _ = sut.apply(log(makeRequestCompleted(logSession, "LOG-R1", usage: total(100)), at: 9000))

        XCTAssertEqual(sut.session(probeKey)?.requests.map(\.completedAt), [nil, 9000])
    }

    func test_apply_foldOfAFoldedSessionKeepsEveryKeyAndAliasPointingAtTheKeptSession() {
        var sut = makeAggregator(applying: [
            log(makeRequestStarted(logSession, "LOG-R1"), at: 1000),
            trace(makeRequestStarted(traceSession, "TRACE-R1"), at: 1005),
        ])
        XCTAssertEqual(sut.session(traceKey)?.key, logKey)

        _ = sut.apply(probe(makeRequestStarted(probeSession, "7-1-1"), at: 1002))
        _ = sut.apply(trace(makeRequestCompleted(traceSession, "TRACE-R1", usage: total(100)), at: 9000))

        let session = sut.session(traceKey)
        XCTAssertEqual(session?.key, probeKey)
        XCTAssertEqual(session?.requests.map(\.completedAt), [9000])
        XCTAssertEqual(session?.requests.map(\.sources), [[.log, .probe, traceKind]])
        XCTAssertEqual(sut.foldedKeys(into: probeKey), [logKey, traceKey])
        XCTAssertEqual(sut.foldedKeys(into: logKey), [logKey, traceKey])
    }

    func test_apply_storesEachRequestUnderTheKeptSessionsOwnIdInEitherArrivalOrder() {
        let probeEvents = [
            probe(makeRequestStarted(probeSession, "7-1-1"), at: 1000),
            probe(makeRequestCompleted(probeSession, "7-1-1", usage: total(100)), at: 2000),
            probe(makeRequestStarted(probeSession, "7-1-2"), at: 5004),
        ]
        let logEvents = [
            log(makeRequestStarted(logSession, "LOG-R1"), at: 1010),
            log(makeRequestCompleted(logSession, "LOG-R1", usage: total(100)), at: 2001),
            log(makeRequestStarted(logSession, "LOG-R2"), at: 5000),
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
            log(makeRequestStarted(logSession, "LOG-R1"), at: 1000),
            trace(makeRequestStarted(traceSession, "TRACE-R1"), at: 1005),
            log(makeRequestStarted(logSession, "LOG-R2"), at: 5000),
            trace(makeRequestStarted(traceSession, "TRACE-R2"), at: 5003),
            probe(makeRequestStarted(probeSession, "7-1-1"), at: 1002),
            probe(makeRequestStarted(probeSession, "7-1-2"), at: 5004),
        ])

        let session = sut.session(probeKey)
        XCTAssertEqual(session?.requests.map(\.id), ["7-1-1", "7-1-2"])
        XCTAssertEqual(session?.requestAliases, ["LOG-R1": "7-1-1", "TRACE-R1": "7-1-1", "LOG-R2": "7-1-2", "TRACE-R2": "7-1-2"])
    }

    // MARK: - Helpers

    private var linkingRequests: [Event] {
        [
            probe(makeRequestStarted(probeSession, "7-1-1"), at: 1000),
            log(makeRequestStarted(logSession, "LOG-R1"), at: 1010),
        ]
    }

    private var finishedLinkingRequests: [Event] {
        linkingRequests + [
            log(makeRequestCompleted(logSession, "LOG-R1", usage: total(100)), at: 2000),
            probe(makeRequestCompleted(probeSession, "7-1-1", usage: total(100)), at: 2010),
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
    private let otherProbeSession: SessionID = "7-2"
    private var otherProbeKey: Session.Key { Session.Key(processID: process.processID, session: otherProbeSession) }

    private func probe(_ payload: Event.Payload, at timestamp: Double) -> Event {
        makeEvent(payload, origin: process, source: .probe, timestamp: timestamp)
    }

    private func log(_ payload: Event.Payload, at timestamp: Double) -> Event {
        makeEvent(payload, origin: process, source: .log, timestamp: timestamp)
    }

    private func trace(_ payload: Event.Payload, at timestamp: Double) -> Event {
        makeEvent(payload, origin: process, source: traceKind, timestamp: timestamp)
    }

    /// A kind no source of Brim's has, as another tool might send.
    private let traceKind = Event.SourceKind(rawValue: "trace")
}
