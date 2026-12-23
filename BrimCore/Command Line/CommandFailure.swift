/// Why a command couldn't finish.
public enum CommandFailure: Error, Sendable, Hashable {
    /// `topic` is the command whose help would say what it takes.
    case usage(BrimCommand.UsageError, topic: BrimCommand.Topic?)
    case noSimulatorBooted
    case severalSimulatorsBooted([String])
    case simulatorNotBooted(String)
    case ambiguousSimulator(String)
    /// `simulator` names it as shown, and `reason` is what `simctl` said.
    case notLaunched(bundleID: String, simulator: String, reason: String)
    case macAppNotFound(bundleID: String)
    /// `--device` given for a Mac app.
    case macAppOnSimulator(path: String)
    case notLaunchedOnMac(bundleID: String, reason: String)
    case macAppWouldNotQuit(bundleID: String, pid: Int)
    case macAppQuitAtLaunch(bundleID: String)
    case timedOut(seconds: Int, finished: Int, expected: Int?)
    case appQuit(finished: Int, expected: Int?)
    /// A source stopped before the run was over.
    case interrupted
    case unreadableFile(path: String)
    case notARun(path: String)
    case newerRun(path: String)
}
