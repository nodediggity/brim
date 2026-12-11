/// A runtime's version as numbers to compare.
enum RuntimeVersion {
    /// `27.1 (24A94232)` is `[27, 1]`; trailing zeros are dropped so `27.0` and `27` are equal, and a version without
    /// numbers is empty.
    static func components(_ version: String) -> [Int] {
        var parts = version.prefix { $0.isNumber || $0 == "." }.split(separator: ".").compactMap { Int($0) }
        while parts.count > 1, parts.last == 0 { parts.removeLast() }
        return parts
    }

    static func precedes(_ lhs: String, _ rhs: String) -> Bool {
        components(lhs).lexicographicallyPrecedes(components(rhs))
    }
}
