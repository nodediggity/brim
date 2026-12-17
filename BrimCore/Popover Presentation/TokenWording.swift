import Foundation

/// How token numbers and their exactness are worded.
enum TokenWording {
    static let missing = "—"

    /// Grouped for the locale, or `—` when unknown.
    static func count(_ count: Int?, locale: Locale) -> String {
        count.map { $0.formatted(.number.locale(locale)) } ?? missing
    }

    static func spokenCounts(of session: Session, locale: Locale) -> String {
        let unknown = popoverLocalized("unknown", locale: locale)
        let tokens = session.contextTokens == nil ? unknown : count(session.contextTokens, locale: locale)
        let size = session.contextSize == nil ? unknown : count(session.contextSize, locale: locale)
        return popoverLocalized("\(tokens) of \(size) tokens", locale: locale)
    }

    /// How full the context is, its counts and their exactness, as spoken.
    static func spokenFill(of session: Session, fill: Double?, level: ContextBudget.Level, locale: Locale) -> String {
        let amount =
            switch (level, fill) {
            case (.exceeded, _): popoverLocalized("Context full", locale: locale)
            case (_, let fill?): popoverLocalized("\(wholePercent(fill))% of context used", locale: locale)
            case (_, nil): popoverLocalized("Context use unknown", locale: locale)
            }
        let exactness = text(for: session.contextMeasurement?.exactness, locale: locale)
        return [amount, spokenCounts(of: session, locale: locale), exactness].joined(separator: ", ")
    }

    /// The fraction as a whole percentage, rounded to the nearest.
    static func wholePercent(_ fraction: Double) -> Int {
        Int((fraction * 100).rounded())
    }

    /// The fraction as a whole percentage, formatted for the locale.
    static func percent(_ fraction: Double, locale: Locale) -> String {
        (Double(wholePercent(fraction)) / 100).formatted(.percent.locale(locale))
    }

    static func text(for exactness: Event.Exactness?, locale: Locale) -> String {
        switch exactness {
        case .exact: popoverLocalized("exact", locale: locale)
        case .counted: popoverLocalized("counted", locale: locale)
        case .estimated: popoverLocalized("estimated", locale: locale)
        case nil: popoverLocalized("no data", locale: locale)
        }
    }

    static func badge(for exactness: Event.Exactness?, locale: Locale) -> ExactnessBadgeViewModel {
        let text = text(for: exactness, locale: locale)
        let toolTip =
            switch exactness {
            case .exact: popoverLocalized("Reported by the Foundation Models framework.", locale: locale)
            case .counted: popoverLocalized("Measured with tokenCount(for:). May omit framework overhead.", locale: locale)
            case .estimated: popoverLocalized("Heuristic estimate.", locale: locale)
            case nil: popoverLocalized("No token count for this item.", locale: locale)
            }
        let shown = exactness == .estimated ? popoverLocalized("~ est.", locale: locale) : text
        return ExactnessBadgeViewModel(
            exactness: exactness, text: shown.uppercased(with: locale), toolTip: toolTip,
            accessibilityLabel: popoverLocalized("Exactness: \(text)", locale: locale))
    }

    /// A number shown without a badge: its exactness follows `description` when spoken, and is its tooltip.
    static func number(_ text: String, value: Int, describing description: String, exactness: Event.Exactness, locale: Locale) -> NumberViewModel {
        NumberViewModel(
            text: text, value: value, toolTip: toolTip(for: exactness, locale: locale),
            accessibilityLabel: popoverLocalized("\(description), \(Self.text(for: exactness, locale: locale))", locale: locale))
    }

    static func toolTip(for exactness: Event.Exactness, locale: Locale) -> String {
        switch exactness {
        case .exact: popoverLocalized("Exact: reported by the Foundation Models framework.", locale: locale)
        case .counted: popoverLocalized("Counted: measured with tokenCount(for:). May omit framework overhead.", locale: locale)
        case .estimated: popoverLocalized("Estimated: a heuristic estimate.", locale: locale)
        }
    }
}
