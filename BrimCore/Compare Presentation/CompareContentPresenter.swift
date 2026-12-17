import Foundation

/// Words Compare's pickers and, for two different runs, their comparison, in the grown popover or the window.
public enum CompareContentPresenter {
    public static func map(
        _ compared: ComparedRuns, numbers: [Session.Key: Int], simulators: [SimulatorDevice], budget: ContextBudget, locale: Locale,
        calendar: Calendar
    ) -> CompareContentViewModel {
        let comparison: ComparisonViewModel? =
            if let a = compared.a, let b = compared.b, a.key != b.key {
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

    /// What Compare's Back returns to.
    public enum Back: Sendable {
        case inspector, session, sessions
    }

    public static func bar(backTo back: Back, locale: Locale) -> CompareBarViewModel {
        let backToolTip =
            switch back {
            case .inspector: compareLocalized("Back to the inspector", locale: locale)
            case .session: compareLocalized("Back to the session", locale: locale)
            case .sessions: compareLocalized("Back to the sessions", locale: locale)
            }
        return CompareBarViewModel(
            title: compareLocalized("Compare Runs", locale: locale),
            subtitle: compareLocalized("A is the baseline, B the change", locale: locale),
            backTitle: compareLocalized("Back", locale: locale),
            backToolTip: backToolTip,
            openInWindowTitle: compareLocalized("Open in Window", locale: locale),
            openInWindowToolTip: compareLocalized("Open Compare in its own window, which stays open while you use the Simulator", locale: locale))
    }
}
