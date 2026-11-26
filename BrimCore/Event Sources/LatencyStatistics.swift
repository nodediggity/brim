/// The most recent latency samples, in milliseconds, with their percentiles.
public struct LatencyStatistics: Equatable, Sendable {
    private static let capacity = 500
    /// Once full, the oldest sample is overwritten at `next`; order doesn't matter, since percentiles sort.
    private var samples: [Double] = []
    private var next = 0

    public init() {}

    public var count: Int { samples.count }

    public mutating func add(_ milliseconds: Double) {
        guard milliseconds.isFinite else { return }
        if samples.count < Self.capacity {
            samples.append(milliseconds)
        } else {
            samples[next] = milliseconds
            next = (next + 1) % Self.capacity
        }
    }

    /// The nearest-rank percentile, for `p` from 0 to 100; none without samples.
    public func percentile(_ p: Double) -> Double? {
        percentiles([p])?.first
    }

    /// Each nearest-rank percentile from one sort; none without samples.
    public func percentiles(_ ps: [Double]) -> [Double]? {
        guard !samples.isEmpty else { return nil }
        let sorted = samples.sorted()
        return ps.map { p in
            let rank = Int((p / 100 * Double(sorted.count)).rounded(.up))
            return sorted[min(max(rank, 1), sorted.count) - 1]
        }
    }
}
