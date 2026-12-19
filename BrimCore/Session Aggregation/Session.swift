/// One language model session of one app process, as the aggregator has folded it from events.
public struct Session: Sendable, Hashable {
    /// A session id with its process, since session ids are unique only within a process.
    public struct Key: Sendable, Hashable {
        public var processID: ProcessID
        public var session: SessionID

        public init(processID: ProcessID, session: SessionID) {
            self.processID = processID
            self.session = session
        }

        public init(udid: String? = nil, pid: Int, session: SessionID) {
            self.init(processID: ProcessID(udid: udid, pid: pid), session: session)
        }
    }

    public internal(set) var key: Key
    public internal(set) var bundleID: String?
    public internal(set) var process: String?
    public internal(set) var sources: Set<Event.SourceKind>
    public internal(set) var model: String?
    public internal(set) var contextSize: Int?
    public internal(set) var toolCount: Int?
    public internal(set) var instructionsTokens: Int?
    public internal(set) var toolDefinitionsTokens: Int?
    public internal(set) var outputFormatTokens: Int?
    /// A setup measurement arrived, so a setup part without a value is zero rather than unknown.
    public internal(set) var setupMeasured: Bool
    /// Created by an event other than `session.started`, and no `session.started` has arrived since.
    public internal(set) var isImplicit: Bool
    /// In milliseconds since the Unix epoch, like every time here.
    public internal(set) var startedAt: Double
    /// Never moves back.
    public internal(set) var lastActivity: Double
    public internal(set) var endedAt: Double?
    public internal(set) var requests: [Request]
    /// The newest, whatever its exactness.
    public internal(set) var contextMeasurement: ContextMeasurement?
    /// Never cleared: a session that overflowed stays overflowed.
    public internal(set) var overflow: Overflow?
    /// Another source's id for a request, to the id it's stored under.
    public internal(set) var requestAliases: [RequestID: RequestID] = [:]

    public init(
        key: Key,
        bundleID: String? = nil,
        process: String? = nil,
        sources: Set<Event.SourceKind> = [],
        model: String? = nil,
        contextSize: Int? = nil,
        toolCount: Int? = nil,
        instructionsTokens: Int? = nil,
        toolDefinitionsTokens: Int? = nil,
        outputFormatTokens: Int? = nil,
        setupMeasured: Bool = false,
        isImplicit: Bool,
        startedAt: Double,
        lastActivity: Double,
        endedAt: Double? = nil,
        requests: [Request] = [],
        contextMeasurement: ContextMeasurement? = nil,
        overflow: Overflow? = nil
    ) {
        self.key = key
        self.bundleID = bundleID
        self.process = process
        self.sources = sources
        self.model = model
        self.contextSize = contextSize
        self.toolCount = toolCount
        self.instructionsTokens = instructionsTokens
        self.toolDefinitionsTokens = toolDefinitionsTokens
        self.outputFormatTokens = outputFormatTokens
        self.setupMeasured = setupMeasured
        self.isImplicit = isImplicit
        self.startedAt = startedAt
        self.lastActivity = lastActivity
        self.endedAt = endedAt
        self.requests = requests
        self.contextMeasurement = contextMeasurement
        self.overflow = overflow
    }

    public var appName: String? {
        Self.appName(process: process, bundleID: bundleID)
    }

    static func appName(process: String?, bundleID: String?) -> String? {
        if let process, !process.isEmpty { return process }
        return bundleID?.split(separator: ".").last.map(String.init)
    }

    public var hasEnded: Bool { endedAt != nil }

    public var contextTokens: Int? { contextMeasurement?.tokens }

    public var hasOverflowed: Bool { overflow != nil }

    public var isResponding: Bool { !hasEnded && requests.contains { !$0.isCompleted } }
}

