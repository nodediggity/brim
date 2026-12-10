/// The stored events an export of a session writes.
public enum ExportedEvents {
    /// A probe's status may come just before the session starts, so reading starts a minute earlier.
    public static func readFrom(for session: Session) -> Double {
        session.startedAt - 60_000
    }

    /// The process's events of the session or a session folded into it, its probe's status whenever it came, and an
    /// overflow without a session from the start to a second after the end, or the last activity before an end.
    /// In timestamp order, ties kept in their stored order.
    public static func chosen(for session: Session, foldedKeys: [Session.Key], from stored: [Event]) -> [Event] {
        let ids = Set(([session.key] + foldedKeys).map(\.session))
        let overflowEnd = (session.endedAt ?? session.lastActivity) + 1_000
        return stored.enumerated()
            .filter { _, event in
                guard event.origin.processID == session.key.processID else { return false }
                switch event.payload {
                case .probeStatus:
                    return true
                case let .contextExceeded(overflow) where overflow.session == nil:
                    return (session.startedAt...overflowEnd).contains(event.timestamp)
                default:
                    return event.sessionID.map(ids.contains) ?? false
                }
            }
            .sorted { ($0.element.timestamp, $0.offset) < ($1.element.timestamp, $1.offset) }
            .map(\.element)
    }
}
