/// The inspector's bar in the grown popover, and its window's title and toolbar.
public struct InspectorHeaderViewModel: Equatable, Sendable {
    /// The session's glyph as the menu bar draws it, then its counts in its level's colour.
    public struct Fill: Equatable, Sendable {
        public let glyph: MenuBarGlyph
        public let counts: String
        /// The tokens the counts give, for rolling them.
        public let tokens: Int?
        public let level: ContextBudget.Level
        /// The counts' exactness.
        public let toolTip: String
        public let accessibilityLabel: String

        public init(
            glyph: MenuBarGlyph, counts: String, tokens: Int?, level: ContextBudget.Level, toolTip: String, accessibilityLabel: String
        ) {
            self.glyph = glyph
            self.counts = counts
            self.tokens = tokens
            self.level = level
            self.toolTip = toolTip
            self.accessibilityLabel = accessibilityLabel
        }
    }

    public let avatar: AvatarViewModel
    public let title: String
    /// The grown popover's, under the title.
    public let subtitle: String
    /// The window's, which adds the host's model since the popover's header isn't beside it.
    public let windowSubtitle: String
    public let fill: Fill
    public let fillTitle: String
    public let backTitle: String
    public let backToolTip: String
    public let viewTitle: String
    public let tokensTitle: String
    public let timingTitle: String
    public let compareTitle: String
    public let compareToolTip: String
    public let exportTitle: String
    public let exportToolTip: String
    public let openInWindowTitle: String
    public let openInWindowToolTip: String
}
