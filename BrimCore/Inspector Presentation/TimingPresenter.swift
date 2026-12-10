import Foundation

/// Words the Timing view's chart and the timing card.
public enum TimingPresenter {
    public static func chart(session: Session, locale: Locale) -> TimingChartViewModel {
        let timed = SessionInsights(session: session).rows.compactMap { row in
            row.request.timing?.durationMs.flatMap { $0 > 0 ? (row.number, $0, row.request.timing?.ttftMs) : nil }
        }
        let longest = timed.map(\.1).max() ?? 0
        let bars = timed.map { number, duration, firstToken in
            let text = DurationWording.duration(duration, locale: locale)
            let spoken = firstToken.map {
                let capped = min(max($0, 0), duration)
                return inspectorLocalized("Request \(number), \(text), first token after \(DurationWording.duration(capped, locale: locale))", locale: locale)
            } ?? inspectorLocalized("Request \(number), \(text)", locale: locale)
            return TimingChartViewModel.Bar(
                number: self.number(number, locale: locale), duration: text, height: duration / longest,
                firstTokenShare: firstToken.map { min(max($0, 0), duration) / duration }, accessibilityLabel: spoken)
        }
        let measuresFirstTokens = session.requests.contains { $0.timing?.ttftMs != nil }
        return TimingChartViewModel(
            title: inspectorLocalized("Time per request", locale: locale),
            firstTokenTitle: inspectorLocalized("First token", locale: locale),
            restTitle: inspectorLocalized("Rest of the response", locale: locale),
            content: bars.isEmpty ? .empty(inspectorLocalized("No completed request with timing yet.", locale: locale)) : .bars(bars),
            note: bars.isEmpty || measuresFirstTokens
                ? nil
                : inspectorLocalized("Time to first token comes from the unified log (tier A); the probe doesn't measure it.", locale: locale))
    }

    public static func table(session: Session, locale: Locale) -> TimingTableViewModel {
        let rows = SessionInsights(session: session).rows.filter(\.request.isCompleted).reversed().map { row in
            let share = cachedShare(of: row.request.usage)
            let duration = DurationWording.duration(row.request.timing?.durationMs, locale: locale)
            let firstToken = DurationWording.duration(row.request.timing?.ttftMs, locale: locale)
            let cached = share.map { TokenWording.percent($0, locale: locale) }
            let spoken = [
                inspectorLocalized(
                    "Request \(row.number), \(duration == TokenWording.missing ? inspectorLocalized("duration unknown", locale: locale) : duration)",
                    locale: locale),
                firstToken == TokenWording.missing ? nil : inspectorLocalized("first token after \(firstToken)", locale: locale),
                cached.map { inspectorLocalized("\($0) of the input cached", locale: locale) },
            ]
            return TimingTableViewModel.Row(
                number: number(row.number, locale: locale), duration: duration, firstToken: firstToken, cachedShare: share,
                cached: cached ?? TokenWording.missing, accessibilityLabel: spoken.compactMap(\.self).joined(separator: ", "))
        }
        return TimingTableViewModel(
            title: inspectorLocalized("Timing", locale: locale),
            numberHeader: inspectorLocalized("#", locale: locale),
            durationHeader: inspectorLocalized("Duration", locale: locale),
            firstTokenHeader: inspectorLocalized("First token", locale: locale),
            cachedHeader: inspectorLocalized("Input cached", locale: locale),
            rows: rows)
    }

    /// At most the whole input, since the counts come from an untrusted producer.
    private static func cachedShare(of usage: Event.TokenUsage?) -> Double? {
        guard let input = usage?.input, input > 0, let cached = usage?.cached else { return nil }
        return min(max(Double(cached) / Double(input), 0), 1)
    }

    private static func number(_ number: Int, locale: Locale) -> String {
        number.formatted(.number.grouping(.never).locale(locale))
    }
}
