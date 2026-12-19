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

    static func waiting(for bundleID: String, requests: Int?, on device: SimulatorDevice, locale: Locale) -> String {
        let simulator = simulator(device, locale: locale)
        guard let requests else {
            return commandLocalized("Waiting for \(bundleID) on \(simulator) to make requests, then go quiet…", locale: locale)
        }
        return commandLocalized("Waiting for \(requests) requests from \(bundleID) on \(simulator)…", locale: locale)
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
        case AppInstaller.Failure.notAnApp(let path): commandLocalized("There's no app at \(path).", locale: locale)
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
