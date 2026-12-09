import Foundation

/// Saves events in arrival order, restores the history once and applies retention daily; failures are told, not thrown.
@MainActor
public final class EventRecorder {
    public private(set) var restored: (events: Int, unreadable: Int) = (0, 0)

    private let history: any EventArchive
    private let now: () -> Date
    private let failed: @MainActor (any Error) -> Void
    private let unsaved: AsyncStream<Event>.Continuation
    private let saver: Task<Void, Never>
    /// The restore at launch runs retention first.
    private var lastRetention: Date
    private var restoreStarted = false

    public init(history: any EventArchive, now: @escaping () -> Date = Date.init, failed: @escaping @MainActor (any Error) -> Void = { _ in }) {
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

    public func restore() async -> StoredEvents? {
        guard !restoreStarted else { return nil }
        restoreStarted = true
        do {
            let stored = try await history.restore()
            restored = (stored.events.count, stored.unreadable)
            return stored
        } catch {
            failed(error)
            return nil
        }
    }

    public func applyRetentionIfDue() {
        let date = now()
        guard date.timeIntervalSince(lastRetention) >= 86_400 else { return }
        lastRetention = date
        let (history, failed) = (history, failed)
        Task {
            do {
                try await history.applyRetention()
            } catch {
                failed(error)
            }
        }
    }
}
