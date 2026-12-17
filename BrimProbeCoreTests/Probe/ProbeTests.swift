import BrimProbeCore
import FoundationModels
import Observation
import Synchronization
import XCTest

@MainActor
final class ProbeTests: XCTestCase {
    func test_start_sendsLoadedThenItsStatus() {
        let (sut, connections, _) = makeSUT()

        sut.start(.init(state: .hooked, detail: "init (table 27.0)", runtime: "iOS 27.1"))
        drain()

        XCTAssertEqual(
            connections.sent,
            [
                event(.status(.init(state: .loaded, runtime: "iOS 27.1", dropped: 0))),
                event(.status(.init(state: .hooked, detail: "init (table 27.0)", runtime: "iOS 27.1"))),
            ])
    }

    func test_start_connectsToTheSocketItsEnvironmentNames() {
        let (sut, connections, _) = makeSUT(environment: ["BRIM_SOCKET": "/tmp/brim/probe.sock"])

        sut.start(.init(state: .disabled, detail: "BRIM_PROBE_DISABLED=1", runtime: "iOS 27.1"))
        drain()

        XCTAssertEqual(connections.paths, ["/tmp/brim/probe.sock"])
    }

    func test_start_givesItsConnectionTheStatusWithItsDrops() throws {
        let (sut, connections, _) = makeSUT()

        sut.start(.init(state: .disabled, detail: "BRIM_PROBE_DISABLED=1", runtime: "iOS 27.1"))
        drain()

        let report = try XCTUnwrap(connections.statusReport)
        XCTAssertEqual(report(3), event(.status(.init(state: .disabled, detail: "BRIM_PROBE_DISABLED=1", runtime: "iOS 27.1", dropped: 3))))
    }

    func test_start_withoutASocketConnectsToNothing() {
        let (sut, connections, _) = makeSUT(environment: [:])

        sut.start(.init(state: .hooked, runtime: "iOS 27.1"))
        drain()

        XCTAssertEqual(connections.paths, [])
    }

    func test_start_logsItsProcessAndStatus() {
        let (sut, _, log) = makeSUT()

        sut.start(.init(state: .hooked, detail: "init (table 27.0)", runtime: "iOS 27.1"))
        drain()

        XCTAssertEqual(log.lines(containing: "loaded"), ["Brim probe loaded pid=4242 udid=6D2C-11 socket=/tmp/probe.sock hooked: init (table 27.0)"])
    }

    func test_start_logsWhatItHasNotAsADash() {
        let origin = ProbeEvent.Origin(udid: nil, pid: 4242, bundleID: nil, process: "Notes")
        let (sut, _, log) = makeSUT(environment: [:], origin: origin)

        sut.start(.init(state: .degraded))
        drain()

        XCTAssertEqual(log.lines(containing: "loaded"), ["Brim probe loaded pid=4242 udid=- socket=- degraded"])
    }

    func test_start_logsTheConnectionComingUpAndGoingDown() throws {
        let (sut, connections, log) = makeSUT()
        sut.start(.init(state: .hooked, runtime: "iOS 27.1"))
        drain()
        let stateHandler = try XCTUnwrap(connections.stateHandler)

        stateHandler(.connected(dropped: 3))
        stateHandler(.disconnected(reason: "write failed: Broken pipe (errno 32)"))

        XCTAssertEqual(
            log.lines(containing: "connected"),
            [
                "connected to Brim: 3 dropped",
                "disconnected from Brim: write failed: Broken pipe (errno 32)",
            ])
    }

    func test_register_logsTheSlotAndWhetherItWasOnTheMainThread() {
        let (sut, _, log) = makeSUT(started: true)
        let onMain = FakeSession()
        let offMain = FakeSession()

        sut.register(onMain, slot: 2)
        onAnotherThread { sut.register(offMain, slot: 0) }
        drain()

        XCTAssertEqual(
            log.lines(containing: "created"),
            [
                "session 4242-1 created via slot 2 (main thread: true)",
                "session 4242-2 created via slot 0 (main thread: false)",
            ])
    }

    func test_isResponding_logsEachStartWithWhetherTheChangeWasOnTheMainThread() {
        let (sut, _, log) = makeSUT(started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)

        respond(session)
        onAnotherThread {
            session.isResponding = true
            session.isResponding = false
        }
        drain()

        XCTAssertEqual(
            log.lines(containing: "started"),
            [
                "4242-1-1 started (change on main thread: true)",
                "4242-1-2 started (change on main thread: false)",
            ])
    }

    func test_register_startsTheSessionWithAnIdFromThePid() {
        let (sut, connections, _) = makeSUT(started: true)
        let session = FakeSession()

        sut.register(session, slot: 0)
        drain()

        XCTAssertEqual(connections.sessionEvents, [event(.sessionStarted(session: "4242-1", model: "system", contextSize: nil))])
    }

    func test_register_startsTheSessionAtTheTimeItWasMade() {
        let clock = TestClock()
        let (sut, connections, _) = makeSUT(clock: clock, started: true)
        drain()
        queue.suspend()

        clock.advance(by: 1)
        sut.register(FakeSession(), slot: 0)
        clock.advance(by: 5)
        queue.resume()
        drain()

        XCTAssertEqual(connections.sessionEvents.first, event(.sessionStarted(session: "4242-1", model: "system", contextSize: nil), at: 1))
    }

    func test_register_numbersEachSessionInTurn() {
        let (sut, connections, _) = makeSUT(started: true)
        let sessions = [FakeSession(), FakeSession(), FakeSession()]

        for session in sessions { sut.register(session, slot: 0) }
        drain()

        XCTAssertEqual(
            connections.sessionEvents.map(\.payload),
            ["4242-1", "4242-2", "4242-3"].map {
                .sessionStarted(session: $0, model: "system", contextSize: nil)
            })
    }

    func test_register_sendsOnItsQueueNotTheCallers() {
        let (sut, connections, _) = makeSUT(started: true)
        let session = FakeSession()
        queue.suspend()

        sut.register(session, slot: 0)

        XCTAssertEqual(connections.sessionEvents, [])
        queue.resume()
        drain()
        XCTAssertEqual(connections.sessionEvents.count, 1)
    }

    func test_register_doesntKeepTheSessionAlive() {
        let (sut, _, _) = makeSUT(started: true)
        var session: FakeSession? = FakeSession()
        weak let registered = session

        sut.register(session!, slot: 0)
        drain()
        session = nil

        XCTAssertNil(registered)
    }

    func test_register_endsTheSessionWhenTheAppReleasesIt() {
        let (sut, connections, _) = makeSUT(started: true)
        var session: FakeSession? = FakeSession()
        sut.register(session!, slot: 0)
        drain()

        session = nil
        drain()

        XCTAssertEqual(
            connections.sessionEvents.map(\.payload),
            [
                .sessionStarted(session: "4242-1", model: "system", contextSize: nil),
                .sessionEnded(session: "4242-1"),
            ])
    }

    func test_register_endsOnlyTheReleasedSessionLoggingThoseStillLive() {
        let (sut, connections, log) = makeSUT(started: true)
        var ending: FakeSession? = FakeSession()
        let live = FakeSession()
        sut.register(ending!, slot: 0)
        sut.register(live, slot: 0)

        ending = nil
        drain()

        XCTAssertEqual(connections.sessionEvents.last?.payload, .sessionEnded(session: "4242-1"))
        XCTAssertEqual(log.lines(containing: "ended"), ["session 4242-1 ended (1 live)"])
    }

    func test_register_endsASessionReleasedBeforeItsStartIsSent() {
        let (sut, connections, _) = makeSUT(started: true)
        drain()
        queue.suspend()

        sut.register(FakeSession(), slot: 0)
        queue.resume()
        drain()

        XCTAssertEqual(
            connections.sessionEvents.map(\.payload),
            [
                .sessionStarted(session: "4242-1", model: "system", contextSize: nil),
                .sessionEnded(session: "4242-1"),
            ])
    }

