/// Shows the menu bar's glyph for the shown sessions, pause and the sources' health, telling the view only when it changes.
@MainActor
public final class MenuBarPresenter {
    private let view: any MenuBarGlyphView
    private var shown: MenuBarGlyph?

    public init(view: any MenuBarGlyphView) {
        self.view = view
    }

    public func present(sessions: [Session], isPaused: Bool, sourceHealth: [Event.SourceKind: SourceHealth]) {
        let glyph = MenuBarGlyph(
            sessions: sessions, budget: .default, isPaused: isPaused, sourceProblem: sourceHealth.values.contains(where: Self.isProblem))
        guard glyph != shown else { return }
        shown = glyph
        view.display(glyph)
    }

    private static func isProblem(_ health: SourceHealth) -> Bool {
        switch health {
        case .reconnecting, .degraded, .failed: true
        case .idle, .running, .finished: false
        }
    }
}
