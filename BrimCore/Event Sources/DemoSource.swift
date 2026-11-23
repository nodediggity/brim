import Foundation

/// Replays an NDJSON file of events as if they were happening now: the first at the replay's start,
/// the gaps between the rest divided by `speed`.
public actor DemoSource {
    public nonisolated let events: AsyncStream<Event>

    public nonisolated let url: URL
    /// 1 replays with the recorded gaps, 3 three times faster.
    public nonisolated let speed: Double

    private let now: @Sendable () -> Date
    private let sleep: @Sendable (Duration) async throws -> Void
    private let eventContinuation: AsyncStream<Event>.Continuation
    private var replay: Task<Void, Never>?

    /// `speed` 0 or below counts as 1. `now` and `sleep` give the replay its time.
    public init(url: URL, speed: Double, now: @escaping @Sendable () -> Date = Date.init, sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.url = url
        self.speed = speed > 0 ? speed : 1
        self.now = now
        self.sleep = sleep
        (events, eventContinuation) = AsyncStream.makeStream(bufferingPolicy: .unbounded)
    }

    public func start() {
        guard let data = try? Data(contentsOf: url) else { return }
        let recorded = EventStreamMapper.map(data).events.enumerated()
            .sorted { ($0.element.timestamp, $0.offset) < ($1.element.timestamp, $1.offset) }
            .map(\.element)
        replay = Task { [weak self] in await self?.play(recorded) }
    }

    /// Each event's offset is measured from the replay's start, not the previous event, so waking late doesn't delay the rest.
    private func play(_ recorded: [Event]) async {
        guard let first = recorded.first?.timestamp else { return }
        let start = now()
        for var event in recorded {
            let offset = (event.timestamp - first) / speed
            let wait = offset - now().timeIntervalSince(start) * 1000
            if wait > 0 {
                do { try await sleep(.milliseconds(wait)) } catch { return }
            }
            event.timestamp = start.timeIntervalSince1970 * 1000 + offset
            eventContinuation.yield(event)
        }
    }
}
