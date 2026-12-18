/// The popover model's part of what the popover shows.
public struct PopoverSessions {
    public var screen: PopoverScreen
    public var names: [Session.Key: String]
    public var numbers: [Session.Key: Int]
    public var groups: [SimulatorGroup]
    public var time: Double
    public var renaming: Session.Key?
    public var filter: SessionFilter?
}
