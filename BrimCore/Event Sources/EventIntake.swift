import Foundation

@MainActor
public final class EventIntake {
    public private(set) var sourceHealth: [Event.SourceKind: SourceHealth] = [:]
    public private(set) var latency = LatencyStatistics()

    private let now: () -> Date
    private let isPaused: @MainActor () -> Bool
    private let apply: @MainActor (Event) -> Void
    private let record: @MainActor (Event) -> Void
    private let healthChanged: @MainActor () -> Void
    private let policy: StoragePolicy
    /// Nothing else holds the sources.
    private var consumed: [(source: any EventSource, tasks: [Task<Void, Never>])] = []

    /// `record` gets each event as it arrived, since the history applies the policy itself.
    public init(
        policy: StoragePolicy = StoragePolicy(), now: @escaping () -> Date = Date.init, isPaused: @escaping @MainActor () -> Bool, apply: @escaping @MainActor (Event) -> Void,
        record: @escaping @MainActor (Event) -> Void, healthChanged: @escaping @MainActor () -> Void
    ) {
        self.policy = policy
        self.now = now
        self.isPaused = isPaused
        self.apply = apply
        self.record = record
        self.healthChanged = healthChanged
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
        guard !isPaused(), let storable = policy.storable(event) else { return }
        latency.add(now().millisecondsSince1970 - event.timestamp)
        apply(storable)
        record(event)
    }
}
