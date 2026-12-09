/// The popover's menu rows: Open Inspector, Settings, the Debug menu's latency line, and Quit.
public struct PopoverMenuViewModel: Equatable, Sendable {
    public let openInspectorTitle: String
    /// Whether there is a session to inspect.
    public let canOpenInspector: Bool
    public let settingsTitle: String
    public let debugTitle: String
    public let latency: String
    public let quitTitle: String
}
