/// The popover model's part of what the popover shows.
public struct PopoverSessions {
    public var screen: PopoverScreen
    public var names: [Session.Key: String]
    public var numbers: [Session.Key: Int]
    public var groups: [SimulatorGroup]
    public var time: Double
    public var renaming: Session.Key?
    public var filter: SessionFilter?

    public init(
        screen: PopoverScreen, names: [Session.Key: String], numbers: [Session.Key: Int], groups: [SimulatorGroup], time: Double,
        renaming: Session.Key?, filter: SessionFilter?
    ) {
        self.screen = screen
        self.names = names
        self.numbers = numbers
        self.groups = groups
        self.time = time
        self.renaming = renaming
        self.filter = filter
    }
}
