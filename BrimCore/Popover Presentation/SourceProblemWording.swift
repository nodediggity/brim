import Foundation

/// Words a source's problem for the header.
public enum SourceProblemWording {
    public static func description(of problem: SourceHealth.Problem, locale: Locale) -> String {
        switch problem {
        case let .unreadableFile(name, reason):
            popoverLocalized("Can't read \(name): \(reason)", locale: locale)
        case let .undecodableLines(count, firstLine):
            popoverLocalized("Skipped \(count) lines that didn't decode, starting at line \(firstLine).", locale: locale)
        case let .simulatorsNotListed(reason):
            popoverLocalized("Can't list simulators: \(reason)", locale: locale)
        case let .unrecognisedLogLines(count, last):
            popoverLocalized("\(count) unrecognised Foundation Models log lines; last: \(last)", locale: locale)
        case .logFormatNotUnderstood:
            popoverLocalized("Foundation Models log lines are arriving, but none could be read. The log's format may have changed.", locale: locale)
        }
    }
}
