extension Session {
    /// Whether this session, rather than `other`, is kept when the two are folded into one.
    func isKept(over other: Session) -> Bool {
        sources.contains(.probe)
    }
}
