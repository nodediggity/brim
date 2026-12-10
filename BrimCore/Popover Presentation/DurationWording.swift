import Foundation

/// How a request's duration is worded.
enum DurationWording {
    /// Whole milliseconds under a second, else seconds to one decimal, or `—` when unknown. A negative or infinite
    /// duration, which only a faulty producer sends, is unknown.
    static func duration(_ milliseconds: Double?, locale: Locale) -> String {
        guard let milliseconds, milliseconds.isFinite, milliseconds >= 0 else { return TokenWording.missing }
        // Compared once rounded, so 999.6 ms reads as 1.0 s rather than 1000 ms.
        let rounded = milliseconds.rounded()
        if rounded < 1000 {
            return popoverLocalized("\(Int(rounded)) ms", locale: locale)
        }
        let seconds = (milliseconds / 1000).formatted(.number.precision(.fractionLength(1)).locale(locale))
        return popoverLocalized("\(seconds) s", locale: locale)
    }
}
