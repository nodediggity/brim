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

    public init(
        policy: @escaping @MainActor () -> StoragePolicy = { StoragePolicy() }, now: @escaping () -> Date = Date.init, apply: @escaping @MainActor (Event) -> Void,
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
        consumed.flatMap(\.tasks).forEach { $0.cancel() }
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
            Task { await source.start() },
        ]
        consumed.append((source, tasks))
    }

    private func receive(_ event: Event) {
        guard !isPaused, let storable = policy().storable(event) else { return }
        latency.add(now().millisecondsSince1970 - event.timestamp)
        apply(storable)
        record(storable)
    }
}
