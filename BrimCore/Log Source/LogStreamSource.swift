import Foundation
import Synchronization

/// Streams the unified log of every booted simulator through the parser: one stream per simulator, opened when it
/// boots and stopped when it shuts down. A stream that ends, cleanly or not, starts again with a new parser after a
/// backoff, for as long as its simulator stays booted. Health puts a failure to list the simulators first, then any
/// stream's problem, then the highest reconnecting attempt.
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
    private var predicate: String
    private let eventContinuation: AsyncStream<Event>.Continuation
    private let healthContinuation: AsyncStream<SourceHealth>.Continuation
    private var following: Task<Void, Never>?
    private var streams: [String: Stream] = [:]
    private var discoveryProblem: SourceHealth.Problem?
    /// Read by every stream before each line, so a new size applies from the next one.
    private nonisolated let hostContextSize = Mutex<Int?>(nil)

    private struct Stream {
        let task: Task<Void, Never>
        /// 0 while the stream runs.
        var attempt = 0
        var problem: SourceHealth.Problem?
    }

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
        streams.values.forEach { $0.task.cancel() }
        eventContinuation.finish()
        healthContinuation.finish()
    }

    /// Follows the simulators afresh, stopping what was running first without reporting idle in between.
    public func start() {
        tearDown()
        setHealth(.running)
        let updates = deviceUpdates()
        following = Task { [weak self] in
            for await update in updates {
                await self?.apply(update)
            }
        }
    }

    public func stop() {
        tearDown()
        setHealth(.idle)
    }

    private func tearDown() {
        following?.cancel()
        following = nil
        streams.values.forEach { $0.task.cancel() }
        streams = [:]
        discoveryProblem = nil
    }

    private func setHealth(_ health: SourceHealth) {
        guard health != self.health else { return }
        self.health = health
        healthContinuation.yield(health)
    }

    private func updateHealth() {
        if let discoveryProblem {
            setHealth(.failed(discoveryProblem))
        } else if let problem = streams.sorted(by: { $0.key < $1.key }).lazy.compactMap(\.value.problem).first {
            setHealth(.degraded(problem))
        } else if let attempt = streams.values.map(\.attempt).max(), attempt > 0 {
            setHealth(.reconnecting(attempt: attempt))
        } else {
            setHealth(.running)
        }
    }

    // Updates and events are checked here on the actor, where stop() cancels the tasks sending them, so one
    // cancelled while it waited for the actor can't slip in after it.

    private func apply(_ update: Result<[SimulatorDevice], any Error>) {
        guard !Task.isCancelled else { return }
        let devices: [SimulatorDevice]
        switch update {
        case let .success(listed):
            devices = listed
            discoveryProblem = nil
        case let .failure(error):
            discoveryProblem = .simulatorsNotListed(reason: error.localizedDescription)
            updateHealth()
            return
        }
        let booted = Set(devices.filter(\.isBooted).map(\.udid))
        for (udid, stream) in streams where !booted.contains(udid) {
            stream.task.cancel()
            streams[udid] = nil
        }
        for udid in booted where streams[udid] == nil {
            open(udid)
        }
        updateHealth()
    }

    private func open(_ udid: String) {
        streams[udid] = Stream(task: streamTask(udid))
    }

    private func streamTask(_ udid: String) -> Task<Void, Never> {
        Task { [weak self, lines, predicate, bundleIdentifier, wait, now] in
            var attempt = 0
            while !Task.isCancelled {
                let started = now()
                var parser = FoundationModelsLogParser(udid: udid, bundleIdentifier: bundleIdentifier)
                var problem = LogStreamProblem()
                // A restarted stream stays reconnecting until it shows it works by giving a line.
                var awaitingFirstLine = attempt > 0
                do {
                    for try await line in lines(udid, predicate) {
                        if awaitingFirstLine {
                            awaitingFirstLine = false
                            await self?.record(attempt: 0, for: udid)
                        }
                        parser.hostContextSize = self?.hostContextSize.withLock { $0 }
                        let events = parser.parse(line: line)
                        if !events.isEmpty {
                            await self?.deliver(events)
                        }
                        if problem.update(with: parser.diagnostics, gaveEvents: !events.isEmpty, at: now()) {
                            await self?.record(problem.current, for: udid)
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
            }
        }
    }

    /// The stream starts again with a new parser, so its problem goes with the old one.
    private func record(attempt: Int, for udid: String) {
        guard !Task.isCancelled, streams[udid] != nil else { return }
        streams[udid]?.attempt = attempt
        streams[udid]?.problem = nil
        updateHealth()
    }

    private func record(_ problem: SourceHealth.Problem?, for udid: String) {
        guard !Task.isCancelled, streams[udid] != nil else { return }
        streams[udid]?.problem = problem
        updateHealth()
    }

    private func deliver(_ events: [Event]) {
        guard !Task.isCancelled else { return }
        events.forEach { eventContinuation.yield($0) }
    }

    /// Restarts every stream with the new predicate in effect, their attempts from the first; a predicate the same
    /// as the one in effect changes nothing.
    public func setPredicateOverride(_ override: String?) {
        let predicate = LogStreamCommand.predicate(override: override)
        guard predicate != self.predicate else { return }
        self.predicate = predicate
        guard following != nil else { return }
        for (udid, stream) in streams {
            stream.task.cancel()
            open(udid)
        }
        updateHealth()
    }

    /// The context size the host's model reports, used in place of the one the log gives; set before or while streaming.
    public func setHostContextSize(_ size: Int?) {
        hostContextSize.withLock { $0 = size }
    }
}
