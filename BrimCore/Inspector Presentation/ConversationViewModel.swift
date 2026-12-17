/// The conversation card: what fills the context, in order, each with its exactness.
public struct ConversationViewModel: Equatable, Sendable {
    public enum Swatch: Equatable, Sendable {
        case part(SessionInsights.Part)
        /// A warning triangle, for the request that ran out of context.
        case warning
    }

    public struct Row: Equatable, Sendable {
        public let swatch: Swatch
        public let title: String
        public let value: String
        /// Tagged, and its value emphasised in amber.
        public let isLong: Bool
        /// A request that ran out of context or failed otherwise, drawn in red.
        public let isFailure: Bool
        /// None for a request that failed.
        public let mark: ExactnessBadgeViewModel?
        public let accessibilityLabel: String

        public init(
            swatch: Swatch, title: String, value: String, isLong: Bool = false, isFailure: Bool = false, mark: ExactnessBadgeViewModel?,
            accessibilityLabel: String
        ) {
            self.swatch = swatch
            self.title = title
            self.value = value
            self.isLong = isLong
            self.isFailure = isFailure
            self.mark = mark
            self.accessibilityLabel = accessibilityLabel
        }
    }

    /// The key to the marks, beside the title.
    public struct KeyEntry: Equatable, Sendable {
        public let exactness: Event.Exactness
        public let title: String

        public init(exactness: Event.Exactness, title: String) {
            self.exactness = exactness
            self.title = title
        }
    }

    public struct Total: Equatable, Sendable {
        public let title: String
        public let value: String
        /// The tokens the value gives, for rolling it.
        public let tokens: Int?
        public let mark: ExactnessBadgeViewModel
        public let accessibilityLabel: String

        public init(title: String, value: String, tokens: Int?, mark: ExactnessBadgeViewModel, accessibilityLabel: String) {
            self.title = title
            self.value = value
            self.tokens = tokens
            self.mark = mark
            self.accessibilityLabel = accessibilityLabel
        }
    }

    public let title: String
    public let key: [KeyEntry]
    public let longTag: String
    public let rows: [Row]
    public let total: Total
    /// Shown while a prompt still carries the session's setup.
    public let caption: String?

    public init(title: String, key: [KeyEntry], longTag: String, rows: [Row], total: Total, caption: String?) {
        self.title = title
        self.key = key
        self.longTag = longTag
        self.rows = rows
        self.total = total
        self.caption = caption
    }
}
