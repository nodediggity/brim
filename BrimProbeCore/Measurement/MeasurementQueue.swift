/// Schedules the probe's transcript measurements, which each take seconds.
public struct MeasurementQueue<Key: Hashable & Sendable, Item, Fingerprint: Hashable & Sendable> {
    /// A session's snapshot to measure.
    public struct Job {
        public var key: Key
        public var item: Item
        public var fingerprint: Fingerprint

        public init(key: Key, item: Item, fingerprint: Fingerprint) {
            self.key = key
            self.item = item
            self.fingerprint = fingerprint
        }
    }

    private var running: Job?
    private var waiting: [Key: Job] = [:]
    private var order: [Key] = []
    private var measured: [Key: Fingerprint] = [:]
    /// Ended sessions with a snapshot still running or waiting.
    private var ended: Set<Key> = []

    public init() {}

    /// How many sessions have a snapshot waiting.
    public var waitingCount: Int { order.count }

    /// Queues a session's snapshot in place of its waiting one, and returns it to start now when nothing runs. A snapshot
    /// whose fingerprint was measured or is running is skipped, as a failed request leaves the transcript as it was.
    public mutating func submit(_ key: Key, item: Item, fingerprint: Fingerprint) -> Job? {
        if measured[key] == fingerprint || running.map({ $0.key == key && $0.fingerprint == fingerprint }) == true {
            waiting[key] = nil
            order.removeAll { $0 == key }
            return nil
        }
        if waiting.updateValue(Job(key: key, item: item, fingerprint: fingerprint), forKey: key) == nil {
            order.append(key)
        }
        return running == nil ? next() : nil
    }

    /// Ends the running job, and returns the next to start. A job not measured can be submitted again.
    public mutating func finish(measured succeeded: Bool) -> Job? {
        if let running {
            if ended.contains(running.key) {
                if waiting[running.key] == nil { ended.remove(running.key) }
            } else if succeeded {
                measured[running.key] = running.fingerprint
            }
        }
        running = nil
        return next()
    }

    /// Forgets an ended session once its running or waiting snapshot is done, so its last request is still measured.
    public mutating func forget(_ key: Key) {
        measured[key] = nil
        if running?.key == key || waiting[key] != nil { ended.insert(key) }
    }

    private mutating func next() -> Job? {
        guard !order.isEmpty else { return nil }
        running = waiting.removeValue(forKey: order.removeFirst())
        return running
    }
}

extension MeasurementQueue.Job: Equatable where Item: Equatable {}
extension MeasurementQueue.Job: Sendable where Item: Sendable {}
extension MeasurementQueue: Sendable where Item: Sendable {}
