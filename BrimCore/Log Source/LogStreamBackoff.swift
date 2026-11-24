/// How long a log stream waits before starting again, and which attempt the next start is.
public enum LogStreamBackoff {
    /// A run at least this long counts as having worked, so the attempts start again.
    public static let stableAfter: Duration = .seconds(10)

    /// 1, 2, 4, 8 and 16 seconds, then 30 for every later attempt.
    public static func delay(attempt: Int) -> Duration {
        let exponent = min(max(attempt, 1) - 1, 5)
        return .seconds(min(30, 1 << exponent))
    }

    public static func attempt(after previous: Int, ran: Duration) -> Int {
        ran >= stableAfter ? 1 : min(previous, .max - 1) + 1
    }
}
