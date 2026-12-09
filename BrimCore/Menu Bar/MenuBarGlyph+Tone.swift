extension MenuBarGlyph {
    /// A colour the app picks for the menu bar's appearance.
    public enum Tone: Sendable, Hashable {
        case neutral
        case amber
        case red
        /// On the solid red capsule.
        case onRed
    }

    /// Neutral everywhere: drawn in black for the menu bar to tint.
    public var isTemplate: Bool {
        tone == .neutral && rows.allSatisfy { tone(for: $0) == .neutral }
    }

    /// The pane's, and the capsule's when there is one: one session's level's tone, neutral when idle, paused or several.
    public var tone: Tone {
        switch style {
        case .ok, .warning, .critical, .exceeded: rows.first.map { Self.tone(for: $0.level) } ?? .neutral
        case .idle, .paused, .several: .neutral
        }
    }

    /// When several, each row has its own level's tone; otherwise the row matches the pane, on red once exceeded.
    public func tone(for row: Row) -> Tone {
        switch style {
        case .several: Self.tone(for: row.level)
        case .exceeded: .onRed
        case .idle, .ok, .warning, .critical, .paused: tone
        }
    }

    /// Drawn at half opacity.
    public var isDimmed: Bool {
        style == .idle || style == .paused
    }

    private static func tone(for level: ContextBudget.Level) -> Tone {
        switch level {
        case .unknown, .ok: .neutral
        case .warning: .amber
        case .critical, .exceeded: .red
        }
    }
}
