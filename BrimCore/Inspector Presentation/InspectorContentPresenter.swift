import Foundation

/// Words the inspector's content: the chosen view's chart, the conversation card and the timing card.
public enum InspectorContentPresenter {
    public static func map(session: Session, view: InspectorView, budget: ContextBudget, locale: Locale) -> InspectorContentViewModel {
        let chart: InspectorContentViewModel.Chart = switch view {
        case .tokens: .tokens(ContextChartPresenter.map(session: session, budget: budget, locale: locale))
        case .timing: .timing(TimingPresenter.chart(session: session, locale: locale))
        }
        return InspectorContentViewModel(
            chart: chart,
            conversation: ConversationPresenter.map(session: session, budget: budget, locale: locale),
            timing: TimingPresenter.table(session: session, locale: locale))
    }
}
