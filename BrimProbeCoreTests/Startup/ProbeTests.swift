import BrimProbeCore
import Observation
import Synchronization
import XCTest

@MainActor
final class ProbeTests: XCTestCase {
    func test_start_sendsLoadedThenItsStatus() {
        let (sut, connections) = makeSUT()

        sut.start(.init(state: .hooked, detail: "init (table 27.0)", runtime: "iOS 27.1"))
        drain()

        XCTAssertEqual(connections.sent, [
            event(.status(.init(state: .loaded, runtime: "iOS 27.1", dropped: 0))),
            event(.status(.init(state: .hooked, detail: "init (table 27.0)", runtime: "iOS 27.1"))),
        ])
    }

    func test_start_connectsToTheSocketItsEnvironmentNames() {
        let (sut, connections) = makeSUT(environment: ["BRIM_SOCKET": "/tmp/brim/probe.sock"])

        sut.start(.init(state: .disabled, detail: "BRIM_PROBE_DISABLED=1", runtime: "iOS 27.1"))
        drain()

        XCTAssertEqual(connections.paths, ["/tmp/brim/probe.sock"])
    }

    func test_start_reportsItsStatusWithTheDropsOnEveryConnection() throws {
        let (sut, connections) = makeSUT()

        sut.start(.init(state: .disabled, detail: "BRIM_PROBE_DISABLED=1", runtime: "iOS 27.1"))
        drain()

        let report = try XCTUnwrap(connections.statusReport)
        XCTAssertEqual(report(3), event(.status(.init(state: .disabled, detail: "BRIM_PROBE_DISABLED=1", runtime: "iOS 27.1", dropped: 3))))
    }

    func test_start_withoutASocketConnectsToNothing() {
        let (sut, connections) = makeSUT(environment: [:])

        sut.start(.init(state: .hooked, runtime: "iOS 27.1"))
        drain()

        XCTAssertEqual(connections.paths, [])
    }

    func test_start_logsItsProcessAndStatus() {
        let (sut, _, log) = makeSUTWithLog()

        sut.start(.init(state: .hooked, detail: "init (table 27.0)", runtime: "iOS 27.1"))
        drain()

        XCTAssertEqual(log.lines(containing: "loaded"), ["Brim probe loaded pid=4242 udid=6D2C-11 socket=/tmp/probe.sock hooked: init (table 27.0)"])
    }

    func test_start_logsWhatItHasNotAsADash() {
        let origin = ProbeEvent.Origin(udid: nil, pid: 4242, bundleID: nil, process: "Notes")
        let (sut, _, log) = makeSUTWithLog(environment: [:], origin: origin)

        sut.start(.init(state: .degraded))
        drain()

        XCTAssertEqual(log.lines(containing: "loaded"), ["Brim probe loaded pid=4242 udid=- socket=- degraded"])
    }

    func test_start_logsTheConnectionComingUpAndGoingDown() throws {
        let (sut, connections, log) = makeSUTWithLog()
        sut.start(.init(state: .hooked, runtime: "iOS 27.1"))
        drain()
        let stateHandler = try XCTUnwrap(connections.stateHandler)

        stateHandler(.connected(dropped: 3))
        stateHandler(.disconnected(reason: "write failed: Broken pipe (errno 32)"))

        XCTAssertEqual(log.lines(containing: "connected"), [
            "connected to Brim: 3 dropped",
            "disconnected from Brim: write failed: Broken pipe (errno 32)",
        ])
    }

    func test_register_logsTheSlotAndWhetherItWasOnTheMainThread() {
        let (sut, _, log) = makeStartedSUTWithLog()
        let onMain = FakeSession(), offMain = FakeSession()

        sut.register(onMain, slot: 2)
        onAnotherThread { sut.register(offMain, slot: 0) }
        drain()

        XCTAssertEqual(log.lines(containing: "created"), [
            "session 4242-1 created via slot 2 (main thread: true)",
            "session 4242-2 created via slot 0 (main thread: false)",
        ])
    }

