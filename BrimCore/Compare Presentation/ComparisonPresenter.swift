import Foundation

/// Words a comparison's banner and cards.
public enum ComparisonPresenter {
    public static func map(_ comparison: SessionComparison, budget: ContextBudget, locale: Locale) -> ComparisonViewModel {
        ComparisonViewModel(
            banner: banner(of: comparison, locale: locale),
            a: card(comparison.a, title: compareLocalized("Run A · context used", locale: locale), budget: budget, locale: locale),
            b: card(comparison.b, title: compareLocalized("Run B · context used", locale: locale), budget: budget, locale: locale),
            difference: difference(of: comparison, locale: locale))
    }

    private static func banner(of comparison: SessionComparison, locale: Locale) -> ComparisonViewModel.Banner {
        let summary = SessionComparisonPresenter.summary(of: comparison, locale: locale)
        guard let relative = comparison.relativeDifference, relative != 0 else {
            return .init(headline: nil, summary: summary, accessibilityLabel: summary)
        }
        let direction: ComparisonViewModel.Direction = relative < 0 ? .less : .more
        let headline = ComparisonViewModel.Headline(
            direction: direction, percent: TokenWording.percent(abs(relative), locale: locale),
            word: direction == .less ? compareLocalized("less", locale: locale) : compareLocalized("more", locale: locale))
        return .init(
            headline: headline, summary: summary,
            accessibilityLabel: compareLocalized("\(headline.percent) \(headline.word). \(summary)", locale: locale))
    }

    private static func card(
        _ side: SessionComparison.Side, title: String, budget: ContextBudget, locale: Locale
    ) -> ComparisonViewModel.RunCard {
        let fill = side.fill.map { TokenWording.percent($0, locale: locale) } ?? TokenWording.missing
        let caption: String? = if side.overflowed {
            compareLocalized("Ran out of context", locale: locale)
        } else {
            side.turnsLeft.map { compareLocalized("About \($0) turns left", locale: locale) }
        }
        let spoken = side.context.map { [spoken($0, locale: locale), fill] } ?? [compareLocalized("unknown", locale: locale)]
        return ComparisonViewModel.RunCard(
            title: title, context: TokenWording.count(side.context?.count, locale: locale), contextToolTip: toolTip(for: side.context, locale: locale),
            fill: fill, level: side.level, barFraction: min(max(side.fill ?? 0, 0), 1), warningFraction: budget.warningThreshold,
            caption: caption, ranOut: side.overflowed, accessibilityLabel: ([title] + spoken + [caption].compactMap(\.self)).joined(separator: ", "))
    }

    private static func difference(of comparison: SessionComparison, locale: Locale) -> ComparisonViewModel.DifferenceCard {
        let title = compareLocalized("Difference", locale: locale)
        let difference = comparison.difference
        let percent = comparison.relativeDifference.map {
            (Double(TokenWording.wholePercent($0)) / 100).formatted(.percent.sign(strategy: .always(includingZero: false)).locale(locale))
        }
        let lines = lines(of: comparison, locale: locale)
        let spoken = difference.map { [spoken($0, signed: true, locale: locale)] + [percent].compactMap(\.self) }
            ?? [compareLocalized("unknown", locale: locale)]
        return ComparisonViewModel.DifferenceCard(
            title: title, value: difference.map { signed($0.count, locale: locale) } ?? TokenWording.missing,
            valueToolTip: toolTip(for: difference, locale: locale), percent: percent,
            direction: (difference?.count ?? 0) > 0 ? .more : .less, lines: lines,
            accessibilityLabel: ([title] + spoken + lines).joined(separator: ", "))
    }

    /// Each part that changed, the steady change, and the compared point when the runs' lengths differ and a request
    /// is compared.
    private static func lines(of comparison: SessionComparison, locale: Locale) -> [String] {
        let parts = comparison.partChanges.filter { $0.delta.count != 0 }.map { change in
            let (a, b) = (TokenWording.count(change.a?.count, locale: locale), TokenWording.count(change.b?.count, locale: locale))
            let delta = signed(change.delta.count, locale: locale)
            return compareLocalized("\(PartWording.title(change.part, locale: locale)): \(a) → \(b) (\(delta))", locale: locale)
        }
        let steady = comparison.steadyChange.map { change in
            compareLocalized("\(signed(change.perRequest.count, locale: locale)) input tokens per request from request \(change.from) on", locale: locale)
        }
        let lengths = comparison.a.requests == comparison.b.requests || comparison.comparedRequests == 0 ? nil : compareLocalized(
            "Compared after \(comparison.comparedRequests) requests: the runs have \(comparison.a.requests) and \(comparison.b.requests).",
            locale: locale)
        return parts + [steady, lengths].compactMap(\.self)
    }

    private static func spoken(_ tokens: SessionInsights.Tokens, signed isSigned: Bool = false, locale: Locale) -> String {
        let count = isSigned ? signed(tokens.count, locale: locale) : TokenWording.count(tokens.count, locale: locale)
        return compareLocalized("\(count) tokens, \(TokenWording.text(for: tokens.exactness, locale: locale))", locale: locale)
    }

    private static func toolTip(for tokens: SessionInsights.Tokens?, locale: Locale) -> String {
        tokens.map { TokenWording.toolTip(for: $0.exactness, locale: locale) } ?? TokenWording.badge(for: nil, locale: locale).toolTip
    }

    /// With its sign, except for 0.
    private static func signed(_ count: Int, locale: Locale) -> String {
        count.formatted(.number.sign(strategy: .always(includingZero: false)).locale(locale))
    }
}
