import Foundation

/// Keeps live events in the history in the order they arrive, gives back the stored ones once at launch, and applies
/// retention once a day.
@MainActor
public final class EventRecorder {
    private let history: EventHistory?
    private let now: () -> Date
    private let failed: @MainActor (any Error) -> Void
    /// Events waiting to be saved, in arrival order, and the task saving them one at a time.
    private let unsaved: AsyncStream<Event>.Continuation
    private let saver: Task<Void, Never>
    /// When retention last ran; the restore at launch runs it first.
    private var lastRetention: Date
    private var restoreStarted = false

    /// - Parameters:
    ///   - history: without one, nothing is kept.
    ///   - failed: told of every failure to read or write the history; recording carries on without what failed.
    public init(history: EventHistory?, now: @escaping () -> Date = Date.init, failed: @escaping @MainActor (any Error) -> Void = { _ in }) {
        self.history = history
        self.now = now
        self.failed = failed
        let (events, unsaved) = AsyncStream<Event>.makeStream()
        self.unsaved = unsaved
        saver = Task { [weak history] in
            for await event in events {
                do {
                    try await history?.save(event)
                } catch {
                    failed(error)
                }
            }
        }
        lastRetention = now()
    }

    isolated deinit {
        unsaved.finish()
        saver.cancel()
    }

    public func save(_ event: Event) {
        unsaved.yield(event)
    }

    /// Applies retention, then gives back the history's last day of events. Only the first call gives any.
    /// - Returns: `nil` without a history, after the first call, or when the restore failed.
    public func restore(retentionDays: Int) async -> StoredEvents? {
        guard !restoreStarted, let history else { return nil }
        restoreStarted = true
        do {
            return try await history.restore(retentionDays: retentionDays)
        } catch {
            failed(error)
            return nil
        }
    }

    /// Applies retention when a day has passed since it last ran.
    public func applyRetentionIfDue(days: Int) {
        let date = now()
        guard let history, date.timeIntervalSince(lastRetention) >= 86_400 else { return }
        lastRetention = date
        let failed = failed
        Task {
            do {
                try await history.applyRetention(days: days)
            } catch {
                failed(error)
            }
        }
    }
}
