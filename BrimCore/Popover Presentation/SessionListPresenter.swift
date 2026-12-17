import Foundation

/// Words the overview and the Ended list: the summary tiles, and the sessions grouped by simulator and app.
public enum SessionListPresenter {
    /// `sessions` are the shown ones, most recently active first; `groups` are every session's, whose order the list keeps.
    public static func overview(sessions: [Session], groups: [SimulatorGroup], inputs: PopoverInputs) -> OverviewViewModel {
        let listed = inputs.filter.map { filter in sessions.filter { filter.keeps(inputs.budget.level(for: $0)) } } ?? sessions
        return OverviewViewModel(
            tiles: tiles(for: sessions, inputs: inputs),
            groups: list(listed, groups: groups, highlighted: sessions.first?.key, inputs: inputs))
    }

    public static func ended(sessions: [Session], groups: [SimulatorGroup], inputs: PopoverInputs) -> [SimulatorGroupViewModel] {
        list(sessions, groups: groups, highlighted: nil, inputs: inputs)
    }

    private static func tiles(for sessions: [Session], inputs: PopoverInputs) -> [SummaryTileViewModel] {
        let levels = sessions.map(inputs.budget.level(for:))
        let locale = inputs.locale
        let chosen = inputs.filter
        func tile(_ count: Int, caption: String, filter: SessionFilter?) -> SummaryTileViewModel {
            let number = count.formatted(.number.locale(locale))
            let isChosen = filter != nil && filter == chosen
            let selects = isChosen ? nil : filter
            let isEnabled = filter == nil ? chosen != nil : count > 0 || isChosen
            let hint =
                selects == nil
                ? popoverLocalized("Lists every session", locale: locale) : popoverLocalized("Lists only these sessions", locale: locale)
            return SummaryTileViewModel(
                number: number, count: count, caption: caption, isAlert: filter != nil && count > 0,
                accessibilityLabel: popoverLocalized("\(number) \(caption)", locale: locale), selects: selects, isChosen: isChosen,
                isEnabled: isEnabled, accessibilityHint: isEnabled ? hint : nil)
        }
        return [
            // The caption leaves the count out, as the tile shows it above.
            tile(sessions.count, caption: popoverLocalized("active sessions caption for \(sessions.count)", locale: locale), filter: nil),
            tile(levels.filter(SessionFilter.critical.keeps).count, caption: popoverLocalized("critical", locale: locale), filter: .critical),
            tile(
                levels.filter(SessionFilter.ranOutOfContext.keeps).count, caption: popoverLocalized("ran out of context", locale: locale),
                filter: .ranOutOfContext),
        ]
    }

