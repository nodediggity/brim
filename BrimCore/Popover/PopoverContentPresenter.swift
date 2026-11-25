import Foundation

/// Words the popover's content for a screen: the empty states' cards, or rows standing in for the sessions, with the
/// ways back and the row that opens today's ended sessions.
public enum PopoverContentPresenter {
    /// `numbers` are the sessions' numbers within their process.
    public static func map(screen: PopoverScreen, numbers: [Session.Key: Int], host: HostModel, simulators: [SimulatorDevice], locale: Locale) -> PopoverContentViewModel {
        let row = { (session: Session) in self.row(for: session, number: numbers[session.key], locale: locale) }
        switch screen {
        case let .live(live, endedToday):
            let content: PopoverContentViewModel.Live = switch live {
            case .empty: .empty(EmptyStatePresenter.map(host: host, simulators: simulators, locale: locale))
            case let .focus(session): .focus(row(session))
            case let .overview(sessions): .overview(sessions.map(row))
            }
            return .live(content, endedToday: endedToday > 0 ? endedTodayRow(count: endedToday, locale: locale) : nil)
        case let .ended(sessions):
            return .ended(
                back: localized("Active sessions", table: "Popover", locale: locale),
                sessions: sessions.map(row),
                emptyText: sessions.isEmpty ? localized("No sessions", table: "Popover", locale: locale) : nil)
        case let .session(session, back):
            let title = switch back {
            case .live: localized("All sessions", table: "Popover", locale: locale)
            case .ended: localized("Ended today", table: "Popover", locale: locale)
            }
            return .session(back: title, session: row(session))
        }
    }

    private static func row(for session: Session, number: Int?, locale: Locale) -> SessionRowViewModel {
        let title = number.map { localized("\(session.appName) · session \($0)", table: "Popover", locale: locale) } ?? session.appName
        return SessionRowViewModel(key: session.key, title: title)
    }

    private static func endedTodayRow(count: Int, locale: Locale) -> EndedTodayRowViewModel {
        EndedTodayRowViewModel(
            title: localized("Ended today", table: "Popover", locale: locale),
            count: localized("\(count) sessions", table: "Popover", locale: locale),
            accessibilityLabel: localized("Ended today, \(count) sessions", table: "Popover", locale: locale),
            accessibilityHint: localized("Lists today's ended sessions", table: "Popover", locale: locale))
    }
}
