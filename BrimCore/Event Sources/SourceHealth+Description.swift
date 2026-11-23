import Foundation

extension SourceHealth.Problem {
    /// The problem in the user's language, for `locale`.
    public func description(locale: Locale) -> String {
        switch self {
        case let .unreadableFile(name, reason):
            localized("Can't read \(name): \(reason)", table: "SourceHealth", locale: locale)
        case let .undecodableLines(count, firstLine):
            localized("Skipped \(count) lines that didn't decode, starting at line \(firstLine).", table: "SourceHealth", locale: locale)
        }
    }
}
