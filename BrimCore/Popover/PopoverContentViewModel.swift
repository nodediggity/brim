/// What the popover's content shows; the session rows stand in for the overview's and the Ended screen's lists until
/// they exist.
public enum PopoverContentViewModel: Equatable, Sendable {
    case live(Live, endedToday: EndedTodayRowViewModel?)
    case ended(back: String, sessions: [SessionRowViewModel], emptyText: String?)
    case session(back: String, session: FocusViewModel)

    public enum Live: Equatable, Sendable {
        case empty([EmptyStateCard])
        case focus(FocusViewModel)
        case overview([SessionRowViewModel])
    }
}

public struct SessionRowViewModel: Equatable, Sendable {
    /// Selects the session when its row is clicked.
    public let key: Session.Key
    public let title: String

    public init(key: Session.Key, title: String) {
        self.key = key
        self.title = title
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
