import Foundation

@MainActor
public final class MenuBarPresenter {
    private let view: any MenuBarGlyphView
    private let locale: Locale
    private var shown: MenuBarGlyph?

    public init(view: any MenuBarGlyphView, locale: Locale = .current) {
        self.view = view
        self.locale = locale
    }

    public func present(sessions: [Session], isPaused: Bool, sourceHealth: [Event.SourceKind: SourceHealth]) {
        let glyph = Self.map(
            sessions: sessions, budget: .default, isPaused: isPaused, sourceProblem: sourceHealth.values.contains(where: Self.isProblem),
            locale: locale)
        guard glyph != shown else { return }
        shown = glyph
        view.display(glyph)
    }

    /// - Parameter sessions: the shown sessions, most recently active first.
    public nonisolated static func map(
        sessions: [Session], budget: ContextBudget, isPaused: Bool, sourceProblem: Bool, locale: Locale
    ) -> MenuBarGlyph {
        let readings = sessions.prefix(isPaused ? 1 : 2).map { Reading($0, budget: budget, locale: locale) }
        let rows = readings.map { MenuBarGlyph.Row(text: $0.amount.text(locale: locale), level: $0.level) }
        let moreSessions = sessions.count - readings.count
        return MenuBarGlyph(
            style: style(of: rows, isPaused: isPaused), fill: readings.first?.paneFill, rows: rows, moreSessions: moreSessions,
            sourceProblem: sourceProblem,
            accessibilityLabel: accessibilityLabel(
                describing: readings, moreSessions: moreSessions, isPaused: isPaused, sourceProblem: sourceProblem, locale: locale))
    }

    private static func isProblem(_ health: SourceHealth) -> Bool {
        switch health {
        case .reconnecting, .degraded, .failed: true
        case .idle, .running, .finished: false
        }
    }

    private nonisolated static func style(of rows: [MenuBarGlyph.Row], isPaused: Bool) -> MenuBarGlyph.Style {
        if isPaused { return .paused }
        guard let latest = rows.first else { return .idle }
        if rows.count > 1 { return .several }

        switch latest.level {
        case .unknown, .ok: return .ok
        case .warning: return .warning
        case .critical: return .critical
        case .exceeded: return .exceeded
        }
    }

    private nonisolated static func accessibilityLabel(
        describing readings: [Reading], moreSessions: Int, isPaused: Bool, sourceProblem: Bool, locale: Locale
    ) -> String {
        var parts = readings.map { $0.description(locale: locale) }
        if moreSessions > 0 { parts.append(menuBarLocalized("and \(moreSessions) more sessions", locale: locale)) }
        var label = parts.isEmpty ? menuBarLocalized("Brim, no active session", locale: locale) : parts.joined(separator: "; ")
        if isPaused { label = menuBarLocalized("\(label), paused", locale: locale) }
        if sourceProblem { label = menuBarLocalized("\(label), a source has a problem", locale: locale) }
        return label + "."
    }
}

private struct Reading {
    enum Amount {
        case full
        case percent(Int)
        case unknown

        func text(locale: Locale) -> String {
            switch self {
            case .full: menuBarLocalized("Full", locale: locale)
            case let .percent(percent): menuBarLocalized("\(percent)%", locale: locale)
            case .unknown: "—"
            }
        }
    }

    let appName: String
    let level: ContextBudget.Level
    let fill: Double?

    init(_ session: Session, budget: ContextBudget, locale: Locale) {
        appName = session.appName ?? menuBarLocalized("pid \(String(session.key.processID.pid))", locale: locale)
        level = budget.level(for: session)
        fill = ContextBudget.fill(for: session)
    }

    var amount: Amount {
        if level == .exceeded { return .full }
        return fill.map { .percent(Int(($0 * 100).rounded())) } ?? .unknown
    }

    var paneFill: Double? {
        if level == .exceeded { return 1 }
        return fill.map { min(max($0, 0), 1) }
    }

    func description(locale: Locale) -> String {
        let reading = switch amount {
        case .full: menuBarLocalized("\(appName), context full", locale: locale)
        case let .percent(percent): menuBarLocalized("\(appName), \(percent)% of context used", locale: locale)
        case .unknown: menuBarLocalized("\(appName), context use unknown", locale: locale)
        }
        return switch level {
        case .warning: menuBarLocalized("\(reading), warning", locale: locale)
        case .critical: menuBarLocalized("\(reading), critical", locale: locale)
        case .unknown, .ok, .exceeded: reading
        }
    }
}
