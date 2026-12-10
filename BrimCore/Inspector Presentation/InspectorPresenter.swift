import Foundation

/// Tells the inspector window only when what it shows changes.
@MainActor
public final class InspectorPresenter {
    private let window: any InspectorWindowView
    private let host: @MainActor () -> HostModel
    private let locale: Locale
    private let calendar: Calendar
    private var shown: InspectorWindowViewModel?

    /// `host` is read at each presentation, since the window's subtitle names the host's model.
    public init(
        window: any InspectorWindowView, host: @escaping @MainActor () -> HostModel, locale: Locale = .current, calendar: Calendar = .current
    ) {
        self.window = window
        self.host = host
        self.locale = locale
        self.calendar = calendar
    }

    /// Whether the window was shown anew.
    @discardableResult
    public func present(_ state: InspectorState) -> Bool {
        let viewModel = map(state)
        guard viewModel != shown else { return false }
        shown = viewModel
        window.display(viewModel)
        return true
    }

    private func map(_ state: InspectorState) -> InspectorWindowViewModel {
        guard let inspected = state.inspected else {
            return .empty(InspectorPlaceholderViewModel(
                windowTitle: inspectorLocalized("Inspector", locale: locale), title: inspectorLocalized("No session", locale: locale),
                text: inspectorLocalized("Pick a session in Brim's menu, then choose Open Inspector.", locale: locale)))
        }
        let key = inspected.session.key
        let inputs = PopoverInputs(
            numbers: state.numbers, names: inspected.name.map { [key: $0] } ?? [:], simulators: state.simulators, host: host(),
            budget: state.budget, now: state.time, locale: locale, calendar: calendar)
        return .session(InspectorPaneViewModel(
            header: InspectorHeaderPresenter.map(session: inspected.session, inputs: inputs), view: inspected.view,
            content: InspectorContentPresenter.map(session: inspected.session, view: inspected.view, budget: state.budget, locale: locale)))
    }
}
