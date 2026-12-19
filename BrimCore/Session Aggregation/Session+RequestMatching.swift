extension Session.Request {
    /// How far apart two sources' reports of one request may be, in milliseconds.
    public static let matchWindowMs: Double = 300

    /// Whether `other` is another source's report of the same real request:
    /// no source in common, starts or completions within the window, and totals that don't disagree.
    public func isSameRequest(as other: Session.Request) -> Bool {
        sources.isDisjoint(with: other.sources) && isClose(to: other) && totalAgrees(with: other)
    }

    /// Whether `other` is another source's report of the same request of one session, however late it came: a session
    /// runs one request at a time, so two that were running at once are one.
    func overlaps(_ other: Session.Request) -> Bool {
        sources.isDisjoint(with: other.sources) && totalAgrees(with: other)
            && startedAt < other.completedAt ?? .infinity && other.startedAt < completedAt ?? .infinity
    }

    private func isClose(to other: Session.Request) -> Bool {
        if abs(startedAt - other.startedAt) <= Self.matchWindowMs { return true }
        guard let completedAt, let otherCompletedAt = other.completedAt else { return false }
        return abs(completedAt - otherCompletedAt) <= Self.matchWindowMs
    }

    private func totalAgrees(with other: Session.Request) -> Bool {
        guard let total = usage?.effectiveTotal, let otherTotal = other.usage?.effectiveTotal else { return true }
        return total == otherTotal
    }
}
