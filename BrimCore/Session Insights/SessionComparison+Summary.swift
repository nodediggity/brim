import Foundation

extension SessionComparison {
    /// The banner in the user's language, its numbers formatted for `locale`.
    public func summary(locale: Locale) -> String {
        guard let banner else { return localized("Not enough requests with token counts to compare yet.", locale: locale) }
        return banner.sentences(locale: locale).joined(separator: " ")
    }
}

extension SessionComparison.Banner {
    /// The statement, then the clause and the part change when there are any, each a whole sentence for translators.
    fileprivate func sentences(locale: Locale) -> [String] {
        func number(_ count: Int) -> String { count.formatted(.number.locale(locale)) }
        func text(_ value: String.LocalizationValue) -> String { localized(value, locale: locale) }

        var sentences: [String]
        switch statement {
        case let .steadyChange(from, perRequest, a, b):
            let (amount, start, end) = (number(abs(perRequest.count)), number(a.count), number(b.count))
            switch (from == 1, perRequest.count < 0) {
            case (true, true):
                sentences = [text("Every compared request in run B reads \(amount) fewer input tokens, so it ends at \(end) instead of \(start).")]
            case (true, false):
                sentences = [text("Every compared request in run B reads \(amount) more input tokens, so it ends at \(end) instead of \(start).")]
            case (false, true):
                sentences = [text("From request \(number(from)) on, each compared request in run B reads \(amount) fewer input tokens, so it ends at \(end) instead of \(start).")]
            case (false, false):
                sentences = [text("From request \(number(from)) on, each compared request in run B reads \(amount) more input tokens, so it ends at \(end) instead of \(start).")]
            }
        case let .same(context, requests):
            sentences = [text("Both runs use \(number(context.count)) tokens after \(requests) requests.")]
        case let .different(a, b, requests):
            sentences = [text("Run B uses \(number(b.count)) tokens after \(requests) requests, against \(number(a.count)) for run A.")]
        }
        switch clause {
        case .doesNotRunOut: sentences.append(text("Run B doesn't run out of context."))
        case .runsOutWhereADidNot: sentences.append(text("Run B runs out of context where run A didn't."))
        case .staysBelow(.critical): sentences.append(text("Run B stays below the critical level."))
        case .staysBelow: sentences.append(text("Run B stays below the warning level."))
        case .crosses(.critical): sentences.append(text("Run B crosses the critical level."))
        case .crosses: sentences.append(text("Run B crosses the warning level."))
        case nil: break
        }
        if let partChange {
            let delta = partChange.delta.count.formatted(.number.sign(strategy: .always()).locale(locale))
            let (a, b) = (partChange.a.map { number($0.count) } ?? text("not measured"), partChange.b.map { number($0.count) } ?? text("not measured"))
            switch partChange.part {
            case .instructions: sentences.append(text("Instructions changed by \(delta) tokens (\(a) → \(b))."))
            case .toolDefinitions: sentences.append(text("Tool descriptions changed by \(delta) tokens (\(a) → \(b))."))
            case .outputFormat: sentences.append(text("Output format changed by \(delta) tokens (\(a) → \(b))."))
            case .earlierTurns, .latestResponse, .free: break
            }
        }
        return sentences
    }
}

private func localized(_ value: String.LocalizationValue, locale: Locale) -> String {
    String(localized: value, table: "SessionComparison", bundle: Bundle(for: BundleToken.self), locale: locale)
}

private final class BundleToken {}
