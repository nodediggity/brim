/// One language model session of one app process, as the aggregator has folded it from events.
public struct Session: Sendable, Hashable {
    /// Identifies a session: session ids are unique only within the process that created them.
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

    public var key: Key
    public var bundleID: String?
    /// The executable's name.
    public var process: String?
    /// Every kind of source that reported an event for the session.
    public var sources: Set<Event.SourceKind>
    public var model: String?
    /// The context window size in tokens.
    public var contextSize: Int?
    public var toolCount: Int?
    public var instructionsTokens: Int?
    public var toolDefinitionsTokens: Int?
    /// What a structured response's schema adds to a prompt.
    public var outputFormatTokens: Int?
    /// A setup measurement arrived, so a setup part without a value is zero rather than unknown.
    public var setupMeasured: Bool
    /// Created by an event other than `session.started`, and no `session.started` has arrived since.
    public var isImplicit: Bool
    /// In milliseconds since the Unix epoch, like every time here.
    public var startedAt: Double
    /// The latest event time applied to the session. Never moves back.
    public var lastActivity: Double
    public var endedAt: Double?
    public var requests: [Request]
    /// The newest measurement of the context, whatever its exactness.
    public var context: Context?
    /// The latest overflow. Never cleared: a session that overflowed stays overflowed.
    public var overflow: Overflow?
    /// Another source's id for a request, to the id the request is stored under.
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
        context: Context? = nil,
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
        self.context = context
        self.overflow = overflow
    }

    /// The fixed part of the context: instructions, tool definitions and output format, each unknown one counted as 0.
    public var setupTokens: Int {
        (instructionsTokens ?? 0) + (toolDefinitionsTokens ?? 0) + (outputFormatTokens ?? 0)
    }

    public var appName: String {
        Self.appName(process: process, bundleID: bundleID, pid: key.processID.pid)
    }

    /// The process name, else the last part of the bundle id, else `pid <pid>`.
    static func appName(process: String?, bundleID: String?, pid: Int) -> String {
        if let process, !process.isEmpty { return process }
        if let last = bundleID?.split(separator: ".").last { return String(last) }
        return "pid \(pid)"
    }

    public var appInitials: String {
        Self.appInitials(of: appName)
    }

    /// `RR` for RecipeRemix or recipe-remix, `NO` for notes: the first two capitals, else the first letters of the first two words,
    /// else the first two characters, uppercased.
    static func appInitials(of name: String) -> String {
        let capitals = name.filter(\.isUppercase)
        if capitals.count >= 2 { return String(capitals.prefix(2)) }
        let words = name.split { !$0.isLetter && !$0.isNumber }
        if words.count >= 2 { return String(words.prefix(2).compactMap(\.first)).uppercased() }
        return name.prefix(2).uppercased()
    }

    public var hasEnded: Bool { endedAt != nil }

    public var contextTokens: Int? { context?.tokens }

    public var hasOverflowed: Bool { overflow != nil }

    /// A request is still waiting for its response.
    public var isResponding: Bool { !hasEnded && requests.contains { !$0.isCompleted } }
}

extension Session {
    /// Folds one event for this session into it. Events are applied in arrival order.
    mutating func apply(_ event: Event) {
        bundleID = event.origin.bundleID ?? bundleID
        process = event.origin.process ?? process
        sources.insert(event.source)
        lastActivity = max(lastActivity, event.timestamp)
        let reportedUnderOwnKey = event.sessionID == key.session

        switch event.payload {
        case let .sessionStarted(payload):
            isImplicit = false
            startedAt = min(startedAt, event.timestamp)
            model = payload.model ?? model
            contextSize = payload.contextSize ?? contextSize
            toolCount = payload.toolCount ?? toolCount
            instructionsTokens = payload.instructionsTokens ?? instructionsTokens
        case .sessionEnded:
            endedAt = max(endedAt ?? event.timestamp, event.timestamp)
        case let .setupMeasured(payload):
            setupMeasured = true
            instructionsTokens = payload.instructions ?? instructionsTokens
            toolDefinitionsTokens = payload.toolDefinitions ?? toolDefinitionsTokens
            toolCount = payload.toolCount ?? toolCount
            outputFormatTokens = payload.outputFormat ?? outputFormatTokens
        case let .requestStarted(payload):
            resolve(Request(reporting: payload, at: event.timestamp, from: event.source), reportedUnderOwnKey: reportedUnderOwnKey)
        case let .requestCompleted(payload):
            resolve(Request(reporting: payload, at: event.timestamp, from: event.source), reportedUnderOwnKey: reportedUnderOwnKey)
            contextSize = contextSize ?? payload.contextSize
            if let usage = payload.usage, let tokens = usage.effectiveTotal {
                offer(Context(tokens: tokens, exactness: usage.exactness, basis: .request, timestamp: event.timestamp))
            }
        case let .transcriptMeasured(payload):
            offer(Context(tokens: payload.tokens, exactness: payload.exactness, basis: .transcript, timestamp: event.timestamp))
        case let .contextExceeded(payload):
            overflow = Overflow(
                tokenCount: payload.tokenCount ?? overflow?.tokenCount,
                contextSize: payload.contextSize ?? overflow?.contextSize,
                timestamp: event.timestamp)
            contextSize = contextSize ?? payload.contextSize
            if let tokens = payload.tokenCount {
                offer(Context(tokens: tokens, exactness: .exact, basis: .overflow, timestamp: event.timestamp))
            }
        case .probeStatus, .unknown:
            break
        }
    }

    /// Takes the measurement unless the one held is strictly newer, so on equal times the later arrival wins.
    mutating func offer(_ measurement: Context) {
        if let context, context.timestamp > measurement.timestamp { return }
        context = measurement
    }

    /// The request stored under `id`, or under the id `id` is an alias of.
    func request(_ id: RequestID) -> Request? {
        let id = storedID(for: id)
        return requests.first { $0.id == id }
    }

    /// The id the request reported as `id` is stored under.
    func storedID(for id: RequestID) -> RequestID {
        requestAliases[id] ?? id
    }

    /// Merges one report of a request into the request it reports: the one with its id or aliased by it,
    /// else the only request it is another source's report of. Otherwise adds it.
    /// A matched request is stored under the id of the report made under this session's own key, so the stored ids
    /// don't depend on arrival order; the other id becomes an alias.
    /// The requests stay in start order: a request whose start the report lowers moves.
    mutating func resolve(_ report: Request, reportedUnderOwnKey: Bool) {
        let id = storedID(for: report.id)
        if let index = requests.firstIndex(where: { $0.id == id }) {
            return merge(report, at: index)
        }
        guard let index = requests.indices.single(where: { requests[$0].isSameRequest(as: report) }) else {
            return insertInStartOrder(report)
        }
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
    /// By their text.
    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.description < rhs.description
    }
}

extension Session.Key: CustomStringConvertible {
    /// `<udid or "host">/<pid>/<session>`: the tie-break when sorting, and the key for user-given names.
    public var description: String {
        "\(processID)/\(session.rawValue)"
    }
}
