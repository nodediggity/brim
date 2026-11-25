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
                back: popoverLocalized("Active sessions", locale: locale),
                sessions: sessions.map(row),
                emptyText: sessions.isEmpty ? popoverLocalized("No sessions", locale: locale) : nil)
        case let .session(session, back):
            let title = switch back {
            case .live: popoverLocalized("All sessions", locale: locale)
            case .ended: popoverLocalized("Ended today", locale: locale)
            }
            return .session(back: title, session: row(session))
        }
    }

    private static func row(for session: Session, number: Int?, locale: Locale) -> SessionRowViewModel {
        let title = number.map { popoverLocalized("\(session.appName) · session \($0)", locale: locale) } ?? session.appName
        return SessionRowViewModel(key: session.key, title: title)
    }

    private static func endedTodayRow(count: Int, locale: Locale) -> EndedTodayRowViewModel {
        EndedTodayRowViewModel(
            title: popoverLocalized("Ended today", locale: locale),
            count: popoverLocalized("\(count) sessions", locale: locale),
            accessibilityLabel: popoverLocalized("Ended today, \(count) sessions", locale: locale),
            accessibilityHint: popoverLocalized("Lists today's ended sessions", locale: locale))
    }
}
