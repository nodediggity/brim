import Foundation

/// Words the overview and the Ended list: the summary tiles, and the sessions grouped by simulator and app.
public enum SessionListPresenter {
    /// `sessions` are the shown ones, most recently active first, which is highlighted; `groups` are every session's, whose
    /// order the list keeps. The tiles count every shown session; the list has those the context's filter keeps.
    public static func overview(sessions: [Session], groups: [SimulatorGroup], context: PopoverContext) -> OverviewViewModel {
        let listed = context.filter.map { filter in sessions.filter { filter.keeps(context.budget.level(for: $0)) } } ?? sessions
        return OverviewViewModel(
            tiles: tiles(for: sessions, context: context),
            groups: list(listed, groups: groups, highlighted: sessions.first?.key, context: context))
    }

    public static func ended(sessions: [Session], groups: [SimulatorGroup], context: PopoverContext) -> [SimulatorGroupViewModel] {
        list(sessions, groups: groups, highlighted: nil, context: context)
    }

    /// The shown sessions, the critical ones, and those whose context is exceeded, overflowed or not, as `Full` shows them.
    /// The last two filter the list while their count is above 0 or while chosen, and the chosen one, or the first tile,
    /// lists every session again.
    private static func tiles(for sessions: [Session], context: PopoverContext) -> [SummaryTileViewModel] {
        let levels = sessions.map(context.budget.level(for:))
        let locale = context.locale
        let chosen = context.filter
        func tile(_ count: Int, caption: String, filter: SessionFilter?) -> SummaryTileViewModel {
            let number = count.formatted(.number.locale(locale))
            let isChosen = filter != nil && filter == chosen
            let selects = isChosen ? nil : filter
            let isEnabled = filter == nil ? chosen != nil : count > 0 || isChosen
            let hint = selects == nil ? popoverLocalized("Lists every session", locale: locale) : popoverLocalized("Lists only these sessions", locale: locale)
            return SummaryTileViewModel(
                number: number, caption: caption, isAlert: filter != nil && count > 0,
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

    /// The groups with the listed sessions, in the groups' order, leaving out those with none.
    private static func list(
        _ sessions: [Session], groups: [SimulatorGroup], highlighted: Session.Key?, context: PopoverContext
    ) -> [SimulatorGroupViewModel] {
        let listed = Dictionary(sessions.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        return groups.compactMap { group in
            let apps = group.apps.compactMap { app -> AppCardViewModel? in
                let rows = app.sessions.compactMap { listed[$0.key] }.map {
                    row(for: $0, isHighlighted: $0.key == highlighted, context: context)
                }
                guard !rows.isEmpty else { return nil }
                return AppCardViewModel(
                    id: app.id, appName: app.appName,
                    avatar: AvatarViewModel(
                        initials: app.appInitials, colorIndex: SessionWording.avatarColorIndex(bundleID: app.bundleID, appName: app.appName)),
                    sessions: rows)
            }
            return apps.isEmpty ? nil : header(for: group.udid, apps: apps, context: context)
        }
    }

    private static func header(for udid: String?, apps: [AppCardViewModel], context: PopoverContext) -> SimulatorGroupViewModel {
        let locale = context.locale
        guard let udid else {
            return SimulatorGroupViewModel(
                id: ProcessID.hostLabel, isHost: true, title: popoverLocalized("Host", locale: locale).uppercased(with: locale), state: nil,
                toolTip: popoverLocalized("This Mac", locale: locale), notes: [], apps: apps)
        }
        let device = context.simulators.first { $0.udid == udid }
        let title = device.map { popoverLocalized("\($0.name) · \($0.runtime.description)", locale: locale) }
            ?? popoverLocalized("Simulator \(String(udid.prefix(8)))", locale: locale)
        let notes = device.map { RuntimeNote.notes(for: $0.runtime, hostMajor: context.host.majorVersion) } ?? []
        return SimulatorGroupViewModel(
            id: udid, isHost: false, title: title.uppercased(with: locale),
            state: device.map(\.isBooted) == false ? popoverLocalized("shut down", locale: locale) : nil,
            toolTip: udid, notes: notes.map { note(for: $0, locale: locale) }, apps: apps)
    }

    private static func note(for note: RuntimeNote, locale: Locale) -> String {
        switch note {
        case let .hostMismatch(hostMajor, runtimeMajor):
            popoverLocalized(
                "iOS \(runtimeMajor) runtime on a macOS \(hostMajor) host: the simulator uses the Mac's model, so some features (e.g. tool calling) may fail.",
                locale: locale)
        case .noTokenCountsInLog:
            popoverLocalized("iOS 26.x logs request timing but no token counts.", locale: locale)
        }
    }

    private static func row(for session: Session, isHighlighted: Bool, context: PopoverContext) -> SessionListRowViewModel {
        let locale = context.locale
        let level = context.budget.level(for: session)
        let fill = ContextBudget.fill(for: session)
        let name = context.names[session.key]
        let title = SessionWording.title(of: session, number: context.numbers[session.key], name: name, locale: locale, calendar: context.calendar)
        let caption = self.caption(for: session, locale: locale)
        let status = status(of: session, now: context.now, locale: locale)
        let statusText = switch status {
        case let .responding(text), let .text(text): text
        }
        let barLabel = SessionCardPresenter.contextAccessibilityLabel(fill: fill, level: level, locale: locale)
        return SessionListRowViewModel(
            key: session.key, title: title,
            glyph: MenuBarGlyph(sessions: [session], budget: context.budget, isPaused: false, sourceProblem: false),
            bar: level == .exceeded ? .stripes : .fill(fill ?? 0), level: level,
            caption: caption.shown, captionToolTip: caption.exactness.map { TokenWording.toolTip(for: $0, locale: locale) },
            status: status, isHighlighted: isHighlighted, menu: SessionCardPresenter.menu(named: name != nil, locale: locale),
            accessibilityLabel: [title, barLabel, caption.spoken, statusText].joined(separator: ", "),
            accessibilityHint: popoverLocalized("Shows this session", locale: locale))
    }

    /// `<tokens> / <size> · <N> requests`, or, once an overflow reported what it needed against a known window, what it needed
    /// and by how much it was over; spoken with the token numbers' exactness.
    private static func caption(for session: Session, locale: Locale) -> (shown: String, spoken: String, exactness: Event.Exactness?) {
        if let overflow = session.overflow, let needed = overflow.tokenCount, let size = overflow.contextSize ?? session.contextSize {
            let neededText = TokenWording.count(needed, locale: locale)
            let request = SessionInsights(session: session).overflowRequest
            let neededPart = request.map { popoverLocalized("Request \($0) needed \(neededText)", locale: locale) }
                ?? popoverLocalized("Needed \(neededText)", locale: locale)
            let spokenNeeded = request.map { popoverLocalized("Request \($0) needed \(neededText) tokens", locale: locale) }
                ?? popoverLocalized("Needed \(neededText) tokens", locale: locale)
            let over = needed > size ? popoverLocalized("\(TokenWording.count(needed - size, locale: locale)) over", locale: locale) : nil
            let exact = TokenWording.text(for: .exact, locale: locale)
            return (
                ([neededPart] + (over.map { [$0] } ?? [])).joined(separator: " · "),
                ([spokenNeeded, exact] + (over.map { [$0] } ?? [])).joined(separator: ", "),
                .exact)
        }
        let tokens = TokenWording.count(session.contextTokens, locale: locale)
        let size = TokenWording.count(session.contextSize, locale: locale)
        let requests = popoverLocalized("\(session.requests.count) requests", locale: locale)
        let unknown = popoverLocalized("unknown", locale: locale)
        let spokenCounts = popoverLocalized(
            "\(session.contextTokens == nil ? unknown : tokens) of \(session.contextSize == nil ? unknown : size) tokens", locale: locale)
        let exactness = session.context?.exactness
        return (
            popoverLocalized("\(tokens) / \(size) · \(requests)", locale: locale),
            ([spokenCounts] + (exactness.map { [TokenWording.text(for: $0, locale: locale)] } ?? []) + [requests]).joined(separator: ", "),
            exactness)
    }

    /// Responding while a live session waits for a response, else `ended <ago>` once it ended, else the time since its activity.
    private static func status(of session: Session, now: Double, locale: Locale) -> SessionListRowViewModel.Status {
        if session.isResponding, SessionAggregator.isLive(session, now: now) {
            return .responding(popoverLocalized("Responding", locale: locale))
        }
        let ago = SessionWording.timeSince(session.lastActivity, now: now, locale: locale)
        return .text(session.hasEnded ? popoverLocalized("ended \(ago)", locale: locale) : ago)
    }
}
