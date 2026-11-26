/// Anything that produces events: the unified log, the probe. Sources fail and restart independently.
///
/// Each stream has one consumer and finishes when the source is destroyed.
public protocol EventSource: AnyObject, Sendable {
    var kind: Event.SourceKind { get }
    /// Events in the order the source produced them.
    var events: AsyncStream<Event> { get }
    var healthUpdates: AsyncStream<SourceHealth> { get }

    /// Starts producing events, or restarts when already running.
    func start() async
}
