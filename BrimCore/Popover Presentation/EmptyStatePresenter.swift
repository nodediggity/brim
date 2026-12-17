import Foundation

/// Words the live screen's cards when no session is shown.
public enum EmptyStatePresenter {
    public static func map(host: HostModel, simulators: [SimulatorDevice], sourcesOff: Bool = false, locale: Locale) -> [EmptyStateCard] {
        let booted = simulators.filter(\.isBooted).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        var cards: [EmptyStateCard] = []
        if case .unavailable(let reason) = host.availability {
            cards.append(.modelUnavailable(modelUnavailable(reason, locale: locale)))
        }
        if let mismatched = booted.first(where: { isMismatched($0, host: host) }) {
            cards.append(.versionMismatch(versionMismatch(mismatched, host: host, locale: locale)))
        }
        cards.append(
            sourcesOff
                ? .sourcesOff(sourcesOffCard(locale: locale))
                : booted.isEmpty
                    ? .nothingToWatch(nothingToWatch(locale: locale))
                    : .listening(listening(on: booted, locale: locale)))
        return cards
    }

    private static func isMismatched(_ device: SimulatorDevice, host: HostModel) -> Bool {
        RuntimeNote.notes(for: device.runtime, hostMajor: host.majorVersion).contains {
            if case .hostMismatch = $0 { true } else { false }
        }
    }

    private static func modelUnavailable(_ reason: HostModel.UnavailableReason, locale: Locale) -> ModelUnavailableViewModel {
        let (title, detail) =
            switch reason {
            case .modelNotReady:
                (
                    popoverLocalized("Apple Intelligence is still downloading", locale: locale),
                    popoverLocalized("The on-device model isn't ready on this Mac, so the Simulator can't use it yet.", locale: locale)
                )
            case .appleIntelligenceNotEnabled:
                (
                    popoverLocalized("Apple Intelligence is off", locale: locale),
                    popoverLocalized("Turn it on in System Settings: the Simulator uses this Mac's model.", locale: locale)
                )
            case .deviceNotEligible:
                (
                    popoverLocalized("This Mac can't run Apple Intelligence", locale: locale),
                    popoverLocalized("The Simulator uses this Mac's model, so model requests will fail here.", locale: locale)
                )
            case .other:
                (
                    popoverLocalized("The on-device model is unavailable", locale: locale),
                    popoverLocalized("The Simulator uses this Mac's model, so model requests will fail until it's available.", locale: locale)
                )
            }
        return ModelUnavailableViewModel(
            title: title, detail: detail, settingsLinkTitle: popoverLocalized("Open Apple Intelligence & Siri Settings", locale: locale))
    }

    private static func versionMismatch(_ device: SimulatorDevice, host: HostModel, locale: Locale) -> VersionMismatchViewModel {
        VersionMismatchViewModel(
            title: popoverLocalized("The Simulator may not reach the model", locale: locale),
            subtitle: popoverLocalized("Mac and simulator major versions should match.", locale: locale),
            hostCaption: popoverLocalized("This Mac", locale: locale),
            hostValue: popoverLocalized("macOS \(host.majorVersion).\(host.minorVersion)", locale: locale),
            simulatorCaption: device.name,
            simulatorValue: device.runtime.description,
            mismatchAccessibilityLabel: popoverLocalized("doesn't match", locale: locale),
            advice: popoverLocalized(
                "Install an iOS \(host.majorVersion) simulator runtime in Xcode, then boot a simulator that uses it.", locale: locale))
    }

    private static func listening(on booted: [SimulatorDevice], locale: Locale) -> ListeningViewModel {
        ListeningViewModel(
            title: booted.count == 1
                ? popoverLocalized("Listening on \(booted[0].name)", locale: locale)
                : popoverLocalized("Listening on \(booted.count) simulators", locale: locale),
            detail: popoverLocalized("Sessions appear as soon as your app calls the model.", locale: locale),
            simulators: booted.map { SessionWording.deviceName($0, locale: locale) })
    }

    private static func sourcesOffCard(locale: Locale) -> SourcesOffViewModel {
        SourcesOffViewModel(
            title: popoverLocalized("Not listening", locale: locale),
            detail: popoverLocalized("The log and the probe are both off. Turn one on in Settings to pick up model sessions.", locale: locale),
            openSettingsTitle: popoverLocalized("Open Sources Settings…", locale: locale))
    }

    private static func nothingToWatch(locale: Locale) -> NothingToWatchViewModel {
        NothingToWatchViewModel(
            title: popoverLocalized("Ready, nothing to watch yet", locale: locale),
            detail: popoverLocalized("Boot a simulator and run your app. Brim picks up model sessions automatically.", locale: locale),
            openSimulatorTitle: popoverLocalized("Open Simulator", locale: locale))
    }
}
