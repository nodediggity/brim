/// What the menu bar item shows: a pane that fills from the bottom, and the fill as text.
public struct MenuBarGlyph: Sendable, Hashable {
    /// Every style differs in shape as well as colour.
    public enum Style: Sendable, Hashable {
        case idle
        /// Also when the fill is unknown.
        case ok
        case warning
        case critical
        case exceeded
        case paused
        case several
    }

    /// A line of text, and the level that colours it.
    public struct Row: Sendable, Hashable {
        public let text: String
        public let level: ContextBudget.Level

        public init(text: String, level: ContextBudget.Level) {
            self.text = text
            self.level = level
        }
    }

    public let style: Style
    /// How full the pane is drawn, 0…1; `nil` draws it empty.
    public let fill: Double?
    /// The latest session's, and the second latest's when several: none without a session, one when paused.
    public let rows: [Row]
    /// How many shown sessions have no row.
    public let moreSessions: Int
    /// Failing or reconnecting.
    public let sourceProblem: Bool
    public let accessibilityLabel: String

    public init(style: Style, fill: Double?, rows: [Row], moreSessions: Int, sourceProblem: Bool, accessibilityLabel: String) {
        self.style = style
        self.fill = fill
        self.rows = rows
        self.moreSessions = moreSessions
        self.sourceProblem = sourceProblem
        self.accessibilityLabel = accessibilityLabel
    }
}
