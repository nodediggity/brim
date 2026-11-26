import Foundation

public struct PopoverState {
    public var screen: PopoverScreen
    public var names: [Session.Key: String]
    public var numbers: [Session.Key: Int]
    public var groups: [SimulatorGroup]
    public var time: Double
    public var pausedAt: Date?
    public var renaming: Session.Key?
    public var filter: SessionFilter?
    public var sourceHealth: [Event.SourceKind: SourceHealth]
    public var latency: LatencyStatistics
    public var simulators: [SimulatorDevice]

    public init(
        screen: PopoverScreen, names: [Session.Key: String], numbers: [Session.Key: Int], groups: [SimulatorGroup],
        time: Double, pausedAt: Date?,
        renaming: Session.Key?, filter: SessionFilter?, sourceHealth: [Event.SourceKind: SourceHealth], latency: LatencyStatistics,
        simulators: [SimulatorDevice]
    ) {
        self.screen = screen
        self.names = names
        self.numbers = numbers
        self.groups = groups
        self.time = time
        self.pausedAt = pausedAt
        self.renaming = renaming
        self.filter = filter
        self.sourceHealth = sourceHealth
        self.latency = latency
        self.simulators = simulators
    }
}
