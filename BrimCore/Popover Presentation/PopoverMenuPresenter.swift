import Foundation

/// Words the popover's menu rows from whether there is a session to inspect (and so to export), whether two runs can be
/// compared, and the latency of live events.
public enum PopoverMenuPresenter {
    public static func map(latency: LatencyStatistics, canOpenInspector: Bool, canCompare: Bool, locale: Locale) -> PopoverMenuViewModel {
        PopoverMenuViewModel(
            openInspectorTitle: popoverLocalized("Open Inspector", locale: locale),
            canOpenInspector: canOpenInspector,
            compareTitle: popoverLocalized("Compare Runs…", locale: locale),
            compareToolTip: popoverLocalized("Compare two runs, e.g. before and after a prompt change.", locale: locale),
            canCompare: canCompare,
            exportTitle: popoverLocalized("Export Session…", locale: locale),
            exportToolTip: exportLocalized("Save this session's events and a readable summary.", locale: locale),
            canExport: canOpenInspector,
            settingsTitle: popoverLocalized("Settings…", locale: locale),
            debugTitle: popoverLocalized("Debug", locale: locale),
            latency: latencyLine(latency, locale: locale),
            quitTitle: popoverLocalized("Quit Brim", locale: locale))
    }

    private static func latencyLine(_ latency: LatencyStatistics, locale: Locale) -> String {
        guard let percentiles = latency.percentiles([50, 95]) else {
            return popoverLocalized("Event latency: no live events yet", locale: locale)
        }
        let (p50, p95) = (percentiles[0], percentiles[1])
        return popoverLocalized(
            "Event latency p50 \(milliseconds(p50, locale: locale)) ms · p95 \(milliseconds(p95, locale: locale)) ms (n=\(latency.count))",
            locale: locale)
    }

    /// Whole milliseconds, cut toward zero. Formatted rather than made an `Int`, since a timestamp from the wire can
    /// give a latency too large for one.
    private static func milliseconds(_ value: Double, locale: Locale) -> String {
        value.formatted(.number.rounded(rule: .towardZero, increment: 1).locale(locale))
    }
}
