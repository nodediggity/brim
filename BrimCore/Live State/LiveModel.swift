import Foundation

/// The app's live state: folds events from its sources into sessions, keeps the time, and tells the menu bar what to show.
@MainActor
public final class LiveModel {
    public private(set) var aggregator = SessionAggregator()

    private let menuBar: MenuBarGlyphView
    private let policy = StoragePolicy()
    /// The model's time in milliseconds since 1970.
    private var nowMs: Double
    private var shownGlyph: MenuBarGlyph?
    private var consumers: [Task<Void, Never>] = []

    public init(menuBar: MenuBarGlyphView, now: @escaping () -> Date = Date.init) {
        self.menuBar = menuBar
        nowMs = now().timeIntervalSince1970 * 1000
    }

    isolated deinit {
        consumers.forEach { $0.cancel() }
    }

    /// Applies an event that passes the storage policy, moving the time on when the event is later.
    public func apply(_ event: Event) {
        guard let event = policy.storable(event) else { return }
        _ = aggregator.apply(event)
        nowMs = max(nowMs, event.timestamp)
        refreshMenuBar()
    }

    /// Applies the source's events as they arrive, and starts it.
    public func consume(_ source: any EventSource) {
        let events = source.events
        consumers.append(Task { [weak self] in
            for await event in events {
                self?.apply(event)
            }
        })
        consumers.append(Task { await source.start() })
    }

    private func refreshMenuBar() {
        let glyph = MenuBarGlyph(sessions: aggregator.shownSessions(now: nowMs), budget: .default, isPaused: false, sourceProblem: false)
        guard glyph != shownGlyph else { return }
        shownGlyph = glyph
        menuBar.display(glyph)
    }
}
