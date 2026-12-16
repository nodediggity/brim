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

extension PopoverContentViewModel {
    /// The relaunch failures this shows that `old` didn't, for VoiceOver to announce; nothing when there was nothing before.
    public func announcements(since old: PopoverContentViewModel?) -> [String] {
        guard let old else { return [] }
        let before = Dictionary(old.relaunchFailures) { first, _ in first }
        return relaunchFailures.filter { before[$0.key] != $0.failure }.map(\.failure)
    }

    private var relaunchFailures: [(key: String, failure: String)] {
        let groups: [SimulatorGroupViewModel] = switch self {
        case let .live(.overview(overview), _): overview.groups
        case let .ended(_, groups, _): groups
        case .live(.empty, _), .session: []
        }
        return groups.flatMap(\.apps).compactMap { app in app.relaunch.failure.map { (app.id, $0) } }
    }
}