    private static func list(
        _ sessions: [Session], groups: [SimulatorGroup], highlighted: Session.Key?, inputs: PopoverInputs
    ) -> [SimulatorGroupViewModel] {
        let listed = Dictionary(sessions.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        return groups.compactMap { group in
            let apps = group.apps.compactMap { app -> AppCardViewModel? in
                let rows = app.sessions.compactMap { listed[$0.key] }.map {
                    row(for: $0, isHighlighted: $0.key == highlighted, inputs: inputs)
                }
                guard !rows.isEmpty else { return nil }
                let appName = AppNameWording.appName(app.appName, pid: app.processID.pid, locale: inputs.locale)
                return AppCardViewModel(
                    id: app.id, appName: appName, avatar: SessionWording.avatar(bundleID: app.bundleID, appName: appName),
                    relaunch: AppRelaunchPresenter.map(AppRelaunchTarget(process: app.processID, bundleID: app.bundleID), inputs: inputs),
                    sessions: rows)
            }
            return apps.isEmpty ? nil : header(for: group.udid, apps: apps, inputs: inputs)
        }
    }

    private static func header(for udid: String?, apps: [AppCardViewModel], inputs: PopoverInputs) -> SimulatorGroupViewModel {
        let locale = inputs.locale
        guard let udid else {
            return SimulatorGroupViewModel(
                id: ProcessID.hostLabel, isHost: true, title: popoverLocalized("Host", locale: locale).uppercased(with: locale), state: nil,
                toolTip: popoverLocalized("This Mac", locale: locale), notes: [], apps: apps)
        }
        let device = inputs.simulators.device(udid: udid)
        let title = SessionWording.simulatorTitle(udid: udid, device: device, locale: locale)
        let notes = device.map { RuntimeNote.notes(for: $0.runtime, hostMajor: inputs.host.majorVersion) } ?? []
        return SimulatorGroupViewModel(
            id: udid, isHost: false, title: title.uppercased(with: locale),
            state: device.map(\.isBooted) == false ? popoverLocalized("shut down", locale: locale) : nil,
            toolTip: udid, notes: notes.map { note(for: $0, locale: locale) }, apps: apps)
    }

    private static func note(for note: RuntimeNote, locale: Locale) -> String {
        switch note {
        case .hostMismatch(let hostMajor, let runtimeMajor):
            popoverLocalized(
                "iOS \(runtimeMajor) runtime on a macOS \(hostMajor) host: the simulator uses the Mac's model, so some features (e.g. tool calling) may fail.",
                locale: locale)
        case .noTokenCountsInLog:
            popoverLocalized("iOS 26.x logs request timing but no token counts.", locale: locale)
        }
    }

    private static func row(for session: Session, isHighlighted: Bool, inputs: PopoverInputs) -> SessionListRowViewModel {
        let locale = inputs.locale
        let level = inputs.budget.level(for: session)
        let fill = ContextBudget.fill(for: session)
        let name = inputs.names[session.key]
        let title = SessionWording.title(of: session, number: inputs.numbers[session.key], name: name, locale: locale, calendar: inputs.calendar)
        let caption = self.caption(for: session, locale: locale)
        let status = SessionWording.status(of: session, now: inputs.now, locale: locale) { popoverLocalized("ended \($0)", locale: locale) }
        let statusText =
            switch status {
            case .responding(let text), .text(let text): text
            }
        let barLabel = SessionCardPresenter.contextAccessibilityLabel(fill: fill, level: level, locale: locale)
        return SessionListRowViewModel(
            key: session.key, title: title,
            glyph: MenuBarPresenter.map(sessions: [session], budget: inputs.budget, isPaused: false, sourceProblem: false, locale: locale),
            bar: level == .exceeded ? .stripes : .fill(fill ?? 0), level: level,
            caption: caption.shown, captionCount: caption.count,
            captionToolTip: caption.exactness.map { TokenWording.toolTip(for: $0, locale: locale) },
            status: status, isHighlighted: isHighlighted, menu: SessionCardPresenter.menu(named: name != nil, locale: locale),
            accessibilityLabel: [title, barLabel, caption.spoken, statusText].joined(separator: ", "),
            accessibilityHint: popoverLocalized("Shows this session", locale: locale))
    }

    private static func caption(
        for session: Session, locale: Locale
    ) -> (shown: String, spoken: String, count: Int?, exactness: Event.Exactness?) {
        if let needed = session.overflow?.tokenCount, session.overflowWindowSize != nil {
            let neededText = TokenWording.count(needed, locale: locale)
            let request = SessionInsights(session: session).overflowRequest
            let neededPart =
                request.map { popoverLocalized("Request \($0) needed \(neededText)", locale: locale) }
                ?? popoverLocalized("Needed \(neededText)", locale: locale)
            let spokenNeeded =
                request.map { popoverLocalized("Request \($0) needed \(neededText) tokens", locale: locale) }
                ?? popoverLocalized("Needed \(neededText) tokens", locale: locale)
            let over = session.overflowExcess.map { popoverLocalized("\(TokenWording.count($0, locale: locale)) over", locale: locale) }
            let exact = TokenWording.text(for: .exact, locale: locale)
            return (
                ([neededPart] + (over.map { [$0] } ?? [])).joined(separator: " · "),
                ([spokenNeeded, exact] + (over.map { [$0] } ?? [])).joined(separator: ", "),
                needed, .exact
            )
        }
        let tokens = TokenWording.count(session.contextTokens, locale: locale)
        let size = TokenWording.count(session.contextSize, locale: locale)
        let requests = popoverLocalized("\(session.requests.count) requests", locale: locale)
        let exactness = session.contextMeasurement?.exactness
        if let failed = SessionInsights(session: session).failedRequest {
            let failure = popoverLocalized("Request \(failed) failed", locale: locale)
            return (
                popoverLocalized("\(failure) · \(tokens) / \(size)", locale: locale),
                ([failure, TokenWording.spokenCounts(of: session, locale: locale)]
                    + (exactness.map { [TokenWording.text(for: $0, locale: locale)] } ?? [])).joined(separator: ", "),
                session.contextTokens, exactness
            )
        }
        return (
            popoverLocalized("\(tokens) / \(size) · \(requests)", locale: locale),
            ([TokenWording.spokenCounts(of: session, locale: locale)] + (exactness.map { [TokenWording.text(for: $0, locale: locale)] } ?? []) + [
                requests
            ]).joined(separator: ", "),
            session.contextTokens, exactness
        )
    }
}
