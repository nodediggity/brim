import Foundation

/// Words the Tokens view's chart from the session's timeline.
public enum ContextChartPresenter {
    public static func map(session: Session, budget: ContextBudget, locale: Locale) -> ContextChartViewModel {
        let timeline = SessionTimeline(session: session, budget: budget)
        let title = inspectorLocalized("Context after each request", locale: locale)
        guard let size = timeline.contextSize, size > 0, !timeline.bars.isEmpty || timeline.failedSlot != nil else {
            return ContextChartViewModel(title: title, legend: [], content: .empty(emptyText(timeline, locale: locale)))
        }
        var slots = timeline.bars.map { ContextChartViewModel.Slot.bar(bar($0, isLatest: $0 == timeline.bars.last, size: size, locale: locale)) }
        if let number = timeline.failedSlot {
            slots.append(.failed(failed(number, needed: session.overflow?.tokenCount, locale: locale)))
        }
        slots += timeline.projections.map { .projected(projected($0, size: size, budget: budget, locale: locale)) }
        return ContextChartViewModel(
            title: title, legend: legend(of: timeline, locale: locale),
            content: .plot(
                ContextChartViewModel.Plot(
                    axis: axis(size: size, budget: budget, locale: locale), slots: slots,
                    footnote: footnote(of: timeline, insights: SessionInsights(session: session), budget: budget, locale: locale),
                    accessibilityLabel: inspectorLocalized(
                        "\(title); warning from \(TokenWording.percent(budget.warningThreshold, locale: locale)), critical from \(TokenWording.percent(budget.criticalThreshold, locale: locale))",
                        locale: locale))))
    }

    /// A completed request without counts is no failure: on iOS 26 every request is one.
    private static func emptyText(_ timeline: SessionTimeline, locale: Locale) -> String {
        if !timeline.bars.isEmpty || timeline.failedSlot != nil {
            return inspectorLocalized("The context window's size isn't known yet.", locale: locale)
        }
        let withoutCounts =
            !timeline.turns.isEmpty && timeline.turns.allSatisfy { $0.prompt == nil && $0.response == nil && !$0.ranOutOfContext && !$0.failed }
        return withoutCounts
            ? inspectorLocalized("This session's runtime logs no token counts per request.", locale: locale)
            : inspectorLocalized("No completed request with token counts yet.", locale: locale)
    }

    private static func legend(of timeline: SessionTimeline, locale: Locale) -> [ContextChartViewModel.LegendEntry] {
        var parts: [SessionInsights.Part] = []
        if timeline.instructions != nil { parts.append(.instructions) }
        if timeline.toolDefinitions != nil { parts.append(.toolDefinitions) }
        if timeline.outputFormat != nil { parts.append(.outputFormat) }
        parts += [.earlierTurns, .latestResponse]
        var entries = parts.map { ContextChartViewModel.LegendEntry(key: .part($0), title: PartWording.title($0, brief: true, locale: locale)) }
        if !timeline.projections.isEmpty {
            entries.append(ContextChartViewModel.LegendEntry(key: .projected, title: inspectorLocalized("Projected", locale: locale)))
        }
        return entries
    }

    private static func axis(size: Int, budget: ContextBudget, locale: Locale) -> [ContextChartViewModel.AxisMark] {
        [
            .init(label: TokenWording.count(size, locale: locale), position: 1, style: .size),
            .init(label: TokenWording.percent(budget.criticalThreshold, locale: locale), position: budget.criticalThreshold, style: .critical),
            .init(label: TokenWording.percent(budget.warningThreshold, locale: locale), position: budget.warningThreshold, style: .warning),
            .init(label: TokenWording.count(0, locale: locale), position: 0, style: .zero),
        ]
    }