extension Session {
    /// Events are applied in arrival order.
    mutating func apply(_ event: Event) {
        bundleID = event.origin.bundleID ?? bundleID
        process = event.origin.process ?? process
        sources.insert(event.source)
        lastActivity = max(lastActivity, event.timestamp)
        let reportedUnderOwnKey = event.sessionID == key.session

        switch event.payload {
        case .sessionStarted(let payload):
            isImplicit = false
            startedAt = min(startedAt, event.timestamp)
            model = payload.model ?? model
            contextSize = payload.contextSize ?? contextSize
            toolCount = payload.toolCount ?? toolCount
            instructionsTokens = payload.instructionsTokens ?? instructionsTokens
        case .sessionEnded:
            endedAt = max(endedAt ?? event.timestamp, event.timestamp)
        case .setupMeasured(let payload):
            setupMeasured = true
            instructionsTokens = payload.instructions ?? instructionsTokens
            toolDefinitionsTokens = payload.toolDefinitions ?? toolDefinitionsTokens
            toolCount = payload.toolCount ?? toolCount
            outputFormatTokens = payload.outputFormat ?? outputFormatTokens
        case .requestStarted(let payload):
            resolve(Request(reporting: payload, at: event.timestamp, from: event.source), reportedUnderOwnKey: reportedUnderOwnKey)
        case .requestCompleted(let payload):
            resolve(Request(reporting: payload, at: event.timestamp, from: event.source), reportedUnderOwnKey: reportedUnderOwnKey)
            contextSize = contextSize ?? payload.contextSize
            if payload.usage?.effectiveTotal != nil, let request = request(payload.request) {
                offerMeasurement(of: request)
            }
        case .transcriptMeasured(let payload):
            offer(ContextMeasurement(tokens: payload.tokens, exactness: payload.exactness, basis: .transcript, timestamp: event.timestamp))
        case .contextExceeded(let payload):
            overflow = Overflow(
                tokenCount: payload.tokenCount ?? overflow?.tokenCount,
                contextSize: payload.contextSize ?? overflow?.contextSize,
                timestamp: event.timestamp)
            contextSize = contextSize ?? payload.contextSize
            if let tokens = payload.tokenCount {
                offer(ContextMeasurement(tokens: tokens, exactness: .exact, basis: .overflow, timestamp: event.timestamp))
            }
        case .probeStatus, .unknown:
            break
        }
    }

    /// Offers the request as merged, as of its latest completion, so the sources' arrival order doesn't change the result.
    mutating func offerMeasurement(of request: Request) {
        guard let usage = request.usage, let tokens = usage.effectiveTotal, let completedAt = request.completedAt else { return }
        offer(ContextMeasurement(tokens: tokens, exactness: usage.exactness, basis: .request(request.id), timestamp: completedAt))
    }

    /// Takes the measurement unless the one held is strictly newer, so on equal times the later arrival wins.
    mutating func offer(_ measurement: ContextMeasurement) {
        if let contextMeasurement, contextMeasurement.timestamp > measurement.timestamp { return }
        contextMeasurement = measurement
    }

    func request(_ id: RequestID) -> Request? {
        let id = storedID(for: id)
        return requests.first { $0.id == id }
    }

    func storedID(for id: RequestID) -> RequestID {
        requestAliases[id] ?? id
    }

    /// A matched request keeps the id reported under this session's own key, so stored ids don't depend on arrival order.
    mutating func resolve(_ report: Request, reportedUnderOwnKey: Bool) {
        let id = storedID(for: report.id)
        if let index = requests.firstIndex(where: { $0.id == id }) {
            return merge(report, at: index)
        }
        let match = requests.indices.single { requests[$0].isSameRequest(as: report) } ?? requests.indices.single { requests[$0].overlaps(report) }
        guard let index = match else { return insertInStartOrder(report) }
        if reportedUnderOwnKey {
            renameRequest(at: index, to: report.id)
        } else {
            requestAliases[report.id] = requests[index].id
        }
        merge(report, at: index)
    }

    private mutating func renameRequest(at index: Int, to newID: RequestID) {
        let oldID = requests[index].id
        requests[index].id = newID
        for (alias, target) in requestAliases where target == oldID {
            requestAliases[alias] = newID
        }
        requestAliases[oldID] = newID
    }

    private mutating func merge(_ report: Request, at index: Int) {
        let start = requests[index].startedAt
        requests[index].merge(report)
        if requests[index].startedAt < start {
            insertInStartOrder(requests.remove(at: index))
        }
    }

    /// Before the first request that starts strictly later, so equal starts keep their arrival order.
    private mutating func insertInStartOrder(_ request: Request) {
        let index = requests.firstIndex { $0.startedAt > request.startedAt } ?? requests.endIndex
        requests.insert(request, at: index)
    }
}

extension Session {
    /// Ends the session because its process was replaced, unless it has ended already or was active after `time`.
    mutating func endReplaced(at time: Double) {
        guard !hasEnded, lastActivity <= time else { return }
        endedAt = time
    }
}

extension Session.Key: Comparable {
    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.description < rhs.description
    }
}

extension Session.Key: CustomStringConvertible {
    /// The tie-break when sorting, and the key for user-given names.
    public var description: String {
        "\(processID)/\(session.rawValue)"
    }
}
