/// What the popover's content shows.
public enum PopoverContentViewModel: Equatable, Sendable {
    case live(Live, endedToday: EndedTodayRowViewModel?)
    case ended(back: String, groups: [SimulatorGroupViewModel], emptyText: String?)
    case session(back: String, session: FocusViewModel)

    /// The empty states' cards, or the overview.
    public enum Live: Equatable, Sendable {
        case empty([EmptyStateCard])
        case overview(OverviewViewModel)
    }
}

/// The row under the live content that opens today's ended sessions.
public struct EndedTodayRowViewModel: Equatable, Sendable {
    public let title: String
    public let count: String
    public let accessibilityLabel: String
    public let accessibilityHint: String

    public init(title: String, count: String, accessibilityLabel: String, accessibilityHint: String) {
        self.title = title
        self.count = count
        self.accessibilityLabel = accessibilityLabel
        self.accessibilityHint = accessibilityHint
    }
}
