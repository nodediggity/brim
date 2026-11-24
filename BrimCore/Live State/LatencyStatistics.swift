/// The most recent latency samples, in milliseconds, with their percentiles.
public struct LatencyStatistics: Equatable, Sendable {
    private let capacity: Int
    private var samples: [Double] = []

    public init(capacity: Int = 500) {
        self.capacity = capacity
    }

    public var count: Int { samples.count }

    public mutating func add(_ milliseconds: Double) {
        guard milliseconds.isFinite else { return }
        samples.append(milliseconds)
        if samples.count > capacity { samples.removeFirst() }
    }

    /// The nearest-rank percentile, for `p` from 0 to 100; none without samples.
    public func percentile(_ p: Double) -> Double? {
        guard !samples.isEmpty else { return nil }
        let sorted = samples.sorted()
        let rank = Int((p / 100 * Double(sorted.count)).rounded(.up))
        return sorted[min(max(rank, 1), sorted.count) - 1]
    }
}
