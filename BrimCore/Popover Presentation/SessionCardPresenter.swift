import Foundation

/// Words the focus layout's session card.
public enum SessionCardPresenter {
    public static func map(session: Session, inputs: PopoverInputs) -> SessionCardViewModel {
        map(session: session, insights: SessionInsights(session: session), inputs: inputs)
    }

    static func map(session: Session, insights: SessionInsights, inputs: PopoverInputs) -> SessionCardViewModel {
        let locale = inputs.locale
        let level = inputs.budget.level(for: session)
        let fill = ContextBudget.fill(for: session)
        return SessionCardViewModel(
            header: header(
                for: session, number: inputs.numbers[session.key], name: inputs.names[session.key], simulators: inputs.simulators,
                isRenaming: inputs.renaming == session.key, now: inputs.now, locale: locale, calendar: inputs.calendar),
            fill: self.fill(of: session, fill: fill, level: level, tokensLeft: insights.tokensLeft, locale: locale),
            bar: bar(shares: insights.shares, fill: fill, level: level, budget: inputs.budget, locale: locale),
            legend: session.hasOverflowed ? nil : legend(of: insights.shares, locale: locale))
    }

    private static func header(
        for session: Session, number: Int?, name: String?, simulators: [SimulatorDevice], isRenaming: Bool, now: Double, locale: Locale,
        calendar: Calendar
    ) -> SessionHeaderViewModel {
        let appName = SessionWording.appName(session.appName, pid: session.key.processID.pid, locale: locale)
        return SessionHeaderViewModel(
            key: session.key,
            appName: appName,
            avatar: SessionWording.avatar(bundleID: session.bundleID, appName: appName),
            title: SessionWording.title(of: session, number: number, name: name, locale: locale, calendar: calendar),
            titleToolTip: popoverLocalized("Double-click to rename", locale: locale),
            name: name ?? "",
            namePlaceholder: popoverLocalized("Session name", locale: locale),
            isRenaming: isRenaming,
            deviceLine: SessionWording.deviceLine(of: session, simulators: simulators, locale: locale),
            status: SessionWording.status(of: session, now: now, locale: locale) { _ in popoverLocalized("Ended", locale: locale) },
            actionsAccessibilityLabel: popoverLocalized("Session actions", locale: locale),
            actions: menu(named: name != nil, locale: locale))
    }

    /// `Rename Session…`, and `Clear Name` for a named session.
    static func menu(named: Bool, locale: Locale) -> [SessionMenuItem] {
        let rename = SessionMenuItem(action: .rename, title: popoverLocalized("Rename Session…", locale: locale))
        return named ? [rename, SessionMenuItem(action: .clearName, title: popoverLocalized("Clear Name", locale: locale))] : [rename]
    }

    private static func fill(
        of session: Session, fill: Double?, level: ContextBudget.Level, tokensLeft: SessionInsights.Tokens?, locale: Locale
    ) -> FillViewModel {
        let tokens = TokenWording.count(session.contextTokens, locale: locale)
        let size = TokenWording.count(session.contextSize, locale: locale)
        let exactness = session.contextMeasurement?.exactness
        let left = tokensLeft.map { left in
            let text = popoverLocalized("\(TokenWording.count(left.count, locale: locale)) tokens left", locale: locale)
            return TokenWording.number(text, describing: text, exactness: left.exactness, locale: locale)
        }
        let amount: FillViewModel.Amount
        let spokenAmount: String
        switch (level, fill) {
        case (.exceeded, _):
            amount = .full(popoverLocalized("Full", locale: locale))
            spokenAmount = popoverLocalized("Context full", locale: locale)
        case let (_, fill?):
            let percent = TokenWording.wholePercent(fill)
            amount = .percent(fill.formatted(.percent.precision(.fractionLength(0)).rounded(rule: .toNearestOrAwayFromZero).locale(locale)))
            spokenAmount = popoverLocalized("\(percent)% of context used", locale: locale)
        case (_, nil):
            amount = .unknown(TokenWording.missing)
            spokenAmount = popoverLocalized("Context use unknown", locale: locale)
        }
        let spoken = [spokenAmount, TokenWording.spokenCounts(of: session, locale: locale), TokenWording.text(for: exactness, locale: locale)] + (left.map { [$0.text] } ?? [])
        return FillViewModel(
            amount: amount, level: level, counts: popoverLocalized("\(tokens) / \(size) tokens", locale: locale), countsEmphasis: tokens,
            badge: TokenWording.badge(for: exactness, locale: locale), tokensLeft: left, accessibilityLabel: spoken.joined(separator: ", "))
    }

