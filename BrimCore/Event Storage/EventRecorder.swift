import Foundation

/// Saves events and applies retention in the order asked, restores the history once and applies retention daily;
/// failures are told, not thrown.
@MainActor
public final class EventRecorder {
    public private(set) var restored: (events: Int, unreadable: Int) = (0, 0)

    private let history: any EventArchive
    private let now: () -> Date
    private let failed: @MainActor (any Error) -> Void
    private let jobs: AsyncStream<Job>.Continuation
    private let worker: Task<Void, Never>
    /// The restore at launch runs retention first.
    private var lastRetention: Date
    private var restoreStarted = false

    private enum Job {
        case save(Event)
        case setRetention(Retention)
        case applyRetention
        case deleteAll
    }

    public init(history: any EventArchive, now: @escaping () -> Date = Date.init, failed: @escaping @MainActor (any Error) -> Void = { _ in }) {
        self.history = history
        self.now = now
        self.failed = failed
        let (queued, jobs) = AsyncStream<Job>.makeStream()
        self.jobs = jobs
        worker = Task { [weak history] in
            for await job in queued {
                do {
                    switch job {
                    case let .save(event):
                        try await history?.save(event)
                    case let .setRetention(retention):
                        await history?.setRetention(retention)
                        try await history?.applyRetention()
                    case .applyRetention:
                        try await history?.applyRetention()
                    case .deleteAll:
                        try await history?.deleteAll()
                    }
                } catch {
                    failed(error)
                }
            }
        }
        lastRetention = now()
    }

    isolated deinit {
        jobs.finish()
        worker.cancel()
    }

    public func save(_ event: Event) {
        jobs.yield(.save(event))
    }

    /// Restores as `retention` says, and keeps it for later retention.
    public func restore(retention: Retention) async -> StoredEvents? {
        guard !restoreStarted else { return nil }
        restoreStarted = true
        do {
            await history.setRetention(retention)
            let stored = try await history.restore()
            restored = (stored.events.count, stored.unreadable)
            return stored
        } catch {
            failed(error)
            return nil
        }
    }

    /// Deletes what the new retention no longer keeps, after the saves already asked for.
    public func setRetention(_ retention: Retention) {
        jobs.yield(.setRetention(retention))
    }

    /// Deletes what was saved, including the saves already asked for, and forgets the restored counts.
    public func deleteAll() {
        restored = (0, 0)
        jobs.yield(.deleteAll)
    }

    public func applyRetentionIfDue() {
        let date = now()
        guard date.timeIntervalSince(lastRetention) >= 86_400 else { return }
        lastRetention = date
        jobs.yield(.applyRetention)
    }
}
