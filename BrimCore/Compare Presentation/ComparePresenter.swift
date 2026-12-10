import Foundation

/// Tells the Compare window only when what it shows changes.
@MainActor
public final class ComparePresenter {
    private let window: any CompareWindowView
    private let locale: Locale
    private let calendar: Calendar
    private var shown: CompareWindowViewModel?

    public init(window: any CompareWindowView, locale: Locale = .current, calendar: Calendar = .current) {
        self.window = window
        self.locale = locale
        self.calendar = calendar
    }

    /// Whether the window was shown anew.
    @discardableResult
    public func present(_ state: CompareState) -> Bool {
        let viewModel = CompareWindowViewModel(
            windowTitle: compareLocalized("Compare Runs", locale: locale),
            content: CompareContentPresenter.map(
                state.compared, numbers: state.numbers, simulators: state.simulators, budget: state.budget, locale: locale, calendar: calendar))
        guard viewModel != shown else { return false }
        shown = viewModel
        window.display(viewModel)
        return true
    }
}
