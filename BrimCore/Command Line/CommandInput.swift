/// What a running command hears: events from its sources, and time passing.
public enum CommandInput: Sendable {
    case event(Event)
    /// The time since listening began.
    case time(Duration)

    /// Everything the streams give, as it arrives, until all of them finish or the reader stops.
    public static func merging(events: [AsyncStream<Event>], times: AsyncStream<Duration>) -> AsyncStream<CommandInput> {
        let (stream, continuation) = AsyncStream<CommandInput>.makeStream()
        let merging = Task {
            await withTaskGroup { group in
                for events in events {
                    group.addTask { for await event in events { continuation.yield(.event(event)) } }
                }
                group.addTask { for await time in times { continuation.yield(.time(time)) } }
            }
            continuation.finish()
        }
        continuation.onTermination = { _ in merging.cancel() }
        return stream
    }
}
