import Foundation
import Synchronization

/// The probe in the process it was injected into, reporting to Brim from start-up on.
///
/// All its state is on its own serial queue.
public final class Probe: @unchecked Sendable {
    /// Opens the connection to Brim's socket at `path`, reporting with `statusReport` on each connection and telling
    /// `stateHandler` when it comes up or goes down.
    public typealias Connect = @Sendable (
        _ path: String, _ statusReport: @escaping ProbeClient.StatusReport, _ stateHandler: @escaping ProbeClient.StateHandler
    ) -> any ProbeEventSink

    private let environment: [String: String]
    private let origin: ProbeEvent.Origin
    private let queue: DispatchQueue
    private let transcriptQueue: DispatchQueue
    /// Set by `BRIM_CAPTURE_TEXT=1`, which Brim passes when its capture setting is on.
    private let captureText: Bool
    private let clock: @Sendable () -> Date
    private let connect: Connect
    private let log: any ProbeLog
    private var sink: (any ProbeEventSink)?
    private var sessionCount = 0
    private var sessions: [String: TrackedSession] = [:]
    private var overflows = OverflowTracker()

    public init(
        environment: [String: String],
        origin: ProbeEvent.Origin,
        queue: DispatchQueue = DispatchQueue(label: "sh.brim.probe", qos: .utility),
        transcriptQueue: DispatchQueue = DispatchQueue(label: "sh.brim.probe.transcript", qos: .utility),
        clock: @escaping @Sendable () -> Date = Date.init,
        connect: @escaping Connect = { ProbeClient(path: $0, statusReport: $1, stateHandler: $2) },
        log: any ProbeLog = SystemProbeLog()
    ) {
        self.environment = environment
        self.origin = origin
        self.queue = queue
        self.transcriptQueue = transcriptQueue
        captureText = environment["BRIM_CAPTURE_TEXT"] == "1"
        self.clock = clock
        self.connect = connect
        self.log = log
    }

    /// Connects to Brim and reports `loaded`, then `status`, which each later connection is told first.
    public func start(_ status: ProbeEvent.Status) {
        let status = reporting(status)
        queue.async { [self] in
            let path = ProbeSocketPath.path(in: environment)
            log.notice("Brim probe loaded pid=\(origin.pid) udid=\(origin.udid ?? "-") socket=\(path ?? "-") \(status.state.rawValue)"
                + (status.detail.map { ": \($0)" } ?? ""))
            if let path {
                let (origin, clock, log) = (origin, clock, log)
                sink = connect(path, { dropped in
                    var report = status
                    report.dropped = dropped
                    return ProbeEvent(time: clock(), origin: origin, payload: .status(report))
                }, { change in
                    switch change {
                    case let .connected(dropped): log.notice("connected to Brim: \(dropped) dropped")
                    case let .disconnected(reason): log.notice("disconnected from Brim: \(reason)")
                    }
                })
            }
            send(.status(.init(state: .loaded, runtime: status.runtime, dropped: 0)))
            send(.status(status))
        }
    }

    private func reporting(_ status: ProbeEvent.Status) -> ProbeEvent.Status {
        guard captureText else { return status }
        var status = status
        status.detail = status.detail.map { "\($0); text capture on" } ?? "text capture on"
        return status
    }

    /// Follows `session`, which the initialiser routed through `slot` returned, called on the thread that made it, from
    /// inside the initialiser.
    public func register(_ session: some ProbeSession, slot: Int) {
        let tracked = TrackedSession(session)
        // A session can start from an earlier transcript, whose requests aren't its own. Read before the app can add a prompt.
        if captureText { tracked.transcriptIndex = session.transcript.count }
        let (time, onMainThread) = (clock(), Thread.isMainThread)
        queue.async { [self] in
            sessionCount += 1
            tracked.id = "\(origin.pid)-\(sessionCount)"
            sessions[tracked.id] = tracked
            log.notice("session \(tracked.id) created via slot \(slot) (main thread: \(onMainThread))")
            send(.sessionStarted(session: tracked.id, model: "system", contextSize: nil), at: time)
        }
        // Queued after the start, so the id is set by the time the end is handled.
        DeallocationObserver.observe(session) { [self] in
            queue.async { [self] in end(tracked) }
        }
        // Before returning to the app, so its first request isn't missed.
        observe(tracked)
    }

