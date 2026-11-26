/// What the popover's content shows: a selected session, today's ended sessions, or what is live.
public enum PopoverScreen: Equatable, Sendable {
    case live(Live, endedToday: Int)
    case ended([Session])
    case session(Session, back: Back)

    /// The live screen's form, from the sessions shown now: the list whenever there is one.
    public enum Live: Equatable, Sendable {
        case empty
        case overview([Session])
    }

    /// Where the session screen's back button returns to.
    public enum Back: Equatable, Sendable {
        case live
        case ended
    }

    /// A selected session while it exists, else today's ended sessions while they're asked for, else what is live.
    /// Ended today means not shown, with a last activity at or after `startOfDay`: a session lingering
    /// after it ended joins them once it leaves the focus.
    /// - Parameter sessions: in recent-activity order.
    public init(sessions: @autoclosure () -> [Session], selected: Session?, showingEnded: Bool, now: Double, startOfDay: Double) {
        if let selected {
            self = .session(selected, back: showingEnded ? .ended : .live)
            return
        }
        let sessions = sessions()
        let shown = sessions.shown(now: now)
        let shownKeys = Set(shown.map(\.key))
        let endedToday = sessions.filter { $0.lastActivity >= startOfDay && !shownKeys.contains($0.key) }
        if showingEnded {
            self = .ended(endedToday)
            return
        }
        self = .live(shown.isEmpty ? .empty : .overview(shown), endedToday: endedToday.count)
    }
}

extension PopoverScreen {
    /// Every session the screen shows.
    public var sessions: [Session] {
        switch self {
        case let .session(session, _): [session]
        case let .live(.overview(sessions), _), let .ended(sessions): sessions
        case .live(.empty, _): []
        }
    }
}
