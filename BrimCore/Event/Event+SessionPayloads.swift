extension Event {
    /// A language model session was created.
    public struct SessionStarted: Sendable, Hashable {
        public static let type = "session.started"

        public var session: SessionID
        public var model: String?
        /// The context window size in tokens.
        public var contextSize: Int?
        public var toolCount: Int?
        public var instructionsTokens: Int?

        public init(session: SessionID, model: String? = nil, contextSize: Int? = nil, toolCount: Int? = nil, instructionsTokens: Int? = nil) {
            self.session = session
            self.model = model
            self.contextSize = contextSize
            self.toolCount = toolCount
            self.instructionsTokens = instructionsTokens
        }
    }

    /// A session ended, or the probe connection that reported it closed.
    public struct SessionEnded: Sendable, Hashable {
        public static let type = "session.ended"

        public var session: SessionID

        public init(session: SessionID) {
            self.session = session
        }
    }

    /// The token count of a session's whole transcript.
    public struct TranscriptMeasured: Sendable, Hashable {
        public static let type = "transcript.measured"

        public var session: SessionID
        public var tokens: Int
        /// How many transcript entries were measured.
        public var entries: Int?
        public var exactness: Exactness

        public init(session: SessionID, tokens: Int, entries: Int? = nil, exactness: Exactness) {
            self.session = session
            self.tokens = tokens
            self.entries = entries
            self.exactness = exactness
        }
    }

    /// The fixed parts of a session's context, in tokens. Each is absent when not measured.
    public struct SetupMeasured: Sendable, Hashable {
        public static let type = "setup.measured"

        public var session: SessionID
        public var instructions: Int?
        public var toolDefinitions: Int?
        public var toolCount: Int?
        /// What a structured response's schema adds to a prompt.
        public var outputFormat: Int?
        public var exactness: Exactness

        public init(session: SessionID, instructions: Int? = nil, toolDefinitions: Int? = nil, toolCount: Int? = nil, outputFormat: Int? = nil, exactness: Exactness) {
            self.session = session
            self.instructions = instructions
            self.toolDefinitions = toolDefinitions
            self.toolCount = toolCount
            self.outputFormat = outputFormat
            self.exactness = exactness
        }
    }

    /// A request failed because the context window overflowed.
    public struct ContextExceeded: Sendable, Hashable {
        public static let type = "context.exceeded"

        /// Absent when the source could not attribute the overflow to a session.
        public var session: SessionID?
        /// The token count the framework reported it needed.
        public var tokenCount: Int?
        public var contextSize: Int?

        public init(session: SessionID? = nil, tokenCount: Int? = nil, contextSize: Int? = nil) {
            self.session = session
            self.tokenCount = tokenCount
            self.contextSize = contextSize
        }
    }

    /// The probe's health, as it reports it.
    public struct ProbeStatus: Sendable, Hashable {
        public static let type = "probe.status"

        public enum State: Sendable, Hashable {
            case loaded, hooked, degraded, disabled
        }

        public var state: State
        public var detail: String?
        /// The simulator runtime, for example `iOS 27.1`.
        public var runtime: String?
        /// Events dropped from the probe's buffer since its last report.
        public var dropped: Int?

        public init(state: State, detail: String? = nil, runtime: String? = nil, dropped: Int? = nil) {
            self.state = state
            self.detail = detail
            self.runtime = runtime
            self.dropped = dropped
        }
    }
}
