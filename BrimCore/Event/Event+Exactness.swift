extension Event {
    /// How a token count was obtained. A closed set, ordered from least to most trustworthy.
    public enum Exactness: Sendable, Hashable, CaseIterable, Comparable {
        /// Not a direct reading.
        case estimated
        /// Measured by Brim with Apple's tokenizer.
        case counted
        /// Reported by the framework itself.
        case exact
    }
}
