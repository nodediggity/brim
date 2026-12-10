/// The Timing view's chart: each request's duration, its first token below the rest of the response.
public struct TimingChartViewModel: Equatable, Sendable {
    public struct Bar: Equatable, Sendable {
        public let number: String
        public let duration: String
        /// Of the longest duration.
        public let height: Double
        /// Of this bar, drawn lighter at its foot; none when not measured.
        public let firstTokenShare: Double?
        public let accessibilityLabel: String

        public init(number: String, duration: String, height: Double, firstTokenShare: Double?, accessibilityLabel: String) {
            self.number = number
            self.duration = duration
            self.height = height
            self.firstTokenShare = firstTokenShare
            self.accessibilityLabel = accessibilityLabel
        }
    }

    public enum Content: Equatable, Sendable {
        case bars([Bar])
        case empty(String)
    }

    public let title: String
    public let firstTokenTitle: String
    public let restTitle: String
    public let content: Content
    /// Why no bar shows its first token.
    public let note: String?

    public init(title: String, firstTokenTitle: String, restTitle: String, content: Content, note: String?) {
        self.title = title
        self.firstTokenTitle = firstTokenTitle
        self.restTitle = restTitle
        self.content = content
        self.note = note
    }
}

/// The timing card: one row per completed request, newest first.
public struct TimingTableViewModel: Equatable, Sendable {
    public struct Row: Equatable, Sendable {
        public let number: String
        public let duration: String
        public let firstToken: String
        /// Of the request's input, drawn as a bar; none when unknown.
        public let cachedShare: Double?
        public let cached: String
        public let accessibilityLabel: String

        public init(number: String, duration: String, firstToken: String, cachedShare: Double?, cached: String, accessibilityLabel: String) {
            self.number = number
            self.duration = duration
            self.firstToken = firstToken
            self.cachedShare = cachedShare
            self.cached = cached
            self.accessibilityLabel = accessibilityLabel
        }
    }

    public let title: String
    public let numberHeader: String
    public let durationHeader: String
    public let firstTokenHeader: String
    public let cachedHeader: String
    public let rows: [Row]

    public init(title: String, numberHeader: String, durationHeader: String, firstTokenHeader: String, cachedHeader: String, rows: [Row]) {
        self.title = title
        self.numberHeader = numberHeader
        self.durationHeader = durationHeader
        self.firstTokenHeader = firstTokenHeader
        self.cachedHeader = cachedHeader
        self.rows = rows
    }
}
