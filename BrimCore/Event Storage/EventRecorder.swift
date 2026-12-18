import Foundation

/// Saves events, applies retention and reads for an export in the order asked, restores the history once and applies retention daily;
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
    /// A restore that a delete-all overtook gives nothing, so deleted sessions aren't shown again.
    private var deletions = 0

    private enum Job {
        case save(Event)
        case setRetention(Retention)
        case setCaptureText(Bool)
        case applyRetention
        case deleteAll
        case read(since: Double, CheckedContinuation<[Event], any Error>)
        case settled(CheckedContinuation<Void, Never>)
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
                    case .save(let event):
                        try await history?.save(event)
                    case .setRetention(let retention):
                        await history?.setRetention(retention)
                        try await history?.applyRetention()
                    case .setCaptureText(let captureText):
                        try await history?.setCaptureText(captureText)
                    case .applyRetention:
                        try await history?.applyRetention()
                    case .deleteAll:
                        try await history?.deleteAll()
                    case .settled(let reply):
                        reply.resume()
                    case .read(let timestamp, let reply):
                        do {
                            reply.resume(returning: try await history?.stored(since: timestamp) ?? [])
                        } catch {
                            reply.resume(throwing: error)
                        }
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

    /// Restores as `retention` and the capture setting say, and keeps both for later.
    public func restore(retention: Retention, captureText: Bool) async -> StoredEvents? {
        guard !restoreStarted else { return nil }
        restoreStarted = true
        let deletionsBefore = deletions
        do {
            await history.setRetention(retention)
            if history.storagePolicy.captureText != captureText { try await history.setCaptureText(captureText) }
            let stored = try await history.restore()
            guard deletions == deletionsBefore else { return nil }
            restored = (stored.events.count, stored.unreadable)
            return stored
        } catch {
            failed(error)
            return nil
        }
    }

    /// Reads after the saves, retention and deletions already asked for; its failure is thrown, not told.
    public func stored(since timestamp: Double) async throws -> [Event] {
        try await withCheckedThrowingContinuation { jobs.yield(.read(since: timestamp, $0)) }
    }

    /// Returns once the jobs already asked for are done.
    public func settled() async {
        await withCheckedContinuation { jobs.yield(.settled($0)) }
    }

    /// Switches the history's policy after the saves already asked for; off also removes the stored text.
    public func setCaptureText(_ captureText: Bool) {
        jobs.yield(.setCaptureText(captureText))
    }

    /// Deletes what the new retention no longer keeps, after the saves already asked for.
    public func setRetention(_ retention: Retention) {
        jobs.yield(.setRetention(retention))
    }

    /// Deletes what was saved, including the saves already asked for, and forgets the restored counts.
    public func deleteAll() {
        restored = (0, 0)
        deletions += 1
        jobs.yield(.deleteAll)
    }

    public func applyRetentionIfDue() {
        let date = now()
        guard date.timeIntervalSince(lastRetention) >= 86_400 else { return }
        lastRetention = date
        jobs.yield(.applyRetention)
    }
}

extension EventRecorder: StoredEventReader {}
