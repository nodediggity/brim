import Foundation

/// Words the inspector's bar and its window's title and toolbar.
public enum InspectorHeaderPresenter {
    public static func map(
        session: Session, number: Int?, name: String?, simulators: [SimulatorDevice], host: HostModel, budget: ContextBudget, locale: Locale,
        calendar: Calendar
    ) -> InspectorHeaderViewModel {
        let appName = AppNameWording.appName(session.appName, pid: session.key.processID.pid, locale: locale)
        let title = SessionWording.title(of: session, number: number, name: name, locale: locale, calendar: calendar)
        let device = simulators.device(udid: session.key.processID.udid)
        let simulator = device.map { SessionWording.deviceName($0, locale: locale) }
        let requests = inspectorLocalized("\(session.requests.count) requests", locale: locale)
        let hostModel = popoverLocalized("macOS \(host.majorVersion).\(host.minorVersion) model", locale: locale)
        return InspectorHeaderViewModel(
            avatar: SessionWording.avatar(bundleID: session.bundleID, appName: appName),
            title: inspectorLocalized("\(appName) — \(title)", locale: locale),
            subtitle: [simulator, requests].compactMap(\.self).joined(separator: " · "),
            windowSubtitle: [simulator, hostModel, requests].compactMap(\.self).joined(separator: " · "),
            fill: fill(of: session, budget: budget, locale: locale),
            fillTitle: inspectorLocalized("Context", locale: locale),
            backTitle: inspectorLocalized("Back", locale: locale),
            backToolTip: inspectorLocalized("Back to the session", locale: locale),
            viewTitle: inspectorLocalized("View", locale: locale),
            tokensTitle: inspectorLocalized("Tokens", locale: locale),
            timingTitle: inspectorLocalized("Timing", locale: locale),
            compareTitle: inspectorLocalized("Compare…", locale: locale),
            compareToolTip: inspectorLocalized("Compare this run with another, e.g. before and after a prompt change.", locale: locale),
            exportTitle: exportLocalized("Export Session", locale: locale),
            exportToolTip: exportLocalized("Save this session's events and a readable summary.", locale: locale),
            openInWindowTitle: inspectorLocalized("Open in Window", locale: locale),
            openInWindowToolTip: inspectorLocalized(
                "Open the inspector in its own window, which stays open while you use the Simulator", locale: locale))
    }

    private static func fill(of session: Session, budget: ContextBudget, locale: Locale) -> InspectorHeaderViewModel.Fill {
        let level = budget.level(for: session)
        let tokens = TokenWording.count(session.contextTokens, locale: locale)
        let size = TokenWording.count(session.contextSize, locale: locale)
        let exactness = session.contextMeasurement?.exactness
        return InspectorHeaderViewModel.Fill(
            glyph: MenuBarPresenter.map(sessions: [session], budget: budget, isPaused: false, sourceProblem: false, locale: locale),
            counts: inspectorLocalized("· \(tokens) / \(size)", locale: locale),
            tokens: session.contextTokens,
            level: level,
            toolTip: exactness.map { TokenWording.toolTip(for: $0, locale: locale) } ?? TokenWording.badge(for: nil, locale: locale).toolTip,
            accessibilityLabel: TokenWording.spokenFill(of: session, fill: ContextBudget.fill(for: session), level: level, locale: locale))
    }
}
