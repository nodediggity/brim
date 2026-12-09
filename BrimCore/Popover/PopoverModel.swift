import Foundation

/// The popover's navigation and renaming, over the tracked sessions and their names.
@MainActor
public final class PopoverModel {
    private let tracker: SessionTracker
    private let naming: SessionNaming
    private let calendar: Calendar
    private let changed: @MainActor () -> Void
    public private(set) var navigation = PopoverNavigation()

    public init(tracker: SessionTracker, naming: SessionNaming, calendar: Calendar = .current, changed: @escaping @MainActor () -> Void) {
        self.tracker = tracker
        self.naming = naming
        self.calendar = calendar
        self.changed = changed
    }

    public var screen: PopoverScreen {
        let startOfDay = calendar.startOfDay(for: Date(timeIntervalSince1970: tracker.time / 1000)).millisecondsSince1970
        let aggregator = tracker.aggregator
        return navigation.screen(sessions: aggregator.sessionsByRecentActivity, session: aggregator.session, now: tracker.time, startOfDay: startOfDay)
    }

    public var sessions: PopoverSessions {
        let screen = screen
        let names = Dictionary(screen.sessions.compactMap { session in name(for: session.key).map { (session.key, $0) } }) { first, _ in first }
        return PopoverSessions(
            screen: screen, names: names, numbers: tracker.aggregator.sessionNumbers,
            groups: Self.listsSessions(screen) ? tracker.aggregator.groupedBySimulator : [], time: tracker.time,
            renaming: navigation.renamingSession, filter: navigation.sessionFilter)
    }

    public func name(for key: Session.Key) -> String? {
        naming.name(for: key, foldedKeys: tracker.aggregator.foldedKeys(into: key))
    }

    /// A folded copy's key renames the session it was folded into.
    public func rename(_ key: Session.Key, to name: String) {
        let key = session(key)
        naming.rename(key, foldedKeys: tracker.aggregator.foldedKeys(into: key), to: name, at: tracker.time)
        navigation.nameChanged(for: key)
        didChange()
    }

    public func select(_ key: Session.Key) {
        navigation.select(key)
        didChange()
    }

    /// Selects the session, found through a folded copy's key too; a session that's gone leaves the screen as it was.
    @discardableResult
    public func open(_ key: Session.Key) -> Bool {
        guard let session = tracker.aggregator.session(key) else { return false }
        select(session.key)
        return true
    }

    public func filter(_ filter: SessionFilter?) {
        guard navigation.filter(filter) else { return }
        didChange()
    }

    public func showEndedSessions() {
        navigation.showEndedSessions()
        didChange()
    }

    public func startRenaming(_ key: Session.Key) {
        navigation.startRenaming(session(key))
        didChange()
    }

    public func commitRenaming(to name: String) {
        guard let key = navigation.stopRenaming() else { return }
        rename(key, to: name)
    }

    public func cancelRenaming() {
        guard navigation.stopRenaming() != nil else { return }
        didChange()
    }

    @discardableResult
    public func goBack() -> Bool {
        guard navigation.goBack(from: screen) else { return false }
        didChange()
        return true
    }

    /// Ends an edit whose session the screen no longer shows alone. Whoever changed the sessions tells of the change.
    public func sessionsChanged() {
        guard navigation.renamingSession != nil else { return }
        navigation.endRenaming(unlessShowing: screen)
    }

    private static func listsSessions(_ screen: PopoverScreen) -> Bool {
        switch screen {
        case .live(.overview, _), .ended: true
        case .live(.empty, _), .session: false
        }
    }

    private func session(_ key: Session.Key) -> Session.Key {
        tracker.aggregator.session(key)?.key ?? key
    }

    private func didChange() {
        sessionsChanged()
        changed()
    }
}
