import Foundation

/// The probe in the process it was injected into, reporting to Brim from start-up on.
///
/// All its state is on its own serial queue.
public final class Probe: @unchecked Sendable {
    /// Opens the connection to Brim's socket at `path`, reporting with `statusReport` on each connection.
    public typealias Connect = @Sendable (_ path: String, _ statusReport: @escaping ProbeClient.StatusReport) -> any ProbeEventSink

    private let environment: [String: String]
    private let origin: ProbeEvent.Origin
    private let queue: DispatchQueue
    private let clock: @Sendable () -> Date
    private let connect: Connect
    private var sink: (any ProbeEventSink)?
    private var sessionCount = 0
    private var sessions: [String: TrackedSession] = [:]

    public init(
        environment: [String: String],
        origin: ProbeEvent.Origin,
        queue: DispatchQueue = DispatchQueue(label: "sh.brim.probe", qos: .utility),
        clock: @escaping @Sendable () -> Date = Date.init,
        connect: @escaping Connect = { ProbeClient(path: $0, statusReport: $1) }
    ) {
        self.environment = environment
        self.origin = origin
        self.queue = queue
        self.clock = clock
        self.connect = connect
    }

    /// Connects to Brim and reports `loaded`, then `status`, which each later connection is told first.
    public func start(_ status: ProbeEvent.Status) {
        queue.async { [self] in
            if let path = ProbeSocketPath.path(in: environment) {
                let (origin, clock) = (origin, clock)
                sink = connect(path) { dropped in
                    var report = status
                    report.dropped = dropped
                    return ProbeEvent(time: clock(), origin: origin, payload: .status(report))
                }
            }
            send(.status(.init(state: .loaded, runtime: status.runtime, dropped: 0)))
            send(.status(status))
        }
    }

    /// Follows `session`, called on the thread that made it, from inside its initialiser.
    public func register(_ session: some ProbeSession) {
        let tracked = TrackedSession(session)
        queue.async { [self] in
            sessionCount += 1
            tracked.id = "\(origin.pid)-\(sessionCount)"
            sessions[tracked.id] = tracked
            send(.sessionStarted(session: tracked.id, model: "system", contextSize: nil))
        }
    }

    private func send(_ payload: ProbeEvent.Payload) {
        sink?.send(ProbeEvent(time: clock(), origin: origin, payload: payload))
    }
}

/// A session the probe follows, held weakly so the app's references alone decide its life.
private final class TrackedSession: @unchecked Sendable {
    weak var session: (any ProbeSession)?
    /// Set on the probe's queue.
    var id = ""

    init(_ session: any ProbeSession) {
        self.session = session
    }
}
