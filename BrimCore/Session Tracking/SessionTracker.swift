import Foundation

@MainActor
public final class SessionTracker {
    public private(set) var aggregator = SessionAggregator()
    public private(set) var time: Double
    public private(set) var pausedAt: Date?

    private let now: () -> Date

    public init(now: @escaping () -> Date = Date.init) {
        self.now = now
        time = now().millisecondsSince1970
    }

    public var isPaused: Bool { pausedAt != nil }

    public var shownSessions: [Session] { aggregator.shownSessions(now: time) }

    /// Doesn't run the storage policy; its callers already have.
    public func apply(_ event: Event) {
        _ = aggregator.apply(event)
        time = max(time, event.timestamp)
    }

    /// The clock wins over a later event's time, so sessions go idle and ended ones stop lingering.
    public func tick() {
        time = now().millisecondsSince1970
    }

    @discardableResult
    public func setPaused(_ paused: Bool) -> Bool {
        guard paused != isPaused else { return false }
        pausedAt = paused ? now() : nil
        return true
    }
}
