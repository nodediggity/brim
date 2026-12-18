/// The probe's most recent timings of its own work, with percentiles.
public struct OverheadStatistics: Hashable, Sendable {
    public static let capacity = 1_000
    private var samples: [Double] = []
    /// Where the next sample goes once `samples` is full, so it replaces the oldest.
    private var next = 0

    public init() {}

    public var count: Int { samples.count }

    /// Non-finite values are ignored.
    public mutating func add(_ milliseconds: Double) {
        guard milliseconds.isFinite else { return }
        if samples.count < Self.capacity {
            samples.append(milliseconds)
        } else {
            samples[next] = milliseconds
        }
        next = (next + 1) % Self.capacity
    }

    /// The nearest-rank percentile, `p` taken within 0...100; `nil` without samples or for a `p` that isn't a number.
    public func percentile(_ p: Double) -> Double? {
        guard !samples.isEmpty, !p.isNaN else { return nil }
        let sorted = samples.sorted()
        let rank = Int((min(max(p, 0), 100) / 100 * Double(sorted.count)).rounded(.up))
        return sorted[min(max(rank, 1), sorted.count) - 1]
    }
}
