import Foundation

extension SourceHealth.Problem {
    /// The problem in the user's language, for `locale`.
    public func description(locale: Locale) -> String {
        switch self {
        case let .unreadableFile(name, reason):
            localized("Can't read \(name): \(reason)", table: "SourceHealth", locale: locale)
        case let .undecodableLines(count, firstLine):
            localized("Skipped \(count) lines that didn't decode, starting at line \(firstLine).", table: "SourceHealth", locale: locale)
        case let .simulatorsNotListed(reason):
            localized("Can't list simulators: \(reason)", table: "SourceHealth", locale: locale)
        case let .unrecognisedLogLines(count, last):
            localized("\(count) unrecognised Foundation Models log lines; last: \(last)", table: "SourceHealth", locale: locale)
        case .logFormatNotUnderstood:
            localized("Foundation Models log lines are arriving, but none could be read. The log's format may have changed.", table: "SourceHealth", locale: locale)
        }
    }
}