    /// Takes an overflow thrown on any thread, with no session attached.
    public func sawOverflow(_ overflow: OverflowTracker.Overflow) {
        queue.async { [self] in
            let inFlight = sessions.values.count(where: \.inFlight)
            log.notice("context overflow thrown: tokenCount=\(overflow.tokenCount ?? -1) contextSize=\(overflow.contextSize ?? -1) (\(inFlight) request(s) in flight)")
            overflows.record(overflow, requestsInFlight: inFlight)
        }
    }

    private func observe(_ tracked: TrackedSession) {
        tracked.session?.onRespondingChange { [self] in boundary(of: tracked) }
    }

    /// Runs on the thread changing `isResponding`, so it only counts, hands off and observes again.
    private func boundary(of tracked: TrackedSession) {
        let time = clock()
        switch tracked.mark(at: time) {
        case let .started(number):
            let onMainThread = Thread.isMainThread
            queue.async { [self] in
                tracked.inFlight = true
                let request = "\(tracked.id)-\(number)"
                log.notice("\(request) started (change on main thread: \(onMainThread))")
                send(.requestStarted(session: tracked.id, request: request), at: time)
            }
        case let .ended(number, start):
            // The app often drops its session as its last response returns.
            nonisolated(unsafe) let session = tracked.session
            queue.async { [self] in
                tracked.inFlight = false
                let durationMs = time.timeIntervalSince(start) * 1_000
                let completed = ProbeEvent.RequestCompleted(session: tracked.id, request: "\(tracked.id)-\(number)", durationMs: durationMs)
                guard captureText, let session else {
                    send(.requestCompleted(completed), at: time)
                    return
                }
                nonisolated(unsafe) let reading = session
                transcriptQueue.async { [self] in
                    let transcript = reading.transcript
                    queue.async { [self] in
                        var completed = completed
                        let captured = TextCapture.request(in: transcript, from: tracked.transcriptIndex)
                        completed.text = captured.text
                        tracked.transcriptIndex = captured.next
                        send(.requestCompleted(completed), at: time)
                    }
                }
            }
        }
        // At once, as a request ending and the next starting can be milliseconds apart.
        observe(tracked)
    }

    private func end(_ tracked: TrackedSession) {
        guard sessions.removeValue(forKey: tracked.id) != nil else { return }
        log.notice("session \(tracked.id) ended (\(sessions.count) live)")
        send(.sessionEnded(session: tracked.id))
    }

    private func send(_ payload: ProbeEvent.Payload, at time: Date? = nil) {
        sink?.send(ProbeEvent(time: time ?? clock(), origin: origin, payload: payload))
    }
}

/// A session the probe follows, held weakly so the app's references alone decide its life.
private final class TrackedSession: @unchecked Sendable {
    /// Where a change of `isResponding` leaves the session's requests.
    enum Boundary {
        case started(Int)
        case ended(Int, startedAt: Date)
    }

    weak var session: (any ProbeSession)?
    /// Set on the probe's queue.
    var id = ""
    /// Set on the probe's queue, in step with the overflows handed to it.
    var inFlight = false
    /// Where the next request's text starts in the transcript; set on the probe's queue.
    var transcriptIndex = 0
    private let changes = Mutex<(count: Int, start: Date)>((0, .distantPast))

    init(_ session: any ProbeSession) {
        self.session = session
    }

    /// Counts a change of `isResponding` without reading it, since it alternates: odd changes start a request, even ones end it.
    func mark(at time: Date) -> Boundary {
        changes.withLock { changes in
            changes.count += 1
            if changes.count % 2 == 1 {
                changes.start = time
                return .started((changes.count + 1) / 2)
            }
            return .ended(changes.count / 2, startedAt: changes.start)
        }
    }
}
