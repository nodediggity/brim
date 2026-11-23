import BrimCore

/// An aggregator that has applied the events, in order.
func makeAggregator(applying events: [Event]) -> SessionAggregator {
    var aggregator = SessionAggregator()
    for event in events {
        _ = aggregator.apply(event)
    }
    return aggregator
}
