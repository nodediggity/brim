import Foundation

/// `value` from the command's string catalog, with its arguments formatted for `locale`.
func commandLocalized(_ value: String.LocalizationValue, locale: Locale) -> String {
    localized(value, table: "CommandLine", locale: locale)
}

/// Words the command's help, its progress and why it couldn't finish.
enum CommandWording {
    /// What `topic` takes, or the menu of commands.
    static func help(for topic: BrimCommand.Topic?, locale: Locale) -> String {
        switch topic {
        case .run: commandLocalized("help run", locale: locale)
        case .watch: commandLocalized("help watch", locale: locale)
        case .compare: commandLocalized("help compare", locale: locale)
        case nil: commandLocalized("help", locale: locale)
        }
    }

    /// `place` is the simulator as named, or this Mac.
    static func waiting(for bundleID: String, requests: Int?, on place: String, locale: Locale) -> String {
        guard let requests else {
            return commandLocalized("Waiting for \(bundleID) on \(place) to make requests, then go quiet…", locale: locale)
        }
        return commandLocalized("Waiting for \(requests) requests from \(bundleID) on \(place)…", locale: locale)
    }

    static func thisMac(locale: Locale) -> String {
        commandLocalized("This Mac", locale: locale)
    }

    static func probeNotLoaded(into app: String, locale: Locale) -> String {
        prefixed(
            commandLocalized(
                "The probe didn't load into \(app), so only the log was heard. If the app uses the hardened runtime, add com.apple.security.cs.disable-library-validation to its Debug entitlements.",
                locale: locale), locale: locale)
    }

    static func simulator(_ device: SimulatorDevice, locale: Locale) -> String {
        commandLocalized("\(device.name) (\(device.runtime.description))", locale: locale)
    }

    static func problem(_ problem: SourceHealth.Problem, locale: Locale) -> String {
        prefixed(SourceProblemWording.description(of: problem, locale: locale, home: .homeDirectory), locale: locale)
    }

    static func failure(_ error: any Error, locale: Locale) -> String {
        prefixed(message(for: error, locale: locale), locale: locale)
    }

    private static func prefixed(_ message: String, locale: Locale) -> String {
        commandLocalized("brim: \(message)", locale: locale)
    }

    private static func message(for error: any Error, locale: Locale) -> String {
        switch error {
        case let failure as CommandFailure: message(for: failure, locale: locale)
        case let problem as SourceHealth.Problem: SourceProblemWording.description(of: problem, locale: locale, home: .homeDirectory)
        case AppInstaller.Failure.notAnApp(let path), BuiltApp.Failure.notAnApp(let path):
            commandLocalized("There's no app at \(path).", locale: locale)
        case BuiltApp.Failure.unsupportedPlatform(let path, let platforms):
            commandLocalized(
                "\(path) is built for \(platforms.joined(separator: ", ")). Brim runs apps built for a simulator or for the Mac.", locale: locale)
        case MacApp.Failure.notDebuggable(let path):
            commandLocalized("\(path) can't be debugged, so the probe can't load into it. Use a Debug build.", locale: locale)
        case let failure as MacSocketPath.Failure: message(for: failure, locale: locale)
        case MacAppLauncher.Failure.probeMissing: commandLocalized("Brim's probe for macOS is missing. Reinstall Brim.", locale: locale)
        case MacAppLauncher.Failure.socketPathTooLong(let bytes):
            commandLocalized("The socket's path is \(bytes) bytes, longer than a socket allows.", locale: locale)
        // `simctl` says more than its status does, such as that the app isn't installed.
        case let exit as ProcessRunner.NonZeroExit where !exit.standardError.isEmpty:
            exit.standardError.trimmingCharacters(in: .whitespacesAndNewlines)
        default: RelaunchWording.message(for: error, locale: locale)
        }
    }

