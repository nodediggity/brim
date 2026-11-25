import Foundation

/// Words the popover's menu rows from whether a demo runs and the latency of live events.
public enum PopoverMenuPresenter {
    public static func map(isDemoRunning: Bool, latency: LatencyStatistics, locale: Locale) -> PopoverMenuViewModel {
        PopoverMenuViewModel(
            debugTitle: popoverLocalized("Debug", locale: locale),
            startDemoTitle: isDemoRunning
                ? popoverLocalized("Restart Demo", locale: locale)
                : popoverLocalized("Start Demo", locale: locale),
            stopDemoTitle: popoverLocalized("Stop Demo", locale: locale),
            canStopDemo: isDemoRunning,
            latency: latencyLine(latency, locale: locale),
            quitTitle: popoverLocalized("Quit Brim", locale: locale))
    }

    private static func latencyLine(_ latency: LatencyStatistics, locale: Locale) -> String {
        guard let percentiles = latency.percentiles([50, 95]) else {
            return popoverLocalized("Event latency: no live events yet", locale: locale)
        }
        let (p50, p95) = (percentiles[0], percentiles[1])
        return popoverLocalized(
            "Event latency p50 \(milliseconds(p50, locale: locale)) ms · p95 \(milliseconds(p95, locale: locale)) ms (n=\(latency.count))", locale: locale)
    }

    /// Whole milliseconds, cut toward zero. Formatted rather than made an `Int`, since a timestamp from the wire can
    /// give a latency too large for one.
    private static func milliseconds(_ value: Double, locale: Locale) -> String {
        value.formatted(.number.rounded(rule: .towardZero, increment: 1).locale(locale))
    }
}
