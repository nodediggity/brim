import Foundation

/// The app's live state: folds events from its sources into sessions, keeps the time, and tells the menu bar what to show.
@MainActor
public final class LiveModel {
    public private(set) var aggregator = SessionAggregator()
    /// Each source's latest health; no entry means the source is off.
    public private(set) var sourceHealth: [Event.SourceKind: SourceHealth] = [:]

    private let menuBar: MenuBarGlyphView
    private let policy = StoragePolicy()
    private let now: () -> Date
    /// The model's time in milliseconds since 1970.
    private var nowMs: Double
    private var shownGlyph: MenuBarGlyph?
    private var consumers: [Task<Void, Never>] = []

    public init(menuBar: MenuBarGlyphView, now: @escaping () -> Date = Date.init) {
        self.menuBar = menuBar
        self.now = now
        nowMs = Self.milliseconds(now())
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

    /// Sets the model's time to the clock's, even back from a later event's, so sessions go idle and ended ones stop lingering.
    /// The app calls it every 5 seconds.
    public func tick() {
        nowMs = Self.milliseconds(now())
        refreshMenuBar()
    }

    /// Applies the source's events and keeps its health as they arrive, and starts it.
    public func consume(_ source: any EventSource) {
        let (kind, events, healthUpdates) = (source.kind, source.events, source.healthUpdates)
        consumers.append(Task { [weak self] in
            for await event in events {
                self?.apply(event)
            }
        })
        consumers.append(Task { [weak self] in
            for await health in healthUpdates {
                self?.sourceHealth[kind] = health
                self?.refreshMenuBar()
            }
        })
        consumers.append(Task { await source.start() })
    }

    /// A source other than the demo is reconnecting, degraded or failed.
    private var hasSourceProblem: Bool {
        sourceHealth.contains { kind, health in
            switch health {
            case .reconnecting, .degraded, .failed: kind != .demo
            case .idle, .running, .finished: false
            }
        }
    }

    private func refreshMenuBar() {
        let glyph = MenuBarGlyph(
            sessions: aggregator.shownSessions(now: nowMs), budget: .default, isPaused: false, sourceProblem: hasSourceProblem)
        guard glyph != shownGlyph else { return }
        shownGlyph = glyph
        menuBar.display(glyph)
    }

    private static func milliseconds(_ date: Date) -> Double {
        date.timeIntervalSince1970 * 1000
    }
}
