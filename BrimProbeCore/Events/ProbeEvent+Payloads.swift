extension ProbeEvent {
    /// The probe's state in its process.
    public struct Status: Sendable, Equatable, Encodable {
        /// How far the probe got in hooking its process.
        public enum State: String, Sendable, Encodable {
            case loaded, hooked, degraded, disabled
        }

        public var state: State
        public var detail: String?
        public var runtime: String?
        public var dropped: Int?

        public init(state: State, detail: String? = nil, runtime: String? = nil, dropped: Int? = nil) {
            self.state = state
            self.detail = detail
            self.runtime = runtime
            self.dropped = dropped
        }
    }

    /// A request's end, with what it used.
    public struct RequestCompleted: Sendable, Equatable {
        public var session: String
        public var request: String
        public var usage: Usage?
        public var durationMs: Double
        public var contextSize: Int?
        public var text: Text?
        /// Ended with an error other than running out of context.
        public var failed: Bool

        public init(
            session: String, request: String, usage: Usage? = nil, durationMs: Double, contextSize: Int? = nil, text: Text? = nil,
            failed: Bool = false
        ) {
            self.session = session
            self.request = request
            self.usage = usage
            self.durationMs = durationMs
            self.contextSize = contextSize
            self.text = text
            self.failed = failed
        }
    }

    /// A request's tokens.
    public struct Usage: Sendable, Equatable, Encodable {
        /// Whether the tokens are the request's own, or shared with requests before it, or counted from the transcript.
        public enum Exactness: String, Sendable, Encodable {
            case exact, estimated, counted
        }

        public var input: Int
        public var cached: Int
        public var output: Int
        public var total: Int
        public var exactness: Exactness

        public init(input: Int, cached: Int, output: Int, total: Int, exactness: Exactness) {
            self.input = input
            self.cached = cached
            self.output = output
            self.total = total
            self.exactness = exactness
        }
    }

    /// A request's prompt and response, sent only with capture on.
    public struct Text: Sendable, Equatable {
        public var prompt: String?
        public var response: String?
        public var truncated: Bool

        public init(prompt: String?, response: String?, truncated: Bool) {
            self.prompt = prompt
            self.response = response
            self.truncated = truncated
        }
    }

    /// The tokens a session's setup takes, counted.
    public struct SetupMeasured: Sendable, Equatable {
        public var session: String
        public var instructions: Int?
        public var toolDefinitions: Int?
        public var toolCount: Int?
        public var outputFormat: Int?

        public init(session: String, instructions: Int? = nil, toolDefinitions: Int? = nil, toolCount: Int? = nil, outputFormat: Int? = nil) {
            self.session = session
            self.instructions = instructions
            self.toolDefinitions = toolDefinitions
            self.toolCount = toolCount
            self.outputFormat = outputFormat
        }
    }
}
