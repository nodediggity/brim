/// What the grown popover shows below its header.
public enum PopoverPaneViewModel: Equatable, Sendable {
    case inspector(InspectorPaneViewModel)
}

/// The inspector in the grown popover: its bar, the chosen view, and the content.
public struct InspectorPaneViewModel: Equatable, Sendable {
    public let header: InspectorHeaderViewModel
    public let view: InspectorView
    public let content: InspectorContentViewModel

    public init(header: InspectorHeaderViewModel, view: InspectorView, content: InspectorContentViewModel) {
        self.header = header
        self.view = view
        self.content = content
    }
}
