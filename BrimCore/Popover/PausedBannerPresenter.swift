import Foundation

/// Words the paused banner, with the time tracking paused in the locale's short time style.
public enum PausedBannerPresenter {
    /// No banner while tracking, when there is no time it paused at.
    public static func map(pausedAt: Date?, locale: Locale, calendar: Calendar) -> PausedBannerViewModel? {
        guard let pausedAt else { return nil }
        return PausedBannerViewModel(
            text: popoverLocalized("Tracking paused · numbers frozen at \(time(of: pausedAt, locale: locale, calendar: calendar))", locale: locale),
            resumeTitle: popoverLocalized("Resume", locale: locale))
    }

    private static func time(of date: Date, locale: Locale, calendar: Calendar) -> String {
        date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar, timeZone: calendar.timeZone))
    }
}
