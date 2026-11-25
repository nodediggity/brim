import Foundation

/// Words the cards the live screen shows when no session is shown: problems first, then what Brim is watching.
public enum EmptyStatePresenter {
    public static func map(host: HostModel, simulators: [SimulatorDevice], locale: Locale) -> [EmptyStateCard] {
        let booted = simulators.filter(\.isBooted).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        var cards: [EmptyStateCard] = []
        if case let .unavailable(reason) = host.availability {
            cards.append(.modelUnavailable(modelUnavailable(reason, locale: locale)))
        }
        if let mismatched = booted.first(where: { isMismatched($0, host: host) }) {
            cards.append(.versionMismatch(versionMismatch(mismatched, host: host, locale: locale)))
        }
        cards.append(booted.isEmpty ? .nothingToWatch(nothingToWatch(locale: locale)) : .listening(listening(on: booted, locale: locale)))
        return cards
    }

    private static func isMismatched(_ device: SimulatorDevice, host: HostModel) -> Bool {
        RuntimeNote.notes(for: device.runtime, hostMajor: host.majorVersion).contains {
            if case .hostMismatch = $0 { true } else { false }
        }
    }

    private static func modelUnavailable(_ reason: HostModel.UnavailableReason, locale: Locale) -> ModelUnavailableViewModel {
        let (title, detail) = switch reason {
        case .modelNotReady: (
            localized("Apple Intelligence is still downloading", table: "Popover", locale: locale),
            localized("The on-device model isn't ready on this Mac, so the Simulator can't use it yet.", table: "Popover", locale: locale))
        case .appleIntelligenceNotEnabled: (
            localized("Apple Intelligence is off", table: "Popover", locale: locale),
            localized("Turn it on in System Settings: the Simulator uses this Mac's model.", table: "Popover", locale: locale))
        case .deviceNotEligible: (
            localized("This Mac can't run Apple Intelligence", table: "Popover", locale: locale),
            localized("The Simulator uses this Mac's model, so model requests will fail here.", table: "Popover", locale: locale))
        case .other: (
            localized("The on-device model is unavailable", table: "Popover", locale: locale),
            localized("The Simulator uses this Mac's model, so model requests will fail until it's available.", table: "Popover", locale: locale))
        }
        return ModelUnavailableViewModel(
            title: title, detail: detail, settingsLinkTitle: localized("Open Apple Intelligence & Siri Settings", table: "Popover", locale: locale))
    }

    private static func versionMismatch(_ device: SimulatorDevice, host: HostModel, locale: Locale) -> VersionMismatchViewModel {
        VersionMismatchViewModel(
            title: localized("The Simulator may not reach the model", table: "Popover", locale: locale),
            subtitle: localized("Mac and simulator major versions should match.", table: "Popover", locale: locale),
            hostCaption: localized("This Mac", table: "Popover", locale: locale),
            hostValue: localized("macOS \(host.majorVersion).\(host.minorVersion)", table: "Popover", locale: locale),
            simulatorCaption: device.name,
            simulatorValue: device.runtime.description,
            mismatchAccessibilityLabel: localized("doesn't match", table: "Popover", locale: locale),
            advice: localized("Install an iOS \(host.majorVersion) simulator runtime in Xcode, then boot a simulator that uses it.", table: "Popover", locale: locale))
    }

    private static func listening(on booted: [SimulatorDevice], locale: Locale) -> ListeningViewModel {
        ListeningViewModel(
            title: booted.count == 1
                ? localized("Listening on \(booted[0].name)", table: "Popover", locale: locale)
                : localized("Listening on \(booted.count) simulators", table: "Popover", locale: locale),
            detail: localized("Sessions appear as soon as your app calls the model.", table: "Popover", locale: locale),
            simulators: booted.map { localized("\($0.name) · \($0.runtime.description)", table: "Popover", locale: locale) })
    }

    private static func nothingToWatch(locale: Locale) -> NothingToWatchViewModel {
        NothingToWatchViewModel(
            title: localized("Ready, nothing to watch yet", table: "Popover", locale: locale),
            detail: localized("Boot a simulator and run your app. Brim picks up model sessions automatically.", table: "Popover", locale: locale),
            openSimulatorTitle: localized("Open Simulator", table: "Popover", locale: locale),
            demoHint: localized("Or start the demo from Debug below.", table: "Popover", locale: locale))
    }
}
