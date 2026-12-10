import Foundation

/// How the parts of a session's context are named, in the popover and the inspector alike.
enum PartWording {
    /// `brief` names the tool descriptions in a word, as a chart's legend does.
    static func title(_ part: SessionInsights.Part, brief: Bool = false, locale: Locale) -> String {
        switch part {
        case .instructions: popoverLocalized("Instructions", locale: locale)
        case .toolDefinitions: brief ? popoverLocalized("Tools", locale: locale) : popoverLocalized("Tool descriptions", locale: locale)
        case .outputFormat: popoverLocalized("Output format", locale: locale)
        case .earlierTurns: popoverLocalized("Earlier turns", locale: locale)
        case .latestResponse: popoverLocalized("Latest response", locale: locale)
        case .free: popoverLocalized("Free", locale: locale)
        }
    }
}
