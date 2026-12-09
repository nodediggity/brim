/// The popover's menu rows: Settings, the Debug menu's latency line, and Quit.
public struct PopoverMenuViewModel: Equatable, Sendable {
    public let settingsTitle: String
    public let debugTitle: String
    public let latency: String
    public let quitTitle: String
}
