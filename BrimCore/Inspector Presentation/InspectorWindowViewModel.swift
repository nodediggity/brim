/// The inspector window: the inspected session, or what to do without one.
public enum InspectorWindowViewModel: Equatable, Sendable {
    case session(InspectorPaneViewModel)
    case empty(InspectorPlaceholderViewModel)
}

/// What the window says while no session is inspected.
public struct InspectorPlaceholderViewModel: Equatable, Sendable {
    public let windowTitle: String
    public let title: String
    public let text: String

    public init(windowTitle: String, title: String, text: String) {
        self.windowTitle = windowTitle
        self.title = title
        self.text = text
    }
}

/// Displays the inspector window; the presenter calls it only when what it shows changes.
@MainActor
public protocol InspectorWindowView: AnyObject {
    func display(_ viewModel: InspectorWindowViewModel)
}
