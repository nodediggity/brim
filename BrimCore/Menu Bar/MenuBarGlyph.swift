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
    /// The latest session's, and the second latest's when several: none without a session, one when paused.
    public let rows: [Row]
    /// How many shown sessions have no row.
    public let moreSessions: Int
    /// A source is failing or reconnecting.
    public let sourceProblem: Bool
    /// What VoiceOver reads for the item, in English.
    public let accessibilityLabel: String

    /// - Parameter sessions: the shown sessions, most recently active first.
    public init(sessions: [Session], budget: ContextBudget, isPaused: Bool, sourceProblem: Bool) {
        let readings = sessions.prefix(isPaused ? 1 : 2).map { Reading($0, budget: budget) }
        rows = readings.map { Row(text: $0.amount.text, level: $0.level) }
        style = Self.style(of: rows, isPaused: isPaused)
        fill = readings.first?.paneFill
        moreSessions = sessions.count - readings.count
        self.sourceProblem = sourceProblem
        accessibilityLabel = Self.accessibilityLabel(
            describing: readings, moreSessions: moreSessions, isPaused: isPaused, sourceProblem: sourceProblem)
    }

    private static func style(of rows: [Row], isPaused: Bool) -> Style {
        if isPaused { return .paused }
        guard let latest = rows.first else { return .idle }
        if rows.count > 1 { return .several }

        switch latest.level {
        case .unknown, .ok: return .ok
        case .warning: return .warning
        case .critical: return .critical
        case .exceeded: return .exceeded
        }
    }

    /// Each session as `<app name>, <amount>`, plus its level when warning or critical, joined by `; `,
    /// and how many more sessions there are; then pause and a source problem when they apply.
    private static func accessibilityLabel(
        describing readings: [Reading], moreSessions: Int, isPaused: Bool, sourceProblem: Bool
    ) -> String {
        var parts = readings.map(\.description)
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
}

/// A described session's level and fill, worked out once for its row, the pane and the label.
private struct Reading {
    enum Amount {
        case full
        /// Rounded to the nearest whole percent.
        case percent(Int)
        case unknown

        var text: String {
            switch self {
            case .full: "Full"
            case let .percent(percent): "\(percent)%"
            case .unknown: "—"
            }
        }

        var spoken: String {
            switch self {
            case .full: "context full"
            case let .percent(percent): "\(percent)% of context used"
            case .unknown: "context use unknown"
            }
        }
    }

    let appName: String
    let level: ContextBudget.Level
    let fill: Double?

    init(_ session: Session, budget: ContextBudget) {
        appName = session.appName
        level = budget.level(for: session)
        fill = ContextBudget.fill(for: session)
    }

    var amount: Amount {
        if level == .exceeded { return .full }
        return fill.map { .percent(Int(($0 * 100).rounded())) } ?? .unknown
    }

    /// Full once exceeded, even when the last measurement was low; else the fill, clamped.
    var paneFill: Double? {
        if level == .exceeded { return 1 }
        return fill.map { min(max($0, 0), 1) }
    }

    var description: String {
        let suffix = switch level {
        case .warning: ", warning"
        case .critical: ", critical"
        case .unknown, .ok, .exceeded: ""
        }
        return "\(appName), \(amount.spoken)\(suffix)"
    }
}
