import Foundation

/// What the popover's presenters word sessions with: their numbers and names, the simulators and host, the budget, the
/// model's time, and the locale and calendar.
public struct PopoverContext {
    public let numbers: [Session.Key: Int]
    public let names: [Session.Key: String]
    public let simulators: [SimulatorDevice]
    public let host: HostModel
    public let budget: ContextBudget
    public let now: Double
    public let locale: Locale
    public let calendar: Calendar

    public init(
        numbers: [Session.Key: Int], names: [Session.Key: String], simulators: [SimulatorDevice], host: HostModel, budget: ContextBudget,
        now: Double, locale: Locale, calendar: Calendar
    ) {
        self.numbers = numbers
        self.names = names
        self.simulators = simulators
        self.host = host
        self.budget = budget
        self.now = now
        self.locale = locale
        self.calendar = calendar
    }
}