    private static func message(for failure: CommandFailure, locale: Locale) -> String {
        switch failure {
        case .usage(let error, let topic):
            [message(for: error, locale: locale), commandLocalized("Try \(helpCommand(for: topic)).", locale: locale)].joined(separator: " ")
        case .noSimulatorBooted: commandLocalized("No simulator is booted.", locale: locale)
        case .severalSimulatorsBooted(let names):
            commandLocalized("Several simulators are booted: \(names.joined(separator: ", ")). Choose one with --device.", locale: locale)
        case .simulatorNotBooted(let name): commandLocalized("No booted simulator is called \(name).", locale: locale)
        case .ambiguousSimulator(let name):
            commandLocalized("More than one booted simulator is called \(name). Give its UDID instead.", locale: locale)
        case .notLaunched(let bundleID, let simulator, let reason):
            [commandLocalized("Couldn't launch \(bundleID) on \(simulator). Is it installed?", locale: locale), reason]
                .filter { !$0.isEmpty }.joined(separator: "\n")
        case .macAppNotFound(let bundleID):
            commandLocalized("There's no Mac app \(bundleID). Give the path of the built app instead.", locale: locale)
        case .macAppOnSimulator(let path):
            commandLocalized("\(path) is a Mac app, so it doesn't run on a simulator. Leave out --device.", locale: locale)
        case .notLaunchedOnMac(let bundleID, let reason):
            [commandLocalized("Couldn't launch \(bundleID).", locale: locale), reason].filter { !$0.isEmpty }.joined(separator: "\n")
        case .macAppQuitAtLaunch(let bundleID):
            commandLocalized("\(bundleID) quit as it opened. Run it from Xcode to see why.", locale: locale)
        case .macAppWouldNotQuit(let bundleID, let pid):
            commandLocalized("A copy of \(bundleID) that was running (pid \(pid)) wouldn't quit, even when forced.", locale: locale)
        case .timedOut(let seconds, let finished, let expected):
            commandLocalized("Timed out after \(seconds) s: \(finishedRequests(finished, of: expected, locale: locale)).", locale: locale)
        case .appQuit(let finished, let expected):
            commandLocalized("The app quit: \(finishedRequests(finished, of: expected, locale: locale)).", locale: locale)
        case .interrupted: commandLocalized("Listening stopped before the run was over.", locale: locale)
        case .unreadableFile(let path): commandLocalized("Can't read \(path).", locale: locale)
        case .notARun(let path): commandLocalized("\(path) isn't a saved run. Make one with brim run --json.", locale: locale)
        case .newerRun(let path): commandLocalized("\(path) was saved by a newer version of Brim.", locale: locale)
        }
    }

    private static func message(for failure: MacSocketPath.Failure, locale: Locale) -> String {
        switch failure {
        case .invalidBundleID(let bundleID): commandLocalized("\(bundleID) isn't a bundle identifier.", locale: locale)
        case .noContainer(let bundleID):
            commandLocalized(
                "\(bundleID) is sandboxed and hasn't been run yet, so it has no container for Brim's socket. Run it once, then try again.",
                locale: locale)
        case .tooLong(let path): commandLocalized("The socket's path in the app's container is too long: \(path).", locale: locale)
        }
    }

    private static func helpCommand(for topic: BrimCommand.Topic?) -> String {
        ["brim", topic?.rawValue, "--help"].compactMap(\.self).joined(separator: " ")
    }

    private static func finishedRequests(_ finished: Int, of expected: Int?, locale: Locale) -> String {
        guard let expected else {
            return finished == 0
                ? commandLocalized("no request finished", locale: locale) : commandLocalized("\(finished) requests finished", locale: locale)
        }
        return commandLocalized("\(finished) of \(expected) requests finished", locale: locale)
    }

    private static func message(for error: BrimCommand.UsageError, locale: Locale) -> String {
        switch error {
        case .unknownCommand(let name): commandLocalized("There's no command \(name).", locale: locale)
        case .unknownOption(let name): commandLocalized("There's no option \(name) here.", locale: locale)
        case .missingValue(let option): commandLocalized("\(option) needs a value.", locale: locale)
        case .invalidValue("--max-context", let value):
            commandLocalized("--max-context takes a number of tokens or a percentage up to 100%, not \(value).", locale: locale)
        case .invalidValue(let option, let value): commandLocalized("\(option) takes a whole number above 0, not \(value).", locale: locale)
        case .missingApp: commandLocalized("Give the app's bundle identifier, or the path of a built app.", locale: locale)
        case .missingRuns: commandLocalized("Give two saved runs: before, then after.", locale: locale)
        case .unexpectedArgument(let argument): commandLocalized("Didn't expect \(argument). An app's own arguments go after --.", locale: locale)
        case .notTogether(let option, let other): commandLocalized("\(option) doesn't work with \(other) here.", locale: locale)
        }
    }
}
