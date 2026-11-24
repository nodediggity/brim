import Foundation

/// Words the popover's header from the host model, the sources' health and whether tracking is paused.
public enum PopoverHeaderPresenter {
    public static func map(host: HostModel, sourceHealth: [Event.SourceKind: SourceHealth], isPaused: Bool, locale: Locale) -> PopoverHeaderViewModel {
        var shown = [
            (kind: Event.SourceKind.log, label: localized("Log", table: "Popover", locale: locale), name: localized("Unified log (tier A)", table: "Popover", locale: locale)),
            (.probe, localized("Counter", table: "Popover", locale: locale), localized("Probe (tier C)", table: "Popover", locale: locale)),
        ]
        if sourceHealth[.demo] != nil {
            shown.append((.demo, localized("Demo", table: "Popover", locale: locale), localized("Demo replay", table: "Popover", locale: locale)))
        }
        return PopoverHeaderViewModel(
            hostModel: localized("macOS \(host.majorVersion).\(host.minorVersion) model", table: "Popover", locale: locale),
            hostModelToolTip: localized("Simulator requests run on this Mac's model. \(availability(host.availability, locale: locale))", table: "Popover", locale: locale),
            sources: shown.map { status(label: $0.label, name: $0.name, health: sourceHealth[$0.kind], locale: locale) },
            pauseButton: isPaused
                ? PauseButtonViewModel(
                    symbol: "play.fill",
                    toolTip: localized("Resume tracking", table: "Popover", locale: locale),
                    accessibilityLabel: localized("Resume tracking", table: "Popover", locale: locale))
                : PauseButtonViewModel(
                    symbol: "pause.fill",
                    toolTip: localized("Pause tracking: numbers freeze until you resume", table: "Popover", locale: locale),
                    accessibilityLabel: localized("Pause tracking", table: "Popover", locale: locale)))
    }

    private static func availability(_ availability: HostModel.Availability, locale: Locale) -> String {
        switch availability {
        case .available:
            return localized("Apple Intelligence on", table: "Popover", locale: locale)
        case let .unavailable(reason):
            let wording = switch reason {
            case .modelNotReady: localized("the model is still downloading", table: "Popover", locale: locale)
            case .appleIntelligenceNotEnabled: localized("Apple Intelligence is off", table: "Popover", locale: locale)
            case .deviceNotEligible: localized("this Mac can't run Apple Intelligence", table: "Popover", locale: locale)
            case .other: localized("the model can't be used", table: "Popover", locale: locale)
            }
            return localized("Apple Intelligence unavailable: \(wording)", table: "Popover", locale: locale)
        }
    }

    /// `label` is shown, and `name` is the full name the status gives. No health, or idle, shows the source as off.
    private static func status(label: String, name: String, health: SourceHealth?, locale: Locale) -> SourceStatusViewModel {
        let (mark, tone, text, word): (SourceStatusViewModel.Mark, SourceStatusViewModel.Tone, String, String) = switch health {
        case .running:
            (.dot, .running, label, localized("running", table: "Popover", locale: locale))
        case let .reconnecting(attempt):
            (.reconnecting, .reconnecting, localized("\(label) reconnecting", table: "Popover", locale: locale),
             localized("reconnecting (attempt \(attempt))", table: "Popover", locale: locale))
        case let .degraded(problem):
            (.problem, .problem, label, localized("degraded: \(problem.description(locale: locale))", table: "Popover", locale: locale))
        case let .failed(problem):
            (.problem, .problem, label, localized("failed: \(problem.description(locale: locale))", table: "Popover", locale: locale))
        case .finished:
            (.ring, .off, label, localized("finished", table: "Popover", locale: locale))
        case .idle, nil:
            (.ring, .off, label, localized("off", table: "Popover", locale: locale))
        }
        return SourceStatusViewModel(mark: mark, tone: tone, text: text, accessibilityLabel: localized("\(name): \(word)", table: "Popover", locale: locale))
    }
}
