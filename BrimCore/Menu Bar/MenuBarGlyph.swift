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

    public let style: Style

    /// - Parameter sessions: the shown sessions, most recently active first.
    public init(sessions: [Session], budget: ContextBudget, isPaused: Bool, sourceProblem: Bool) {
        style = Self.style(sessions: sessions, budget: budget, isPaused: isPaused)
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
