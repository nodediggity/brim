import BrimProbeCore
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

    func test_register_startsTheSessionWithAnIdFromThePid() {
        let (sut, connections) = makeStartedSUT()
        let session = FakeSession()

        sut.register(session)
        drain()

        XCTAssertEqual(connections.sessionEvents, [event(.sessionStarted(session: "4242-1", model: "system", contextSize: nil))])
    }

    func test_register_numbersEachSessionInTurn() {
        let (sut, connections) = makeStartedSUT()
        let sessions = [FakeSession(), FakeSession(), FakeSession()]

        sessions.forEach(sut.register)
        drain()

        XCTAssertEqual(connections.sessionEvents.map(\.payload), ["4242-1", "4242-2", "4242-3"].map {
            .sessionStarted(session: $0, model: "system", contextSize: nil)
        })
    }

    func test_register_sendsOnItsQueueNotTheCallers() {
        let (sut, connections) = makeStartedSUT()
        let session = FakeSession()
        queue.suspend()

        sut.register(session)

        XCTAssertEqual(connections.sessionEvents, [])
        queue.resume()
        drain()
        XCTAssertEqual(connections.sessionEvents.count, 1)
    }

    func test_register_doesntKeepTheSessionAlive() {
        let (sut, _) = makeStartedSUT()
        var session: FakeSession? = FakeSession()
        weak let registered = session

        sut.register(session!)
        drain()
        session = nil

        XCTAssertNil(registered)
    }

    // MARK: - Helpers

    private final class FakeSession: ProbeSession {
        var isResponding = false
    }

    private let origin = ProbeEvent.Origin(udid: "6D2C-11", pid: 4242, bundleID: "com.example.notes", process: "Notes")
    private let now = Date(timeIntervalSince1970: 1_760_178_000)
    private let queue = DispatchQueue(label: "ProbeTests")

    private func makeSUT(environment: [String: String] = ["BRIM_SOCKET": "/tmp/probe.sock"]) -> (Probe, Connections) {
        let connections = Connections()
        let now = now
        let sut = Probe(environment: environment, origin: origin, queue: queue, clock: { now }, connect: connections.connect)
        trackForMemoryLeaks(sut)
        return (sut, connections)
    }

    private func makeStartedSUT() -> (Probe, Connections) {
        let (sut, connections) = makeSUT()
        sut.start(.init(state: .hooked, runtime: "iOS 27.1"))
        return (sut, connections)
    }

    private func drain() {
        queue.sync {}
    }

    private func event(_ payload: ProbeEvent.Payload) -> ProbeEvent {
        ProbeEvent(time: now, origin: origin, payload: payload)
    }

    private final class Connections: ProbeEventSink, Sendable {
        private let state = Mutex<(paths: [String], report: ProbeClient.StatusReport?, sent: [ProbeEvent])>(([], nil, []))

        var paths: [String] { state.withLock { $0.paths } }
        var statusReport: ProbeClient.StatusReport? { state.withLock { $0.report } }
        var sent: [ProbeEvent] { state.withLock { $0.sent } }
        var sessionEvents: [ProbeEvent] {
            sent.filter { if case .status = $0.payload { false } else { true } }
        }

        func connect(path: String, statusReport: @escaping ProbeClient.StatusReport) -> any ProbeEventSink {
            state.withLock {
                $0.paths.append(path)
                $0.report = statusReport
            }
            return self
        }

        func send(_ event: ProbeEvent) {
            state.withLock { $0.sent.append(event) }
        }
    }
}
