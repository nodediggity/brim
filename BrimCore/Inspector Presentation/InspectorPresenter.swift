import Foundation

/// Tells the inspector's content only when what it shows changes.
@MainActor
public final class InspectorPresenter {
    private let content: any InspectorContentView
    private let locale: Locale
    private var shown: InspectorContentViewModel?

    public init(content: any InspectorContentView, locale: Locale = .current) {
        self.content = content
        self.locale = locale
    }

    /// Whether the content was shown anew.
    @discardableResult
    public func present(_ session: Session, view: InspectorView, budget: ContextBudget) -> Bool {
        let viewModel = InspectorContentPresenter.map(session: session, view: view, budget: budget, locale: locale)
        guard viewModel != shown else { return false }
        shown = viewModel
        content.display(viewModel)
        return true
    }
}
