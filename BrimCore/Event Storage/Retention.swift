import Foundation

public struct Retention: Sendable, Hashable {
    /// How long the history keeps events and session names.
    public let days: Int
    /// What a launch gives back of the history.
    public let restoredDays: Int

    public init(days: Int = 7, restoredDays: Int = 1) {
        self.days = days
        self.restoredDays = restoredDays
    }

    /// The timestamp `days` before `now`, keeping at least a day.
    public static func cutoff(days: Int, before now: Date) -> Double {
        now.addingTimeInterval(-Double(max(days, 1)) * 86_400).millisecondsSince1970
    }
}