    private static func bar(_ bar: SessionTimeline.Bar, isLatest: Bool, size: Int, locale: Locale) -> ContextChartViewModel.Bar {
        let layers = bar.shares.filter { $0.tokens.count > 0 }
        let exactness = bar.shares.last?.tokens.exactness ?? .exact
        let total = TokenWording.count(bar.total, locale: locale)
        let spokenLayers = layers.map {
            "\(PartWording.title($0.part, brief: true, locale: locale)) \(TokenWording.count($0.tokens.count, locale: locale))"
        }
        return ContextChartViewModel.Bar(
            number: RequestWording.number(bar.number, locale: locale),
            layers: layers.map { .init(part: $0.part, height: Double($0.tokens.count) / Double(size)) },
            totalLabel: isLatest ? total : nil,
            toolTip: TokenWording.toolTip(for: exactness, locale: locale),
            accessibilityLabel: inspectorLocalized(
                "Request \(bar.number), \(total) tokens, \(TokenWording.text(for: exactness, locale: locale)); \(spokenLayers.joined(separator: ", "))",
                locale: locale))
    }

    private static func failed(_ number: Int, needed: Int?, locale: Locale) -> ContextChartViewModel.Failed {
        guard let needed else {
            return .init(
                number: RequestWording.number(number, locale: locale), label: inspectorLocalized("overflow", locale: locale),
                accessibilityLabel: inspectorLocalized("Request \(number) ran out of context", locale: locale))
        }
        let count = TokenWording.count(needed, locale: locale)
        return .init(
            number: RequestWording.number(number, locale: locale), label: inspectorLocalized("needed \(count)", locale: locale),
            accessibilityLabel: inspectorLocalized("Request \(number) ran out of context, needed \(count) tokens", locale: locale))
    }

    private static func projected(
        _ projection: SessionTimeline.Projection, size: Int, budget: ContextBudget, locale: Locale
    ) -> ContextChartViewModel.Projected {
        let level = budget.level(tokens: projection.total, contextSize: size)
        let spoken =
            projection.overflows
            ? inspectorLocalized("Request \(projection.number), projected to run out of context", locale: locale)
            : inspectorLocalized(
                "Request \(projection.number), projected, \(TokenWording.count(projection.total, locale: locale)) tokens, estimated", locale: locale)
        return .init(
            number: RequestWording.number(projection.number, locale: locale), height: Double(projection.total) / Double(size),
            isAlarming: projection.overflows || level >= .critical,
            overflowLabel: projection.overflows ? inspectorLocalized("overflow", locale: locale) : nil,
            accessibilityLabel: spoken)
    }

    private static func footnote(
        of timeline: SessionTimeline, insights: SessionInsights, budget: ContextBudget, locale: Locale
    ) -> ContextChartViewModel.Footnote? {
        if let step = timeline.projectionStep {
            var tail: [String] = []
            if let at = timeline.crossesWarningAt {
                tail.append(
                    inspectorLocalized("crosses \(TokenWording.percent(budget.warningThreshold, locale: locale)) on request \(at)", locale: locale))
            }
            if let at = timeline.crossesCriticalAt {
                tail.append(
                    inspectorLocalized("crosses \(TokenWording.percent(budget.criticalThreshold, locale: locale)) on request \(at)", locale: locale))
            }
            if let at = timeline.overflowsAt {
                tail.append(inspectorLocalized("overflows on request \(at)", locale: locale))
            }
            let says =
                tail.isEmpty
                ? inspectorLocalized("no overflow within \(SessionTimeline.maxProjections) more requests", locale: locale)
                : tail.joined(separator: ", ")
            let signed = step.formatted(.number.sign(strategy: .always()).locale(locale))
            return .projection(inspectorLocalized("Projection at \(signed) tokens per request (estimate): \(says).", locale: locale))
        }
        if let request = insights.overflowRequest {
            return .failure(inspectorLocalized("Request \(request) ran out of context.", locale: locale))
        }
        return insights.failedRequest.map { .failure(inspectorLocalized("Request \($0) failed.", locale: locale)) }
    }
}
