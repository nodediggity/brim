import Foundation

/// Words the focus layout: the session card, the overflow or turns left, and the recent requests.
public enum FocusPresenter {
    /// How many of the newest requests are listed.
    static let recentRequestCount = 8

    public static func map(
        session: Session, number: Int?, name: String?, simulators: [SimulatorDevice], budget: ContextBudget, now: Double, locale: Locale,
        calendar: Calendar
    ) -> FocusViewModel {
        let insights = SessionInsights(session: session)
        let outlook: FocusViewModel.Outlook? = if session.hasOverflowed {
            .overflow(overflowCard(for: session, insights: insights, locale: locale))
        } else {
            insights.turnsLeft.map { .turnsLeft(turnsLeftCard(turns: $0, locale: locale)) }
        }
        return FocusViewModel(
            session: SessionCardPresenter.map(
                session: session, number: number, name: name, simulators: simulators, budget: budget, now: now, locale: locale, calendar: calendar),
            outlook: outlook,
            requests: insights.rows.isEmpty
                ? nil : recentRequests(insights, isLive: SessionAggregator.isLive(session, now: now), locale: locale))
    }

    private static func turnsLeftCard(turns: Int, locale: Locale) -> TurnsLeftCardViewModel {
        let about = popoverLocalized("About", locale: locale)
        let count = popoverLocalized("\(turns) more turns", locale: locale)
        return TurnsLeftCardViewModel(
            text: StyledText(text: popoverLocalized("\(about) \(count) at the current pace", locale: locale), bold: [count], italic: [about]),
            badge: TokenWording.badge(for: .estimated, locale: locale),
            toolTip: popoverLocalized("Tokens left divided by the average growth per request after the first.", locale: locale),
            accessibilityLabel: popoverLocalized("Estimate: about \(turns) more turns at the current pace", locale: locale))
    }

    /// The needed count against the overflow's window, else the session's; the earlier turns' share of the window from the
    /// last request total, less the instructions.
    private static func overflowCard(for session: Session, insights: SessionInsights, locale: Locale) -> OverflowCardViewModel {
        let title = insights.overflowRequest.map { popoverLocalized("Request \($0) ran out of context", locale: locale) }
            ?? popoverLocalized("Ran out of context", locale: locale)
        let neededCount = session.overflow?.tokenCount
        let size = session.overflow?.contextSize ?? session.contextSize
        let needed = neededCount.flatMap { needed in
            size.map { size in
                let neededText = TokenWording.count(needed, locale: locale)
                let sizeText = TokenWording.count(size, locale: locale)
                return OverflowCardViewModel.Needed(
                    text: StyledText(
                        text: popoverLocalized("It needed \(neededText) tokens; the window holds \(sizeText).", locale: locale),
                        bold: [neededText, sizeText]),
                    // The framework's own error reports the needed count.
                    toolTip: TokenWording.toolTip(for: .exact, locale: locale),
                    accessibilityLabel: popoverLocalized(
                        "It needed \(neededText) tokens, \(TokenWording.text(for: .exact, locale: locale)); the window holds \(sizeText).",
                        locale: locale),
                    over: needed > size ? popoverLocalized("\(TokenWording.count(needed - size, locale: locale)) over.", locale: locale) : nil)
            }
        }
        return OverflowCardViewModel(
            title: title, needed: needed,
            unknownNeeded: neededCount == nil ? popoverLocalized("The framework didn't report how many tokens it needed.", locale: locale) : nil,
            advice: advice(for: session, insights: insights, locale: locale))
    }

    private static func advice(for session: Session, insights: SessionInsights, locale: Locale) -> OverflowCardViewModel.Advice? {
        guard let total = insights.rows.last(where: { $0.total != nil })?.total, let size = session.contextSize, size > 0 else { return nil }
        let earlier = max(0, total.count - (session.instructionsTokens ?? 0))
        let percent = Int((Double(earlier) / Double(size) * 100).rounded())
        return OverflowCardViewModel.Advice(
            text: popoverLocalized("Earlier turns are \(percent)% of the window. Try:", locale: locale),
            tips: [
                popoverLocalized("• Start a new session and carry a summary forward", locale: locale),
                popoverLocalized("• Trim or shorten earlier turns", locale: locale),
            ])
    }

