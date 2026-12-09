import Foundation

/// Turns the shown sessions, pause and the sources' health into the glyph, displaying it only when it changes.
@MainActor
public final class MenuBarPresenter {
    private let view: any MenuBarGlyphView
    private let budget: ContextBudget
    private let locale: Locale
    private var shown: Inputs?

    public init(view: any MenuBarGlyphView, budget: ContextBudget = .default, locale: Locale = .current) {
        self.view = view
        self.budget = budget
        self.locale = locale
    }

    public func present(sessions: [Session], isPaused: Bool, sourceHealth: [Event.SourceKind: SourceHealth]) {
        let inputs = Inputs(
            sessions: sessions, budget: budget, isPaused: isPaused, sourceProblem: sourceHealth.values.contains(where: \.needsAttention),
            locale: locale)
        guard inputs != shown else { return }
        shown = inputs
        view.display(Self.glyph(for: inputs, locale: locale))
    }

    /// `sessions` are the shown ones, most recently active first.
    public nonisolated static func map(
        sessions: [Session], budget: ContextBudget, isPaused: Bool, sourceProblem: Bool, locale: Locale
    ) -> MenuBarGlyph {
        glyph(for: Inputs(sessions: sessions, budget: budget, isPaused: isPaused, sourceProblem: sourceProblem, locale: locale), locale: locale)
    }

    private nonisolated static func glyph(for inputs: Inputs, locale: Locale) -> MenuBarGlyph {
        let rows = inputs.readings.map { MenuBarGlyph.Row(text: $0.amount.text(locale: locale), level: $0.level) }
        return MenuBarGlyph(
            style: style(of: rows, isPaused: inputs.isPaused), fill: inputs.readings.first?.paneFill, rows: rows,
            moreSessions: inputs.moreSessions, sourceProblem: inputs.sourceProblem,
            accessibilityLabel: accessibilityLabel(
                describing: inputs.readings, moreSessions: inputs.moreSessions, isPaused: inputs.isPaused,
                sourceProblem: inputs.sourceProblem, locale: locale))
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

/// What the glyph is made from, so an unchanged glyph is known before its text is worded.
private struct Inputs: Equatable {
    let readings: [Reading]
    let moreSessions: Int
    let isPaused: Bool
    let sourceProblem: Bool

    init(sessions: [Session], budget: ContextBudget, isPaused: Bool, sourceProblem: Bool, locale: Locale) {
        readings = sessions.prefix(isPaused ? 1 : 2).map { Reading($0, budget: budget, locale: locale) }
        moreSessions = sessions.count - readings.count
        self.isPaused = isPaused
        self.sourceProblem = sourceProblem
    }
}

private struct Reading: Equatable {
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
        appName = AppNameWording.appName(session.appName, pid: session.key.processID.pid, locale: locale)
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
