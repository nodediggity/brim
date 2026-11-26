/// Where the user has taken the popover: the session it shows alone, whether it lists today's ended sessions, the
/// overview's filter, and the session whose title is being edited.
public struct PopoverNavigation: Equatable, Sendable {
    /// Kept while the popover is closed.
    public private(set) var selectedSession: Session.Key?
    public private(set) var isShowingEndedSessions = false
    /// `nil` lists every shown session.
    public private(set) var sessionFilter: SessionFilter?
    /// Only ever the session the screen shows alone.
    public private(set) var renamingSession: Session.Key?

    public init() {}

    public func screen(of aggregator: SessionAggregator, now: Double, startOfDay: Double) -> PopoverScreen {
        PopoverScreen(aggregator: aggregator, selected: selectedSession, showingEnded: isShowingEndedSessions, now: now, startOfDay: startOfDay)
    }

    public mutating func select(_ key: Session.Key) {
        selectedSession = key
    }

    /// - Returns: whether the filter changed.
    @discardableResult
    public mutating func filter(_ filter: SessionFilter?) -> Bool {
        guard filter != sessionFilter else { return false }
        sessionFilter = filter
        return true
    }

    public mutating func showEndedSessions() {
        isShowingEndedSessions = true
    }

    /// Shows the session alone, editing its title.
    public mutating func startRenaming(_ key: Session.Key) {
        selectedSession = key
        renamingSession = key
    }

    /// - Returns: the session that was being renamed, if any.
    @discardableResult
    public mutating func stopRenaming() -> Session.Key? {
        defer { renamingSession = nil }
        return renamingSession
    }

    /// Ends an edit open over the session's name once the name changes, rather than saving a draft of the name it replaced.
    public mutating func nameChanged(for key: Session.Key) {
        if renamingSession == key {
            renamingSession = nil
        }
    }

    /// Ends an edit once `screen` no longer shows its session alone.
    public mutating func endRenaming(unlessShowing screen: PopoverScreen) {
        guard let renamingSession else { return }
        if case let .session(session, _) = screen, session.key == renamingSession { return }
        self.renamingSession = nil
    }

    /// Leaves a shown session for the screen it was opened from, or the ended sessions for the live screen; on the
    /// live screen there is nowhere to go back to.
    /// - Returns: whether it went back.
    public mutating func goBack(from screen: PopoverScreen) -> Bool {
        selectedSession = nil
        switch screen {
        case .session: return true
        case .ended:
            isShowingEndedSessions = false
            return true
        case .live: return false
        }
    }
}
