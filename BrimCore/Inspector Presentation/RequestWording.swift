import Foundation

/// How a request's number is worded.
enum RequestWording {
    /// Never grouped, as it names a request rather than counts.
    static func number(_ number: Int, locale: Locale) -> String {
        number.formatted(.number.grouping(.never).locale(locale))
    }
}
