extension Session {
    /// Whether this session, rather than `other`, is kept when the two are folded into one: the one the probe reported,
    /// else the one a `session.started` announced, else the one that started first, else the one whose key sorts first.
    func isKept(over other: Session) -> Bool {
        let probe = sources.contains(.probe), otherProbe = other.sources.contains(.probe)
        if probe != otherProbe { return probe }
        if isImplicit != other.isImplicit { return !isImplicit }
        if startedAt != other.startedAt { return startedAt < other.startedAt }
        return key.description < other.key.description
    }
}
