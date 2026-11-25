/// What the popover's content shows: a selected session, today's ended sessions, or what is live.
public enum PopoverScreen: Equatable, Sendable {
    case live(Live, endedToday: Int)
    case ended([Session])
    case session(Session, back: Back)

    /// The live screen's form, from the sessions shown now.
    public enum Live: Equatable, Sendable {
        case empty
        case focus(Session)
        case overview([Session])
    }

    /// Where the session screen's back button returns to.
    public enum Back: Equatable, Sendable {
        case live
        case ended
    }

    /// A selected session while it exists, else today's ended sessions while they're asked for, else what is live.
    /// Ended today means not active, with a last activity at or after `startOfDay`, and not shown: a session lingering
    /// after it ended joins them once it leaves the focus.
    public init(aggregator: SessionAggregator, selected: Session.Key?, showingEnded: Bool, now: Double, startOfDay: Double) {
        if let selected, let session = aggregator.session(selected) {
            self = .session(session, back: showingEnded ? .ended : .live)
            return
        }
        let sessions = aggregator.sessionsByRecentActivity
        let shown = SessionAggregator.shown(sessions, now: now)
        let shownKeys = Set(shown.map(\.key))
        let endedToday = sessions.filter {
            !SessionAggregator.isActive($0, now: now) && $0.lastActivity >= startOfDay && !shownKeys.contains($0.key)
        }
        if showingEnded {
            self = .ended(endedToday)
            return
        }
        let live: Live = switch shown.count {
        case 0: .empty
        case 1: .focus(shown[0])
        default: .overview(shown)
        }
        self = .live(live, endedToday: endedToday.count)
    }
}

extension PopoverScreen {
    /// Every session the screen shows.
    public var sessions: [Session] {
        switch self {
        case let .live(.focus(session), _), let .session(session, _): [session]
        case let .live(.overview(sessions), _), let .ended(sessions): sessions
        case .live(.empty, _): []
        }
    }
}
