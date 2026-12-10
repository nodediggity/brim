/// Everything the inspector window shows, as values.
public struct InspectorState {
    public var inspected: InspectedSession?
    public var numbers: [Session.Key: Int]
    public var simulators: [SimulatorDevice]
    public var budget: ContextBudget
    /// The tracker's time, in milliseconds.
    public var time: Double

    public init(inspected: InspectedSession?, numbers: [Session.Key: Int], simulators: [SimulatorDevice], budget: ContextBudget, time: Double) {
        self.inspected = inspected
        self.numbers = numbers
        self.simulators = simulators
        self.budget = budget
        self.time = time
    }
}
