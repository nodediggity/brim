/// What the grown popover shows below its header.
public enum PopoverPaneViewModel: Equatable, Sendable {
    case inspector(InspectorPaneViewModel)
    case compare(ComparePaneViewModel)
}

/// The inspector in the grown popover or the window: its bar, the chosen view, and the content.
public struct InspectorPaneViewModel: Equatable, Sendable {
    public let header: InspectorHeaderViewModel
    public let view: InspectorView
    public let content: InspectorContentViewModel
    /// Whether two runs can be compared.
    public let canCompare: Bool

    public init(header: InspectorHeaderViewModel, view: InspectorView, content: InspectorContentViewModel, canCompare: Bool) {
        self.header = header
        self.view = view
        self.content = content
        self.canCompare = canCompare
    }
}
