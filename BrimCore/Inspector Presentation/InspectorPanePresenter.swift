import Foundation

/// Words the inspector's pane, in the grown popover or the window: its bar, and its chosen view's content.
enum InspectorPanePresenter {
    /// The session's name comes with it, as the popover's screen may not list it.
    static func map(
        _ inspected: InspectedSession, numbers: [Session.Key: Int], simulators: [SimulatorDevice], host: HostModel, budget: ContextBudget,
        canCompare: Bool, locale: Locale, calendar: Calendar
    ) -> InspectorPaneViewModel {
        let session = inspected.session
        return InspectorPaneViewModel(
            header: InspectorHeaderPresenter.map(
                session: session, number: numbers[session.key], name: inspected.name, simulators: simulators, host: host, budget: budget,
                locale: locale, calendar: calendar),
            view: inspected.view,
            content: InspectorContentPresenter.map(
                session: session, view: inspected.view, captureText: inspected.captureText, budget: budget, locale: locale),
            canCompare: canCompare)
    }
}
