extension Session {
    public static let idleTimeoutMs: Double = 600_000

    public static let endedLingerMs: Double = 8_000

    public func isActive(now: Double, idleTimeout: Double = idleTimeoutMs) -> Bool {
        !hasEnded && now - lastActivity <= idleTimeout
    }

    /// Activity within the idle timeout, exclusive, so a request that never completed stops showing as in flight once its
    /// session is that old. At exactly the timeout, a session is still active but no longer live.
    public func isLive(now: Double, idleTimeout: Double = idleTimeoutMs) -> Bool {
        now - lastActivity < idleTimeout
    }

    /// A request is waiting for its response and the session is still live, so the wait isn't a request that never completed.
    public func isResponding(now: Double) -> Bool {
        isResponding && isLive(now: now)
    }
}

extension [Session] {
    /// Of sessions in recent-activity order, the active ones, else the most recently active one for under `linger` after it
    /// ended, so a run of sessions carries on from one to the next instead of flashing idle between them.
    public func shown(now: Double, idleTimeout: Double = Session.idleTimeoutMs, linger: Double = Session.endedLingerMs) -> [Session] {
        let active = filter { $0.isActive(now: now, idleTimeout: idleTimeout) }
        guard active.isEmpty, let recent = first, let endedAt = recent.endedAt, now - endedAt < linger else {
            return active
        }
        return [recent]
    }
}
