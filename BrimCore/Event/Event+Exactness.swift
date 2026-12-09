extension Event {
    /// How a token count was obtained, ordered from least to most trustworthy.
    public enum Exactness: Sendable, Hashable, Comparable {
        case estimated
        case counted
        case exact
    }
}
