import Foundation

public enum Retention {
    /// How long the history keeps events and session names.
    public static let days = 7

    /// What a launch gives back of the history.
    public static let restoredDays = 1

    /// The timestamp `days` before `now`, keeping at least a day.
    public static func cutoff(days: Int, before now: Date) -> Double {
        now.addingTimeInterval(-Double(max(days, 1)) * 86_400).millisecondsSince1970
    }
}
