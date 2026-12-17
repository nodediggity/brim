import Foundation

/// Consumes the sources: it pauses, times and gates their events, and keeps each source's health.
@MainActor
public final class EventIntake {
    public private(set) var sourceHealth: [Event.SourceKind: SourceHealth] = [:]
    public private(set) var latency = LatencyStatistics()
    public private(set) var pausedAt: Date?

    private let now: () -> Date
    private let apply: @MainActor (Event) -> Void
    private let record: @MainActor (Event) -> Void
    private let healthChanged: @MainActor () -> Void
    private let policy: @MainActor () -> StoragePolicy
    /// Nothing else holds the sources.
    private var consumed: [(source: any EventSource, tasks: [Task<Void, Never>])] = []
    private var turnedOff: Set<Event.SourceKind> = []
    private var logPredicateOverride: String?
    /// The latest start or stop, which the next one waits for, so they reach the sources in the order asked.
    private var control: Task<Void, Never>?

    public init(
        policy: @escaping @MainActor () -> StoragePolicy = { StoragePolicy() }, now: @escaping () -> Date = Date.init,
        apply: @escaping @MainActor (Event) -> Void,
        record: @escaping @MainActor (Event) -> Void, healthChanged: @escaping @MainActor () -> Void
    ) {
        self.policy = policy
        self.now = now
        self.apply = apply
        self.record = record
        self.healthChanged = healthChanged
    }

    public var isPaused: Bool { pausedAt != nil }

    /// Events that arrive while paused are dropped, not held.
    @discardableResult
    public func setPaused(_ paused: Bool) -> Bool {
        guard paused != isPaused else { return false }
        pausedAt = paused ? now() : nil
        return true
    }

    isolated deinit {
        for task in consumed.flatMap(\.tasks) { task.cancel() }
        control?.cancel()
    }

    public func consume(_ source: any EventSource) {
        let (kind, events, healthUpdates) = (source.kind, source.events, source.healthUpdates)
        let tasks = [
            Task { [weak self] in
                for await event in events {
                    self?.receive(event)
                }
            },
            Task { [weak self] in
                for await health in healthUpdates {
                    self?.sourceHealth[kind] = health
                    self?.healthChanged()
                }
            },
        ]
        consumed.append((source, tasks))
        if let source = source as? any LogPredicateReceiving, let override = logPredicateOverride {
            run { await source.setPredicateOverride(override) }
        }
        if !turnedOff.contains(kind) { run { await source.start() } }
    }

    /// A source of a kind turned off is stopped, and isn't started when consumed.
    public func setEnabled(_ enabled: Bool, for kind: Event.SourceKind) {
        guard enabled == turnedOff.contains(kind) else { return }
        if enabled { turnedOff.remove(kind) } else { turnedOff.insert(kind) }
        for source in consumed.map(\.source) where source.kind == kind {
            run { enabled ? await source.start() : await source.stop() }
        }
    }

    /// Given to every source that reads the log, before it starts.
    public func setLogPredicateOverride(_ override: String?) {
        guard override != logPredicateOverride else { return }
        logPredicateOverride = override
        for case let source as any LogPredicateReceiving in consumed.map(\.source) {
            run { await source.setPredicateOverride(override) }
        }
    }

    private func run(_ operation: @escaping @Sendable () async -> Void) {
        let previous = control
        control = Task {
            await previous?.value
            await operation()
        }
    }

    private func receive(_ event: Event) {
        guard !isPaused, let storable = policy().storable(event) else { return }
        latency.add(now().millisecondsSince1970 - event.timestamp)
        apply(storable)
        record(storable)
    }
}