    private static func recentRequests(_ insights: SessionInsights, isLive: Bool, locale: Locale) -> RecentRequestsViewModel {
        let largest = insights.largestGrowth
        let footer = insights.rows.last(where: { $0.request.usage != nil })?.request.usage.map { usage in
            RecentRequestsViewModel.Footer(
                badge: TokenWording.badge(for: usage.exactness, locale: locale), note: largest.map { note(on: $0, locale: locale) })
        }
        return RecentRequestsViewModel(
            title: popoverLocalized("Recent requests", locale: locale),
            order: popoverLocalized("newest first", locale: locale),
            columns: [
                popoverLocalized("#", locale: locale), popoverLocalized("Input", locale: locale), popoverLocalized("Cached", locale: locale),
                popoverLocalized("Output", locale: locale), popoverLocalized("Time", locale: locale), popoverLocalized("Growth", locale: locale),
            ],
            rows: insights.rows.suffix(recentRequestCount).reversed().map {
                row(for: $0, isLargest: $0.number == largest?.number, isLive: isLive, locale: locale)
            },
            footer: footer)
    }

    /// A request still waiting shows a spinner while its session is live.
    private static func row(for row: SessionInsights.Row, isLargest: Bool, isLive: Bool, locale: Locale) -> RecentRequestsViewModel.Row {
        let request = row.request
        let usage = request.usage
        let counts = (
            input: TokenWording.count(usage?.input, locale: locale), cached: TokenWording.count(usage?.cached, locale: locale),
            output: TokenWording.count(usage?.output, locale: locale))
        let duration = self.duration(request.timing?.durationMs, locale: locale)
        let growth: RecentRequestsViewModel.Row.Growth = switch (row.growth, row.isSetup, isLargest) {
        case (nil, _, _): .unknown(TokenWording.missing)
        case let (growth?, true, _): .setup(signed(growth, locale: locale), caption: popoverLocalized("setup", locale: locale))
        case let (growth?, false, true): .largest(popoverLocalized("▲ \(signed(growth, locale: locale))", locale: locale))
        case let (growth?, false, false): .plain(signed(growth, locale: locale))
        }
        return RecentRequestsViewModel.Row(
            number: String(row.number), input: counts.input, cached: counts.cached, output: counts.output,
            time: request.isCompleted || !isLive ? .duration(duration) : .responding,
            growth: growth,
            toolTip: usage.map { TokenWording.toolTip(for: $0.exactness, locale: locale) },
            accessibilityLabel: rowAccessibilityLabel(row, counts: counts, duration: duration, isLargest: isLargest, locale: locale))
    }

    /// `Request <N>, input <i>, cached <c>, output <o>, <duration>, [setup | grew] <g> tokens, [largest growth], <exactness>`, or
    /// what a request without counts is doing.
    private static func rowAccessibilityLabel(
        _ row: SessionInsights.Row, counts: (input: String, cached: String, output: String), duration: String, isLargest: Bool, locale: Locale
    ) -> String {
        guard let usage = row.request.usage else {
            return row.request.isCompleted
                ? popoverLocalized("Request \(row.number): no token counts", locale: locale)
                : popoverLocalized("Request \(row.number): responding", locale: locale)
        }
        var parts = [
            popoverLocalized("Request \(row.number)", locale: locale),
            popoverLocalized("input \(counts.input)", locale: locale),
            popoverLocalized("cached \(counts.cached)", locale: locale),
            popoverLocalized("output \(counts.output)", locale: locale),
            duration,
        ]
        if let growth = row.growth {
            let count = TokenWording.count(growth, locale: locale)
            parts.append(row.isSetup ? popoverLocalized("setup \(count) tokens", locale: locale) : popoverLocalized("grew \(count) tokens", locale: locale))
        }
        if isLargest { parts.append(popoverLocalized("largest growth", locale: locale)) }
        parts.append(TokenWording.text(for: usage.exactness, locale: locale))
        return parts.joined(separator: ", ")
    }

    private static func note(on largest: SessionInsights.Row, locale: Locale) -> String {
        guard let added = largest.addedInput else { return popoverLocalized("Request \(largest.number) grew the context most.", locale: locale) }
        return popoverLocalized(
            "Request \(largest.number) grew the context most: its prompt added \(TokenWording.count(added, locale: locale)) tokens.", locale: locale)
    }

    /// `+` before zero and positive counts.
    private static func signed(_ count: Int, locale: Locale) -> String {
        count.formatted(.number.sign(strategy: .always(includingZero: true)).locale(locale))
    }

    /// Whole milliseconds below a second, else seconds to one decimal; `—` when unknown.
    private static func duration(_ milliseconds: Double?, locale: Locale) -> String {
        guard let milliseconds else { return TokenWording.missing }
        if milliseconds < 1000 {
            return popoverLocalized("\(Int(milliseconds.rounded())) ms", locale: locale)
        }
        let seconds = (milliseconds / 1000).formatted(.number.precision(.fractionLength(1)).locale(locale))
        return popoverLocalized("\(seconds) s", locale: locale)
    }
}
