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

    private static let bundledSessionName = "demo-session.ndjson"

    /// The bundled demo: three sessions of two apps on two simulators, ending in one overflow.
    public static var bundledSessionURL: URL? { Bundle.brimCore.url(forResource: bundledSessionName, withExtension: nil) }

    /// A replay of the bundled demo at the default speed. Should the file be missing, the replay fails naming it.
    public static func bundled() -> DemoSource {
        DemoSource(url: bundledSessionURL ?? Bundle.brimCore.bundleURL.appending(path: bundledSessionName))
    }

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

    /// Plays the file from the beginning, cancelling a replay already playing.
    public func start() {
        replay?.cancel()
        replay = Task { [weak self, url, speed, now, sleep] in
            let loaded: (events: [Event], health: SourceHealth)
            do {
                loaded = try await Self.load(url)
            } catch {
                await self?.report(.failed(.unreadableFile(name: url.lastPathComponent, reason: error.localizedDescription)))
                return
            }
            await self?.report(loaded.health)
            await Self.play(loaded.events, speed: speed, now: now, sleep: sleep) { await self?.deliver($0) }
            await self?.report(.finished)
        }
    }

    public func stop() {
        replay?.cancel()
        replay = nil
        guard health != .idle else { return }
        setHealth(.idle)
    }

    private func setHealth(_ health: SourceHealth) {
        self.health = health
        healthContinuation.yield(health)
    }

    // A replay's reports are checked here on the actor, where start() and stop() cancel it, so a replay
    // cancelled while it waited for the actor can't slip in after them.

    private func report(_ health: SourceHealth) {
        guard !Task.isCancelled else { return }
        setHealth(health)
    }

    private func deliver(_ event: Event) {
        guard !Task.isCancelled else { return }
        eventContinuation.yield(event)
    }

    /// The file's events in timestamp order, ties in file order, and the health they start the replay with.
    @concurrent
    private static func load(_ url: URL) async throws -> (events: [Event], health: SourceHealth) {
        let decoded = EventStreamMapper.map(try Data(contentsOf: url))
        let events = decoded.events.enumerated()
            .sorted { ($0.element.timestamp, $0.offset) < ($1.element.timestamp, $1.offset) }
            .map(\.element)
        guard let firstError = decoded.errors.first else { return (events, .running) }
        return (events, .degraded(.undecodableLines(count: decoded.errors.count, firstLine: firstError.line)))
    }

    /// Each event's offset is measured from the replay's start, not the previous event, so waking late doesn't delay the rest.
    /// Static, so a replay waiting for its next event doesn't keep the source alive.
    private static func play(_ recorded: [Event], speed: Double, now: () -> Date, sleep: (Duration) async throws -> Void, deliver: (Event) async -> Void) async {
        guard let first = recorded.first?.timestamp else { return }
        let start = now()
        for var event in recorded {
            let offset = (event.timestamp - first) / speed
            let wait = offset - now().timeIntervalSince(start) * 1000
            if wait > 0 {
                do { try await sleep(.milliseconds(wait)) } catch { return }
            }
            event.timestamp = start.timeIntervalSince1970 * 1000 + offset
            await deliver(event)
        }
    }
}
