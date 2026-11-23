import Foundation

/// Replays an NDJSON file of events as if they were happening now: the first at the replay's start,
/// the gaps between the rest divided by `speed`.
public actor DemoSource: EventSource {
    public nonisolated let kind = Event.SourceKind.demo
    public nonisolated let events: AsyncStream<Event>
    /// Keeps the newest 16 values.
    public nonisolated let healthUpdates: AsyncStream<SourceHealth>

    public nonisolated let url: URL
    /// 1 replays with the recorded gaps, 3 three times faster.
    public nonisolated let speed: Double

    public private(set) var health = SourceHealth.idle

    /// The bundled demo: three sessions of two apps on two simulators, ending in one overflow.
    public static var bundledSessionURL: URL? { Bundle.brimCore.url(forResource: "demo-session", withExtension: "ndjson") }

    /// Plays the bundled demo in about a minute.
    public static let defaultSpeed: Double = 3

    private let now: @Sendable () -> Date
    private let sleep: @Sendable (Duration) async throws -> Void
    private let eventContinuation: AsyncStream<Event>.Continuation
    private let healthContinuation: AsyncStream<SourceHealth>.Continuation
    private var replay: Task<Void, Never>?

    /// `speed` 0 or below counts as 1. `now` and `sleep` give the replay its time.
    public init(url: URL, speed: Double = defaultSpeed, now: @escaping @Sendable () -> Date = Date.init, sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.url = url
        self.speed = speed > 0 ? speed : 1
        self.now = now
        self.sleep = sleep
        (events, eventContinuation) = AsyncStream.makeStream(bufferingPolicy: .unbounded)
        (healthUpdates, healthContinuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(16))
    }

    deinit {
        replay?.cancel()
        eventContinuation.finish()
        healthContinuation.finish()
    }

    public func start() {
        replay?.cancel()
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            replay = nil
            setHealth(.failed(.unreadableFile(name: url.lastPathComponent, reason: error.localizedDescription)))
            return
        }
        let decoded = EventStreamMapper.map(data)
        let recorded = decoded.events.enumerated()
            .sorted { ($0.element.timestamp, $0.offset) < ($1.element.timestamp, $1.offset) }
            .map(\.element)
        if let firstError = decoded.errors.first {
            setHealth(.degraded(.undecodableLines(count: decoded.errors.count, firstLine: firstError.line)))
        } else {
            setHealth(.running)
        }
        replay = Task { [weak self, speed, now, sleep, eventContinuation] in
            await Self.play(recorded, speed: speed, now: now, sleep: sleep, into: eventContinuation)
            guard !Task.isCancelled else { return }
            await self?.setHealth(.finished)
        }
    }

    public func stop() {
        replay?.cancel()
        replay = nil
        setHealth(.idle)
    }

    private func setHealth(_ health: SourceHealth) {
        self.health = health
        healthContinuation.yield(health)
    }

    /// Each event's offset is measured from the replay's start, not the previous event, so waking late doesn't delay the rest.
    /// Static, so a replay waiting for its next event doesn't keep the source alive.
    private static func play(_ recorded: [Event], speed: Double, now: () -> Date, sleep: (Duration) async throws -> Void, into continuation: AsyncStream<Event>.Continuation) async {
        guard let first = recorded.first?.timestamp else { return }
        let start = now()
        for var event in recorded {
            let offset = (event.timestamp - first) / speed
            let wait = offset - now().timeIntervalSince(start) * 1000
            if wait > 0 {
                do { try await sleep(.milliseconds(wait)) } catch { return }
            }
            guard !Task.isCancelled else { return }
            event.timestamp = start.timeIntervalSince1970 * 1000 + offset
            continuation.yield(event)
        }
    }
}
