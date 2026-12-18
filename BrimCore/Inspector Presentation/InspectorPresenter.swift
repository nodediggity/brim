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

    public func present(_ state: InspectorState) {
        let viewModel = map(state)
        guard viewModel != shown else { return }
        shown = viewModel
        window.display(viewModel)
    }

    private func map(_ state: InspectorState) -> InspectorWindowViewModel {
        guard let inspected = state.inspected else {
            return .empty(
                InspectorPlaceholderViewModel(
                    windowTitle: inspectorLocalized("Inspector", locale: locale), title: inspectorLocalized("No session", locale: locale),
                    text: inspectorLocalized("Pick a session in Brim's menu, then choose Open Inspector.", locale: locale)))
        }
        return .session(
            InspectorPanePresenter.map(
                inspected, numbers: state.numbers, simulators: state.simulators, host: host(), budget: state.budget, canCompare: state.canCompare,
                locale: locale, calendar: calendar))
    }
}
