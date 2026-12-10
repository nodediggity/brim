/// The runs Compare offers and the two chosen, with the names the user gave them.
public struct ComparedRuns {
    /// Most recently active first.
    public var runs: [Session]
    public var a: Session?
    public var b: Session?
    public var names: [Session.Key: String]

    public init(runs: [Session], a: Session?, b: Session?, names: [Session.Key: String]) {
        self.runs = runs
        self.a = a
        self.b = b
        self.names = names
    }
}

/// Everything the Compare window shows, as values.
public struct CompareState {
    public var compared: ComparedRuns
    public var numbers: [Session.Key: Int]
    public var simulators: [SimulatorDevice]
    public var budget: ContextBudget

    public init(compared: ComparedRuns, numbers: [Session.Key: Int], simulators: [SimulatorDevice], budget: ContextBudget) {
        self.compared = compared
        self.numbers = numbers
        self.simulators = simulators
        self.budget = budget
    }
}
