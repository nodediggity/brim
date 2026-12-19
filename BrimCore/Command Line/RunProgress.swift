/// What one launch of an app has done so far, and whether its run is over. Times are since the run began.
public struct RunProgress: Sendable {
    /// Why a run was taken to be over.
    public enum Ending: String, Sendable, Hashable, Codable {
        /// The requests asked for have finished.
        case requests
        /// Nothing happened for a while, which an app that only paused does too.
        case quiet
        case appQuit
    }

    static let quiet: Duration = .seconds(10)
    /// Sources report a request at slightly different times, and a session's setup just after it.
    static let settling: Duration = .seconds(3)

    private struct Call: Hashable {
        let session: SessionID
        let request: RequestID
    }

    public private(set) var aggregator = SessionAggregator()
    private let pid: Int
    private let expectedRequests: Int?
    private let policy: StoragePolicy
    private var returnedCalls: Set<Call> = []
    private var lastEvent: Duration?
    private var expectedSince: Duration?
    private var quitSince: Duration?

    public init(pid: Int, expectedRequests: Int?, captureText: Bool) {
        self.pid = pid
        self.expectedRequests = expectedRequests
        policy = StoragePolicy(captureText: captureText)
    }

    /// In the order they started.
    public var sessions: [Session] {
        aggregator.sessionsByRecentActivity.sorted { ($0.startedAt, $0.key) < ($1.startedAt, $1.key) }
    }

    /// Only the probe sees a call return: the log completes a request once for each of a tool loop's inferences. So the
    /// log's word is taken only for a session the probe doesn't report.
    public var finishedRequests: Int {
        returnedCalls.count + sessions.filter { !$0.sources.contains(.probe) }.flatMap(\.requests).count(where: \.isCompleted)
    }

    public mutating func apply(_ event: Event, at time: Duration) {
        guard event.origin.pid == pid, let event = policy.storable(event) else { return }
        lastEvent = time
        _ = aggregator.apply(event)
        if event.source == .probe, case .requestCompleted(let completed) = event.payload {
            returnedCalls.insert(Call(session: completed.session, request: completed.request))
        }
    }

    /// Asked again and again as time passes, as each condition has to hold for a while.
    public mutating func ending(at time: Duration, appIsRunning: Bool) -> Ending? {
        let finished = finishedRequests
        if let expectedRequests {
            expectedSince = finished >= expectedRequests ? expectedSince ?? time : nil
            if let expectedSince, time - expectedSince >= Self.settling { return .requests }
        } else if finished > 0, let lastEvent, time - lastEvent >= Self.quiet, !sessions.contains(where: \.isResponding) {
            return .quiet
        }
        quitSince = appIsRunning ? nil : quitSince ?? time
        if let quitSince, time - quitSince >= Self.settling { return .appQuit }
        return nil
    }
}
