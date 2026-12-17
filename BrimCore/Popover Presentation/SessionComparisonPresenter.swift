import Foundation

/// Words a comparison's banner as whole sentences.
public enum SessionComparisonPresenter {
    public static func summary(of comparison: SessionComparison, locale: Locale) -> String {
        guard let banner = comparison.banner else { return localized("Not enough requests with token counts to compare yet.", locale: locale) }
        return banner.sentences(locale: locale).joined(separator: " ")
    }
}

extension SessionComparison.Banner {
    /// The statement, then the clause and the part change when there are any, each a whole sentence for translators.
    fileprivate func sentences(locale: Locale) -> [String] {
        [statementSentence(locale: locale), clauseSentence(locale: locale), partChange.flatMap { Self.sentence(for: $0, locale: locale) }]
            .compactMap { $0 }
    }

    private func statementSentence(locale: Locale) -> String {
        switch statement {
        case .steadyChange(let change, let a, let b):
            Self.sentence(for: change, a: number(a.count, locale), b: number(b.count, locale), locale: locale)
        case .same(let context, let requests):
            localized("Both runs use \(number(context.count, locale)) tokens after \(requests) requests.", locale: locale)
        case .different(let a, let b, let requests):
            localized(
                "Run B uses \(number(b.count, locale)) tokens after \(requests) requests, against \(number(a.count, locale)) for run A.",
                locale: locale)
        }
    }

    private func clauseSentence(locale: Locale) -> String? {
        switch clause {
        case .doesNotRunOut: localized("Run B doesn't run out of context.", locale: locale)
        case .runsOutWhereADidNot: localized("Run B runs out of context where run A didn't.", locale: locale)
        case .staysBelow(.critical): localized("Run B stays below the critical level.", locale: locale)
        case .staysBelow: localized("Run B stays below the warning level.", locale: locale)
        case .crosses(.critical): localized("Run B crosses the critical level.", locale: locale)
        case .crosses: localized("Run B crosses the warning level.", locale: locale)
        case nil: nil
        }
    }

    private static func sentence(for change: SessionComparison.SteadyChange, a: String, b: String, locale: Locale) -> String {
        let (from, amount) = (number(change.from, locale), number(abs(change.perRequest.count), locale))
        return switch (change.from == 1, change.perRequest.count < 0) {
        case (true, true):
            localized("Every compared request in run B reads \(amount) fewer input tokens, so it ends at \(b) instead of \(a).", locale: locale)
        case (true, false):
            localized("Every compared request in run B reads \(amount) more input tokens, so it ends at \(b) instead of \(a).", locale: locale)
        case (false, true):
            localized(
                "From request \(from) on, each compared request in run B reads \(amount) fewer input tokens, so it ends at \(b) instead of \(a).",
                locale: locale)
        case (false, false):
            localized(
                "From request \(from) on, each compared request in run B reads \(amount) more input tokens, so it ends at \(b) instead of \(a).",
                locale: locale)
        }
    }

    private static func sentence(for change: SessionComparison.PartChange, locale: Locale) -> String? {
        let delta = change.delta.count.formatted(.number.sign(strategy: .always()).locale(locale))
        let notMeasured = localized("not measured", locale: locale)
        let (a, b) = (change.a.map { number($0.count, locale) } ?? notMeasured, change.b.map { number($0.count, locale) } ?? notMeasured)
        return switch change.part {
        case .instructions: localized("Instructions changed by \(delta) tokens (\(a) → \(b)).", locale: locale)
        case .toolDefinitions: localized("Tool descriptions changed by \(delta) tokens (\(a) → \(b)).", locale: locale)
        case .outputFormat: localized("Output format changed by \(delta) tokens (\(a) → \(b)).", locale: locale)
        case .earlierTurns, .latestResponse, .free: nil
        }
    }
}

private func number(_ count: Int, _ locale: Locale) -> String {
    count.formatted(.number.locale(locale))
}

private func localized(_ value: String.LocalizationValue, locale: Locale) -> String {
    localized(value, table: "SessionComparison", locale: locale)
}
