import Foundation

/// Words a comparison's banner, cards and table.
public enum ComparisonPresenter {
    public static func map(_ comparison: SessionComparison, budget: ContextBudget, locale: Locale) -> ComparisonViewModel {
        ComparisonViewModel(
            banner: banner(of: comparison, locale: locale),
            a: card(comparison.a, title: compareLocalized("Run A · context used", locale: locale), budget: budget, locale: locale),
            b: card(comparison.b, title: compareLocalized("Run B · context used", locale: locale), budget: budget, locale: locale),
            difference: difference(of: comparison, locale: locale),
            table: table(of: comparison, locale: locale))
    }

    private static func banner(of comparison: SessionComparison, locale: Locale) -> ComparisonViewModel.Banner {
        let summary = SessionComparisonPresenter.summary(of: comparison, locale: locale)
        guard let relative = comparison.relativeDifference, TokenWording.wholePercent(abs(relative)) != 0 else {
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
        let caption: String? =
            if side.overflowed {
                compareLocalized("Ran out of context", locale: locale)
            } else if let failed = side.failedRequest {
                compareLocalized("Request \(failed) failed", locale: locale)
            } else {
                side.turnsLeft.map { compareLocalized("About \($0) turns left", locale: locale) }
            }
        let spoken = side.context.map { [spoken($0, locale: locale), fill] } ?? [compareLocalized("unknown", locale: locale)]
        return ComparisonViewModel.RunCard(
            title: title, context: TokenWording.count(side.context?.count, locale: locale),
            contextToolTip: toolTip(for: side.context, locale: locale),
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
        let spoken =
            difference.map { [spoken($0, signed: true, locale: locale)] + [percent].compactMap(\.self) }
            ?? [compareLocalized("unknown", locale: locale)]
        return ComparisonViewModel.DifferenceCard(
            title: title, value: difference.map { signed($0.count, locale: locale) } ?? TokenWording.missing,
            valueToolTip: toolTip(for: difference, locale: locale), percent: percent,
            direction: direction(of: difference?.count), lines: lines,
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
            compareLocalized(
                "\(signed(change.perRequest.count, locale: locale)) input tokens per request from request \(change.from) on", locale: locale)
        }
        let measuredA = comparison.rows.count { $0.inputA != nil }
        let measuredB = comparison.rows.count { $0.inputB != nil }
        let lengths =
            measuredA == measuredB || comparison.comparedRequests == 0
            ? nil
            : compareLocalized(
                "Compared after \(comparison.comparedRequests) requests: the runs have \(measuredA) and \(measuredB) measured.", locale: locale)
        return parts + [steady, lengths].compactMap(\.self)
    }

    private static func table(of comparison: SessionComparison, locale: Locale) -> ComparisonViewModel.Table {
        let largest = comparison.rows.flatMap { [$0.inputA?.count ?? 0, $0.inputB?.count ?? 0] }.max() ?? 0
        return ComparisonViewModel.Table(
            title: compareLocalized("Input tokens per request", locale: locale),
            legendA: compareLocalized("Run A", locale: locale), legendB: compareLocalized("Run B", locale: locale),
            numberHeading: compareLocalized("#", locale: locale), aHeading: compareLocalized("A", locale: locale),
            bHeading: compareLocalized("B", locale: locale), deltaHeading: compareLocalized("Δ", locale: locale),
            rows: comparison.rows.map { row(of: $0, largest: largest, locale: locale) })
    }

    private static func row(of row: SessionComparison.Row, largest: Int, locale: Locale) -> ComparisonViewModel.Row {
        let number = RequestWording.number(row.number, locale: locale)
        let (a, b) = (TokenWording.count(row.inputA?.count, locale: locale), TokenWording.count(row.inputB?.count, locale: locale))
        let delta = row.delta.map { signed($0.count, locale: locale) }
        let none = compareLocalized("none", locale: locale)
        let exactness = [row.inputA, row.inputB].compactMap { $0?.exactness }.min()
        let spoken = [
            compareLocalized("Request \(number)", locale: locale),
            compareLocalized("run A \(row.inputA == nil ? none : a)", locale: locale),
            compareLocalized("run B \(row.inputB == nil ? none : b)", locale: locale),
            delta.map {
                row.delta?.count == 0 ? compareLocalized("no difference", locale: locale) : compareLocalized("difference \($0)", locale: locale)
            },
            exactness.map { TokenWording.text(for: $0, locale: locale) },
        ]
        let direction = direction(of: row.delta?.count)
        return ComparisonViewModel.Row(
            number: number, aFraction: fraction(row.inputA, of: largest), bFraction: fraction(row.inputB, of: largest), a: a, b: b,
            delta: delta ?? TokenWording.missing, direction: direction,
            aToolTip: row.inputA.map { TokenWording.toolTip(for: $0.exactness, locale: locale) },
            bToolTip: row.inputB.map { TokenWording.toolTip(for: $0.exactness, locale: locale) },
            deltaToolTip: row.delta.map { TokenWording.toolTip(for: $0.exactness, locale: locale) },
            accessibilityLabel: spoken.compactMap(\.self).joined(separator: ", "))
    }

    private static func fraction(_ input: SessionInsights.Tokens?, of largest: Int) -> Double {
        guard let input, largest > 0 else { return 0 }
        return Double(input.count) / Double(largest)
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

    /// None without a difference.
    private static func direction(of delta: Int?) -> ComparisonViewModel.Direction? {
        switch delta {
        case let count? where count < 0: .less
        case let count? where count > 0: .more
        default: nil
        }
    }
}
