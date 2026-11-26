import Foundation

/// Presents the live model in the popover's parts, telling each part only when what it shows changes.
@MainActor
public final class PopoverPresenter {
    private let header: any PopoverHeaderView
    private let banner: any PausedBannerView
    private let content: any PopoverContentView
    private let menu: any PopoverMenuView
    private let host: @MainActor () -> HostModel
    private let locale: Locale
    private let calendar: Calendar

    private var shownHeader: PopoverHeaderViewModel?
    private var shownBanner: PausedBannerViewModel??
    private var shownContent: PopoverContentViewModel?
    private var shownMenu: PopoverMenuViewModel?

    /// - Parameters:
    ///   - host: read at each presentation, since the model's availability can change while Brim runs.
    ///   - calendar: gives the paused banner's and the session titles' time zone.
    public init(
        header: any PopoverHeaderView, banner: any PausedBannerView, content: any PopoverContentView, menu: any PopoverMenuView,
        host: @escaping @MainActor () -> HostModel, locale: Locale = .current, calendar: Calendar = .current
    ) {
        self.header = header
        self.banner = banner
        self.content = content
        self.menu = menu
        self.host = host
        self.locale = locale
        self.calendar = calendar
    }

    /// - Returns: whether any part was shown anew.
    @discardableResult
    public func present(_ model: LiveModel) -> Bool {
        let host = host()
        let screen = model.screen
        let names = Dictionary(screen.sessions.compactMap { session in model.name(for: session.key).map { (session.key, $0) } }) { first, _ in first }
        let context = PopoverContext(
            numbers: model.aggregator.sessionNumbers, names: names, simulators: model.simulators, host: host, budget: .default,
            now: model.time, locale: locale, calendar: calendar, renaming: model.renamingSession,
            filter: model.sessionFilter)
        let shown = [
            show(
                PopoverHeaderPresenter.map(host: host, sourceHealth: model.sourceHealth, isPaused: model.isPaused, locale: locale),
                last: &shownHeader, in: header.display),
            show(PausedBannerPresenter.map(pausedAt: model.pausedAt, locale: locale, calendar: calendar), last: &shownBanner, in: banner.display),
            show(PopoverContentPresenter.map(screen: screen, groups: model.aggregator.groupedBySimulator, context: context), last: &shownContent, in: content.display),
            show(
                PopoverMenuPresenter.map(isDemoRunning: model.isDemoRunning, latency: model.latency, locale: locale),
                last: &shownMenu, in: menu.display),
        ]
        return shown.contains(true)
    }

    /// Displays `value` unless it is what was last displayed; `last` is `nil` until the first display.
    private func show<Value: Equatable>(_ value: Value, last: inout Value?, in display: (Value) -> Void) -> Bool {
        guard last != .some(value) else { return false }
        last = value
        display(value)
        return true
    }
}