    /// Stripes once exceeded; else the parts other than the free space as shares of the whole, or one fill without parts.
    private static func bar(
        shares: [SessionInsights.Share], fill: Double?, level: ContextBudget.Level, budget: ContextBudget, locale: Locale
    ) -> SegmentedContextBarViewModel {
        let barFill: SegmentedContextBarViewModel.Fill
        if level == .exceeded {
            barFill = .stripes
        } else if shares.isEmpty {
            barFill = .single(fill ?? 0)
        } else {
            let total = Double(max(1, shares.reduce(0) { $0 + $1.tokens.count }))
            barFill = .parts(shares.filter { $0.part != .free && $0.tokens.count > 0 }.map {
                SegmentedContextBarViewModel.Part(part: $0.part, fraction: Double($0.tokens.count) / total)
            })
        }
        let markers = [(ContextBudget.Level.warning, budget.warningThreshold), (.critical, budget.criticalThreshold)].map { level, threshold in
            SegmentedContextBarViewModel.Marker(level: level, position: threshold, label: String(TokenWording.wholePercent(threshold)))
        }
        return SegmentedContextBarViewModel(
            fill: barFill, level: level, markers: markers, accessibilityLabel: contextAccessibilityLabel(fill: fill, level: level, locale: locale))
    }

    /// `Context <N>%, <level>`, or `Context —, unknown` without a fill.
    static func contextAccessibilityLabel(fill: Double?, level: ContextBudget.Level, locale: Locale) -> String {
        let amount = fill.map { popoverLocalized("\(TokenWording.wholePercent($0))%", locale: locale) } ?? TokenWording.missing
        return popoverLocalized("Context \(amount), \(levelDescription(level, locale: locale))", locale: locale)
    }

    private static func levelDescription(_ level: ContextBudget.Level, locale: Locale) -> String {
        switch level {
        case .unknown: popoverLocalized("unknown", locale: locale)
        case .ok: popoverLocalized("OK", locale: locale)
        case .warning: popoverLocalized("warning", locale: locale)
        case .critical: popoverLocalized("critical", locale: locale)
        case .exceeded: popoverLocalized("context exceeded", locale: locale)
        }
    }

    /// The parts as the insights give them: the setup parts with tokens, the earlier turns, the latest response when it has
    /// tokens, and the free space. The note says the setup parts were counted.
    private static func legend(of shares: [SessionInsights.Share], locale: Locale) -> PartsLegendViewModel? {
        guard !shares.isEmpty else { return nil }
        let entries = shares.map { share in
            let label = partLabel(share.part, locale: locale)
            let count = TokenWording.count(share.tokens.count, locale: locale)
            return PartsLegendViewModel.Entry(part: share.part, label: label, tokens: TokenWording.number(
                count, describing: popoverLocalized("\(label), \(count) tokens", locale: locale), exactness: share.tokens.exactness, locale: locale))
        }
        let hasSetup = shares.contains { [.instructions, .toolDefinitions, .outputFormat].contains($0.part) }
        return PartsLegendViewModel(
            entries: entries, note: hasSetup ? popoverLocalized("Parts counted by Brim with Apple's token counter", locale: locale) : nil)
    }

    private static func partLabel(_ part: SessionInsights.Part, locale: Locale) -> String {
        switch part {
        case .instructions: popoverLocalized("Instructions", locale: locale)
        case .toolDefinitions: popoverLocalized("Tool descriptions", locale: locale)
        case .outputFormat: popoverLocalized("Output format", locale: locale)
        case .earlierTurns: popoverLocalized("Earlier turns", locale: locale)
        case .latestResponse: popoverLocalized("Latest response", locale: locale)
        case .free: popoverLocalized("Free", locale: locale)
        }
    }
}
