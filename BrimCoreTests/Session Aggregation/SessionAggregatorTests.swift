import BrimCore
import XCTest

final class SessionAggregatorTests: XCTestCase {
    func test_apply_ignoresEventsThatTargetNoSession() {
        var sut = SessionAggregator()

        XCTAssertNil(sut.apply(makeEvent(.probeStatus(.init(state: .hooked)))))
        XCTAssertNil(sut.apply(makeEvent(.unknown(type: "session.paused"))))
    }

    func test_apply_sessionStarted_createsASessionWithItsMetadata() {
        var sut = SessionAggregator()
        let origin = Event.Origin(udid: "SIM-A", pid: 100, bundleID: "com.example.App", process: "App")
        let event = makeEvent(started(session: "100-1", model: "system", contextSize: 4096, toolCount: 2, instructionsTokens: 120), origin: origin)
        let key = Session.Key(udid: "SIM-A", pid: 100, session: "100-1")

        XCTAssertEqual(sut.apply(event), key)
        XCTAssertEqual(
            sut.session(key),
            Session(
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
            sut.apply(makeEvent(started(session: "100-1", model: "model-\(index)"), origin: origin))
        }

        XCTAssertEqual(keys, origins.map { Session.Key(udid: $0.udid, pid: $0.pid, session: "100-1") })
        XCTAssertEqual(keys.map { $0.flatMap(sut.session)?.model }, ["model-0", "model-1", "model-2", "model-3"])
    }

    func test_apply_refreshesTheSessionFromEveryEventThatTargetsIt() {
        for payload in [started()] + otherPayloads {
            var sut = makeAggregator(applying: [
                makeEvent(started(), origin: .init(pid: 4242, bundleID: "com.example.Old", process: "Old"), timestamp: 10)
            ])

            XCTAssertEqual(
                sut.apply(makeEvent(payload, origin: .init(pid: 4242, bundleID: "com.example.New", process: "New"), source: .log, timestamp: 20)),
                key, payload.type)

            let session = sut.session(key)
            XCTAssertEqual(session?.bundleID, "com.example.New", payload.type)
            XCTAssertEqual(session?.process, "New", payload.type)
            XCTAssertEqual(session?.sources, [.probe, .log], payload.type)
            XCTAssertEqual(session?.lastActivity, 20, payload.type)
        }
    }

    func test_apply_keepsMetadataTheEventLacksAndNeverMovesLastActivityBack() {
        let sut = makeAggregator(applying: [
            makeEvent(started(), origin: .init(pid: 4242, bundleID: "com.example.App", process: "App"), timestamp: 20),
            makeEvent(ended(), timestamp: 10),
        ])

        let session = sut.session(key)
        XCTAssertEqual(session?.bundleID, "com.example.App")
        XCTAssertEqual(session?.process, "App")
        XCTAssertEqual(session?.sources, [.probe])
        XCTAssertEqual(session?.lastActivity, 20)
    }

    func test_apply_createsAnImplicitSessionFromAnyOtherEventThatNamesOne() {
        for payload in otherPayloads {
            var sut = SessionAggregator()

            XCTAssertEqual(
                sut.apply(makeEvent(payload, origin: .init(pid: 4242, bundleID: "com.example.App", process: "App"), timestamp: 10)), key, payload.type
            )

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
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(), timestamp: 20),
            makeEvent(transcriptMeasured(), timestamp: 10),
            makeEvent(ended(), timestamp: 30),
        ])

