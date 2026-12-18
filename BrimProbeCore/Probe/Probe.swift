import Foundation
import Synchronization

/// The probe in the process it was injected into, reporting to Brim from start-up on.
///
/// All its state is on its own serial queue.
public final class Probe: @unchecked Sendable {
    /// Opens the connection to Brim's socket at `path`, reporting with `statusReport` on each connection and telling
    /// `stateHandler` when it comes up or goes down.
    public typealias Connect =
        @Sendable (
            _ path: String, _ statusReport: @escaping ProbeClient.StatusReport, _ stateHandler: @escaping ProbeClient.StateHandler
        ) -> any ProbeEventSink
    /// Runs `work` on the queue that reads usage, `delay` seconds from now.
    public typealias ScheduleUsageRead = @Sendable (_ delay: TimeInterval, _ work: @escaping @Sendable () -> Void) -> Void

    private let environment: [String: String]
    private let origin: ProbeEvent.Origin
    private let model: any ProbeModel
    private let queue: DispatchQueue
    private let transcriptQueue: DispatchQueue
    private let contextSizeQueue: DispatchQueue
    /// Set by `BRIM_CAPTURE_TEXT=1`, which Brim passes when its capture setting is on.
    private let captureText: Bool
    /// How long each request's end holds the probe's queue, to test what waits behind it. Debug builds only.
    private let testStall: TimeInterval
    private let clock: @Sendable () -> Date
    private let connect: Connect
    private let readUsage: ScheduleUsageRead
    private let stopwatch: any ProbeStopwatch
    private let log: any ProbeLog
    private var sink: (any ProbeEventSink)?
    private var sessionCount = 0
    private var sessions: [String: TrackedSession] = [:]
    private var overflows = OverflowTracker()
    /// Off with `BRIM_PROBE_MEASURE_SETUP=0`, and where the model can't count.
    private var setupMeter: SetupMeter?
    /// Off where the model can't count.
    private var transcriptMeter: TranscriptMeter?
    /// Off where the model can't count.
    private var toolLoopMeter: ToolLoopMeter?
    /// Known once a lookup gives more than 0, and kept for the process's life.
    private var contextSize: Int?
    private var lookingUpContextSize = false
    private var nextContextSizeLookup = Date.distantPast
    private var contextSizeRetryDelay: TimeInterval = 2
    /// The probe's work on the app's threads since the process started, per section.
    private var overhead: [OverheadSection: (wall: OverheadStatistics, cpu: OverheadStatistics, onMainThread: Int)] = [:]

    public init(
        environment: [String: String],
        origin: ProbeEvent.Origin,
        model: any ProbeModel,
        queue: DispatchQueue = DispatchQueue(label: "sh.brim.probe", qos: .utility),
        transcriptQueue: DispatchQueue = DispatchQueue(label: "sh.brim.probe.transcript", qos: .utility),
        contextSizeQueue: DispatchQueue = DispatchQueue(label: "sh.brim.probe.context-size", qos: .utility),
        clock: @escaping @Sendable () -> Date = Date.init,
        chain: CountingChain = CountingChain(),
        connect: @escaping Connect = { ProbeClient(path: $0, statusReport: $1, stateHandler: $2) },
        readUsage: ScheduleUsageRead? = nil,
        stopwatch: any ProbeStopwatch = SignpostStopwatch(),
        log: any ProbeLog = SystemProbeLog()
    ) {
        self.environment = environment
        self.origin = origin
        self.model = model
        self.queue = queue
        self.transcriptQueue = transcriptQueue
        self.contextSizeQueue = contextSizeQueue
        captureText = environment["BRIM_CAPTURE_TEXT"] == "1"
        #if DEBUG
            testStall = environment["BRIM_PROBE_TEST_STALL_MS"].flatMap(Double.init).map { max($0, 0) / 1_000 } ?? 0
        #else
            testStall = 0
        #endif
        self.clock = clock
        self.connect = connect
        self.readUsage = readUsage ?? { delay, work in usageQueue.asyncAfter(deadline: .now() + delay, execute: work) }
        self.stopwatch = stopwatch
        self.log = log
        guard model.countsTokens else { return }
        // The meters count on the model the app is using, so one count runs at a time.
        if environment["BRIM_PROBE_MEASURE_SETUP"] != "0" {
            setupMeter = SetupMeter(
                queue: queue, transcriptQueue: transcriptQueue, chain: chain, model: model, clock: clock, log: log,
                report: { [weak self] in self?.send(.setupMeasured($0)) })
        }
        transcriptMeter = TranscriptMeter(
            queue: queue, transcriptQueue: transcriptQueue, chain: chain, model: model, clock: clock, log: log,
            report: { [weak self] in self?.send(.transcriptMeasured(session: $0, tokens: $1, entries: $2)) })
        toolLoopMeter = ToolLoopMeter(queue: queue, chain: chain, model: model, log: log)
    }

