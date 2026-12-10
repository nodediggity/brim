import Foundation

/// Tells each of the popover's parts only when what it shows changes.
@MainActor
public final class PopoverPresenter {
    private let header: any PopoverHeaderView
    private let banner: any PausedBannerView
    private let content: any PopoverContentView
    private let menu: any PopoverMenuView
    private let pane: any PopoverPaneView
    private let host: @MainActor () -> HostModel
    private let locale: Locale
    private let calendar: Calendar

    private var shownHeader: PopoverHeaderViewModel?
    private var shownBanner: PausedBannerViewModel??
    private var shownContent: PopoverContentViewModel?
    private var shownMenu: PopoverMenuViewModel?
    private var shownPane: PopoverPaneViewModel??

    /// `host` is read at each presentation, since the model's availability can change while Brim runs.
    public init(
        header: any PopoverHeaderView, banner: any PausedBannerView, content: any PopoverContentView, menu: any PopoverMenuView,
        pane: any PopoverPaneView, host: @escaping @MainActor () -> HostModel, locale: Locale = .current, calendar: Calendar = .current
    ) {
        self.header = header
        self.banner = banner
        self.content = content
        self.menu = menu
        self.pane = pane
        self.host = host
        self.locale = locale
        self.calendar = calendar
    }

    /// Whether any part was shown anew.
    @discardableResult
    public func present(_ state: PopoverState) -> Bool {
        let host = host()
        let inputs = PopoverInputs(sessions: state.sessions, simulators: state.simulators, host: host, budget: state.budget, locale: locale, calendar: calendar)
        let shown = [
            show(
                PopoverHeaderPresenter.map(host: host, sourceHealth: state.sourceHealth, isPaused: state.pausedAt != nil, locale: locale),
                last: &shownHeader, in: header.display),
            show(PausedBannerPresenter.map(pausedAt: state.pausedAt, locale: locale, calendar: calendar), last: &shownBanner, in: banner.display),
            show(PopoverContentPresenter.map(screen: state.sessions.screen, groups: state.sessions.groups, inputs: inputs), last: &shownContent, in: content.display),
            show(
                PopoverMenuPresenter.map(latency: state.latency, canOpenInspector: state.canOpenInspector, locale: locale),
                last: &shownMenu, in: menu.display),
            show(state.inspected.map { pane($0, inputs: inputs) }, last: &shownPane, in: pane.display),
        ]
        return shown.contains(true)
    }

    /// The session's name comes with it, as the popover's screen may not list it.
    private func pane(_ inspected: InspectedSession, inputs: PopoverInputs) -> PopoverPaneViewModel {
        var names = inputs.names
        names[inspected.session.key] = inspected.name
        let inputs = PopoverInputs(
            numbers: inputs.numbers, names: names, simulators: inputs.simulators, host: inputs.host, budget: inputs.budget, now: inputs.now,
            locale: inputs.locale, calendar: inputs.calendar)
        return .inspector(InspectorPaneViewModel(
            header: InspectorHeaderPresenter.map(session: inspected.session, inputs: inputs), view: inspected.view,
            content: InspectorContentPresenter.map(session: inspected.session, view: inspected.view, budget: inputs.budget, locale: locale)))
    }

    /// Displays `value` unless it is what was last displayed; `last` is `nil` until the first display.
    private func show<Value: Equatable>(_ value: Value, last: inout Value?, in display: (Value) -> Void) -> Bool {
        guard last != .some(value) else { return false }
        last = value
        display(value)
        return true
    }
}