        XCTAssertEqual(sut.session(key)?.startedAt, 20)
    }

    func test_apply_lateSessionStartedCompletesAnImplicitSessionAndMovesItsStartBack() {
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(), timestamp: 20),
            makeEvent(started(model: "system", contextSize: 4096, toolCount: 2, instructionsTokens: 120), timestamp: 10),
        ])

        let session = sut.session(key)
        XCTAssertEqual(session?.isImplicit, false)
        XCTAssertEqual(session?.startedAt, 10)
        XCTAssertEqual(session?.lastActivity, 20)
        XCTAssertEqual(session?.model, "system")
        XCTAssertEqual(session?.contextSize, 4096)
        XCTAssertEqual(session?.toolCount, 2)
        XCTAssertEqual(session?.instructionsTokens, 120)
    }

    func test_apply_lateSessionStartedKeepsAnEarlierStart() {
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(), timestamp: 10),
            makeEvent(started(), timestamp: 20),
        ])

        let session = sut.session(key)
        XCTAssertEqual(session?.isImplicit, false)
        XCTAssertEqual(session?.startedAt, 10)
    }

    func test_apply_sessionStartedReplacesOnlyTheMetadataItHas() {
        let sut = makeAggregator(applying: [
            makeEvent(started(model: "system", contextSize: 4096, toolCount: 2, instructionsTokens: 120), timestamp: 10),
            makeEvent(started(model: "custom"), timestamp: 20),
            makeEvent(started(contextSize: 8192), timestamp: 30),
        ])

        let session = sut.session(key)
        XCTAssertEqual(session?.model, "custom")
        XCTAssertEqual(session?.contextSize, 8192)
        XCTAssertEqual(session?.toolCount, 2)
        XCTAssertEqual(session?.instructionsTokens, 120)
    }

    func test_apply_sessionEndedEndsTheSession() {
        var sut = makeAggregator(applying: [makeEvent(started(), timestamp: 10)])
        XCTAssertEqual(sut.session(key)?.hasEnded, false)

        _ = sut.apply(makeEvent(ended(), timestamp: 20))

        let session = sut.session(key)
        XCTAssertEqual(session?.endedAt, 20)
        XCTAssertEqual(session?.hasEnded, true)
    }

    func test_apply_sessionEndedKeepsTheLaterOfTwoEnds() {
        for (first, second) in [(20.0, 30.0), (30.0, 20.0)] {
            let sut = makeAggregator(applying: [makeEvent(ended(), timestamp: first), makeEvent(ended(), timestamp: second)])

            XCTAssertEqual(sut.session(key)?.endedAt, 30, "ends at \(first) then \(second)")
        }
    }

    func test_apply_keepsAnEndedSessionEndedWhileLaterEventsStillUpdateIt() {
        let sut = makeAggregator(applying: [
            makeEvent(ended(), timestamp: 20),
            makeEvent(started(model: "system"), timestamp: 30),
            makeEvent(requestStarted(), origin: .init(pid: 4242, process: "App"), timestamp: 40),
        ])

        let session = sut.session(key)
        XCTAssertEqual(session?.endedAt, 20)
        XCTAssertEqual(session?.model, "system")
        XCTAssertEqual(session?.process, "App")
        XCTAssertEqual(session?.lastActivity, 40)
    }

    func test_apply_setupMeasuredReplacesEachPartItHas() {
        var sut = makeAggregator(applying: [makeEvent(started(), timestamp: 10)])
        XCTAssertEqual(sut.session(key)?.setupMeasured, false)

        _ = sut.apply(makeEvent(setupMeasured(instructions: 412, toolDefinitions: 300, toolCount: 3, outputFormat: 50), timestamp: 20))
        _ = sut.apply(makeEvent(setupMeasured(toolDefinitions: 320), timestamp: 30))

        let session = sut.session(key)
        XCTAssertEqual(session?.instructionsTokens, 412)
        XCTAssertEqual(session?.toolDefinitionsTokens, 320)
        XCTAssertEqual(session?.toolCount, 3)
        XCTAssertEqual(session?.outputFormatTokens, 50)
        XCTAssertEqual(session?.setupMeasured, true)
    }

    func test_apply_setupMeasuredWithNoPartsStillMarksTheSetupMeasured() {
        let sut = makeAggregator(applying: [makeEvent(setupMeasured(), timestamp: 10)])

        XCTAssertEqual(sut.session(key)?.setupMeasured, true)
    }

    func test_apply_takesToolCountAndInstructionsFromWhicheverEventArrivedLastWithAValue() {
        var sut = makeAggregator(applying: [
            makeEvent(started(toolCount: 2, instructionsTokens: 120), timestamp: 30),
            makeEvent(setupMeasured(instructions: 412, toolCount: 3), timestamp: 20),
        ])
        XCTAssertEqual(sut.session(key)?.toolCount, 3)
        XCTAssertEqual(sut.session(key)?.instructionsTokens, 412)

        _ = sut.apply(makeEvent(started(toolCount: 5), timestamp: 10))

        let session = sut.session(key)
        XCTAssertEqual(session?.toolCount, 5)
        XCTAssertEqual(session?.instructionsTokens, 412)
    }

    func test_apply_requestStartedAddsARequestAndTheSessionIsResponding() {
        var sut = makeAggregator(applying: [makeEvent(started(), timestamp: 10)])
        XCTAssertEqual(sut.session(key)?.isResponding, false)

        _ = sut.apply(makeEvent(requestStarted(), source: .log, timestamp: 20))

        let session = sut.session(key)
        XCTAssertEqual(session?.requests, [Session.Request(id: "4242-1-1", startedAt: 20, sources: [.log])])
        XCTAssertEqual(session?.isResponding, true)
    }

    func test_apply_requestCompletedCompletesTheRequestAndTheSessionStopsResponding() {
        let usage = Event.TokenUsage(input: 812, output: 140, total: 952, exactness: .exact)
        let timing = Event.RequestTiming(durationMs: 10, ttftMs: 4)
        let text = Event.RequestText(prompt: "Hi", response: "Hello")

        let sut = makeAggregator(applying: [
            makeEvent(started(), timestamp: 10),
            makeEvent(requestStarted(), timestamp: 20),
            makeEvent(requestCompleted(usage: usage, timing: timing, text: text), timestamp: 30),
        ])

        let session = sut.session(key)
        XCTAssertEqual(
            session?.requests,
            [Session.Request(id: "4242-1-1", startedAt: 20, completedAt: 30, usage: usage, timing: timing, text: text, sources: [.probe])])
        XCTAssertEqual(session?.isResponding, false)
    }

    func test_apply_requestCompletedWithoutAStartAddsTheRequestStartedItsDurationEarlier() {
        let usage = Event.TokenUsage(input: 812, output: 140, exactness: .exact)
        let timing = Event.RequestTiming(durationMs: 1830, ttftMs: 420)

        let sut = makeAggregator(applying: [makeEvent(requestCompleted(usage: usage, timing: timing), source: .log, timestamp: 30_000)])

        XCTAssertEqual(
            sut.session(key)?.requests,
            [Session.Request(id: "4242-1-1", startedAt: 28_170, completedAt: 30_000, usage: usage, timing: timing, sources: [.log])])
    }

    func test_apply_requestCompletedWithoutAStartOrAUsableDurationAddsTheRequestStartedWhenItCompleted() {
        for timing in [nil, Event.RequestTiming(ttftMs: 420), Event.RequestTiming(durationMs: -5_000)] {
            let sut = makeAggregator(applying: [makeEvent(requestCompleted(timing: timing), timestamp: 30_000)])

            XCTAssertEqual(
                sut.session(key)?.requests,
                [Session.Request(id: "4242-1-1", startedAt: 30_000, completedAt: 30_000, timing: timing, sources: [.probe])],
                "\(String(describing: timing))")
        }
    }

    func test_apply_moreReportsForARequestKeepTheEarliestStartAndTheLatestCompletion() {
        let sut = makeAggregator(applying: [
            makeEvent(requestCompleted(timing: .init(durationMs: 5)), timestamp: 30),
            makeEvent(requestStarted(), timestamp: 20),
            makeEvent(requestStarted(), timestamp: 22),
            makeEvent(requestCompleted(timing: .init(durationMs: 30)), timestamp: 40),
        ])

        let requests = sut.session(key)?.requests
        XCTAssertEqual(requests?.map(\.id), ["4242-1-1"])
        XCTAssertEqual(requests?.first?.startedAt, 10)
        XCTAssertEqual(requests?.first?.completedAt, 40)
    }

    func test_apply_aLaterCompletionFromTheSameSourceReplacesTheUsageWhateverItsExactness() {
        let last = Event.TokenUsage(input: 454, output: 27, total: 481, exactness: .estimated)

        let sut = makeAggregator(applying: [
            makeEvent(completedWithTotal(378), source: .log, timestamp: 30),
            makeEvent(requestCompleted(usage: last), source: .log, timestamp: 50),
        ])

        XCTAssertEqual(sut.session(key)?.requests.first?.usage, last)
    }

    func test_apply_aLaterCompletionFromTheSameSourceRunsTheDurationToItKeepingTheFirstTimeToFirstToken() {
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(), source: .log, timestamp: 20),
            makeEvent(
                requestCompleted(usage: .init(total: 378, exactness: .exact), timing: .init(durationMs: 10, ttftMs: 4)), source: .log, timestamp: 30),
            makeEvent(
                requestCompleted(usage: .init(total: 481, exactness: .exact), timing: .init(durationMs: 5, ttftMs: 2)), source: .log, timestamp: 50),
        ])

        XCTAssertEqual(sut.session(key)?.requests.first?.timing, Event.RequestTiming(durationMs: 30, ttftMs: 4))
    }

    func test_apply_aCompletionFromTheSameSourceAtTheSameTimeLeavesTheUsage() {
        let sut = makeAggregator(applying: [
            makeEvent(completedWithTotal(378), source: .log, timestamp: 30),
            makeEvent(completedWithTotal(481), source: .log, timestamp: 30),
        ])

        XCTAssertEqual(sut.session(key)?.requests.first?.usage?.total, 378)
    }

    func test_apply_aLaterCompletionFromAnotherSourceThanTheUsagesLeavesAMoreExactUsage() {
        let sut = makeAggregator(applying: [
            makeEvent(completedWithTotal(378, exactness: .counted), source: .log, timestamp: 30),
            makeEvent(completedWithTotal(1293, exactness: .exact), source: .probe, timestamp: 31),
            makeEvent(completedWithTotal(481, exactness: .counted), source: .log, timestamp: 40),
        ])

        XCTAssertEqual(sut.session(key)?.requests.first?.usage?.total, 1293)
    }

    func test_apply_anEarlierCompletionFromTheSameSourceArrivingLaterLeavesTheRequestsState() {
        let first = Event.TokenUsage(total: 378, exactness: .exact)
        let last = Event.TokenUsage(total: 481, exactness: .exact)

        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(), source: .log, timestamp: 20),
            makeEvent(requestCompleted(usage: last, timing: .init(durationMs: 5)), source: .log, timestamp: 50),
            makeEvent(requestCompleted(usage: first, timing: .init(durationMs: 10)), source: .log, timestamp: 30),
        ])

        let request = sut.session(key)?.requests.first
        XCTAssertEqual(request?.usage, last)
        XCTAssertEqual(request?.completedAt, 50)
        XCTAssertEqual(request?.timing?.durationMs, 5)
    }

    func test_apply_moreReportsForARequestReplaceItsUsageOnlyWithAStrictlyHigherExactness() {
        let cases: [(held: Event.Exactness?, offered: Event.Exactness, kept: Event.Exactness)] = [
            (nil, .estimated, .estimated),
            (.estimated, .counted, .counted),
            (.counted, .exact, .exact),
            (.counted, .counted, .counted),
            (.exact, .estimated, .exact),
        ]

        for (held, offered, kept) in cases {
            let sut = makeAggregator(applying: [
                makeEvent(requestCompleted(usage: held.map { .init(total: 100, exactness: $0) }), source: .log, timestamp: 30),
                makeEvent(completedWithTotal(200, exactness: offered), source: .probe, timestamp: 40),
            ])

            let usage = sut.session(key)?.requests.first?.usage
            let message = "held \(String(describing: held)), offered \(offered)"
            XCTAssertEqual(usage?.exactness, kept, message)
            XCTAssertEqual(usage?.total, kept == held ? 100 : 200, message)
        }
    }

    func test_apply_reportsFromBothSourcesKeepTheLogsUsageOnEqualExactness() {
        let logs = makeEvent(completedWithTotal(481), source: .log, timestamp: 30)
        let probes = makeEvent(completedWithTotal(1293), source: .probe, timestamp: 31)

        for events in [[logs, probes], [probes, logs]] {
            let sut = makeAggregator(applying: events)

            XCTAssertEqual(sut.session(key)?.requests.first?.usage?.total, 481, "\(events.map(\.source))")
        }
    }

    func test_apply_reportsFromBothSourcesKeepAUsageWithATotalOverOneWithoutOnEqualExactness() {
        let logs = makeEvent(requestCompleted(usage: .init(input: 454, exactness: .exact)), source: .log, timestamp: 30)
        let probes = makeEvent(completedWithTotal(481), source: .probe, timestamp: 31)

        for events in [[logs, probes], [probes, logs]] {
            let sut = makeAggregator(applying: events)

            let session = sut.session(key)
            XCTAssertEqual(session?.requests.first?.usage?.total, 481, "\(events.map(\.source))")
            XCTAssertEqual(session?.contextTokens, 481, "\(events.map(\.source))")
        }
    }

    func test_apply_aStrictlyMoreExactLogReportReplacesTheProbesUsage() {
        let sut = makeAggregator(applying: [
            makeEvent(completedWithTotal(100, exactness: .estimated), source: .probe, timestamp: 30),
            makeEvent(completedWithTotal(200, exactness: .exact), source: .log, timestamp: 31),
        ])

        XCTAssertEqual(sut.session(key)?.requests.first?.usage?.total, 200)
    }

    func test_apply_moreReportsForARequestTakeEachTimingFieldAndTheTextFromTheFirstReportThatHasIt() {
        let sut = makeAggregator(applying: [
            makeEvent(requestCompleted(), timestamp: 30),
            makeEvent(requestCompleted(timing: .init(durationMs: 10)), timestamp: 30),
            makeEvent(requestCompleted(timing: .init(durationMs: 20, ttftMs: 5), text: .init(prompt: "first")), timestamp: 30),
            makeEvent(requestCompleted(timing: .init(durationMs: 30, ttftMs: 6), text: .init(prompt: "second")), timestamp: 30),
        ])

        let request = sut.session(key)?.requests.first
        XCTAssertEqual(request?.timing, .init(durationMs: 10, ttftMs: 5))
        XCTAssertEqual(request?.text, .init(prompt: "first"))
    }

    func test_apply_moreReportsForARequestUniteTheirSources() {
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(), source: .probe, timestamp: 20),
            makeEvent(requestCompleted(), source: .log, timestamp: 30),
        ])

        XCTAssertEqual(sut.session(key)?.requests.first?.sources, [.probe, .log])
    }

    func test_apply_keepsRequestsInStartOrderWhenACompletionArrivesFirst() {
        let sut = makeAggregator(applying: [
            makeEvent(started(), timestamp: 10),
            makeEvent(requestStarted("r2"), timestamp: 40),
            makeEvent(requestCompleted("r1", usage: .init(total: 100, exactness: .exact), timing: .init(durationMs: 15)), timestamp: 35),
            makeEvent(requestStarted("r1"), timestamp: 20),
        ])

        let session = sut.session(key)
        XCTAssertEqual(session?.requests.map(\.id), ["r1", "r2"])
        XCTAssertEqual(session?.requests.first?.startedAt, 20)
        XCTAssertEqual(session?.requests.first?.isCompleted, true)
        XCTAssertEqual(session?.isResponding, true)
    }

    func test_apply_insertsANewRequestBeforeTheFirstThatStartsLaterSoEqualStartsKeepTheirArrivalOrder() {
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted("r1"), timestamp: 30),
            makeEvent(requestStarted("r2"), timestamp: 10),
            makeEvent(requestStarted("r3"), timestamp: 20),
            makeEvent(requestStarted("r4"), timestamp: 20),
            makeEvent(requestCompleted("r5"), timestamp: 20),
        ])

        XCTAssertEqual(sut.session(key)?.requests.map(\.id), ["r2", "r3", "r4", "r5", "r1"])
    }

    func test_apply_movesARequestWhoseStartAnUpdateLowersAndLeavesTheOthersInPlace() {
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted("r1"), timestamp: 20),
            makeEvent(requestStarted("r2"), timestamp: 20),
            makeEvent(requestStarted("r3"), timestamp: 30),
            makeEvent(requestStarted("r4"), timestamp: 40),
            makeEvent(requestStarted("r5"), timestamp: 50),
            makeEvent(requestCompleted("r1", timing: .init(durationMs: 20)), timestamp: 50),
            makeEvent(requestCompleted("r4", timing: .init(durationMs: 30)), timestamp: 50),
            makeEvent(requestCompleted("r5", timing: .init(durationMs: 55)), timestamp: 60),
        ])

        let requests = sut.session(key)?.requests
        XCTAssertEqual(requests?.map(\.id), ["r5", "r1", "r2", "r4", "r3"])
        XCTAssertEqual(requests?.map(\.startedAt), [5, 20, 20, 20, 30])
    }

    func test_apply_requestCompletedOffersItsTotalAsTheContext() {
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(), timestamp: 20),
            makeEvent(requestCompleted(usage: .init(total: 900, exactness: .exact), timing: .init(durationMs: 10)), timestamp: 30),
        ])

        let session = sut.session(key)
        XCTAssertEqual(
            session?.contextMeasurement, Session.ContextMeasurement(tokens: 900, exactness: .exact, basis: .request("4242-1-1"), timestamp: 30))
        XCTAssertEqual(session?.contextTokens, 900)
    }

    func test_apply_requestCompletedOffersTheRequestsHeldTotalWhenItsOwnUsageLoses() {
        let sut = makeAggregator(applying: [
            makeEvent(completedWithTotal(100, exactness: .counted), source: .log, timestamp: 30),
            makeEvent(completedWithTotal(120, exactness: .counted), source: .probe, timestamp: 40),
        ])

        let session = sut.session(key)
        XCTAssertEqual(session?.requests.first?.usage?.total, 100)
        XCTAssertEqual(
            session?.contextMeasurement, Session.ContextMeasurement(tokens: 100, exactness: .counted, basis: .request("4242-1-1"), timestamp: 40))
    }

    func test_apply_requestCompletedOffersTheMergedRequestAsOfItsLatestCompletionInEitherOrder() {
        let logs = makeEvent(completedWithTotal(481), source: .log, timestamp: 30)
        let probes = makeEvent(completedWithTotal(1293), source: .probe, timestamp: 31)

        for events in [[logs, probes], [probes, logs]] {
            let sut = makeAggregator(applying: events)

            XCTAssertEqual(
                sut.session(key)?.contextMeasurement,
                Session.ContextMeasurement(tokens: 481, exactness: .exact, basis: .request("4242-1-1"), timestamp: 31), "\(events.map(\.source))")
        }
    }

    func test_apply_aProbeOnlyToolLoopsCountedCompletionReplacesItsEstimatedSumKeepingItsEndAndDuration() throws {
        let counted = Event.TokenUsage(input: 300, cached: 0, output: 100, total: 400, exactness: .counted)
        let sum = Event.TokenUsage(input: 1227, cached: 0, output: 72, total: 1299, exactness: .estimated)

        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(), source: .probe, timestamp: 20),
            makeEvent(requestCompleted(usage: sum, timing: .init(durationMs: 10)), source: .probe, timestamp: 30),
            makeEvent(requestCompleted(usage: counted, timing: .init(durationMs: 10)), source: .probe, timestamp: 30),
        ])

        let session = try XCTUnwrap(sut.session(key))
        XCTAssertEqual(session.requests.count, 1)
        XCTAssertEqual(session.requests.first?.usage, counted)
        XCTAssertEqual(session.requests.first?.completedAt, 30)
        XCTAssertEqual(session.requests.first?.timing, Event.RequestTiming(durationMs: 10))
        XCTAssertEqual(
            session.contextMeasurement, Session.ContextMeasurement(tokens: 400, exactness: .counted, basis: .request("4242-1-1"), timestamp: 30))
    }

    func test_apply_aProbeToolLoopsCountedCompletionLeavesTheLogsExactUsageInEitherOrder() {
        let logs = [
            makeEvent(requestStarted(), source: .log, timestamp: 20),
            makeEvent(completedWithTotal(378), source: .log, timestamp: 25),
            makeEvent(completedWithTotal(481), source: .log, timestamp: 30),
        ]
        let probes = [
            makeEvent(requestStarted(), source: .probe, timestamp: 20),
            makeEvent(
                requestCompleted(usage: .init(input: 1227, cached: 0, output: 72, total: 1299, exactness: .estimated), timing: .init(durationMs: 10)),
                source: .probe, timestamp: 30),
            makeEvent(
                requestCompleted(usage: .init(input: 370, cached: 0, output: 100, total: 470, exactness: .counted), timing: .init(durationMs: 10)),
                source: .probe, timestamp: 30),
        ]

        for events in [logs + probes, probes + logs] {
            let sut = makeAggregator(applying: events)

            XCTAssertEqual(sut.session(key)?.requests.map(\.usage), [.init(total: 481, exactness: .exact)], "\(events.map(\.source))")
            XCTAssertEqual(
                sut.session(key)?.contextMeasurement,
                Session.ContextMeasurement(tokens: 481, exactness: .exact, basis: .request("4242-1-1"), timestamp: 30), "\(events.map(\.source))")
        }
    }

    func test_apply_requestCompletedWithoutATotalLeavesTheContextUntouched() {
        for usage in [nil, Event.TokenUsage(input: 700, exactness: .exact)] {
            let sut = makeAggregator(applying: [
                makeEvent(transcriptMeasured(tokens: 500), timestamp: 10),
                makeEvent(requestCompleted(usage: usage), timestamp: 20),
            ])

            XCTAssertEqual(
                sut.session(key)?.contextMeasurement, Session.ContextMeasurement(tokens: 500, exactness: .counted, basis: .transcript, timestamp: 10),
                "\(String(describing: usage))")
        }
    }

    func test_apply_requestCompletedWithoutUsageDoesNotOfferTheTotalItsRequestHolds() {
        let sut = makeAggregator(applying: [
            makeEvent(completedWithTotal(100), timestamp: 10),
            makeEvent(transcriptMeasured(tokens: 500), timestamp: 20),
            makeEvent(requestCompleted(), timestamp: 30),
        ])

        XCTAssertEqual(
            sut.session(key)?.contextMeasurement, Session.ContextMeasurement(tokens: 500, exactness: .counted, basis: .transcript, timestamp: 20))
    }

    func test_apply_requestCompletedOffersInputPlusOutputWhenTheUsageHasNoTotal() {
        let sut = makeAggregator(applying: [makeEvent(requestCompleted(usage: .init(input: 700, output: 50, exactness: .estimated)), timestamp: 20)])

        XCTAssertEqual(
            sut.session(key)?.contextMeasurement,
            Session.ContextMeasurement(tokens: 750, exactness: .estimated, basis: .request("4242-1-1"), timestamp: 20))
    }

    func test_apply_transcriptMeasuredOffersItsTokensAsTheContext() {
        let sut = makeAggregator(applying: [makeEvent(transcriptMeasured(tokens: 870, exactness: .estimated), timestamp: 20)])

        XCTAssertEqual(
            sut.session(key)?.contextMeasurement, Session.ContextMeasurement(tokens: 870, exactness: .estimated, basis: .transcript, timestamp: 20))
    }

    func test_apply_keepsTheNewestContextMeasurementWhateverItsExactnessOrBasis() {
        let cases: [(events: [Event], context: Session.ContextMeasurement)] = [
            (
                [makeEvent(completedWithTotal(900), timestamp: 10), makeEvent(transcriptMeasured(tokens: 870), timestamp: 20)],
                Session.ContextMeasurement(tokens: 870, exactness: .counted, basis: .transcript, timestamp: 20)
            ),
            (
                [makeEvent(completedWithTotal(900), timestamp: 10), makeEvent(transcriptMeasured(tokens: 880), timestamp: 10)],
                Session.ContextMeasurement(tokens: 880, exactness: .counted, basis: .transcript, timestamp: 10)
            ),
        ]

        for (index, (events, context)) in cases.enumerated() {
            XCTAssertEqual(makeAggregator(applying: events).session(key)?.contextMeasurement, context, "case \(index)")
        }
    }

    func test_apply_keepsTheNewestContextMeasurementInAnyArrivalOrder() {
        let measurements = [(100, 10.0), (200, 20.0), (300, 30.0)]
        let orders = [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]]

        for order in orders {
            let sut = makeAggregator(applying: order.map { makeEvent(transcriptMeasured(tokens: measurements[$0].0), timestamp: measurements[$0].1) })

            XCTAssertEqual(sut.session(key)?.contextTokens, 300, "order \(order)")
        }
    }

    func test_apply_requestCompletedFillsTheContextSizeOnlyWhileItIsUnknown() {
        var sut = makeAggregator(applying: [
            makeEvent(requestCompleted("r1"), timestamp: 10),
            makeEvent(requestCompleted("r2", contextSize: 4096), timestamp: 20),
        ])
        XCTAssertEqual(sut.session(key)?.contextSize, 4096)

        _ = sut.apply(makeEvent(requestCompleted("r3", contextSize: 8192), timestamp: 30))
        XCTAssertEqual(sut.session(key)?.contextSize, 4096)

        _ = sut.apply(makeEvent(started(contextSize: 8192), timestamp: 40))
        XCTAssertEqual(sut.session(key)?.contextSize, 8192)
    }

    func test_apply_contextExceededRecordsTheOverflowAndOffersItsCount() {
        var sut = makeAggregator(applying: [makeEvent(started(), timestamp: 10)])
        XCTAssertEqual(sut.session(key)?.hasOverflowed, false)

        _ = sut.apply(makeEvent(exceeded(tokenCount: 4102, contextSize: 4096), timestamp: 20))

        let session = sut.session(key)
        XCTAssertEqual(session?.overflow, Session.Overflow(tokenCount: 4102, contextSize: 4096, timestamp: 20))
        XCTAssertEqual(session?.hasOverflowed, true)
        XCTAssertEqual(session?.contextSize, 4096)
        XCTAssertEqual(session?.contextMeasurement, Session.ContextMeasurement(tokens: 4102, exactness: .exact, basis: .overflow, timestamp: 20))
    }

    func test_apply_contextExceededFillsTheContextSizeOnlyWhileItIsUnknown() {
        let sut = makeAggregator(applying: [
            makeEvent(started(contextSize: 4096), timestamp: 10),
            makeEvent(exceeded(tokenCount: 8200, contextSize: 8192), timestamp: 20),
        ])

        XCTAssertEqual(sut.session(key)?.contextSize, 4096)
    }

    func test_apply_laterContextExceededReplacesTheOverflowButKeepsTheEarlierCountAndSizeWhereItHasNone() {
        var sut = makeAggregator(applying: [
            makeEvent(exceeded(tokenCount: 4102, contextSize: 4096), timestamp: 20),
            makeEvent(exceeded(), timestamp: 30),
        ])
        XCTAssertEqual(sut.session(key)?.overflow, Session.Overflow(tokenCount: 4102, contextSize: 4096, timestamp: 30))
        XCTAssertEqual(sut.session(key)?.contextMeasurement?.timestamp, 20)

        _ = sut.apply(makeEvent(exceeded(tokenCount: 5000), timestamp: 25))
        XCTAssertEqual(sut.session(key)?.overflow, Session.Overflow(tokenCount: 5000, contextSize: 4096, timestamp: 25))
    }

    func test_apply_keepsTheSessionOverflowedWhileANewerMeasurementReplacesTheContext() {
        let sut = makeAggregator(applying: [
            makeEvent(exceeded(tokenCount: 4200), timestamp: 40),
            makeEvent(transcriptMeasured(tokens: 300), timestamp: 50),
            makeEvent(ended(), timestamp: 60),
        ])

        let session = sut.session(key)
        XCTAssertEqual(session?.contextTokens, 300)
        XCTAssertEqual(session?.hasOverflowed, true)
    }

    func test_apply_keepsTheOverflowCountWhenTheFailedRequestCompletesWithoutUsageAtTheSameTime() {
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(), timestamp: 10),
            makeEvent(exceeded(tokenCount: 4099, contextSize: 4096), timestamp: 20),
            makeEvent(requestCompleted(), timestamp: 20),
        ])

        XCTAssertEqual(
            sut.session(key)?.contextMeasurement, Session.ContextMeasurement(tokens: 4099, exactness: .exact, basis: .overflow, timestamp: 20))
    }

    func test_apply_unattributedContextExceededGoesToTheMostRecentlyActiveSessionOfItsProcess() {
        let process = Event.Origin(udid: "SIM-A", pid: 100)
        var sut = makeAggregator(applying: [
            makeEvent(started(session: "100-1"), origin: process, timestamp: 30),
            makeEvent(started(session: "100-2"), origin: process, timestamp: 20),
            makeEvent(started(session: "200-1"), origin: .init(udid: "SIM-A", pid: 200), timestamp: 50),
            makeEvent(started(session: "100-1"), origin: .init(udid: "SIM-B", pid: 100), timestamp: 50),
            makeEvent(started(session: "100-1"), origin: .init(pid: 100), timestamp: 50),
        ])

        let key = sut.apply(makeEvent(unattributedExceeded(), origin: process, timestamp: 40))

        XCTAssertEqual(key, Session.Key(udid: "SIM-A", pid: 100, session: "100-1"))
        let overflowed = [
            Session.Key(udid: "SIM-A", pid: 100, session: "100-1"),
            Session.Key(udid: "SIM-A", pid: 100, session: "100-2"),
            Session.Key(udid: "SIM-A", pid: 200, session: "200-1"),
            Session.Key(udid: "SIM-B", pid: 100, session: "100-1"),
            Session.Key(pid: 100, session: "100-1"),
        ].map { sut.session($0)?.hasOverflowed }
        XCTAssertEqual(overflowed, [true, false, false, false, false])
    }

    func test_apply_unattributedContextExceededOnATieGoesToTheSessionWhoseLatestActivityArrivedLast() {
        let process = Event.Origin(udid: "SIM-A", pid: 100)
        let cases: [(events: [(session: SessionID, timestamp: Double)], target: SessionID)] = [
            ([("100-1", 30), ("100-2", 30)], "100-2"),
            ([("100-2", 30), ("100-1", 30)], "100-1"),
            ([("100-1", 30), ("100-2", 30), ("100-1", 30)], "100-1"),
            ([("100-1", 30), ("100-2", 30), ("100-1", 10)], "100-2"),
        ]

        for (events, target) in cases {
            var sut = makeAggregator(applying: events.map { makeEvent(started(session: $0.session), origin: process, timestamp: $0.timestamp) })

            let key = sut.apply(makeEvent(unattributedExceeded(), origin: process, timestamp: 40))

            XCTAssertEqual(key, Session.Key(udid: "SIM-A", pid: 100, session: target), "\(events)")
        }
    }

    func test_apply_unattributedContextExceededCreatesAnImplicitSessionWhenItsProcessHasNone() {
        let simulator = Event.Origin(udid: "SIM-B", pid: 100)
        var sut = makeAggregator(applying: [makeEvent(started(session: "100-1"), origin: .init(udid: "SIM-A", pid: 100), timestamp: 10)])

        let key = sut.apply(makeEvent(unattributedExceeded(tokenCount: 4200, contextSize: 4096), origin: simulator, timestamp: 20))

        XCTAssertEqual(key, Session.Key(udid: "SIM-B", pid: 100, session: "100-implicit"))
        let session = key.flatMap(sut.session)
        XCTAssertEqual(session?.isImplicit, true)
        XCTAssertEqual(session?.contextSize, 4096)
        XCTAssertEqual(session?.contextTokens, 4200)
        XCTAssertEqual(sut.session(Session.Key(udid: "SIM-A", pid: 100, session: "100-1"))?.hasOverflowed, false)
    }

    func test_apply_endedSessionIsNeverResponding() {
        let sut = makeAggregator(applying: [
            makeEvent(requestStarted(), timestamp: 20),
            makeEvent(ended(), timestamp: 30),
        ])

        let session = sut.session(key)
        XCTAssertEqual(session?.requests.map(\.isCompleted), [false])
        XCTAssertEqual(session?.isResponding, false)
    }

    // MARK: - Helpers

    /// The session most tests are about: `makeEvent`'s default origin, pid 4242.
    private let key = Session.Key(pid: 4242, session: "4242-1")

    /// Every payload that names the session, other than `session.started`.
    private var otherPayloads: [Event.Payload] {
        [
            ended(),
            requestStarted(),
            requestCompleted(),
            transcriptMeasured(),
            setupMeasured(),
            exceeded(),
        ]
    }

    private func started(
        session: SessionID? = nil, model: String? = nil, contextSize: Int? = nil, toolCount: Int? = nil, instructionsTokens: Int? = nil
    ) -> Event.Payload {
        .sessionStarted(
            .init(
                session: session ?? key.session, model: model, contextSize: contextSize, toolCount: toolCount, instructionsTokens: instructionsTokens)
        )
    }

    private func ended() -> Event.Payload {
        .sessionEnded(.init(session: key.session))
    }

    private func requestStarted(_ request: RequestID = "4242-1-1") -> Event.Payload {
        .requestStarted(.init(session: key.session, request: request))
    }

    private func requestCompleted(
        _ request: RequestID = "4242-1-1", usage: Event.TokenUsage? = nil, timing: Event.RequestTiming? = nil, contextSize: Int? = nil,
        text: Event.RequestText? = nil
    ) -> Event.Payload {
        .requestCompleted(.init(session: key.session, request: request, usage: usage, timing: timing, contextSize: contextSize, text: text))
    }

    private func transcriptMeasured(tokens: Int = 1234, exactness: Event.Exactness = .counted) -> Event.Payload {
        .transcriptMeasured(.init(session: key.session, tokens: tokens, exactness: exactness))
    }

    private func exceeded(tokenCount: Int? = nil, contextSize: Int? = nil) -> Event.Payload {
        .contextExceeded(.init(session: key.session, tokenCount: tokenCount, contextSize: contextSize))
    }

    private func unattributedExceeded(tokenCount: Int? = nil, contextSize: Int? = nil) -> Event.Payload {
        .contextExceeded(.init(tokenCount: tokenCount, contextSize: contextSize))
    }

    private func completedWithTotal(_ total: Int, exactness: Event.Exactness = .exact) -> Event.Payload {
        requestCompleted(usage: .init(total: total, exactness: exactness))
    }

    private func setupMeasured(instructions: Int? = nil, toolDefinitions: Int? = nil, toolCount: Int? = nil, outputFormat: Int? = nil)
        -> Event.Payload
    {
        .setupMeasured(
            .init(
                session: key.session, instructions: instructions, toolDefinitions: toolDefinitions, toolCount: toolCount, outputFormat: outputFormat,
                exactness: .counted))
    }
}
