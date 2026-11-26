import Foundation

public enum Retention {
    /// The timestamp `days` before `now`, keeping at least a day.
    public static func cutoff(days: Int, before now: Date) -> Double {
        now.addingTimeInterval(-Double(max(days, 1)) * 86_400).millisecondsSince1970
    }
}
