import Foundation

extension Date {
    /// The date as event timestamps measure time: milliseconds since the Unix epoch.
    var millisecondsSince1970: Double {
        timeIntervalSince1970 * 1_000
    }
}