    /// Connects to Brim and reports `loaded`, then `status`, which each later connection is told first.
    public func start(_ status: ProbeEvent.Status) {
        let status = reporting(status)
        queue.async { [self] in
            let path = ProbeSocketPath.path(in: environment)
            log.notice(
                "Brim probe loaded pid=\(origin.pid) udid=\(origin.udid ?? "-") socket=\(path ?? "-") \(status.state.rawValue)"
                    + (status.detail.map { ": \($0)" } ?? ""))
            if let path {
                let (origin, clock, log) = (origin, clock, log)
                sink = connect(
                    path,
                    { dropped in
                        var report = status
                        report.dropped = dropped
                        return ProbeEvent(time: clock(), origin: origin, payload: .status(report))
                    },
                    { change in
                        switch change {
                        case .connected(let dropped): log.notice("connected to Brim: \(dropped) dropped")
                        case .disconnected(let reason): log.notice("disconnected from Brim: \(reason)")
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
        timed(.register) {
            let tracked = TrackedSession(session)
            // A session can start from an earlier transcript, whose requests aren't its own. Read before the app can add a prompt.
            tracked.transcriptIndex = session.transcript.count
            let (time, onMainThread) = (clock(), Thread.isMainThread)
            queue.async { [self] in
                sessionCount += 1
                tracked.id = "\(origin.pid)-\(sessionCount)"
                sessions[tracked.id] = tracked
                log.notice("session \(tracked.id) created via slot \(slot) (main thread: \(onMainThread))")
                send(.sessionStarted(session: tracked.id, model: "system", contextSize: contextSize), at: time)
            }
            // Queued after the start, so the id is set by the time the end is handled. The overhead is logged once
            // the deallocation's own time is in, which the probe's queue can take after the end.
            DeallocationObserver.observe(session) { [self] in
                timed(.deallocation, { queue.async { [self] in end(tracked) } }, then: { [self] in logOverhead() })
            }
            // Before returning to the app, so its first request isn't missed.
            observe(tracked)
        }
    }

    /// Takes an overflow thrown on any thread, with no session attached.
    public func sawOverflow(_ overflow: OverflowTracker.Overflow) {
        queue.async { [self] in
            let inFlight = sessions.values.count(where: \.inFlight)
            log.notice(
                "context overflow thrown: tokenCount=\(overflow.tokenCount ?? -1) contextSize=\(overflow.contextSize ?? -1) (\(inFlight) request(s) in flight)"
            )
            overflows.record(overflow, requestsInFlight: inFlight)
        }
    }

    private func observe(_ tracked: TrackedSession) {
        tracked.session?.onRespondingChange { [self] in timed(.requestBoundary) { boundary(of: tracked) } }
    }

    /// Runs on the thread changing `isResponding`, so it only counts, hands off and observes again.
    private func boundary(of tracked: TrackedSession) {
        let time = clock()
        switch tracked.mark(at: time) {
        case .started(let number):
            let onMainThread = Thread.isMainThread
            queue.async { [self] in
                tracked.inFlight = true
                let request = "\(tracked.id)-\(number)"
                log.notice("\(request) started (change on main thread: \(onMainThread))")
                send(.requestStarted(session: tracked.id, request: request), at: time)
                lookUpContextSize()
            }
        case .ended(let number, let start):
            // The app often drops its session as its last response returns.
            nonisolated(unsafe) let session = tracked.session
            // In boundary order, so the next request's start is queued after it and before this one's usage arrives.
            queue.async { [testStall] in
                tracked.inFlight = false
                if testStall > 0 { Thread.sleep(forTimeInterval: testStall) }
            }
            // Usage is updated just after the change, and must be read before the next request ends.
            readUsage(0.02) { [self] in
                let snapshot = session?.usageSoFar.map { UsageLedger.Snapshot(usage: $0, requestsEnded: tracked.requestsEnded) }
                let readAt = clock()
                queue.async { [self] in
                    finish(tracked, session: session, request: number, startedAt: start, endedAt: time, snapshot: snapshot, readAt: readAt)
                }
            }
        }
        // At once, as a request ending and the next starting can be milliseconds apart.
        observe(tracked)
    }

    private func finish(
        _ tracked: TrackedSession, session: (any ProbeSession)?, request number: Int, startedAt start: Date, endedAt time: Date,
        snapshot: UsageLedger.Snapshot?, readAt: Date
    ) {
        let began = clock()
        let request = "\(tracked.id)-\(number)"
        lookUpContextSize()
        var completed = ProbeEvent.RequestCompleted(
            session: tracked.id, request: request, durationMs: time.timeIntervalSince(start) * 1_000, contextSize: contextSize)
        let usageReading = snapshot.map { tracked.ledger.record(request: number, $0) }
        if let snapshot, let usageReading {
            let timing = "read +\(milliseconds(from: time, to: readAt)) ms, queued \(milliseconds(from: readAt, to: clock())) ms"
            let cumulative = "cumulative input=\(snapshot.usage.input) output=\(snapshot.usage.output)"
            switch usageReading {
            case .usage(let usage):
                completed.usage = usage
                log.notice("\(request) usage Δ input=\(usage.input) output=\(usage.output) \(usage.exactness.rawValue) (\(cumulative); \(timing))")
            case .unchanged:
                log.notice("\(request) usage unchanged (\(cumulative); \(timing))")
            case .unattributed:
                log.error(
                    "\(request) usage read +\(milliseconds(from: time, to: readAt)) ms, after request \(snapshot.requestsEnded) ended: its share goes to a later request as estimated"
                )
            }
        }
        // Known only where there's usage: a failed request adds none.
        let failed = usageReading == .unchanged
        let overflow = overflows.take(requestStartedAt: start, endedAt: time, hadUsage: usageReading != nil && !failed)
        if overflow != nil { log.notice("\(request) ended with a context overflow") }
        completed.failed = failed && overflow == nil
        let read = clock()
        // Without usage from the system, the transcript gives the request a number.
        let measuringTranscript = snapshot == nil
        // Only the transcript shows a tool loop, whose usage the system reports summed.
        guard captureText || snapshot != nil, let session else {
            complete(
                completed, overflow: overflow, of: tracked, session: session, measuringTranscript: measuringTranscript, at: time,
                began: began, steps: [("usage", read)])
            return
        }
        logHeld(request, began: began, steps: [("usage", read)])
        nonisolated(unsafe) let reading = session
        // Every completion of a session goes through the transcript's queue, so a failed request can't overtake the one before it.
        transcriptQueue.async { [self, completed, failed] in
            // A failed request added nothing to the transcript, so the next prompt there isn't its own.
            let transcript = failed ? nil : reading.transcript
            queue.async { [self] in
                let resumed = clock()
                var completed = completed
                if let transcript, let request = TranscriptRequest.at(tracked.transcriptIndex, in: transcript), request.isAnswered {
                    if captureText { completed.text = TextCapture.text(of: request) }
                    tracked.transcriptIndex = request.next
                    // The system sums the usage of each time the model ran, though the session holds only what the last left.
                    // The sum goes as estimated, so the request keeps a number if the count never comes.
                    if request.callsATool, let summed = completed.usage {
                        completed.usage?.exactness = .estimated
                        countToolLoop(of: completed, entries: request, session: reading, summed: summed, at: time)
                    }
                }
                let captured = clock()
                complete(
                    completed, overflow: overflow, of: tracked, session: reading, measuringTranscript: measuringTranscript, at: time,
                    began: resumed, steps: [("text", captured)])
            }
        }
    }

    /// Completes the request again once its usage is counted, at its end, so it's held as of then.
    private func countToolLoop(
        of completed: ProbeEvent.RequestCompleted, entries: TranscriptRequest, session: any ProbeSession, summed: ProbeEvent.Usage, at time: Date
    ) {
        guard let toolLoopMeter else {
            log.notice("\(completed.request) tool loop: the model can't count, so the sum stays, estimated")
            return
        }
        log.notice("\(completed.request) tool loop: counting what's held")
        let counted = ProbeEvent.RequestCompleted(
            session: completed.session, request: completed.request, durationMs: completed.durationMs, contextSize: completed.contextSize)
        toolLoopMeter.count(completed.request, of: entries, session: session, summed: summed) { [self] usage in
            var counted = counted
            counted.usage = usage
            send(.requestCompleted(counted), at: time)
        }
    }

    /// Sends the request's completion, then measures what follows from its end.
    private func complete(
        _ completed: ProbeEvent.RequestCompleted, overflow: OverflowTracker.Overflow?, of tracked: TrackedSession, session: (any ProbeSession)?,
        measuringTranscript: Bool, at time: Date, began: Date, steps: [(name: String, until: Date)]
    ) {
        if let overflow {
            // Before the request it ended, as the log source orders them.
            send(.contextExceeded(session: tracked.id, tokenCount: overflow.tokenCount, contextSize: overflow.contextSize ?? contextSize), at: time)
        }
        send(.requestCompleted(completed), at: time)
        let sent = clock()
        if let session, measuringTranscript { transcriptMeter?.requestEnded(tracked.id, session: session, request: completed.request) }
        let metered = clock()
        if let session { setupMeter?.requestEnded(tracked.id, session: session) }
        let ended = clock()
        logHeld(completed.request, began: began, steps: steps + [("events", sent), ("transcript meter", metered), ("setup meter", ended)])
    }

    /// Everything behind it on the queue waited, so says which step it was, each timed from the one before.
    private func logHeld(_ request: String, began: Date, steps: [(name: String, until: Date)]) {
        guard let ended = steps.last?.until, ended.timeIntervalSince(began) > 0.25 else { return }
        var from = began
        let shares = steps.map { step in
            defer { from = step.until }
            return "\(step.name) \(milliseconds(from: from, to: step.until))"
        }
        log.error("\(request) held the probe queue for \(milliseconds(from: began, to: ended)) ms: \(shares.joined(separator: ", "))")
    }

    /// Looks the model's context size up on its own queue, as it can block for seconds: while it's unknown, one lookup at a
    /// time, waiting longer after each lookup that gives none.
    private func lookUpContextSize() {
        guard contextSize == nil, !lookingUpContextSize, clock() >= nextContextSizeLookup else { return }
        lookingUpContextSize = true
        contextSizeQueue.async { [self] in
            let began = clock()
            let size = model.contextSize
            let took = milliseconds(from: began, to: clock())
            queue.async { [self] in
                lookingUpContextSize = false
                log.notice("context size lookup: \(size) after \(took) ms")
                guard size > 0 else {
                    nextContextSizeLookup = clock() + contextSizeRetryDelay
                    contextSizeRetryDelay = min(contextSizeRetryDelay * 2, 60)
                    return
                }
                contextSize = size
            }
        }
    }

    private func milliseconds(from start: Date, to end: Date) -> Int {
        Int((end.timeIntervalSince(start) * 1_000).rounded())
    }

    private func end(_ tracked: TrackedSession) {
        guard sessions.removeValue(forKey: tracked.id) != nil else { return }
        transcriptMeter?.sessionEnded(tracked.id)
        setupMeter?.sessionEnded(tracked.id)
        log.notice("session \(tracked.id) ended (\(sessions.count) live)")
        send(.sessionEnded(session: tracked.id))
    }

    /// Runs `work` on the app's thread, timed; the time goes to the probe's queue after, and `then` runs there once
    /// it's in.
    private func timed(_ section: OverheadSection, _ work: () -> Void, then: (@Sendable () -> Void)? = nil) {
        let taken = stopwatch.time(section.rawValue, work)
        let onMainThread = Thread.isMainThread
        queue.async { [self] in
            var entry = overhead[section] ?? (OverheadStatistics(), OverheadStatistics(), 0)
            entry.wall.add(taken.wall)
            entry.cpu.add(taken.cpu)
            if onMainThread { entry.onMainThread += 1 }
            overhead[section] = entry
            then?()
        }
    }

    /// Wall time far above CPU time means the app's thread was waiting, not working.
    private func logOverhead() {
        for section in OverheadSection.allCases {
            guard let entry = overhead[section] else { continue }
            log.notice(
                "overhead \(section.rawValue): n=\(entry.wall.count) wall p50/p95/max=\(percentiles(entry.wall))ms cpu=\(percentiles(entry.cpu))ms main-thread=\(entry.onMainThread)"
            )
        }
    }

    private func percentiles(_ statistics: OverheadStatistics) -> String {
        [50, 95, 100].map { String(format: "%.3f", statistics.percentile($0) ?? 0) }.joined(separator: "/")
    }

    private func send(_ payload: ProbeEvent.Payload, at time: Date? = nil) {
        sink?.send(ProbeEvent(time: time ?? clock(), origin: origin, payload: payload))
    }
}

/// The probe's work on the app's threads. The error hook runs on every throw, so it isn't timed.
private enum OverheadSection: String, CaseIterable {
    case register
    case requestBoundary = "request boundary"
    case deallocation
}

/// Apart from the probe's queue, so a read waiting behind other work there can't come after the next request has ended;
/// serial, so the reads hand their snapshots to the probe's queue in the order the requests ended.
private let usageQueue = DispatchQueue(label: "sh.brim.probe.usage", qos: .userInitiated)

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
    /// Used on the probe's queue.
    var ledger = UsageLedger()
    private let changes = Mutex<(count: Int, start: Date)>((0, .distantPast))

    init(_ session: any ProbeSession) {
        self.session = session
    }

    var requestsEnded: Int {
        changes.withLock { $0.count / 2 }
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
