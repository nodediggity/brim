public struct PopoverNavigation: Equatable, Sendable {
    public private(set) var selectedSession: Session.Key?
    public private(set) var isShowingEndedSessions = false
    public private(set) var sessionFilter: SessionFilter?
    public private(set) var renamingSession: Session.Key?

    public init() {}

    /// - Parameters:
    ///   - sessions: in recent-activity order.
    ///   - session: the session under a key, or under the key of the session it was folded into.
    public func screen(
        sessions: @autoclosure () -> [Session], session: (Session.Key) -> Session?, now: Double, startOfDay: Double
    ) -> PopoverScreen {
        PopoverScreen(
            sessions: sessions(), selected: selectedSession.flatMap(session), showingEnded: isShowingEndedSessions, now: now,
            startOfDay: startOfDay)
    }

    public mutating func select(_ key: Session.Key) {
        selectedSession = key
    }

    @discardableResult
    public mutating func filter(_ filter: SessionFilter?) -> Bool {
        guard filter != sessionFilter else { return false }
        sessionFilter = filter
        return true
    }

    public mutating func showEndedSessions() {
        isShowingEndedSessions = true
    }

    public mutating func startRenaming(_ key: Session.Key) {
        selectedSession = key
        renamingSession = key
    }

    @discardableResult
    public mutating func stopRenaming() -> Session.Key? {
        defer { renamingSession = nil }
        return renamingSession
    }

    /// So a draft of the old name is never saved over the new one.
    public mutating func nameChanged(for key: Session.Key) {
        if renamingSession == key {
            renamingSession = nil
        }
    }

    public mutating func endRenaming(unlessShowing screen: PopoverScreen) {
        guard let renamingSession else { return }
        if case let .session(session, _) = screen, session.key == renamingSession { return }
        self.renamingSession = nil
    }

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
