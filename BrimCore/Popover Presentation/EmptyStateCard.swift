/// A card the live screen shows when no session is shown: problems first, then what Brim is watching.
public enum EmptyStateCard: Equatable, Sendable {
    /// The Mac's model can't serve requests; the link opens Apple Intelligence & Siri settings.
    case modelUnavailable(EmptyStateMessage)
    case versionMismatch(VersionMismatchViewModel)
    case listening(ListeningViewModel)
    /// No simulator is booted; the button opens the Simulator.
    case nothingToWatch(EmptyStateMessage)
    /// Says nothing is listened to while every source is off, with a way to Settings.
    case sourcesOff(EmptyStateMessage)
}

/// A card's title and line, and the title of the one thing it offers to do.
public struct EmptyStateMessage: Equatable, Sendable {
    public let title: String
    public let detail: String
    public let actionTitle: String

    public init(title: String, detail: String, actionTitle: String) {
        self.title = title
        self.detail = detail
        self.actionTitle = actionTitle
    }
}

/// A booted simulator whose major version differs from the Mac's, side by side with this Mac.
public struct VersionMismatchViewModel: Equatable, Sendable {
    public let title: String
    public let subtitle: String
    public let hostCaption: String
    public let hostValue: String
    public let simulatorCaption: String
    public let simulatorValue: String
    /// For the mark between the two.
    public let mismatchAccessibilityLabel: String
    public let advice: String

    public init(
        title: String, subtitle: String, hostCaption: String, hostValue: String, simulatorCaption: String, simulatorValue: String,
        mismatchAccessibilityLabel: String, advice: String
    ) {
        self.title = title
        self.subtitle = subtitle
        self.hostCaption = hostCaption
        self.hostValue = hostValue
        self.simulatorCaption = simulatorCaption
        self.simulatorValue = simulatorValue
        self.mismatchAccessibilityLabel = mismatchAccessibilityLabel
        self.advice = advice
    }
}

/// The booted simulators Brim is listening on, one line each.
public struct ListeningViewModel: Equatable, Sendable {
    public let title: String
    public let detail: String
    public let simulators: [String]

    public init(title: String, detail: String, simulators: [String]) {
        self.title = title
        self.detail = detail
        self.simulators = simulators
    }
}
