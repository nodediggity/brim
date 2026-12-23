import Foundation
import Synchronization

/// Streams the unified log of every booted simulator through the parser, one stream per simulator, and the Mac's own
/// log when given a way to read it.
public actor LogStreamSource: EventSource {
    /// Lists of simulators, the first at once and then on each change.
    public typealias DeviceUpdates = @Sendable () -> AsyncStream<Result<[SimulatorDevice], any Error>>
    /// A simulator's log lines through a predicate; stopping iteration ends the stream.
    public typealias Lines = @Sendable (_ udid: String, _ predicate: String) -> AsyncThrowingStream<String, any Error>
    /// The Mac's log lines through a predicate.
    public typealias MacLines = @Sendable (_ predicate: String) -> AsyncThrowingStream<String, any Error>

    public nonisolated let kind = Event.SourceKind.log
    public nonisolated let events: AsyncStream<Event>
    /// Keeps the newest 16 values, so a consumer that falls behind loses the older ones.
    public nonisolated let healthUpdates: AsyncStream<SourceHealth>
    public private(set) var health = SourceHealth.idle

    private let deviceUpdates: DeviceUpdates
    private let lines: Lines
    private let macLines: MacLines?
    private let bundleIdentifier: @Sendable (String) -> String?
    private let wait: @Sendable (Duration) async throws -> Void
    private let now: @Sendable () -> ContinuousClock.Instant
    private var predicate = LogStreamCommand.defaultPredicate
    private let eventContinuation: AsyncStream<Event>.Continuation
    private let healthContinuation: AsyncStream<SourceHealth>.Continuation
    private var following: Task<Void, Never>?
    /// By simulator UDID; the Mac's has none.
    private var streams: [String?: Stream] = [:]
    private var discoveryProblem: SourceHealth.Problem?
    /// Read by every stream before each line, so a new size applies from the next one.
    private nonisolated let hostContextSize = Mutex<Int?>(nil)

    private struct Stream {
        let task: Task<Void, Never>
        /// Above 0 from a restart until the stream gives its first line.
        var attempt = 0
        var problem: SourceHealth.Problem?
    }

    public init(
        deviceUpdates: @escaping DeviceUpdates, lines: @escaping Lines, macLines: MacLines? = nil,
        bundleIdentifier: @escaping @Sendable (String) -> String?,
        wait: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        now: @escaping @Sendable () -> ContinuousClock.Instant = { .now }
    ) {
        self.deviceUpdates = deviceUpdates
        self.lines = lines
        self.macLines = macLines
        self.bundleIdentifier = bundleIdentifier
        self.wait = wait
        self.now = now
        (events, eventContinuation) = AsyncStream.makeStream(bufferingPolicy: .unbounded)
        (healthUpdates, healthContinuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(16))
    }

    deinit {
        following?.cancel()
        for stream in streams.values { stream.task.cancel() }
        eventContinuation.finish()
        healthContinuation.finish()
    }

    /// Follows the simulators afresh, stopping what was running first without reporting idle in between.
    public func start() {
        tearDown()
        setHealth(.running)
        if macLines != nil {
            open(nil)
        }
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
        for stream in streams.values { stream.task.cancel() }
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
        } else if let problem = streams.sorted(by: { ($0.key ?? "") < ($1.key ?? "") }).lazy.compactMap(\.value.problem).first {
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
        case .success(let listed):
            devices = listed
            discoveryProblem = nil
        case .failure(let error):
            discoveryProblem = .simulatorsNotListed(reason: error.localizedDescription)
            updateHealth()
            return
        }
        let booted = Set(devices.filter(\.isBooted).map(\.udid))
        for case (let udid?, let stream) in streams where !booted.contains(udid) {
            stream.task.cancel()
            streams[udid] = nil
        }
        for udid in booted where streams[udid] == nil {
            open(udid)
        }
        updateHealth()
    }

    /// Opens the first stream here on the actor, so a list or predicate taken in has opened its streams by the time
    /// the source takes the next.
    private func open(_ udid: String?) {
        let read: @Sendable (_ predicate: String) -> AsyncThrowingStream<String, any Error>
        if let udid {
            read = { [lines] in lines(udid, $0) }
        } else if let macLines {
            read = macLines
        } else {
            return
        }
        streams[udid] = Stream(task: streamTask(udid, read: read, firstStream: read(predicate)))
    }

    private func streamTask(
        _ udid: String?, read: @escaping @Sendable (String) -> AsyncThrowingStream<String, any Error>,
        firstStream: AsyncThrowingStream<String, any Error>
    ) -> Task<Void, Never> {
        Task { [weak self, predicate, bundleIdentifier, wait, now] in
            var attempt = 0
            var next: AsyncThrowingStream<String, any Error>? = firstStream
            while !Task.isCancelled {
                let stream = next ?? read(predicate)
                next = nil
                let started = now()
                var parser = FoundationModelsLogParser(udid: udid, bundleIdentifier: bundleIdentifier)
                var problem = LogStreamProblem()
                // A restarted stream stays reconnecting until it shows it works by giving a line.
                var awaitingFirstLine = attempt > 0
                do {
                    for try await line in stream {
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
    private func record(attempt: Int, for udid: String?) {
        guard !Task.isCancelled, streams[udid] != nil else { return }
        streams[udid]?.attempt = attempt
        streams[udid]?.problem = nil
        updateHealth()
    }

    private func record(_ problem: SourceHealth.Problem?, for udid: String?) {
        guard !Task.isCancelled, streams[udid] != nil else { return }
        streams[udid]?.problem = problem
        updateHealth()
    }

    private func deliver(_ events: [Event]) {
        guard !Task.isCancelled else { return }
        for event in events { eventContinuation.yield(event) }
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

    public func setHostContextSize(_ size: Int?) {
        hostContextSize.withLock { $0 = size }
    }
}
