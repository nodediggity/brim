/// Anything that produces events: the unified log, the probe, the demo. Sources fail and restart independently.
///
/// Each stream has one consumer and finishes when the source is destroyed, not when it stops.
public protocol EventSource: AnyObject, Sendable {
    var kind: Event.SourceKind { get }
    /// Events in the order the source produced them.
    var events: AsyncStream<Event> { get }
    var healthUpdates: AsyncStream<SourceHealth> { get }

    /// Starts producing events, or starts again from the beginning when already running.
    func start() async
    /// Stops producing events. Safe to call when not running.
    func stop() async
}
