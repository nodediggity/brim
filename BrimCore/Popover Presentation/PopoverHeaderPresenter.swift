import Foundation

/// Words the popover's header from the host model, the sources' health and whether tracking is paused.
public enum PopoverHeaderPresenter {
    public static func map(host: HostModel, sourceHealth: [Event.SourceKind: SourceHealth], isPaused: Bool, locale: Locale, home: URL)
        -> PopoverHeaderViewModel
    {
        let shown = [
            (
                kind: Event.SourceKind.log, label: popoverLocalized("Log", locale: locale),
                name: popoverLocalized("Unified log (tier A)", locale: locale)
            ),
            (.probe, popoverLocalized("Probe", locale: locale), popoverLocalized("Probe (tier C)", locale: locale)),
        ]
        return PopoverHeaderViewModel(
            hostModel: popoverLocalized("macOS \(host.majorVersion).\(host.minorVersion) model", locale: locale),
            hostModelToolTip: popoverLocalized(
                "Simulator requests run on this Mac's model. \(availability(host.availability, locale: locale))", locale: locale),
            sources: shown.map { status(of: $0.kind, label: $0.label, name: $0.name, health: sourceHealth[$0.kind], locale: locale, home: home) },
            problems: shown.compactMap { problem(label: $0.label, health: sourceHealth[$0.kind], locale: locale, home: home) },
            pauseButton: isPaused
                ? PauseButtonViewModel(
                    action: .resume,
                    toolTip: popoverLocalized("Resume tracking", locale: locale),
                    accessibilityLabel: popoverLocalized("Resume tracking", locale: locale))
                : PauseButtonViewModel(
                    action: .pause,
                    toolTip: popoverLocalized("Pause tracking: numbers freeze until you resume", locale: locale),
                    accessibilityLabel: popoverLocalized("Pause tracking", locale: locale)))
    }

    private static func availability(_ availability: HostModel.Availability, locale: Locale) -> String {
        switch availability {
        case .available:
            return popoverLocalized("Apple Intelligence on", locale: locale)
        case .unavailable(let reason):
            let wording =
                switch reason {
                case .modelNotReady: popoverLocalized("the model is still downloading", locale: locale)
                case .appleIntelligenceNotEnabled: popoverLocalized("Apple Intelligence is off", locale: locale)
                case .deviceNotEligible: popoverLocalized("this Mac can't run Apple Intelligence", locale: locale)
                case .other: popoverLocalized("the model can't be used", locale: locale)
                }
            return popoverLocalized("Apple Intelligence unavailable: \(wording)", locale: locale)
        }
    }

    /// A failed or degraded source's reason, after its label; other healths have none.
    private static func problem(label: String, health: SourceHealth?, locale: Locale, home: URL) -> SourceProblemViewModel? {
        switch health {
        case .failed(let problem):
            SourceProblemViewModel(
                severity: .failed,
                text: popoverLocalized(
                    "\(label) failed: \(SourceProblemWording.description(of: problem, locale: locale, home: home))", locale: locale))
        case .degraded(let problem):
            SourceProblemViewModel(
                severity: .degraded,
                text: popoverLocalized(
                    "\(label) degraded: \(SourceProblemWording.description(of: problem, locale: locale, home: home))", locale: locale))
        case .idle, .running, .reconnecting, .finished, nil:
            nil
        }
    }

    /// `label` is shown, and `name` is the full name the status gives. No health, or idle, shows the source as off.
    private static func status(
        of source: Event.SourceKind, label: String, name: String, health: SourceHealth?, locale: Locale, home: URL
    ) -> SourceStatusViewModel {
        let (state, text, word): (SourceStatusViewModel.State, String, String) =
            switch health {
            case .running:
                (.running, label, popoverLocalized("running", locale: locale))
            case .reconnecting(let attempt):
                (
                    .reconnecting, popoverLocalized("\(label) reconnecting", locale: locale),
                    popoverLocalized("reconnecting (attempt \(attempt))", locale: locale)
                )
            case .degraded(let problem):
                (
                    .problem, label,
                    popoverLocalized("degraded: \(SourceProblemWording.description(of: problem, locale: locale, home: home))", locale: locale)
                )
            case .failed(let problem):
                (
                    .problem, label,
                    popoverLocalized("failed: \(SourceProblemWording.description(of: problem, locale: locale, home: home))", locale: locale)
                )
            case .finished:
                (.off, label, popoverLocalized("finished", locale: locale))
            case .idle, nil:
                (.off, label, popoverLocalized("off", locale: locale))
            }
        return SourceStatusViewModel(
            source: source, state: state, text: text, accessibilityLabel: popoverLocalized("\(name): \(word)", locale: locale))
    }
}
