/// The popover's header: the host model, each source's status and the pause button.
public struct PopoverHeaderViewModel: Equatable, Sendable {
    public let hostModel: String
    public let hostModelToolTip: String
    public let sources: [SourceStatusViewModel]
    /// Shown under the header, one line each.
    public let problems: [SourceProblemViewModel]
    public let pauseButton: PauseButtonViewModel
}

/// Why a source failed or is degraded.
public struct SourceProblemViewModel: Equatable, Sendable {
    /// How bad the problem is.
    public enum Severity: Equatable, Sendable {
        /// Shown in red.
        case failed
        /// Shown in amber.
        case degraded
    }

    public let severity: Severity
    public let text: String

    public init(severity: Severity, text: String) {
        self.severity = severity
        self.text = text
    }
}

/// A source's status; its accessibility label is also its tooltip.
public struct SourceStatusViewModel: Equatable, Sendable {
    /// The status's kind, which picks its colour.
    public enum State: Equatable, Sendable {
        case running
        case reconnecting
        case problem
        case off
    }

    /// Which source it is.
    public let source: Event.SourceKind
    public let state: State
    public let text: String
    public let accessibilityLabel: String

    public init(source: Event.SourceKind, state: State, text: String, accessibilityLabel: String) {
        self.source = source
        self.state = state
        self.text = text
        self.accessibilityLabel = accessibilityLabel
    }
}

/// The header's pause or resume button.
public struct PauseButtonViewModel: Equatable, Sendable {
    /// What pressing the button does.
    public enum Action: Equatable, Sendable {
        case pause
        case resume
    }

    public let action: Action
    public let toolTip: String
    public let accessibilityLabel: String

    public init(action: Action, toolTip: String, accessibilityLabel: String) {
        self.action = action
        self.toolTip = toolTip
        self.accessibilityLabel = accessibilityLabel
    }
}
