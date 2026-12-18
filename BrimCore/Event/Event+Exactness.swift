extension Event {
    /// How a token count was obtained, ordered from least to most trustworthy.
    public enum Exactness: String, Sendable, Hashable, CaseIterable, Comparable {
        case estimated
        case counted
        case exact

        public static func < (lhs: Self, rhs: Self) -> Bool {
            allCases.firstIndex(of: lhs)! < allCases.firstIndex(of: rhs)!
        }
    }
}
