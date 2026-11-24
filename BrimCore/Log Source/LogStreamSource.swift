import Foundation

/// Streams the unified log of every booted simulator through the parser: one stream per simulator, opened when it
/// boots and stopped when it shuts down. A stream that ends, cleanly or not, starts again with a new parser after a
/// backoff, for as long as its simulator stays booted.
public actor LogStreamSource: EventSource {
    /// Lists of simulators, the first at once and then on each change.
    public typealias DeviceUpdates = @Sendable () -> AsyncStream<Result<[SimulatorDevice], any Error>>
    /// A simulator's log lines through a predicate; stopping iteration ends the stream.
    public typealias Lines = @Sendable (_ udid: String, _ predicate: String) -> AsyncThrowingStream<String, any Error>

    public nonisolated let kind = Event.SourceKind.log
    public nonisolated let events: AsyncStream<Event>
    /// Keeps the newest 16 values.
    public nonisolated let healthUpdates: AsyncStream<SourceHealth>
    public private(set) var health = SourceHealth.idle

    private let deviceUpdates: DeviceUpdates
    private let lines: Lines
    private let bundleIdentifier: @Sendable (String) -> String?
    private let wait: @Sendable (Duration) async throws -> Void
    private let now: @Sendable () -> ContinuousClock.Instant
    private let predicate: String
    private let eventContinuation: AsyncStream<Event>.Continuation
    private let healthContinuation: AsyncStream<SourceHealth>.Continuation
    private var following: Task<Void, Never>?
    private var streams: [String: Task<Void, Never>] = [:]
    /// Each stream's latest attempt, 0 while it runs.
    private var attempts: [String: Int] = [:]

    /// - Parameters:
    ///   - bundleIdentifier: The bundle identifier for an executable's path, when it can be found.
    ///   - predicateOverride: What the user set in place of the default predicate, if anything.
    ///   - wait: Waits before a stream starts again.
    public init(
        deviceUpdates: @escaping DeviceUpdates, lines: @escaping Lines, bundleIdentifier: @escaping @Sendable (String) -> String?,
        predicateOverride: String? = nil, wait: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        now: @escaping @Sendable () -> ContinuousClock.Instant = { .now }
    ) {
        self.deviceUpdates = deviceUpdates
        self.lines = lines
        self.bundleIdentifier = bundleIdentifier
        self.wait = wait
        self.now = now
        predicate = LogStreamCommand.predicate(override: predicateOverride)
        (events, eventContinuation) = AsyncStream.makeStream(bufferingPolicy: .unbounded)
        (healthUpdates, healthContinuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(16))
    }

    deinit {
        following?.cancel()
        streams.values.forEach { $0.cancel() }
        eventContinuation.finish()
        healthContinuation.finish()
    }

    /// Follows the simulators afresh, stopping what was running first.
    public func start() {
        stop()
        setHealth(.running)
        let updates = deviceUpdates()
        following = Task { [weak self] in
            for await update in updates {
                await self?.apply(update)
            }
        }
    }

    public func stop() {
        following?.cancel()
        following = nil
        streams.values.forEach { $0.cancel() }
        streams = [:]
        attempts = [:]
        setHealth(.idle)
    }

    private func setHealth(_ health: SourceHealth) {
        guard health != self.health else { return }
        self.health = health
        healthContinuation.yield(health)
    }

    /// Reconnecting with the highest attempt among the streams, else running.
    private func updateHealth() {
        let attempt = attempts.values.max() ?? 0
        setHealth(attempt > 0 ? .reconnecting(attempt: attempt) : .running)
    }

    // Updates and events are checked here on the actor, where stop() cancels the tasks sending them, so one
    // cancelled while it waited for the actor can't slip in after it.

    private func apply(_ update: Result<[SimulatorDevice], any Error>) {
        guard !Task.isCancelled, case let .success(devices) = update else { return }
        let booted = Set(devices.filter(\.isBooted).map(\.udid))
        for (udid, stream) in streams where !booted.contains(udid) {
            stream.cancel()
            streams[udid] = nil
            attempts[udid] = nil
        }
        for udid in booted where streams[udid] == nil {
            streams[udid] = stream(udid)
            attempts[udid] = 0
        }
        updateHealth()
    }

    private func stream(_ udid: String) -> Task<Void, Never> {
        Task { [weak self, lines, predicate, bundleIdentifier, wait, now] in
            var attempt = 0
            while !Task.isCancelled {
                let started = now()
                var parser = FoundationModelsLogParser(udid: udid, bundleIdentifier: bundleIdentifier)
                do {
                    for try await line in lines(udid, predicate) {
                        let events = parser.parse(line: line)
                        if !events.isEmpty {
                            await self?.deliver(events)
                        }
                    }
                } catch {}
                attempt = LogStreamBackoff.attempt(after: attempt, ran: now() - started)
                await self?.record(attempt: attempt, for: udid)
                do {
                    try await wait(LogStreamBackoff.delay(attempt: attempt))
                } catch {
                    return
                }
                await self?.record(attempt: 0, for: udid)
            }
        }
    }

    private func record(attempt: Int, for udid: String) {
        guard !Task.isCancelled, attempts[udid] != nil else { return }
        attempts[udid] = attempt
        updateHealth()
    }

    private func deliver(_ events: [Event]) {
        guard !Task.isCancelled else { return }
        events.forEach { eventContinuation.yield($0) }
    }
}
