import Foundation

/// Words the popover's content for a screen: the empty states' cards, the focus layout, or the listed sessions in their
/// groups, with the ways back and the row that opens today's ended sessions.
public enum PopoverContentPresenter {
    /// `groups` are every session's, in the order the lists keep.
    public static func map(screen: PopoverScreen, groups: [SimulatorGroup], context: PopoverContext) -> PopoverContentViewModel {
        let locale = context.locale
        switch screen {
        case let .live(live, endedToday):
            let content: PopoverContentViewModel.Live = switch live {
            case .empty: .empty(EmptyStatePresenter.map(host: context.host, simulators: context.simulators, locale: locale))
            case let .focus(session): .focus(FocusPresenter.map(session: session, context: context))
            case let .overview(sessions): .overview(SessionListPresenter.overview(sessions: sessions, groups: groups, context: context))
            }
            return .live(content, endedToday: endedToday > 0 ? endedTodayRow(count: endedToday, locale: locale) : nil)
        case let .ended(sessions):
            return .ended(
                back: popoverLocalized("Active sessions", locale: locale),
                groups: SessionListPresenter.ended(sessions: sessions, groups: groups, context: context),
                emptyText: sessions.isEmpty ? popoverLocalized("No sessions", locale: locale) : nil)
        case let .session(session, back):
            let title = switch back {
            case .live: popoverLocalized("All sessions", locale: locale)
            case .ended: popoverLocalized("Ended today", locale: locale)
            }
            return .session(back: title, session: FocusPresenter.map(session: session, context: context))
        }
    }

    private static func endedTodayRow(count: Int, locale: Locale) -> EndedTodayRowViewModel {
        EndedTodayRowViewModel(
            title: popoverLocalized("Ended today", locale: locale),
            count: popoverLocalized("\(count) sessions", locale: locale),
            accessibilityLabel: popoverLocalized("Ended today, \(count) sessions", locale: locale),
            accessibilityHint: popoverLocalized("Lists today's ended sessions", locale: locale))
    }
}
