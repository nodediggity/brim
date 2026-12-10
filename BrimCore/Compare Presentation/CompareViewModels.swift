/// Compare's pickers, and the comparison when two different runs are chosen.
public struct CompareContentViewModel: Equatable, Sendable {
    public let pickers: ComparePickersViewModel
    /// `nil` while the pickers' note shows instead.
    public let comparison: ComparisonViewModel?
}

/// Compare's bar in the grown popover.
public struct CompareBarViewModel: Equatable, Sendable {
    public let title: String
    public let subtitle: String
    public let backTitle: String
    public let backToolTip: String
    public let openInWindowTitle: String
    public let openInWindowToolTip: String

    public init(title: String, subtitle: String, backTitle: String, backToolTip: String, openInWindowTitle: String, openInWindowToolTip: String) {
        self.title = title
        self.subtitle = subtitle
        self.backTitle = backTitle
        self.backToolTip = backToolTip
        self.openInWindowTitle = openInWindowTitle
        self.openInWindowToolTip = openInWindowToolTip
    }
}

/// Compare in the grown popover: its bar and its content.
public struct ComparePaneViewModel: Equatable, Sendable {
    public let bar: CompareBarViewModel
    public let content: CompareContentViewModel

    public init(bar: CompareBarViewModel, content: CompareContentViewModel) {
        self.bar = bar
        self.content = content
    }
}

/// The Compare window: its title and its content.
public struct CompareWindowViewModel: Equatable, Sendable {
    public let windowTitle: String
    public let content: CompareContentViewModel

    public init(windowTitle: String, content: CompareContentViewModel) {
        self.windowTitle = windowTitle
        self.content = content
    }
}

/// Displays the Compare window; the presenter calls it only when what it shows changes.
@MainActor
public protocol CompareWindowView: AnyObject {
    func display(_ viewModel: CompareWindowViewModel)
}
