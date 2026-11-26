import Foundation

/// How token numbers and their exactness are worded in the popover.
enum TokenWording {
    static let missing = "—"

    /// Grouped for the locale, or `—` when unknown.
    static func count(_ count: Int?, locale: Locale) -> String {
        count.map { $0.formatted(.number.locale(locale)) } ?? missing
    }

    /// `<tokens> of <size> tokens`, each `unknown` when missing.
    static func spokenCounts(of session: Session, locale: Locale) -> String {
        let unknown = popoverLocalized("unknown", locale: locale)
        let tokens = session.contextTokens == nil ? unknown : count(session.contextTokens, locale: locale)
        let size = session.contextSize == nil ? unknown : count(session.contextSize, locale: locale)
        return popoverLocalized("\(tokens) of \(size) tokens", locale: locale)
    }

    /// The fraction as a whole percentage, rounded to the nearest.
    static func wholePercent(_ fraction: Double) -> Int {
        Int((fraction * 100).rounded())
    }

    /// `exact`, `counted` or `~ est.`, and `no data` without a number.
    static func text(for exactness: Event.Exactness?, locale: Locale) -> String {
        switch exactness {
        case .exact: popoverLocalized("exact", locale: locale)
        case .counted: popoverLocalized("counted", locale: locale)
        case .estimated: popoverLocalized("~ est.", locale: locale)
        case nil: popoverLocalized("no data", locale: locale)
        }
    }

    static func badge(for exactness: Event.Exactness?, locale: Locale) -> ExactnessBadgeViewModel {
        let text = text(for: exactness, locale: locale)
        let toolTip = switch exactness {
        case .exact: popoverLocalized("Reported by the Foundation Models framework.", locale: locale)
        case .counted: popoverLocalized("Measured with tokenCount(for:). May omit framework overhead.", locale: locale)
        case .estimated: popoverLocalized("Heuristic estimate.", locale: locale)
        case nil: popoverLocalized("No token count for this item.", locale: locale)
        }
        return ExactnessBadgeViewModel(
            exactness: exactness, text: text.uppercased(with: locale), toolTip: toolTip, accessibilityLabel: popoverLocalized("Exactness: \(text)", locale: locale))
    }

    /// A number shown without a badge: its exactness follows `description` when spoken, and is its tooltip.
    static func number(_ text: String, describing description: String, exactness: Event.Exactness, locale: Locale) -> NumberViewModel {
        NumberViewModel(
            text: text, toolTip: toolTip(for: exactness, locale: locale),
            accessibilityLabel: popoverLocalized("\(description), \(Self.text(for: exactness, locale: locale))", locale: locale))
    }

    /// The tooltip of a number shown without a badge.
    static func toolTip(for exactness: Event.Exactness, locale: Locale) -> String {
        switch exactness {
        case .exact: popoverLocalized("Exact: reported by the Foundation Models framework.", locale: locale)
        case .counted: popoverLocalized("Counted: measured with tokenCount(for:). May omit framework overhead.", locale: locale)
        case .estimated: popoverLocalized("Estimated: a heuristic estimate.", locale: locale)
        }
    }
}
