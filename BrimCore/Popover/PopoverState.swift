import Foundation

/// Everything the popover shows, as values.
public struct PopoverState {
    public var sessions: PopoverSessions
    public var pausedAt: Date?
    public var sourceHealth: [Event.SourceKind: SourceHealth]
    public var latency: LatencyStatistics
    public var simulators: [SimulatorDevice]
    public var budget: ContextBudget
    /// Every source is turned off in Settings.
    public var sourcesOff = false
    public var canOpenInspector: Bool
    /// The session the popover has grown to inspect.
    public var inspected: InspectedSession?
    /// Whether two runs can be compared.
    public var canCompare: Bool
    /// The runs the popover has grown to compare, over the inspector when it shows one too.
    public var compared: ComparedRuns?
    public var relaunches = AppRelaunches()

    public init(
        sessions: PopoverSessions, pausedAt: Date?, sourceHealth: [Event.SourceKind: SourceHealth], latency: LatencyStatistics,
        simulators: [SimulatorDevice], budget: ContextBudget, canOpenInspector: Bool = false, inspected: InspectedSession? = nil,
        canCompare: Bool = false, compared: ComparedRuns? = nil
    ) {
        self.canCompare = canCompare
        self.compared = compared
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
