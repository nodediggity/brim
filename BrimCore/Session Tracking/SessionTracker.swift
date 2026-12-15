import Foundation

/// The sessions folded so far and the model's time.
@MainActor
public final class SessionTracker {
    public private(set) var aggregator = SessionAggregator()
    public private(set) var time: Double

    private let now: () -> Date

    public init(now: @escaping () -> Date = Date.init) {
        self.now = now
        time = now().millisecondsSince1970
    }

    public var shownSessions: [Session] { aggregator.shownSessions(now: time) }

    /// The session the event changed, if any. Doesn't run the storage policy; its callers already have.
    @discardableResult
    public func apply(_ event: Event) -> Session? {
        let key = aggregator.apply(event)
        time = max(time, event.timestamp)
        return key.flatMap(aggregator.session)
    }

    public func removeCapturedText() {
        aggregator.removeCapturedText()
    }

    public func removeAllSessions() {
        aggregator.removeSessions { _ in true }
    }

    /// The clock wins over a later event's time, so sessions go idle and ended ones stop lingering.
    public func tick() {
        time = now().millisecondsSince1970
    }
}
