/// What the grown popover shows below its header.
public enum PopoverPaneViewModel: Equatable, Sendable {
    case inspector(InspectorPaneViewModel)
    case compare(ComparePaneViewModel)
}

/// The inspector in the grown popover or the window: its bar and the content, which is for the chosen view.
public struct InspectorPaneViewModel: Equatable, Sendable {
    public let header: InspectorHeaderViewModel
    public let content: InspectorContentViewModel
    /// Whether two runs can be compared.
    public let canCompare: Bool

    public init(header: InspectorHeaderViewModel, content: InspectorContentViewModel, canCompare: Bool) {
        self.header = header
        self.content = content
        self.canCompare = canCompare
    }
}
