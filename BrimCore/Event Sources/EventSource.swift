/// Anything that produces events. Each stream has one consumer and finishes when the source is destroyed.
public protocol EventSource: AnyObject, Sendable {
    var kind: Event.SourceKind { get }
    /// Events in the order the source produced them.
    var events: AsyncStream<Event> { get }
    var healthUpdates: AsyncStream<SourceHealth> { get }

    /// Starts producing events, or restarts when already running.
    func start() async

    /// Stops producing events until started again; its health goes idle.
    func stop() async
}
