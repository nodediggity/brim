/// Where the probe's events go.
public protocol ProbeEventSink: Sendable {
    /// Takes the event and returns at once.
    func send(_ event: ProbeEvent)
}

extension ProbeClient: ProbeEventSink {}