    func test_register_endsTheSessionAfterItsLastRequestIsCompleted() {
        let (sut, connections, _) = makeSUT(started: true)
        var session: FakeSession? = FakeSession()
        sut.register(session!, slot: 0)
        drain()
        queue.suspend()

        respond(session!)
        session = nil
        queue.resume()
        drain()
        // The completion releases the session on the queue, so its end is queued behind the first drain.
        drain()

        XCTAssertEqual(
            connections.sessionEvents.map(\.payload),
            [
                .sessionStarted(session: "4242-1", model: "system", contextSize: nil),
                .requestStarted(session: "4242-1", request: "4242-1-1"),
                .requestCompleted(.init(session: "4242-1", request: "4242-1-1", durationMs: 0)),
                .sessionEnded(session: "4242-1"),
            ])
    }

    func test_isResponding_startsARequestAtTheChangeThatStartsIt() {
        let clock = TestClock()
        let (sut, connections, _) = makeSUT(clock: clock, started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)

        clock.advance(by: 1)
        session.isResponding = true
        drain()

        XCTAssertEqual(connections.requestEvents, [event(.requestStarted(session: "4242-1", request: "4242-1-1"), at: 1)])
    }

    func test_isResponding_completesTheRequestAtTheChangeThatEndsItWithItsDuration() {
        let clock = TestClock()
        let (sut, connections, _) = makeSUT(clock: clock, started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)

        clock.advance(by: 1)
        session.isResponding = true
        clock.advance(by: 0.25)
        session.isResponding = false
        clock.advance(by: 5)
        drain()

        XCTAssertEqual(
            connections.requestEvents.last, event(.requestCompleted(.init(session: "4242-1", request: "4242-1-1", durationMs: 250)), at: 1.25))
    }

    func test_isResponding_numbersEachRequestOfASessionInTurn() {
        let (sut, connections, _) = makeSUT(started: true)
        let first = FakeSession()
        let second = FakeSession()
        sut.register(first, slot: 0)
        sut.register(second, slot: 0)

        respond(first)
        drain()
        respond(second)
        drain()
        respond(first)
        drain()

        XCTAssertEqual(
            connections.requestEvents.map(\.payload),
            [
                .requestStarted(session: "4242-1", request: "4242-1-1"),
                .requestCompleted(.init(session: "4242-1", request: "4242-1-1", durationMs: 0)),
                .requestStarted(session: "4242-2", request: "4242-2-1"),
                .requestCompleted(.init(session: "4242-2", request: "4242-2-1", durationMs: 0)),
                .requestStarted(session: "4242-1", request: "4242-1-2"),
                .requestCompleted(.init(session: "4242-1", request: "4242-1-2", durationMs: 0)),
            ])
    }

    func test_isResponding_isFollowedFromRegistrationWithTheTimeOfEachChange() {
        let clock = TestClock()
        let (sut, connections, _) = makeSUT(clock: clock, started: true)
        let session = FakeSession()
        drain()
        queue.suspend()

        sut.register(session, slot: 0)
        clock.advance(by: 1)
        session.isResponding = true
        clock.advance(by: 5)
        queue.resume()
        drain()

        XCTAssertEqual(
            connections.sessionEvents.map(\.payload),
            [
                .sessionStarted(session: "4242-1", model: "system", contextSize: nil),
                .requestStarted(session: "4242-1", request: "4242-1-1"),
            ])
        XCTAssertEqual(connections.requestEvents.map(\.time), [time(1)])
    }

    func test_isResponding_keepsTheSessionAliveUntilItsRequestIsCompleted() {
        let (sut, connections, _) = makeSUT(started: true)
        var session: FakeSession? = FakeSession()
        weak let registered = session
        sut.register(session!, slot: 0)
        drain()

        queue.suspend()
        respond(session!)
        session = nil
        XCTAssertNotNil(registered, "Expected the session kept until its request is sent")
        queue.resume()
        drain()

        XCTAssertNil(registered)
        XCTAssertEqual(connections.requestEvents.count, 2)
    }

    func test_sawOverflow_logsItWithTheRequestsInFlight() {
        let (sut, _, log) = makeSUT(started: true)
        let busy = FakeSession()
        let idle = FakeSession()
        sut.register(busy, slot: 0)
        sut.register(idle, slot: 0)
        busy.isResponding = true

        sut.sawOverflow(.init(tokenCount: 4_089, contextSize: 4_096, at: time(1)))
        drain()

        XCTAssertEqual(log.lines(containing: "overflow"), ["context overflow thrown: tokenCount=4089 contextSize=4096 (1 request(s) in flight)"])
    }

    func test_sawOverflow_logsAnOverflowWithoutCountsAsMinusOne() {
        let (sut, _, log) = makeSUT(started: true)

        sut.sawOverflow(.init(at: time(1)))
        drain()

        XCTAssertEqual(log.lines(containing: "overflow"), ["context overflow thrown: tokenCount=-1 contextSize=-1 (0 request(s) in flight)"])
    }

