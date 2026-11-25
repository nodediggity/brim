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
    /// `nil` until the banner is first shown, which may be as no banner.
    private var shownBanner: PausedBannerViewModel??
    private var shownContent: PopoverContentViewModel?
    private var shownMenu: PopoverMenuViewModel?

    /// - Parameters:
    ///   - host: read at each presentation, since the model's availability can change while Brim runs.
    ///   - calendar: gives the paused banner's time zone.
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

    public func present(_ model: LiveModel) {
        let host = host()
        let header = PopoverHeaderPresenter.map(host: host, sourceHealth: model.sourceHealth, isPaused: model.isPaused, locale: locale)
        if header != shownHeader {
            shownHeader = header
            self.header.display(header)
        }
        let banner = PausedBannerPresenter.map(isPaused: model.isPaused, pausedAt: model.pausedAt, locale: locale, calendar: calendar)
        if shownBanner != .some(banner) {
            shownBanner = .some(banner)
            self.banner.display(banner)
        }
        let content = PopoverContentPresenter.map(
            screen: model.screen, numbers: model.aggregator.sessionNumbers, host: host, simulators: model.simulators, locale: locale)
        if content != shownContent {
            shownContent = content
            self.content.display(content)
        }
        let menu = PopoverMenuPresenter.map(isDemoRunning: model.isDemoRunning, latency: model.latency, locale: locale)
        if menu != shownMenu {
            shownMenu = menu
            self.menu.display(menu)
        }
    }
}
