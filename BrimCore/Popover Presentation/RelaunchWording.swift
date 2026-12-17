import Foundation

/// Words why an app can't be relaunched with the probe, and why its relaunch failed.
public enum RelaunchWording {
    public static func unavailable(_ reason: RelaunchUnavailable, locale: Locale) -> String {
        switch reason {
        case .notOnASimulator: popoverLocalized("Only simulator apps can be relaunched with the probe.", locale: locale)
        case .bundleIDUnknown: popoverLocalized("The app's bundle identifier isn't known yet.", locale: locale)
        case .simulatorNotRunning: popoverLocalized("The simulator isn't running.", locale: locale)
        case .probeServerOff: popoverLocalized("The probe server is off (BRIM_PROBE_SERVER=0).", locale: locale)
        case .probeNotBundled: popoverLocalized("The probe isn't bundled with this build of Brim.", locale: locale)
        }
    }

    public static func failure(_ error: any Error, locale: Locale) -> String {
        popoverLocalized("Relaunch failed: \(message(for: error, locale: locale))", locale: locale)
    }

    private static func message(for error: any Error, locale: Locale) -> String {
        switch error {
        case let failure as ProbeLauncher.Failure:
            switch failure {
            case .invalidBundleID(let bundleID): popoverLocalized("\"\(bundleID)\" isn't a valid bundle identifier", locale: locale)
            case .invalidUDID(let udid): popoverLocalized("\"\(udid)\" isn't a simulator UDID", locale: locale)
            case .probeMissing: popoverLocalized("libBrimProbe.dylib isn't in Brim's bundle", locale: locale)
            case .socketPathTooLong(let bytes):
                popoverLocalized("the probe socket path is \(bytes) bytes; Unix sockets allow fewer than 104", locale: locale)
            case .unexpectedOutput(let output): popoverLocalized("unexpected simctl output: \(output)", locale: locale)
            }
        case let exit as ProcessRunner.NonZeroExit:
            exit.endedBySignal
                ? popoverLocalized("\(exit.command.joined(separator: " ")) was ended by signal \(Int(exit.status))", locale: locale)
                : popoverLocalized("\(exit.command.joined(separator: " ")) exited with status \(Int(exit.status))", locale: locale)
        case let timedOut as ProcessRunner.TimedOut:
            popoverLocalized("simctl launch didn't finish within \(Int(timedOut.timeout.components.seconds)) s", locale: locale)
        default:
            error.localizedDescription
        }
    }
}