    func test_isResponding_logsEachStartWithWhetherTheChangeWasOnTheMainThread() {
        let (sut, _, log) = makeStartedSUTWithLog()
        let session = FakeSession()
        sut.register(session, slot: 0)

        respond(session)
        onAnotherThread {
            session.isResponding = true
            session.isResponding = false
        }
        drain()

        XCTAssertEqual(log.lines(containing: "started"), [
            "4242-1-1 started (change on main thread: true)",
            "4242-1-2 started (change on main thread: false)",
        ])
    }

    func test_register_startsTheSessionWithAnIdFromThePid() {
        let (sut, connections) = makeStartedSUT()
        let session = FakeSession()

        sut.register(session, slot: 0)
        drain()

        XCTAssertEqual(connections.sessionEvents, [event(.sessionStarted(session: "4242-1", model: "system", contextSize: nil))])
    }

    func test_register_startsTheSessionAtTheTimeItWasMade() {
        let clock = TestClock()
        let (sut, connections) = makeStartedSUT(clock: clock)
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
        let (sut, connections) = makeStartedSUT()
        let sessions = [FakeSession(), FakeSession(), FakeSession()]

        sessions.forEach { sut.register($0, slot: 0) }
        drain()

        XCTAssertEqual(connections.sessionEvents.map(\.payload), ["4242-1", "4242-2", "4242-3"].map {
            .sessionStarted(session: $0, model: "system", contextSize: nil)
        })
    }

    func test_register_sendsOnItsQueueNotTheCallers() {
        let (sut, connections) = makeStartedSUT()
        let session = FakeSession()
        queue.suspend()

        sut.register(session, slot: 0)

        XCTAssertEqual(connections.sessionEvents, [])
        queue.resume()
        drain()
        XCTAssertEqual(connections.sessionEvents.count, 1)
    }

    func test_register_doesntKeepTheSessionAlive() {
        let (sut, _) = makeStartedSUT()
        var session: FakeSession? = FakeSession()
        weak let registered = session

        sut.register(session!, slot: 0)
        drain()
        session = nil

        XCTAssertNil(registered)
    }

    func test_register_endsTheSessionWhenTheAppReleasesIt() {
        let (sut, connections) = makeStartedSUT()
        var session: FakeSession? = FakeSession()
        sut.register(session!, slot: 0)
        drain()

        session = nil
        drain()

        XCTAssertEqual(connections.sessionEvents.map(\.payload), [
            .sessionStarted(session: "4242-1", model: "system", contextSize: nil),
            .sessionEnded(session: "4242-1"),
        ])
    }

    func test_register_endsOnlyTheReleasedSessionLoggingThoseStillLive() {
        let (sut, connections, log) = makeStartedSUTWithLog()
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
        let (sut, connections) = makeStartedSUT()
        drain()
        queue.suspend()

        sut.register(FakeSession(), slot: 0)
        queue.resume()
        drain()

        XCTAssertEqual(connections.sessionEvents.map(\.payload), [
            .sessionStarted(session: "4242-1", model: "system", contextSize: nil),
            .sessionEnded(session: "4242-1"),
        ])
    }

    func test_register_endsTheSessionAfterItsLastRequestIsCompleted() {
        let (sut, connections) = makeStartedSUT()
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

        XCTAssertEqual(connections.sessionEvents.map(\.payload), [
            .sessionStarted(session: "4242-1", model: "system", contextSize: nil),
            .requestStarted(session: "4242-1", request: "4242-1-1"),
            .requestCompleted(.init(session: "4242-1", request: "4242-1-1", durationMs: 0)),
            .sessionEnded(session: "4242-1"),
        ])
    }

