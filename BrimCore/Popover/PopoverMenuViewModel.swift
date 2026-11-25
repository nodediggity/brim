/// The popover's menu rows for now: the Debug menu's demo items and latency line, and Quit.
public struct PopoverMenuViewModel: Equatable, Sendable {
    public let debugTitle: String
    public let startDemoTitle: String
    public let stopDemoTitle: String
    public let canStopDemo: Bool
    public let latency: String
    public let quitTitle: String
}
