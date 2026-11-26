import Foundation

enum Retention {
    /// The timestamp `days` before `now`, keeping at least a day.
    static func cutoff(days: Int, before now: Date) -> Double {
        now.addingTimeInterval(-Double(max(days, 1)) * 86_400).millisecondsSince1970
    }
}
