/// What the menu bar item shows: a pane that fills from the bottom, and the fill as text.
/// Every state differs in shape as well as colour. The app draws it.
public struct MenuBarGlyph: Sendable, Hashable {
    public enum Style: Sendable, Hashable {
        /// No session shown.
        case idle
        /// One session, its fill ok or unknown.
        case ok
        case warning
        case critical
        case exceeded
        /// The last numbers, dimmed.
        case paused
        /// More than one session shown.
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
    /// None when idle, one when paused or for one session, two when several: the latest first.
    public let rows: [Row]
    /// How many shown sessions have no row.
    public let moreSessions: Int
    /// A source is failing or reconnecting.
    public let sourceProblem: Bool
    /// What VoiceOver reads for the item, in English.
    public let accessibilityLabel: String

    /// - Parameter sessions: the shown sessions, most recently active first.
    public init(sessions: [Session], budget: ContextBudget, isPaused: Bool, sourceProblem: Bool) {
        style = Self.style(sessions: sessions, budget: budget, isPaused: isPaused)
        fill = sessions.first.flatMap { Self.paneFill(of: $0, budget: budget) }
        let described = sessions.prefix(isPaused ? 1 : 2)
        rows = described.map { Self.row(for: $0, budget: budget) }
        moreSessions = sessions.count - described.count
        self.sourceProblem = sourceProblem
        accessibilityLabel = Self.accessibilityLabel(
            describing: described, moreSessions: moreSessions, budget: budget, isPaused: isPaused, sourceProblem: sourceProblem)
    }

    /// Full once exceeded, even when the last measurement was low; else the fill, clamped.
    private static func paneFill(of session: Session, budget: ContextBudget) -> Double? {
        if budget.level(for: session) == .exceeded { return 1 }
        return ContextBudget.fill(for: session).map { min(max($0, 0), 1) }
    }

    private static func row(for session: Session, budget: ContextBudget) -> Row {
        let level = budget.level(for: session)
        let text = level == .exceeded ? "Full" : ContextBudget.fill(for: session).map(percent) ?? "—"
        return Row(text: text, level: level)
    }

    /// Each session as `<app name>, <amount>`, plus its level when warning or critical, joined by `; `,
    /// and how many more sessions there are; then pause and a source problem when they apply.
    private static func accessibilityLabel(
        describing sessions: ArraySlice<Session>, moreSessions: Int, budget: ContextBudget, isPaused: Bool, sourceProblem: Bool
    ) -> String {
        var parts = sessions.map { description(of: $0, budget: budget) }
        switch moreSessions {
        case 0: break
        case 1: parts.append("and 1 more session")
        default: parts.append("and \(moreSessions) more sessions")
        }
        var label = parts.isEmpty ? "Brim, no active session" : parts.joined(separator: "; ")
        if isPaused { label += ", paused" }
        if sourceProblem { label += ", a source has a problem" }
        return label + "."
    }

    private static func description(of session: Session, budget: ContextBudget) -> String {
        let level = budget.level(for: session)
        let amount = level == .exceeded
            ? "context full"
            : ContextBudget.fill(for: session).map { "\(percent($0)) of context used" } ?? "context use unknown"
        switch level {
        case .warning: return "\(session.appName), \(amount), warning"
        case .critical: return "\(session.appName), \(amount), critical"
        case .unknown, .ok, .exceeded: return "\(session.appName), \(amount)"
        }
    }

    /// Rounded to the nearest whole percent, with no space: `38%`.
    private static func percent(_ fill: Double) -> String {
        "\(Int((fill * 100).rounded()))%"
    }

    private static func style(sessions: [Session], budget: ContextBudget, isPaused: Bool) -> Style {
        if isPaused { return .paused }
        guard let latest = sessions.first else { return .idle }
        if sessions.count > 1 { return .several }

        switch budget.level(for: latest) {
        case .unknown, .ok: return .ok
        case .warning: return .warning
        case .critical: return .critical
        case .exceeded: return .exceeded
        }
    }
}
