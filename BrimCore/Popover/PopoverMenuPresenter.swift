import Foundation

/// Words the popover's menu rows from whether a demo runs and the latency of live events.
public enum PopoverMenuPresenter {
    public static func map(isDemoRunning: Bool, latency: LatencyStatistics, locale: Locale) -> PopoverMenuViewModel {
        PopoverMenuViewModel(
            debugTitle: localized("Debug", table: "Popover", locale: locale),
            startDemoTitle: isDemoRunning
                ? localized("Restart Demo", table: "Popover", locale: locale)
                : localized("Start Demo", table: "Popover", locale: locale),
            stopDemoTitle: localized("Stop Demo", table: "Popover", locale: locale),
            canStopDemo: isDemoRunning,
            latency: latencyLine(latency, locale: locale),
            quitTitle: localized("Quit Brim", table: "Popover", locale: locale))
    }

    private static func latencyLine(_ latency: LatencyStatistics, locale: Locale) -> String {
        guard let p50 = latency.percentile(50), let p95 = latency.percentile(95) else {
            return localized("Event latency: no live events yet", table: "Popover", locale: locale)
        }
        return localized(
            "Event latency p50 \(milliseconds(p50, locale: locale)) ms · p95 \(milliseconds(p95, locale: locale)) ms (n=\(latency.count))",
            table: "Popover", locale: locale)
    }

    /// Whole milliseconds, cut toward zero. Formatted rather than made an `Int`, since a timestamp from the wire can
    /// give a latency too large for one.
    private static func milliseconds(_ value: Double, locale: Locale) -> String {
        value.formatted(.number.rounded(rule: .towardZero, increment: 1).locale(locale))
    }
}
