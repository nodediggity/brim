import Foundation

/// Takes in the events and health of the sources it consumes: drops events while paused or as the storage policy
/// does, times the rest from their timestamps, and passes them on.
@MainActor
public final class EventIntake {
    /// Each source's latest health; no entry means the source is off.
    public private(set) var sourceHealth: [Event.SourceKind: SourceHealth] = [:]
    /// How long kept events took from their timestamps to arriving.
    public private(set) var latency = LatencyStatistics()

    private let now: () -> Date
    private let isPaused: @MainActor () -> Bool
    private let apply: @MainActor (Event) -> Void
    private let record: @MainActor (Event) -> Void
    private let healthChanged: @MainActor () -> Void
    private let policy = StoragePolicy()
    /// Each consumed source, kept alive here since nothing else need hold it, with its tasks.
    private var consumed: [(source: any EventSource, tasks: [Task<Void, Never>])] = []

    /// - Parameters:
    ///   - apply: given each kept event as the storage policy allows it.
    ///   - record: given each kept event as it arrived, since the history applies its own policy.
    public init(
        now: @escaping () -> Date = Date.init, isPaused: @escaping @MainActor () -> Bool, apply: @escaping @MainActor (Event) -> Void,
        record: @escaping @MainActor (Event) -> Void, healthChanged: @escaping @MainActor () -> Void
    ) {
        self.now = now
        self.isPaused = isPaused
        self.apply = apply
        self.record = record
        self.healthChanged = healthChanged
    }

    isolated deinit {
        consumed.flatMap(\.tasks).forEach { $0.cancel() }
    }

    /// Takes in the source's events and health as they arrive, and starts it.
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
