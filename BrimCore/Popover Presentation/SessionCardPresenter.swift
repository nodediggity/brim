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
            header: header(for: session, inputs: inputs),
            fill: self.fill(of: session, fill: fill, level: level, tokensLeft: insights.tokensLeft, locale: locale),
            bar: bar(shares: insights.shares, fill: fill, level: level, budget: inputs.budget, locale: locale),
            legend: session.hasOverflowed ? nil : legend(of: insights.shares, locale: locale))
    }

    private static func header(for session: Session, inputs: PopoverInputs) -> SessionHeaderViewModel {
        let locale = inputs.locale
        let name = inputs.names[session.key]
        let appName = AppNameWording.appName(session.appName, pid: session.key.processID.pid, locale: locale)
        let relaunch = AppRelaunchTarget(process: session.key.processID, bundleID: session.bundleID)
        return SessionHeaderViewModel(
            key: session.key,
            appName: appName,
            avatar: SessionWording.avatar(bundleID: session.bundleID, appName: appName),
            title: SessionWording.title(of: session, number: inputs.numbers[session.key], name: name, locale: locale, calendar: inputs.calendar),
            titleToolTip: popoverLocalized("Double-click to rename", locale: locale),
            name: name ?? "",
            namePlaceholder: popoverLocalized("Session name", locale: locale),
            isRenaming: inputs.renaming == session.key,
            deviceLine: SessionWording.deviceLine(of: session, simulators: inputs.simulators, locale: locale),
            status: SessionWording.status(of: session, now: inputs.now, locale: locale) { _ in popoverLocalized("Ended", locale: locale) },
            actionsAccessibilityLabel: popoverLocalized("Session actions", locale: locale),
            actions: menu(named: name != nil, locale: locale) + [AppRelaunchPresenter.menuItem(relaunch, appName: appName, inputs: inputs)],
            relaunchFailure: AppRelaunchPresenter.map(relaunch, inputs: inputs).failure)
    }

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
            return TokenWording.number(text, value: left.count, describing: text, exactness: left.exactness, locale: locale)
        }
        let amount: FillViewModel.Amount =
            switch (level, fill) {
            case (.exceeded, _): .full(popoverLocalized("Full", locale: locale))
            case (_, let fill?): .percent(TokenWording.percent(fill, locale: locale))
            case (_, nil): .unknown(TokenWording.missing)
            }
        let spoken = [TokenWording.spokenFill(of: session, fill: fill, level: level, locale: locale)] + (left.map { [$0.text] } ?? [])
        return FillViewModel(
            amount: amount, percent: level == .exceeded ? nil : fill.map(TokenWording.wholePercent), level: level,
            counts: popoverLocalized("\(tokens) / \(size) tokens", locale: locale), countsEmphasis: tokens, tokens: session.contextTokens,
            badge: TokenWording.badge(for: exactness, locale: locale), tokensLeft: left, accessibilityLabel: spoken.joined(separator: ", "))
    }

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
            barFill = .parts(
                shares.filter { $0.part != .free && $0.tokens.count > 0 }.map {
                    SegmentedContextBarViewModel.Part(part: $0.part, fraction: Double($0.tokens.count) / total)
                })
        }
        let markers = [(ContextBudget.Level.warning, budget.warningThreshold), (.critical, budget.criticalThreshold)].map { level, threshold in
            SegmentedContextBarViewModel.Marker(level: level, position: threshold, label: String(TokenWording.wholePercent(threshold)))
        }
        return SegmentedContextBarViewModel(
            fill: barFill, level: level, markers: markers, accessibilityLabel: contextAccessibilityLabel(fill: fill, level: level, locale: locale))
    }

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

    private static func legend(of shares: [SessionInsights.Share], locale: Locale) -> PartsLegendViewModel? {
        guard !shares.isEmpty else { return nil }
        let entries = shares.map { share in
            let label = PartWording.title(share.part, locale: locale)
            let count = TokenWording.count(share.tokens.count, locale: locale)
            return PartsLegendViewModel.Entry(
                part: share.part, label: label,
                tokens: TokenWording.number(
                    count, value: share.tokens.count, describing: popoverLocalized("\(label), \(count) tokens", locale: locale),
                    exactness: share.tokens.exactness, locale: locale))
        }
        let hasSetup = shares.contains { [.instructions, .toolDefinitions, .outputFormat].contains($0.part) }
        return PartsLegendViewModel(
            entries: entries, note: hasSetup ? popoverLocalized("Parts counted by Brim with Apple's token counter", locale: locale) : nil)
    }
}
