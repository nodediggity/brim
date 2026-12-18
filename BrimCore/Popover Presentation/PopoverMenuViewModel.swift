/// The popover's menu rows: Open Inspector, Compare Runs…, Export Session…, Settings, the Debug menu's latency line, and Quit.
public struct PopoverMenuViewModel: Equatable, Sendable {
    public let openInspectorTitle: String
    /// Whether there is a session to inspect, which is also the one Export Session… saves.
    public let canOpenInspector: Bool
    public let compareTitle: String
    public let compareToolTip: String
    /// Whether two runs can be compared.
    public let canCompare: Bool
    public let exportTitle: String
    public let exportToolTip: String
    public let settingsTitle: String
    public let debugTitle: String
    public let latency: String
    public let quitTitle: String
}
