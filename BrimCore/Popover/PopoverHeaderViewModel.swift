/// The popover's header: the host model, each source's status and the pause button.
public struct PopoverHeaderViewModel: Equatable, Sendable {
    public let hostModel: String
    public let hostModelToolTip: String
    public let sources: [SourceStatusViewModel]
    public let pauseButton: PauseButtonViewModel
}

/// A source's status; its accessibility label is also its tooltip.
public struct SourceStatusViewModel: Equatable, Sendable {
    public enum Mark: Equatable, Sendable {
        case dot
        case reconnecting
        case problem
        case ring
    }

    public enum Tone: Equatable, Sendable {
        case running
        case reconnecting
        case problem
        case off
    }

    public let mark: Mark
    public let tone: Tone
    public let text: String
    public let accessibilityLabel: String

    public init(mark: Mark, tone: Tone, text: String, accessibilityLabel: String) {
        self.mark = mark
        self.tone = tone
        self.text = text
        self.accessibilityLabel = accessibilityLabel
    }
}

public struct PauseButtonViewModel: Equatable, Sendable {
    /// An SF Symbol name.
    public let symbol: String
    public let toolTip: String
    public let accessibilityLabel: String

    public init(symbol: String, toolTip: String, accessibilityLabel: String) {
        self.symbol = symbol
        self.toolTip = toolTip
        self.accessibilityLabel = accessibilityLabel
    }
}