    func test_isResponding_startsARequestAtTheChangeThatStartsIt() {
        let clock = TestClock()
        let (sut, connections) = makeStartedSUT(clock: clock)
        let session = FakeSession()
        sut.register(session, slot: 0)

        clock.advance(by: 1)
        session.isResponding = true
        drain()

        XCTAssertEqual(connections.requestEvents, [event(.requestStarted(session: "4242-1", request: "4242-1-1"), at: 1)])
    }

    func test_isResponding_completesTheRequestAtTheChangeThatEndsItWithItsDuration() {
        let clock = TestClock()
        let (sut, connections) = makeStartedSUT(clock: clock)
        let session = FakeSession()
        sut.register(session, slot: 0)

        clock.advance(by: 1)
        session.isResponding = true
        clock.advance(by: 0.25)
        session.isResponding = false
        drain()

        XCTAssertEqual(connections.requestEvents.last, event(.requestCompleted(.init(session: "4242-1", request: "4242-1-1", durationMs: 250)), at: 1.25))
    }

    func test_isResponding_numbersEachRequestOfASessionInTurn() {
        let (sut, connections) = makeStartedSUT()
        let first = FakeSession(), second = FakeSession()
        sut.register(first, slot: 0)
        sut.register(second, slot: 0)

        respond(first)
        respond(second)
        respond(first)
        drain()

        XCTAssertEqual(connections.requestEvents.map(\.payload), [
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
        let (sut, connections) = makeStartedSUT(clock: clock)
        let session = FakeSession()
        drain()
        queue.suspend()

        sut.register(session, slot: 0)
        clock.advance(by: 1)
        session.isResponding = true
        clock.advance(by: 5)
        queue.resume()
        drain()

        XCTAssertEqual(connections.sessionEvents.map(\.payload), [
            .sessionStarted(session: "4242-1", model: "system", contextSize: nil),
            .requestStarted(session: "4242-1", request: "4242-1-1"),
        ])
        XCTAssertEqual(connections.requestEvents.map(\.time), [time(1)])
    }

    func test_isResponding_keepsTheSessionAliveUntilItsRequestIsCompleted() {
        let (sut, connections) = makeStartedSUT()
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
        let (sut, _, log) = makeStartedSUTWithLog()
        let busy = FakeSession(), idle = FakeSession()
        sut.register(busy, slot: 0)
        sut.register(idle, slot: 0)
        busy.isResponding = true

        sut.sawOverflow(.init(tokenCount: 4_089, contextSize: 4_096, at: time(1)))
        drain()

        XCTAssertEqual(log.lines(containing: "overflow"), ["context overflow thrown: tokenCount=4089 contextSize=4096 (1 request(s) in flight)"])
    }

    func test_sawOverflow_logsAnOverflowWithoutCountsAsMinusOne() {
        let (sut, _, log) = makeStartedSUTWithLog()

        sut.sawOverflow(.init(at: time(1)))
        drain()

        XCTAssertEqual(log.lines(containing: "overflow"), ["context overflow thrown: tokenCount=-1 contextSize=-1 (0 request(s) in flight)"])
    }

    func test_sawOverflow_countsTheRequestsInFlightAsTheQueueSeesThem() {
        let (sut, _, log) = makeStartedSUTWithLog()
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

        XCTAssertEqual(log.lines(containing: "overflow"), [
            "context overflow thrown: tokenCount=-1 contextSize=-1 (1 request(s) in flight)",
            "context overflow thrown: tokenCount=-1 contextSize=-1 (0 request(s) in flight)",
        ])
    }

    func test_sendsAndLogsOnlyFromItsQueue() {
        let (sut, connections, log) = makeStartedSUTWithLog()
        var session: FakeSession? = FakeSession()
        sut.register(session!, slot: 0)
        respond(session!)
        sut.sawOverflow(.init(at: time(1)))
        drain()
        session = nil
        drain()

        XCTAssertEqual(connections.sent.map(\.payload).count, 6, "Expected a session's whole life")
        XCTAssertEqual(Set(connections.sendingQueues), ["ProbeTests"])
        XCTAssertEqual(log.lines.count, 5, "Expected a session's whole life")
        XCTAssertEqual(Set(log.queues), ["ProbeTests"])
    }

    // MARK: - Helpers

    @Observable
    fileprivate final class FakeSession: ProbeSession, @unchecked Sendable {
        var isResponding = false
    }

    private final class TestClock: Sendable {
        private let elapsed = Mutex<TimeInterval>(0)

        func advance(by seconds: TimeInterval) {
            elapsed.withLock { $0 += seconds }
        }

        func now(from start: Date) -> Date {
            start + elapsed.withLock { $0 }
        }
    }

    private let origin = ProbeEvent.Origin(udid: "6D2C-11", pid: 4242, bundleID: "com.example.notes", process: "Notes")
    private let now = Date(timeIntervalSince1970: 1_760_178_000)
    private let queue = DispatchQueue(label: "ProbeTests")

    private func makeSUT(environment: [String: String] = ["BRIM_SOCKET": "/tmp/probe.sock"], clock: TestClock = TestClock()) -> (Probe, Connections) {
        let (sut, connections, _) = makeSUTWithLog(environment: environment, clock: clock)
        return (sut, connections)
    }

    private func makeSUTWithLog(
        environment: [String: String] = ["BRIM_SOCKET": "/tmp/probe.sock"], origin: ProbeEvent.Origin? = nil, clock: TestClock = TestClock()
    ) -> (Probe, Connections, LogSpy) {
        let connections = Connections()
        let log = LogSpy()
        let now = now
        let sut = Probe(environment: environment, origin: origin ?? self.origin, queue: queue, clock: { clock.now(from: now) }, connect: connections.connect, log: log)
        trackForMemoryLeaks(sut)
        return (sut, connections, log)
    }

    private func makeStartedSUTWithLog() -> (Probe, Connections, LogSpy) {
        let (sut, connections, log) = makeSUTWithLog()
        sut.start(.init(state: .hooked, runtime: "iOS 27.1"))
        return (sut, connections, log)
    }

    private func makeStartedSUT(clock: TestClock = TestClock()) -> (Probe, Connections) {
        let (sut, connections) = makeSUT(clock: clock)
        sut.start(.init(state: .hooked, runtime: "iOS 27.1"))
        return (sut, connections)
    }

    private func drain() {
        queue.sync {}
    }

    private func onAnotherThread(_ work: @escaping @Sendable () -> Void) {
        let done = DispatchGroup()
        DispatchQueue.global().async(group: done, execute: work)
        done.wait()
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

        var paths: [String] { state.withLock { $0.paths } }
        var statusReport: ProbeClient.StatusReport? { state.withLock { $0.report } }
        var stateHandler: ProbeClient.StateHandler? { state.withLock { $0.stateHandler } }
        var sent: [ProbeEvent] { state.withLock { $0.sent.map(\.event) } }
        /// The label of the queue each event was sent from.
        var sendingQueues: [String] { state.withLock { $0.sent.map(\.queue) } }
        var sessionEvents: [ProbeEvent] {
            sent.filter { if case .status = $0.payload { false } else { true } }
        }
        var requestEvents: [ProbeEvent] {
            sent.filter {
                switch $0.payload {
                case .requestStarted, .requestCompleted: true
                default: false
                }
            }
        }

        func connect(path: String, statusReport: @escaping ProbeClient.StatusReport, stateHandler: @escaping ProbeClient.StateHandler) -> any ProbeEventSink {
            state.withLock {
                $0.paths.append(path)
                $0.report = statusReport
                $0.stateHandler = stateHandler
            }
            return self
        }

        func send(_ event: ProbeEvent) {
            let queue = String(cString: __dispatch_queue_get_label(nil))
            state.withLock { $0.sent.append((event, queue)) }
        }
    }
}
