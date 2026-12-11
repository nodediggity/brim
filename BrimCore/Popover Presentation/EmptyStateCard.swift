/// A card the live screen shows when no session is shown: problems first, then what Brim is watching.
public enum EmptyStateCard: Equatable, Sendable {
    case modelUnavailable(ModelUnavailableViewModel)
    case versionMismatch(VersionMismatchViewModel)
    case listening(ListeningViewModel)
    case nothingToWatch(NothingToWatchViewModel)
    case sourcesOff(SourcesOffViewModel)
}

/// The Mac's model can't serve requests; the link opens Apple Intelligence & Siri settings.
public struct ModelUnavailableViewModel: Equatable, Sendable {
    public let title: String
    public let detail: String
    public let settingsLinkTitle: String

    public init(title: String, detail: String, settingsLinkTitle: String) {
        self.title = title
        self.detail = detail
        self.settingsLinkTitle = settingsLinkTitle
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

/// No simulator is booted; the button opens the Simulator.
public struct NothingToWatchViewModel: Equatable, Sendable {
    public let title: String
    public let detail: String
    public let openSimulatorTitle: String

    public init(title: String, detail: String, openSimulatorTitle: String) {
        self.title = title
        self.detail = detail
        self.openSimulatorTitle = openSimulatorTitle
    }
}

/// Says nothing is listened to while every source is off, with a way to Settings.
public struct SourcesOffViewModel: Equatable, Sendable {
    public let title: String
    public let detail: String
    public let openSettingsTitle: String

    public init(title: String, detail: String, openSettingsTitle: String) {
        self.title = title
        self.detail = detail
        self.openSettingsTitle = openSettingsTitle
    }
}
