import Foundation

/// Words Compare's run pickers and the note shown when there is nothing to compare.
public enum ComparePickersPresenter {
    public static func map(
        runs: [Session], a: Session?, b: Session?, numbers: [Session.Key: Int], names: [Session.Key: String], simulators: [SimulatorDevice],
        locale: Locale, calendar: Calendar
    ) -> ComparePickersViewModel {
        let wording = RunWording(numbers: numbers, names: names, simulators: simulators, locale: locale, calendar: calendar)
        return ComparePickersViewModel(
            a: wording.picker(badge: compareLocalized("A", locale: locale), run: a, label: compareLocalized("Run A", locale: locale)),
            b: wording.picker(badge: compareLocalized("B", locale: locale), run: b, label: compareLocalized("Run B", locale: locale)),
            entries: runs.map { run in
                ComparePickersViewModel.Entry(
                    key: run.key, title: compareLocalized("\(wording.appName(of: run)) — \(wording.title(of: run))", locale: locale),
                    detail: wording.detail(of: run))
            },
            swapToolTip: compareLocalized("Swap A and B", locale: locale),
            swapAccessibilityLabel: compareLocalized("Swap runs A and B", locale: locale),
            note: note(a: a, b: b, runs: runs.count, locale: locale))
    }

    private static func note(a: Session?, b: Session?, runs: Int, locale: Locale) -> String? {
        if let a, let b {
            return a.key == b.key ? compareLocalized("Pick two different runs.", locale: locale) : nil
        }
        guard runs >= 2 else {
            return compareLocalized("Compare needs two runs with token counts. Run your app twice, before and after a change.", locale: locale)
        }
        return compareLocalized("Pick a run for A and for B.", locale: locale)
    }
}

private struct RunWording {
    let numbers: [Session.Key: Int]
    let names: [Session.Key: String]
    let simulators: [SimulatorDevice]
    let locale: Locale
    let calendar: Calendar

    func picker(badge: String, run: Session?, label: String) -> ComparePickersViewModel.Picker {
        guard let run else {
            let ask = compareLocalized("Choose a run", locale: locale)
            return .init(badge: badge, title: ask, detail: nil, detailToolTip: nil, isChosen: false, accessibilityLabel: label, accessibilityValue: ask)
        }
        let title = compareLocalized("\(appName(of: run)) · \(self.title(of: run))", locale: locale)
        let detail = detail(of: run)
        let exactness = run.contextMeasurement?.exactness
        return .init(
            badge: badge, title: title, detail: detail,
            detailToolTip: exactness.map { TokenWording.toolTip(for: $0, locale: locale) } ?? TokenWording.badge(for: nil, locale: locale).toolTip,
            isChosen: true, accessibilityLabel: label,
            accessibilityValue: compareLocalized("\(title), \(detail), \(TokenWording.text(for: exactness, locale: locale))", locale: locale))
    }

    func appName(of run: Session) -> String {
        AppNameWording.appName(run.appName, pid: run.key.processID.pid, locale: locale)
    }

    func title(of run: Session) -> String {
        SessionWording.title(of: run, number: numbers[run.key], name: names[run.key], locale: locale, calendar: calendar)
    }

    /// The listed simulator's name, the request count and the context's tokens.
    func detail(of run: Session) -> String {
        let simulator = run.key.processID.udid.flatMap { udid in simulators.first { $0.udid == udid }?.name }
        let requests = compareLocalized("\(run.requests.count) requests", locale: locale)
        let tokens = compareLocalized("\(TokenWording.count(run.contextTokens, locale: locale)) tokens", locale: locale)
        return [simulator, requests, tokens].compactMap(\.self).joined(separator: " · ")
    }
}
