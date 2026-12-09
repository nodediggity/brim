import Foundation

/// Everything the popover shows, as values.
public struct PopoverState {
    public var sessions: PopoverSessions
    public var pausedAt: Date?
    public var sourceHealth: [Event.SourceKind: SourceHealth]
    public var latency: LatencyStatistics
    public var simulators: [SimulatorDevice]
    public var budget: ContextBudget
    public var canOpenInspector: Bool
    /// The session the popover has grown to inspect.
    public var inspected: InspectedSession?

    public init(
        sessions: PopoverSessions, pausedAt: Date?, sourceHealth: [Event.SourceKind: SourceHealth], latency: LatencyStatistics,
        simulators: [SimulatorDevice], budget: ContextBudget, canOpenInspector: Bool = false, inspected: InspectedSession? = nil
    ) {
        self.canOpenInspector = canOpenInspector
        self.inspected = inspected
        self.sessions = sessions
        self.pausedAt = pausedAt
        self.sourceHealth = sourceHealth
        self.latency = latency
        self.budget = budget
        self.simulators = simulators
    }
}
