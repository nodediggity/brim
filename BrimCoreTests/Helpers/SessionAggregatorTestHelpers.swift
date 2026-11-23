import BrimCore

/// An aggregator that has applied the events, in order.
func makeAggregator(applying events: [Event]) -> SessionAggregator {
    var aggregator = SessionAggregator()
    for event in events {
        _ = aggregator.apply(event)
    }
    return aggregator
}

/// A probe session and a log session of the process reporting the same request, so the log's is folded into the probe's.
func makeLinkedSessions(in origin: Event.Origin) -> (events: [Event], probe: Session.Key, log: Session.Key) {
    let probe = Session.Key(processID: origin.processID, session: "PROBE-S1")
    let log = Session.Key(processID: origin.processID, session: "LOG-S1")
    let events = [
        makeEvent(makeRequestStarted(probe.session, "PROBE-R1"), origin: origin, source: .probe, timestamp: 1000),
        makeEvent(makeRequestStarted(log.session, "LOG-R1"), origin: origin, source: .log, timestamp: 1010),
    ]
    return (events, probe, log)
}
