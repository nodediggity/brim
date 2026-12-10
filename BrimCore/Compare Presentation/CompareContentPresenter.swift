import Foundation

/// Words Compare's pickers and, for two different runs, their comparison, in the grown popover or the window.
public enum CompareContentPresenter {
    public static func map(
        _ compared: ComparedRuns, numbers: [Session.Key: Int], simulators: [SimulatorDevice], budget: ContextBudget, locale: Locale,
        calendar: Calendar
    ) -> CompareContentViewModel {
        let comparison: ComparisonViewModel? = if let a = compared.a, let b = compared.b, a.key != b.key {
            ComparisonPresenter.map(SessionComparison(a: a, b: b, budget: budget), budget: budget, locale: locale)
        } else {
            nil
        }
        return CompareContentViewModel(
            pickers: ComparePickersPresenter.map(
                runs: compared.runs, a: compared.a, b: compared.b, numbers: numbers, names: compared.names, simulators: simulators,
                locale: locale, calendar: calendar),
            comparison: comparison)
    }

    /// Compare's bar, whose Back returns to the inspector when Compare was opened over it.
    public static func bar(overInspector: Bool, locale: Locale) -> CompareBarViewModel {
        CompareBarViewModel(
            title: compareLocalized("Compare Runs", locale: locale),
            subtitle: compareLocalized("A is the baseline, B the change", locale: locale),
            backTitle: compareLocalized("Back", locale: locale),
            backToolTip: overInspector ? compareLocalized("Back to the inspector", locale: locale) : compareLocalized("Back to the session", locale: locale),
            openInWindowTitle: compareLocalized("Open in Window", locale: locale),
            openInWindowToolTip: compareLocalized("Open Compare in its own window, which stays open while you use the Simulator", locale: locale))
    }
}
