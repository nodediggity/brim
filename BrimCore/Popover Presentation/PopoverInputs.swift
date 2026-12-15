import Foundation

/// What the popover's presenters word from, beyond the sessions.
public struct PopoverInputs {
    public let numbers: [Session.Key: Int]
    public let names: [Session.Key: String]
    public let simulators: [SimulatorDevice]
    public let host: HostModel
    public let budget: ContextBudget
    public let now: Double
    public let locale: Locale
    public let calendar: Calendar
    public let renaming: Session.Key?
    public let filter: SessionFilter?
    /// Every source is turned off in Settings.
    public let sourcesOff: Bool
    public let relaunches: AppRelaunches

    public init(
        numbers: [Session.Key: Int], names: [Session.Key: String], simulators: [SimulatorDevice], host: HostModel, budget: ContextBudget,
        now: Double, locale: Locale, calendar: Calendar, renaming: Session.Key? = nil,
        filter: SessionFilter? = nil, sourcesOff: Bool = false, relaunches: AppRelaunches = AppRelaunches()
    ) {
        self.numbers = numbers
        self.names = names
        self.simulators = simulators
        self.host = host
        self.budget = budget
        self.now = now
        self.locale = locale
        self.calendar = calendar
        self.renaming = renaming
        self.filter = filter
        self.sourcesOff = sourcesOff
        self.relaunches = relaunches
    }

    public init(
        sessions: PopoverSessions, simulators: [SimulatorDevice], host: HostModel, budget: ContextBudget, locale: Locale, calendar: Calendar,
        sourcesOff: Bool = false, relaunches: AppRelaunches = AppRelaunches()
    ) {
        self.init(
            numbers: sessions.numbers, names: sessions.names, simulators: simulators, host: host, budget: budget, now: sessions.time,
            locale: locale, calendar: calendar, renaming: sessions.renaming, filter: sessions.filter, sourcesOff: sourcesOff,
            relaunches: relaunches)
    }
}