    func test_sawOverflow_countsTheRequestsInFlightAsTheQueueSeesThem() {
        let (sut, _, log) = makeSUT(started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        respond(session)
        drain()
        queue.suspend()

        session.isResponding = true
        sut.sawOverflow(.init(at: time(1)))
        session.isResponding = false
        sut.sawOverflow(.init(at: time(2)))
        queue.resume()
        drain()

        XCTAssertEqual(
            log.lines(containing: "overflow"),
            [
                "context overflow thrown: tokenCount=-1 contextSize=-1 (1 request(s) in flight)",
                "context overflow thrown: tokenCount=-1 contextSize=-1 (0 request(s) in flight)",
            ])
    }

    func test_isResponding_completesEachRequestWithTheUsageItAdded() {
        let (sut, connections, _) = makeSUT(started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)

        session.usageSoFar = .init(input: 100, cached: 10, output: 20)
        respond(session)
        drain()
        session.usageSoFar = .init(input: 250, cached: 40, output: 50)
        respond(session)
        drain()

        XCTAssertEqual(
            connections.completedUsage,
            [
                .init(input: 100, cached: 10, output: 20, total: 120, exactness: .exact),
                .init(input: 150, cached: 30, output: 30, total: 180, exactness: .exact),
            ])
    }

    func test_isResponding_readsUsageOnTheUsageQueue20msAfterTheRequestEnds() {
        let (sut, connections, _) = makeSUT(started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)

        respond(session)
        queue.sync {}

        XCTAssertEqual(usageReads.delays, [0.02])
        XCTAssertEqual(session.usageReadQueues, [])
        XCTAssertEqual(connections.requestEvents.count, 1, "Expected the completion to wait for its usage")

        drain()

        XCTAssertEqual(session.usageReadQueues, ["ProbeTests.usage"])
        XCTAssertEqual(connections.requestEvents.count, 2)
    }

    func test_isResponding_readsUsageWhileTheProbesQueueIsHeld() {
        let (sut, _, _) = makeSUT(started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        drain()
        queue.suspend()

        respond(session)
        usageReads.run()

        XCTAssertEqual(session.usageReadQueues.count, 1)
        queue.resume()
        drain()
    }

    func test_isResponding_countsTheRequestsEndedAfterReadingUsage() {
        let (sut, connections, _) = makeSUT(started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        session.usageSoFar = .init(input: 100, cached: 0, output: 20)
        session.whileReadingUsage = endingAnotherRequest(of: session)

        respond(session)
        drain()

        XCTAssertEqual(connections.completedUsage.first, .some(nil), "Expected the request read after the next ended to have no usage of its own")
    }

    func test_isResponding_completesTheRequestWithoutUsageWhereTheSessionHasNone() {
        let (sut, connections, log) = makeSUT(started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)

        respond(session)
        drain()

        XCTAssertEqual(connections.completedUsage, [nil])
        XCTAssertEqual(log.lines(containing: "usage"), [])
    }

    func test_isResponding_logsEachRequestsUsageWithWhenItWasReadAndHowLongItWaited() {
        let clock = TestClock()
        let (sut, _, log) = makeSUT(clock: clock, started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        session.usageSoFar = .init(input: 100, cached: 10, output: 20)

        respond(session)
        queue.sync {}
        queue.suspend()
        clock.advance(by: 0.02)
        usageReads.run()
        clock.advance(by: 0.5)
        queue.resume()
        queue.sync {}
        respond(session)
        queue.sync {}
        clock.advance(by: 0.021)
        usageReads.run()
        queue.sync {}

        XCTAssertEqual(
            log.lines(containing: "usage"),
            [
                "4242-1-1 usage Δ input=100 output=20 exact (cumulative input=100 output=20; read +20 ms, queued 500 ms)",
                "4242-1-2 usage unchanged (cumulative input=100 output=20; read +21 ms, queued 0 ms)",
            ])
    }

    func test_isResponding_logsAUsageReadAfterTheNextRequestEndedAsAnError() {
        let clock = TestClock()
        let (sut, _, log) = makeSUT(clock: clock, started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        session.usageSoFar = .init(input: 100, cached: 0, output: 20)
        session.whileReadingUsage = endingAnotherRequest(of: session)

        respond(session)
        clock.advance(by: 0.035)
        drain()

        XCTAssertEqual(log.errors, ["4242-1-1 usage read +35 ms, after request 2 ended: its share goes to a later request as estimated"])
    }

    func test_isResponding_givesALateReadsShareToTheNextRequestReadInTimeAsEstimated() {
        let (sut, connections, _) = makeSUT(started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)

        lateRead(of: session)
        drain()
        session.usageSoFar = .init(input: 300, cached: 40, output: 60)
        respond(session)
        drain()

        XCTAssertEqual(
            connections.completedUsage,
            [
                nil,
                .init(input: 250, cached: 40, output: 50, total: 300, exactness: .estimated),
                .init(input: 50, cached: 0, output: 10, total: 60, exactness: .exact),
            ])
    }

    func test_isResponding_givesEachRequestItsUsageWhileTheProbesQueueIsHeld() {
        let (sut, connections, _) = makeSUT(started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        drain()
        queue.suspend()

        session.usageSoFar = .init(input: 100, cached: 0, output: 20)
        respond(session)
        usageReads.run()
        session.usageSoFar = .init(input: 250, cached: 0, output: 50)
        respond(session)
        usageReads.run()
        queue.resume()
        drain()

        XCTAssertEqual(
            connections.completedUsage,
            [
                .init(input: 100, cached: 0, output: 20, total: 120, exactness: .exact),
                .init(input: 150, cached: 0, output: 30, total: 180, exactness: .exact),
            ])
    }

    func test_isResponding_sendsAFailedRequestWithoutUsageNotZeros_markedFailed() {
        let (sut, connections, _) = makeSUT(started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)

        session.usageSoFar = .init(input: 100, cached: 0, output: 20)
        respond(session)
        drain()
        respond(session)
        drain()

        XCTAssertEqual(connections.completedUsage, [.init(input: 100, cached: 0, output: 20, total: 120, exactness: .exact), nil])
        XCTAssertEqual(connections.completedFailed, [false, true])
    }

    func test_isResponding_withTextCaptureCapturesNothingForAFailedRequestAndLeavesItsPlace() {
        let (sut, connections, _) = makeSUT(environment: capturing, started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)

        session.usageSoFar = .init(input: 100, cached: 0, output: 20)
        session.transcript = Transcript(entries: [prompt("First"), response("One")])
        respond(session)
        drain()
        respond(session)
        session.transcript = Transcript(entries: [prompt("First"), response("One"), prompt("Third")])
        drain()
        session.usageSoFar = .init(input: 250, cached: 0, output: 50)
        session.transcript = Transcript(entries: [prompt("First"), response("One"), prompt("Third"), response("Three")])
        respond(session)
        drain()

        XCTAssertEqual(
            connections.requestEvents.compactMap(\.completedText),
            [
                ProbeEvent.Text(prompt: "First", response: "One", truncated: false),
                ProbeEvent.Text(prompt: "Third", response: "Three", truncated: false),
            ])
        XCTAssertEqual(session.transcriptReadQueues.count, 3, "Expected the failed request's transcript left unread")
    }

    func test_isResponding_withTextCaptureCompletesAFailedRequestAfterTheOneBeforeIt() {
        let (sut, connections, _) = makeSUT(environment: capturing, started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        session.usageSoFar = .init(input: 100, cached: 0, output: 20)
        session.transcript = Transcript(entries: [prompt("First"), response("One")])
        drain()

        transcriptQueue.suspend()
        respond(session)
        drain(waitingForTranscripts: false)
        respond(session)
        drain(waitingForTranscripts: false)
        transcriptQueue.resume()
        drain()

        let completed = connections.sent.compactMap { event -> String? in
            guard case .requestCompleted(let completed) = event.payload else { return nil }
            return completed.request
        }
        XCTAssertEqual(completed, ["4242-1-1", "4242-1-2"])
    }

    func test_isResponding_withTextCaptureSendsAFailedRequestsOverflowAfterTheRequestBeforeIt() {
        let clock = TestClock()
        let (sut, connections, _) = makeSUT(environment: capturing, clock: clock, started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        session.usageSoFar = .init(input: 100, cached: 0, output: 20)
        session.transcript = Transcript(entries: [prompt("First"), response("One")])
        drain()

        transcriptQueue.suspend()
        respond(session)
        drain(waitingForTranscripts: false)
        clock.advance(by: 1)
        session.isResponding = true
        sut.sawOverflow(.init(tokenCount: 4_097, contextSize: 4_096, at: time(1.5)))
        clock.advance(by: 1)
        session.isResponding = false
        drain(waitingForTranscripts: false)
        transcriptQueue.resume()
        drain()

        let order = connections.sent.compactMap { event -> String? in
            switch event.payload {
            case .requestCompleted(let completed): "\(completed.request) completed"
            case .contextExceeded: "overflow"
            default: nil
            }
        }
        XCTAssertEqual(order, ["4242-1-1 completed", "overflow", "4242-1-2 completed"])
    }

    func test_isResponding_withTextCaptureCapturesTheTextOfARequestReadLate() {
        let (sut, connections, _) = makeSUT(environment: capturing, started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        session.transcript = Transcript(entries: [prompt("First"), response("One"), prompt("Second"), response("Two")])

        lateRead(of: session)
        drain()

        XCTAssertEqual(
            connections.requestEvents.compactMap(\.completedText),
            [
                ProbeEvent.Text(prompt: "First", response: "One", truncated: false),
                ProbeEvent.Text(prompt: "Second", response: "Two", truncated: false),
            ])
    }

    func test_isResponding_sendsAnOverflowBeforeTheRequestThatFailedWithIt() {
        let clock = TestClock()
        let (sut, connections, log) = makeSUT(clock: clock, started: true)
        let session = FakeSession()
        session.usageSoFar = .init()
        sut.register(session, slot: 0)

        clock.advance(by: 1)
        session.isResponding = true
        sut.sawOverflow(.init(tokenCount: 4_097, contextSize: 4_096, at: time(1.5)))
        clock.advance(by: 1)
        session.isResponding = false
        clock.advance(by: 5)
        drain()

        XCTAssertEqual(
            connections.sessionEvents.suffix(2),
            [
                event(.contextExceeded(session: "4242-1", tokenCount: 4_097, contextSize: 4_096), at: 2),
                event(.requestCompleted(.init(session: "4242-1", request: "4242-1-1", durationMs: 1_000)), at: 2),
            ])
        XCTAssertEqual(log.lines(containing: "ended with"), ["4242-1-1 ended with a context overflow"])
    }

    func test_isResponding_leavesAnOverflowForTheRequestWithoutUsageWhenAnotherSucceeds() {
        let (sut, connections, _) = makeSUT(started: true)
        let succeeding = FakeSession()
        let failing = FakeSession()
        failing.usageSoFar = .init()
        sut.register(succeeding, slot: 0)
        sut.register(failing, slot: 0)
        succeeding.isResponding = true
        failing.isResponding = true

        sut.sawOverflow(.init(tokenCount: 4_097, contextSize: 4_096, at: time(0)))
        succeeding.usageSoFar = .init(input: 100, cached: 0, output: 20)
        succeeding.isResponding = false
        drain()
        failing.isResponding = false
        drain()

        XCTAssertEqual(connections.overflows, [.contextExceeded(session: "4242-2", tokenCount: 4_097, contextSize: 4_096)])
    }

    func test_isResponding_givesAnOverflowToARequestWhereTheSessionHasNoUsage() {
        let (sut, connections, _) = makeSUT(started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        session.isResponding = true

        sut.sawOverflow(.init(at: time(0)))
        session.isResponding = false
        drain()

        XCTAssertEqual(connections.overflows, [.contextExceeded(session: "4242-1", tokenCount: nil, contextSize: nil)])
    }

    func test_isResponding_givesNoOverflowToARequestReadLate() {
        let (sut, connections, _) = makeSUT(started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        session.isResponding = true
        sut.sawOverflow(.init(at: time(0)))
        session.usageSoFar = .init(input: 250, cached: 40, output: 50)
        session.whileReadingUsage = endingAnotherRequest(of: session)

        session.isResponding = false
        drain()

        XCTAssertEqual(connections.overflows, [])
    }

    func test_isResponding_givesNoOverflowThrownBeforeTheRequestStarted() {
        let clock = TestClock()
        let (sut, connections, _) = makeSUT(clock: clock, started: true)
        let earlier = FakeSession()
        let later = FakeSession()
        later.usageSoFar = .init()
        sut.register(earlier, slot: 0)
        sut.register(later, slot: 0)
        earlier.isResponding = true
        sut.sawOverflow(.init(at: time(0)))
        earlier.usageSoFar = .init(input: 100, cached: 0, output: 20)
        earlier.isResponding = false
        drain()

        clock.advance(by: 1)
        respond(later)
        drain()

        XCTAssertEqual(connections.overflows, [])
    }

    func test_register_looksUpNoContextSize() {
        let (sut, _, _) = makeSUT(started: true)

        sut.register(FakeSession(), slot: 0)
        drain()

        XCTAssertEqual(model.contextSizeReadQueues, [])
    }

    func test_isResponding_looksUpTheContextSizeOnItsQueueWhenARequestStarts() {
        let clock = TestClock()
        let (sut, _, log) = makeSUT(clock: clock, started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        model.sizes = [4_096]
        model.whileReadingContextSize = { clock.advance(by: 0.3) }

        session.isResponding = true
        queue.sync {}
        queue.suspend()
        contextSizeQueue.sync {}
        clock.advance(by: 5)
        queue.resume()
        drain()

        XCTAssertEqual(model.contextSizeReadQueues, ["ProbeTests.contextSize"])
        XCTAssertEqual(log.lines(containing: "context size"), ["context size lookup: 4096 after 300 ms"])
    }

    func test_isResponding_looksUpTheContextSizeWhenARequestEnds() {
        let clock = TestClock()
        let (sut, _, _) = makeSUT(clock: clock, started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        session.isResponding = true
        drain()

        clock.advance(by: 2)
        session.isResponding = false
        drain()

        XCTAssertEqual(model.contextSizeReadQueues.count, 2)
    }

    func test_isResponding_looksUpTheContextSizeOnceAtATime() {
        let (sut, _, _) = makeSUT(started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        contextSizeQueue.suspend()

        respond(session)
        respond(session)
        drain(waitingForContextSize: false)
        contextSizeQueue.resume()
        drain()

        XCTAssertEqual(model.contextSizeReadQueues.count, 1)
    }

    func test_isResponding_putsTheKnownContextSizeOnWhatItSends() {
        let (sut, connections, _) = makeSUT(started: true)
        let first = FakeSession()
        let second = FakeSession()
        sut.register(first, slot: 0)
        model.sizes = [4_096]
        first.isResponding = true
        sut.sawOverflow(.init(tokenCount: 4_097, at: time(0)))
        first.isResponding = false
        drain()

        sut.register(second, slot: 0)
        drain()

        XCTAssertEqual(
            connections.sessionEvents.map(\.payload),
            [
                .sessionStarted(session: "4242-1", model: "system", contextSize: nil),
                .requestStarted(session: "4242-1", request: "4242-1-1"),
                .contextExceeded(session: "4242-1", tokenCount: 4_097, contextSize: 4_096),
                .requestCompleted(.init(session: "4242-1", request: "4242-1-1", durationMs: 0, contextSize: 4_096)),
                .sessionStarted(session: "4242-2", model: "system", contextSize: 4_096),
            ])
    }

    func test_isResponding_keepsTheContextSizeAnOverflowCarries() {
        let (sut, connections, _) = makeSUT(started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        model.sizes = [4_096]
        session.isResponding = true
        sut.sawOverflow(.init(tokenCount: 8_200, contextSize: 8_192, at: time(0)))
        session.isResponding = false
        drain()

        XCTAssertEqual(connections.overflows, [.contextExceeded(session: "4242-1", tokenCount: 8_200, contextSize: 8_192)])
    }

    func test_isResponding_looksUpAKnownContextSizeNoMore() {
        let (sut, _, _) = makeSUT(started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        model.sizes = [4_096]

        respond(session)
        drain()
        respond(session)
        drain()

        XCTAssertEqual(model.contextSizeReadQueues.count, 1)
    }

    func test_isResponding_looksUpAnUnknownContextSizeAgainAfterADelayThatDoublesUpToAMinute() {
        let clock = TestClock()
        let (sut, _, _) = makeSUT(clock: clock, started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        respond(session)
        drain()

        for delay: TimeInterval in [2, 4, 8, 16, 32, 60, 60] {
            let lookups = model.contextSizeReadQueues.count
            clock.advance(by: delay - 0.5)
            respond(session)
            drain()
            XCTAssertEqual(model.contextSizeReadQueues.count, lookups, "Expected no lookup before \(delay) s")
            clock.advance(by: 0.5)
            respond(session)
            drain()
            XCTAssertEqual(model.contextSizeReadQueues.count, lookups + 1, "Expected a lookup after \(delay) s")
        }
    }

    func test_isResponding_measuresTheSessionsSetupAfterEachRequest() {
        let counting = FakeModel()
        let (sut, connections, _) = makeSUT(model: counting, started: true)
        let session = FakeSession()
        session.usageSoFar = .init(input: 100, cached: 0, output: 20)
        session.transcript = Transcript(entries: [
            .instructions(.init(segments: [.text(.init(content: "Be brief."))], toolDefinitions: [])), prompt("Hi"),
        ])
        let registering = currentQueueLabel()
        sut.register(session, slot: 0)

        respond(session)
        drain()

        let measured = eventually { connections.setupMeasurements == [.init(session: "4242-1", instructions: 0)] }
        XCTAssertTrue(measured, "Got \(connections.setupMeasurements)")
        XCTAssertEqual(
            session.transcriptReadQueues, [registering, "ProbeTests.transcript", "ProbeTests.transcript"],
            "Expected the request's read, then the meter's")
    }

    func test_isResponding_withSetupMeasurementOffMeasuresNone() {
        let (sut, _, _) = makeSUT(
            environment: ["BRIM_SOCKET": "/tmp/probe.sock", "BRIM_PROBE_MEASURE_SETUP": "0"], model: FakeModel(), started: true)
        let session = FakeSession()
        session.usageSoFar = .init(input: 100, cached: 0, output: 20)
        let registering = currentQueueLabel()
        sut.register(session, slot: 0)

        respond(session)
        drain()

        XCTAssertEqual(session.transcriptReadQueues, [registering, "ProbeTests.transcript"], "Expected only the request's read")
    }

    func test_isResponding_measuresNoSetupWhereTheModelCantCount() {
        let (sut, _, _) = makeSUT(model: FakeModel(countsTokens: false), started: true)
        let session = FakeSession()
        let registering = currentQueueLabel()
        sut.register(session, slot: 0)

        respond(session)
        drain()

        XCTAssertEqual(session.transcriptReadQueues, [registering])
    }

    func test_isResponding_readsEachRequestsUsageInTheOrderTheRequestsEnded() {
        let (sut, connections, _) = makeSUT(readingUsageOnItsOwnQueue: true, started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        session.usageSoFar = .init(input: 100, cached: 0, output: 20)
        let slowFirstRead = Mutex(true)
        session.whileReadingUsage = {
            if slowFirstRead.withLock({
                defer { $0 = false }
                return $0
            }) {
                Thread.sleep(forTimeInterval: 0.2)
            }
        }

        respond(session)
        respond(session)

        let deadline = Date() + 2
        while connections.completedUsage.count < 2, Date() < deadline { Thread.sleep(forTimeInterval: 0.01) }
        XCTAssertEqual(connections.completedUsage, [nil, .init(input: 100, cached: 0, output: 20, total: 120, exactness: .estimated)])
    }

    func test_isResponding_measuresTheTranscriptWhereTheSessionHasNoUsage() {
        let (sut, connections, _) = makeSUT(environment: notMeasuringSetup, model: FakeModel(), started: true)
        let session = FakeSession()
        session.transcript = Transcript(entries: [prompt("Hi")])
        sut.register(session, slot: 0)

        respond(session)
        drain()

        let measured = eventually { connections.sent.map(\.payload).contains(.transcriptMeasured(session: "4242-1", tokens: 0, entries: 1)) }
        XCTAssertTrue(measured)
    }

    func test_isResponding_measuresNoTranscriptWhereTheSessionHasUsage() {
        let (sut, connections, _) = makeSUT(environment: notMeasuringSetup, model: FakeModel(), started: true)
        let session = FakeSession()
        session.usageSoFar = .init(input: 100, cached: 0, output: 20)
        sut.register(session, slot: 0)

        respond(session)
        drain()
        respond(session)
        drain()
        Thread.sleep(forTimeInterval: 0.1)

        XCTAssertEqual(session.transcriptReadQueues.count, 2, "Expected only the registration's read and the first request's")
        XCTAssertFalse(connections.sent.contains { if case .transcriptMeasured = $0.payload { true } else { false } })
    }

    func test_isResponding_countsForTheSetupAndTheTranscriptOneAtATime() {
        let counting = FakeModel()
        let (sut, connections, _) = makeSUT(model: counting, started: true)
        let session = FakeSession()
        session.transcript = Transcript(entries: [
            .instructions(.init(segments: [.text(.init(content: "Be brief."))], toolDefinitions: [])), prompt("Hi"),
        ])
        sut.register(session, slot: 0)

        respond(session)
        drain()

        let measured = eventually { connections.setupMeasurements.count == 1 && counting.countsAsked.count == 2 }
        XCTAssertTrue(measured)
        XCTAssertEqual(counting.mostCountsAtOnce, 1)
    }

    func test_isResponding_logsARequestsEndThatHeldTheQueueOver250msWithEachStep() {
        let clock = TestClock()
        let (sut, connections, log) = makeSUT(clock: clock, started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        connections.whileSendingACompletion = { clock.advance(by: 0.3) }

        respond(session)
        drain()

        XCTAssertEqual(log.errors, ["4242-1-1 held the probe queue for 300 ms: usage 0, events 300, transcript meter 0, setup meter 0"])
    }

    func test_isResponding_withTextCaptureLogsARequestsEndThatHeldTheQueueOver250msWithTheText() {
        let clock = TestClock()
        let (sut, connections, log) = makeSUT(environment: capturing, clock: clock, started: true)
        let session = FakeSession()
        session.transcript = Transcript(entries: [prompt("First"), response("One")])
        sut.register(session, slot: 0)
        connections.whileSendingACompletion = { clock.advance(by: 0.3) }

        respond(session)
        drain()

        XCTAssertEqual(log.errors, ["4242-1-1 held the probe queue for 300 ms: text 0, events 300, transcript meter 0, setup meter 0"])
    }

    func test_isResponding_logsNothingForARequestsEndThatHeldTheQueue250msOrLess() {
        let clock = TestClock()
        let (sut, connections, log) = makeSUT(clock: clock, started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        connections.whileSendingACompletion = { clock.advance(by: 0.25) }

        respond(session)
        drain()

        XCTAssertEqual(log.errors, [])
    }

    func test_register_timesItsWorkOnTheAppsThreads() {
        let (sut, _, _) = makeSUT(started: true)

        liveTwoRequestsOnTwoThreads(sut)

        XCTAssertEqual(
            stopwatch.sections, ["register", "request boundary", "request boundary", "request boundary", "request boundary", "deallocation"])
    }

    func test_register_logsItsOverheadPerSectionAtTheSessionsEnd() {
        let (sut, _, log) = makeSUT(started: true)

        liveTwoRequestsOnTwoThreads(sut)

        XCTAssertEqual(
            log.lines(containing: "overhead"),
            [
                "overhead register: n=1 wall p50/p95/max=0.080/0.080/0.080ms cpu=0.050/0.050/0.050ms main-thread=1",
                "overhead request boundary: n=4 wall p50/p95/max=0.020/0.020/0.020ms cpu=0.010/0.010/0.010ms main-thread=2",
                "overhead deallocation: n=1 wall p50/p95/max=0.012/0.012/0.012ms cpu=0.006/0.006/0.006ms main-thread=1",
            ])
    }

    func test_register_logsTheOverheadSinceTheProcessStartedAtEachSessionsEnd() {
        let (sut, _, log) = makeSUT(started: true)
        var first: FakeSession? = FakeSession()
        var second: FakeSession? = FakeSession()
        sut.register(first!, slot: 0)
        sut.register(second!, slot: 0)

        first = nil
        drain()
        drain()
        second = nil
        drain()
        drain()

        XCTAssertEqual(
            log.lines(containing: "overhead register"),
            [
                "overhead register: n=2 wall p50/p95/max=0.080/0.080/0.080ms cpu=0.050/0.050/0.050ms main-thread=2",
                "overhead register: n=2 wall p50/p95/max=0.080/0.080/0.080ms cpu=0.050/0.050/0.050ms main-thread=2",
            ])
        XCTAssertEqual(log.lines(containing: "overhead deallocation").map { $0.contains("n=1") }, [true, false])
    }

    func test_isResponding_withATestStallHoldsTheQueueAtEachRequestsEndButNotItsUsageRead() {
        let (sut, connections, _) = makeSUT(environment: ["BRIM_SOCKET": "/tmp/probe.sock", "BRIM_PROBE_TEST_STALL_MS": "200"], started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        session.usageSoFar = .init(input: 100, cached: 0, output: 20)
        drain()

        let began = Date()
        respond(session)
        usageReads.run()
        let read = Date()
        queue.sync {}
        let freed = Date()
        drain()

        XCTAssertLessThan(read.timeIntervalSince(began), 0.1, "Expected the usage read not to wait for the stall")
        XCTAssertGreaterThanOrEqual(freed.timeIntervalSince(began), 0.2)
        XCTAssertEqual(connections.completedUsage, [.init(input: 100, cached: 0, output: 20, total: 120, exactness: .exact)])
    }

    func test_isResponding_withoutAValidTestStallDoesntHoldTheQueue() {
        for value in ["0", "-200", "soon"] {
            let (sut, _, _) = makeSUT(environment: ["BRIM_SOCKET": "/tmp/probe.sock", "BRIM_PROBE_TEST_STALL_MS": value], started: true)
            let session = FakeSession()
            sut.register(session, slot: 0)
            drain()

            let began = Date()
            respond(session)
            drain()

            XCTAssertLessThan(Date().timeIntervalSince(began), 0.1, "for \(value)")
        }
    }

    func test_sendsAndLogsOnlyFromItsQueue() {
        let (sut, connections, log) = makeSUT(started: true)
        var session: FakeSession? = FakeSession()
        sut.register(session!, slot: 0)
        respond(session!)
        sut.sawOverflow(.init(at: time(1)))
        drain()
        session = nil
        drain()

        XCTAssertEqual(connections.sent.map(\.payload).count, 6, "Expected a session's whole life")
        XCTAssertEqual(Set(connections.sendingQueues), ["ProbeTests"])
        XCTAssertEqual(log.lines.count, 9, "Expected a session's whole life")
        XCTAssertEqual(Set(log.queues), ["ProbeTests"])
    }

    func test_start_withTextCaptureOnEndsItsStatusSayingSo() throws {
        let (sut, connections, _) = makeSUT(environment: ["BRIM_SOCKET": "/tmp/probe.sock", "BRIM_CAPTURE_TEXT": "1"])
        let (bare, bareConnections, _) = makeSUT(environment: ["BRIM_SOCKET": "/tmp/probe.sock", "BRIM_CAPTURE_TEXT": "1"])

        sut.start(.init(state: .hooked, detail: "init (table 27.0)", runtime: "iOS 27.1"))
        bare.start(.init(state: .hooked, runtime: "iOS 27.1"))
        drain()

        let capturing = ProbeEvent.Status(state: .hooked, detail: "init (table 27.0); text capture on", runtime: "iOS 27.1")
        XCTAssertEqual(connections.sent.last, event(.status(capturing)))
        XCTAssertEqual(
            try XCTUnwrap(connections.statusReport)(0).payload,
            .status(.init(state: .hooked, detail: capturing.detail, runtime: "iOS 27.1", dropped: 0)))
        XCTAssertEqual(bareConnections.sent.last?.payload, .status(.init(state: .hooked, detail: "text capture on", runtime: "iOS 27.1")))
    }

    func test_start_withTextCaptureOffOrAnyOtherValueLeavesItsStatus() {
        for value in [nil, "0", "true"] {
            var environment = ["BRIM_SOCKET": "/tmp/probe.sock"]
            environment["BRIM_CAPTURE_TEXT"] = value
            let (sut, connections, _) = makeSUT(environment: environment)

            sut.start(.init(state: .hooked, detail: "init (table 27.0)", runtime: "iOS 27.1"))
            drain()

            XCTAssertEqual(connections.sent.last?.payload, .status(.init(state: .hooked, detail: "init (table 27.0)", runtime: "iOS 27.1")))
        }
    }

    func test_isResponding_withTextCaptureSendsEachRequestsTextReadByPosition() {
        let (sut, connections, _) = makeSUT(environment: capturing, started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)

        session.isResponding = true
        session.transcript = Transcript(entries: [prompt("First"), response("One")])
        session.isResponding = false
        session.isResponding = true
        session.transcript = Transcript(entries: [prompt("First"), response("One"), prompt("Second"), response("Two")])
        session.isResponding = false
        drain()

        XCTAssertEqual(
            connections.requestEvents.compactMap(\.completedText),
            [
                ProbeEvent.Text(prompt: "First", response: "One", truncated: false),
                ProbeEvent.Text(prompt: "Second", response: "Two", truncated: false),
            ])
    }

    func test_isResponding_withTextCaptureSkipsTheTranscriptASessionStartedFrom() {
        let (sut, connections, _) = makeSUT(environment: capturing, started: true)
        let session = FakeSession()
        session.transcript = Transcript(entries: [prompt("Earlier"), response("Before")])
        sut.register(session, slot: 0)

        session.isResponding = true
        session.transcript = Transcript(entries: [prompt("Earlier"), response("Before"), prompt("Now"), response("After")])
        session.isResponding = false
        drain()

        XCTAssertEqual(connections.requestEvents.compactMap(\.completedText), [ProbeEvent.Text(prompt: "Now", response: "After", truncated: false)])
    }

    func test_isResponding_withTextCaptureCompletesTheRequestAtTheChangeThatEndsIt() {
        let clock = TestClock()
        let (sut, connections, _) = makeSUT(environment: capturing, clock: clock, started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)

        clock.advance(by: 1)
        session.isResponding = true
        clock.advance(by: 0.25)
        session.isResponding = false
        clock.advance(by: 5)
        drain()

        XCTAssertEqual(connections.requestEvents.last?.time, time(1.25))
    }

    func test_isResponding_readsWhereTheSessionStartsAsItsRegisteredThenEachRequestOnTheTranscriptQueue() {
        let (sut, connections, _) = makeSUT(environment: capturing, started: true)
        let session = FakeSession()
        session.transcript = Transcript(entries: [prompt("Hi")])
        let registering = currentQueueLabel()
        sut.register(session, slot: 0)

        respond(session)
        drain()

        XCTAssertEqual(session.transcriptReadQueues, [registering, "ProbeTests.transcript"])
        XCTAssertEqual(Set(connections.sendingQueues), ["ProbeTests"])
    }

    func test_isResponding_withTextCaptureOffReadsTheTranscriptOnlyAsItsRegisteredWhereTheSessionHasNoUsage() {
        let (sut, connections, _) = makeSUT(started: true)
        let session = FakeSession()
        session.transcript = Transcript(entries: [prompt("Hi")])
        let registering = currentQueueLabel()
        sut.register(session, slot: 0)

        respond(session)
        drain()

        XCTAssertEqual(session.transcriptReadQueues, [registering])
        XCTAssertEqual(connections.requestEvents.last?.payload, .requestCompleted(.init(session: "4242-1", request: "4242-1-1", durationMs: 0)))
    }

    func test_isResponding_withTextCaptureOffReadsTheTranscriptOnItsQueueBeforeCompletingARequestWithUsage() {
        let (sut, connections, _) = makeSUT(started: true)
        let session = FakeSession()
        let registering = currentQueueLabel()
        sut.register(session, slot: 0)
        session.usageSoFar = .init(input: 100, cached: 0, output: 20)
        session.transcript = Transcript(entries: [prompt("Hi"), response("Hello")])
        session.whileReadingTranscript = { [connections] in
            XCTAssertEqual(connections.completedUsage, [], "Expected the transcript read before the request completed")
        }

        respond(session)
        drain()

        XCTAssertEqual(session.transcriptReadQueues, [registering, "ProbeTests.transcript"])
        XCTAssertEqual(connections.requestEvents.compactMap(\.completedText), [])
        XCTAssertEqual(connections.completedUsage, [.init(input: 100, cached: 0, output: 20, total: 120, exactness: .exact)])
    }

    func test_isResponding_withTextCaptureOffReadsNoTranscriptForAFailedRequest() {
        let (sut, _, _) = makeSUT(started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        session.usageSoFar = .init(input: 100, cached: 0, output: 20)
        session.transcript = Transcript(entries: [prompt("Hi"), response("Hello")])

        respond(session)
        drain()
        respond(session)
        drain()

        XCTAssertEqual(
            session.transcriptReadQueues.count, 2, "Expected the transcript read as the session's registered and after the first request only")
    }

    func test_isResponding_withTextCaptureOffCompletesAFailedRequestAfterTheOneBeforeItWhereTheSessionHasUsage() {
        let (sut, connections, _) = makeSUT(started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        session.usageSoFar = .init(input: 100, cached: 0, output: 20)
        session.transcript = Transcript(entries: [prompt("First"), response("One")])
        drain()

        transcriptQueue.suspend()
        respond(session)
        drain(waitingForTranscripts: false)
        respond(session)
        drain(waitingForTranscripts: false)
        transcriptQueue.resume()
        drain()

        let completed = connections.sent.compactMap { event -> String? in
            guard case .requestCompleted(let completed) = event.payload else { return nil }
            return completed.request
        }
        XCTAssertEqual(completed, ["4242-1-1", "4242-1-2"])
    }

    func test_isResponding_completesARequestThatCalledAToolWithTheSystemsSumAsEstimatedThenWithWhatItLeftHeldCountedAtItsEnd() {
        let clock = TestClock()
        let (sut, connections, log) = makeSUT(environment: notMeasuringSetup, model: countingEntries, clock: clock, started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        session.usageSoFar = .init(input: 1_227, cached: 0, output: 72)
        session.transcript = Transcript(entries: [prompt("Weather?"), toolCalls(), toolOutput(), response("Sunny."), prompt("Next")])

        clock.advance(by: 1)
        session.isResponding = true
        clock.advance(by: 0.5)
        session.isResponding = false
        clock.advance(by: 5)
        drain()

        XCTAssertTrue(eventually { connections.completedUsage.count == 2 })
        XCTAssertEqual(
            connections.requestEvents.filter(\.isCompletion),
            [
                event(.requestCompleted(.init(session: "4242-1", request: "4242-1-1", usage: estimatedSum, durationMs: 500)), at: 1.5),
                event(
                    .requestCompleted(.init(session: "4242-1", request: "4242-1-1", usage: counted(input: 300, output: 100), durationMs: 500)),
                    at: 1.5),
            ])
        XCTAssertEqual(log.lines(containing: "tool loop").first, "4242-1-1 tool loop: counting what's held")
    }

    func test_isResponding_withTextCaptureCompletesARequestThatCalledAToolWithItsTextOnce() {
        let (sut, connections, _) = makeSUT(environment: capturing, model: countingEntries, started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        session.usageSoFar = .init(input: 1_227, cached: 0, output: 72)
        session.transcript = Transcript(entries: [prompt("Weather?"), toolCalls(), toolOutput(), response("Sunny.")])

        respond(session)
        drain()

        XCTAssertTrue(eventually { connections.completedUsage.count == 2 })
        XCTAssertEqual(connections.completedUsage, [estimatedSum, counted(input: 300, output: 100)])
        XCTAssertEqual(
            connections.requestEvents.compactMap(\.completedText), [ProbeEvent.Text(prompt: "Weather?", response: "Sunny.", truncated: false)])
    }

    func test_isResponding_findsAToolLoopInTheRequestAfterOneWithoutByPosition() {
        let (sut, connections, _) = makeSUT(environment: notMeasuringSetup, model: countingEntries, started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        session.usageSoFar = .init(input: 100, cached: 0, output: 20)
        session.transcript = Transcript(entries: [prompt("Hi"), response("Hello")])
        respond(session)
        drain()
        session.usageSoFar = .init(input: 1_327, cached: 0, output: 92)
        session.transcript = Transcript(entries: [prompt("Hi"), response("Hello"), prompt("Weather?"), toolCalls(), toolOutput(), response("Sunny.")])
        respond(session)
        drain()

        XCTAssertTrue(eventually { connections.completedUsage.count == 3 })
        XCTAssertEqual(
            connections.completedUsage,
            [.init(input: 100, cached: 0, output: 20, total: 120, exactness: .exact), estimatedSum, counted(input: 500, output: 100)])
    }

    func test_isResponding_givesTheRequestAfterAToolLoopOnlyItsOwnUsage() {
        let (sut, connections, _) = makeSUT(environment: notMeasuringSetup, model: countingEntries, started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        session.usageSoFar = .init(input: 1_227, cached: 0, output: 72)
        session.transcript = Transcript(entries: [prompt("Weather?"), toolCalls(), toolOutput(), response("Sunny.")])
        respond(session)
        drain()
        XCTAssertTrue(eventually { connections.completedUsage.count == 2 })
        session.usageSoFar = .init(input: 1_727, cached: 0, output: 102)
        session.transcript = Transcript(entries: [
            prompt("Weather?"), toolCalls(), toolOutput(), response("Sunny."), prompt("Thanks"), response("Bye."),
        ])
        respond(session)
        drain()

        XCTAssertEqual(
            connections.completedUsage,
            [estimatedSum, counted(input: 300, output: 100), .init(input: 500, cached: 0, output: 30, total: 530, exactness: .exact)])
    }

    func test_isResponding_leavesAToolLoopWithTheSumWhereTheSessionIsRespondingAgainBeforeItsCount() {
        let (sut, connections, log) = makeSUT(environment: notMeasuringSetup, model: countingEntries, started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        session.usageSoFar = .init(input: 1_227, cached: 0, output: 72)
        session.transcript = Transcript(entries: [prompt("Weather?"), toolCalls(), toolOutput(), response("Sunny.")])
        transcriptQueue.suspend()
        respond(session)
        drain(waitingForTranscripts: false)
        session.isResponding = true

        transcriptQueue.resume()
        drain()

        XCTAssertTrue(eventually { !log.lines(containing: "count skipped").isEmpty })
        XCTAssertEqual(connections.completedUsage, [estimatedSum])
    }

    func test_isResponding_leavesItsPlaceForARequestThatLeftNoAnswerAsAThrowingToolLeavesIt() {
        let (sut, connections, _) = makeSUT(environment: notMeasuringSetup, model: countingEntries, started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        session.usageSoFar = .init(input: 272, cached: 0, output: 19)
        session.transcript = Transcript(entries: [prompt("Next"), toolCalls()])
        respond(session)
        drain()
        session.usageSoFar = .init(input: 1_499, cached: 0, output: 91)
        session.transcript = Transcript(entries: [prompt("Next"), toolCalls(), toolOutput(), response("Sunny.")])
        respond(session)
        drain()

        XCTAssertTrue(eventually { connections.completedUsage.count == 3 })
        XCTAssertEqual(
            connections.completedUsage,
            [.init(input: 272, cached: 0, output: 19, total: 291, exactness: .exact), estimatedSum, counted(input: 300, output: 100)])
    }

    func test_isResponding_withTextCaptureCapturesNoTextForARequestThatLeftNoAnswer() {
        let (sut, connections, _) = makeSUT(environment: capturing, started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        session.usageSoFar = .init(input: 272, cached: 0, output: 19)
        session.transcript = Transcript(entries: [prompt("Next")])
        respond(session)
        drain()
        session.usageSoFar = .init(input: 372, cached: 0, output: 39)
        session.transcript = Transcript(entries: [prompt("Next"), response("Done.")])
        respond(session)
        drain()

        XCTAssertEqual(
            connections.requestEvents.filter(\.isCompletion).map(\.completedText),
            [nil, ProbeEvent.Text(prompt: "Next", response: "Done.", truncated: false)])
    }

    func test_isResponding_completesAToolLoopWithTheSystemsSumAsEstimatedWhereTheModelCantCount() {
        let (sut, connections, log) = makeSUT(started: true)
        let session = FakeSession()
        sut.register(session, slot: 0)
        session.usageSoFar = .init(input: 1_227, cached: 0, output: 72)
        session.transcript = Transcript(entries: [prompt("Weather?"), toolCalls(), toolOutput(), response("Sunny.")])

        respond(session)
        drain()

        XCTAssertEqual(connections.completedUsage, [estimatedSum])
        XCTAssertEqual(log.lines(containing: "tool loop"), ["4242-1-1 tool loop: the model can't count, so the sum stays, estimated"])
    }

    func test_isResponding_withTextCaptureEndsTheSessionAfterItsLastRequestWithItsText() {
        let (sut, connections, _) = makeSUT(environment: capturing, started: true)
        var session: FakeSession? = FakeSession()
        sut.register(session!, slot: 0)
        session?.transcript = Transcript(entries: [prompt("Hi"), response("Hello")])
        drain()

        respond(session!)
        session = nil
        drain()
        drain()

        XCTAssertEqual(
            connections.sessionEvents.map(\.payload),
            [
                .sessionStarted(session: "4242-1", model: "system", contextSize: nil),
                .requestStarted(session: "4242-1", request: "4242-1-1"),
                .requestCompleted(
                    .init(session: "4242-1", request: "4242-1-1", durationMs: 0, text: .init(prompt: "Hi", response: "Hello", truncated: false))),
                .sessionEnded(session: "4242-1"),
            ])
    }

    // MARK: - Helpers

    private let capturing = ["BRIM_SOCKET": "/tmp/probe.sock", "BRIM_CAPTURE_TEXT": "1"]
    private let notMeasuringSetup = ["BRIM_SOCKET": "/tmp/probe.sock", "BRIM_PROBE_MEASURE_SETUP": "0"]
    private let transcriptQueue = DispatchQueue(label: "ProbeTests.transcript")

    private func prompt(_ text: String) -> Transcript.Entry {
        .prompt(Transcript.Prompt(segments: [.text(.init(content: text))]))
    }

    private func response(_ text: String) -> Transcript.Entry {
        .response(Transcript.Response(assetIDs: [], segments: [.text(.init(content: text))]))
    }

    /// The usage of a tool loop's every run, which the system sums.
    private let estimatedSum = ProbeEvent.Usage(input: 1_227, cached: 0, output: 72, total: 1_299, exactness: .estimated)

    /// Counts 100 tokens an entry.
    private let countingEntries = FakeModel(counts: { $0.count * 100 })

    private func counted(input: Int, output: Int) -> ProbeEvent.Usage {
        .init(input: input, cached: 0, output: output, total: input + output, exactness: .counted)
    }

    private func toolCalls() -> Transcript.Entry {
        .toolCalls(Transcript.ToolCalls([Transcript.ToolCall(id: "c1", toolName: "weather", arguments: GeneratedContent("Paris"))]))
    }

    private func toolOutput() -> Transcript.Entry {
        .toolOutput(Transcript.ToolOutput(id: "c1", toolName: "weather", segments: [.text(.init(content: "Sunny"))]))
    }

    private let origin = ProbeEvent.Origin(udid: "6D2C-11", pid: 4242, bundleID: "com.example.notes", process: "Notes")
    private let now = Date(timeIntervalSince1970: 1_760_178_000)
    private let queue = DispatchQueue(label: "ProbeTests")
    private let usageReads = UsageReads()
    private let contextSizeQueue = DispatchQueue(label: "ProbeTests.contextSize")
    private let model = FakeModel(countsTokens: false)
    private let stopwatch = FakeStopwatch()

    private func makeSUT(
        environment: [String: String] = ["BRIM_SOCKET": "/tmp/probe.sock"], origin: ProbeEvent.Origin? = nil, model: FakeModel? = nil,
        clock: TestClock = TestClock(), readingUsageOnItsOwnQueue: Bool = false, started: Bool = false
    ) -> (Probe, Connections, LogSpy) {
        let connections = Connections()
        let log = LogSpy()
        let now = now
        let sut = Probe(
            environment: environment, origin: origin ?? self.origin, model: model ?? self.model, queue: queue, transcriptQueue: transcriptQueue,
            contextSizeQueue: contextSizeQueue, clock: { clock.now(from: now) }, connect: connections.connect,
            readUsage: readingUsageOnItsOwnQueue ? nil : usageReads.schedule, stopwatch: stopwatch, log: log)
        trackForMemoryLeaks(sut)
        if started {
            sut.start(.init(state: .hooked, runtime: "iOS 27.1"))
        }
        return (sut, connections, log)
    }

    /// Lets the probe's queue finish, with each context size lookup it starts, then each usage read and what follows it.
    private func drain(waitingForContextSize: Bool = true, waitingForTranscripts: Bool = true) {
        let lookUps = waitingForContextSize ? { self.contextSizeQueue.sync {} } : {}
        queue.sync {}
        lookUps()
        queue.sync {}
        usageReads.run()
        queue.sync {}
        lookUps()
        queue.sync {}
        guard waitingForTranscripts else { return }
        transcriptQueue.sync {}
        queue.sync {}
    }

    /// Gives each section a fixed time, keeping the sections it timed.
    private final class FakeStopwatch: ProbeStopwatch {
        private let timed = Mutex<[String]>([])
        private let times = ["register": (0.08, 0.05), "request boundary": (0.02, 0.01), "deallocation": (0.012, 0.006)]

        var sections: [String] { timed.withLock { $0 } }

        func time(_ section: String, _ work: () -> Void) -> (wall: Double, cpu: Double) {
            work()
            timed.withLock { $0.append(section) }
            return times[section] ?? (0, 0)
        }
    }

    /// Keeps each usage read the probe schedules, to run on the tests' usage queue when they choose.
    private final class UsageReads: Sendable {
        private let state = Mutex<(delays: [TimeInterval], pending: [@Sendable () -> Void])>(([], []))
        private let queue = DispatchQueue(label: "ProbeTests.usage")

        var delays: [TimeInterval] { state.withLock { $0.delays } }

        func schedule(after delay: TimeInterval, _ work: @escaping @Sendable () -> Void) {
            state.withLock {
                $0.delays.append(delay)
                $0.pending.append(work)
            }
        }

        /// Runs the reads scheduled so far, and any they schedule.
        func run() {
            while let next = state.withLock({ $0.pending.isEmpty ? nil : $0.pending.removeFirst() }) {
                queue.sync(execute: next)
            }
        }
    }

    private func onAnotherThread(_ work: @escaping @Sendable () -> Void) {
        let done = DispatchGroup()
        DispatchQueue.global().async(group: done, execute: work)
        done.wait()
    }

    /// Ends the session's next request while its usage is read, once, as a read that comes late.
    private func endingAnotherRequest(of session: FakeSession) -> @Sendable () -> Void {
        { [weak session] in
            session?.whileReadingUsage = nil
            session?.isResponding = true
            session?.isResponding = false
        }
    }

    /// Two requests, the first read after the second ended, with 250 input, 40 cached and 50 output between them.
    private func lateRead(of session: FakeSession) {
        session.usageSoFar = .init(input: 250, cached: 40, output: 50)
        session.whileReadingUsage = endingAnotherRequest(of: session)
        respond(session)
    }

    /// A session with a request on the main thread and one on another, then released.
    private func liveTwoRequestsOnTwoThreads(_ sut: Probe) {
        var session: FakeSession? = FakeSession()
        sut.register(session!, slot: 0)
        respond(session!)
        onAnotherThread { [session] in
            session?.isResponding = true
            session?.isResponding = false
        }
        drain()
        session = nil
        drain()
        drain()
    }

    private func respond(_ session: FakeSession) {
        session.isResponding = true
        session.isResponding = false
    }

    private func time(_ seconds: TimeInterval) -> Date {
        now + seconds
    }

    private func event(_ payload: ProbeEvent.Payload, at seconds: TimeInterval = 0) -> ProbeEvent {
        ProbeEvent(time: time(seconds), origin: origin, payload: payload)
    }

    private final class Connections: ProbeEventSink, Sendable {
        private let state = Mutex<
            (paths: [String], report: ProbeClient.StatusReport?, stateHandler: ProbeClient.StateHandler?, sent: [(event: ProbeEvent, queue: String)])
        >(([], nil, nil, []))
        private let sendingACompletion = Mutex<(@Sendable () -> Void)?>(nil)

        /// Runs as each `request.completed` is sent.
        var whileSendingACompletion: (@Sendable () -> Void)? {
            get { sendingACompletion.withLock { $0 } }
            set { sendingACompletion.withLock { $0 = newValue } }
        }

        var paths: [String] { state.withLock { $0.paths } }
        var statusReport: ProbeClient.StatusReport? { state.withLock { $0.report } }
        var stateHandler: ProbeClient.StateHandler? { state.withLock { $0.stateHandler } }
        var sent: [ProbeEvent] { state.withLock { $0.sent.map(\.event) } }
        /// The label of the queue each event was sent from.
        var sendingQueues: [String] { state.withLock { $0.sent.map(\.queue) } }
        var sessionEvents: [ProbeEvent] {
            sent.filter { if case .status = $0.payload { false } else { true } }
        }
        var setupMeasurements: [ProbeEvent.SetupMeasured] {
            sent.compactMap { if case .setupMeasured(let measured) = $0.payload { measured } else { nil } }
        }
        var overflows: [ProbeEvent.Payload] {
            sent.map(\.payload).filter { if case .contextExceeded = $0 { true } else { false } }
        }
        var completedFailed: [Bool] {
            sent.compactMap { event in
                if case .requestCompleted(let completed) = event.payload { completed.failed } else { nil }
            }
        }
        var completedUsage: [ProbeEvent.Usage?] {
            sent.compactMap { event -> ProbeEvent.Usage?? in
                if case .requestCompleted(let completed) = event.payload { .some(completed.usage) } else { nil }
            }
        }
        var requestEvents: [ProbeEvent] {
            sent.filter {
                switch $0.payload {
                case .requestStarted, .requestCompleted: true
                default: false
                }
            }
        }

        func connect(path: String, statusReport: @escaping ProbeClient.StatusReport, stateHandler: @escaping ProbeClient.StateHandler)
            -> any ProbeEventSink
        {
            state.withLock {
                $0.paths.append(path)
                $0.report = statusReport
                $0.stateHandler = stateHandler
            }
            return self
        }

        func send(_ event: ProbeEvent) {
            let queue = currentQueueLabel()
            state.withLock { $0.sent.append((event, queue)) }
            if case .requestCompleted = event.payload { whileSendingACompletion?() }
        }
    }
}

extension ProbeEvent {
    fileprivate var isCompletion: Bool {
        if case .requestCompleted = payload { true } else { false }
    }

    fileprivate var completedText: ProbeEvent.Text? {
        if case .requestCompleted(let completed) = payload { completed.text } else { nil }
    }
}
