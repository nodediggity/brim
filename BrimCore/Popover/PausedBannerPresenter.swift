import Foundation

/// Words the paused banner, with the time tracking paused in the locale's short time style.
public enum PausedBannerPresenter {
    /// No banner while tracking.
    public static func map(isPaused: Bool, pausedAt: Date?, locale: Locale, calendar: Calendar) -> PausedBannerViewModel? {
        guard isPaused else { return nil }
        let text = if let pausedAt {
            localized("Tracking paused · numbers frozen at \(time(of: pausedAt, locale: locale, calendar: calendar))", table: "Popover", locale: locale)
        } else {
            localized("Tracking paused", table: "Popover", locale: locale)
        }
        return PausedBannerViewModel(text: text, resumeTitle: localized("Resume", table: "Popover", locale: locale))
    }

    private static func time(of date: Date, locale: Locale, calendar: Calendar) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar, timeZone: calendar.timeZone))
    }
}
