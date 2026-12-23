import Foundation

/// What the `brim` command does for its arguments. Everything outside it, the simulator and the model included, is
/// reached through its `Dependencies`.
public struct CommandLineTool: Sendable {
    public enum ExitCode: Int32, Sendable {
        case passed = 0
        /// The app ran and the run didn't pass.
        case didNotPass = 1
        case couldNotFinish = 2
    }

    /// Which sources a command listens to.
    public enum Listening: Sendable, Hashable {
        /// `socketPath` is where the probe reaches the command, the command's own when absent.
        case logAndProbe(socketPath: String?)
        case log
    }

    public struct Launch: Sendable, Hashable {
        public var bundleID: String
        public var udid: String
        public var arguments: [String]
        public var captureText: Bool

        public init(bundleID: String, udid: String, arguments: [String], captureText: Bool) {
            self.bundleID = bundleID
            self.udid = udid
            self.arguments = arguments
            self.captureText = captureText
        }
    }

    public struct MacLaunch: Sendable, Hashable {
        public var app: MacApp
        public var socketPath: String
        public var arguments: [String]
        public var captureText: Bool

        public init(app: MacApp, socketPath: String, arguments: [String], captureText: Bool) {
            self.app = app
            self.socketPath = socketPath
            self.arguments = arguments
            self.captureText = captureText
        }
    }

    public struct Dependencies: Sendable {
        public var simulators: @Sendable () async throws -> [SimulatorDevice]
        public var folderExists: @Sendable (_ path: String) -> Bool
        /// Gives the installed app's bundle identifier.
        public var install: @Sendable (_ app: String, _ udid: String) async throws -> String
        public var listen: @Sendable (Listening) async throws -> AsyncStream<CommandInput>
        /// Gives the app's process id.
        public var launch: @Sendable (Launch) async throws -> Int32
        /// The path of the Mac app Launch Services knows by this bundle identifier.
        public var findMacApp: @Sendable (_ bundleID: String) -> String?
        /// The property list of an app's entitlements, as `codesign` prints it.
        public var entitlements: @Sendable (_ appPath: String) async throws -> Data
        public var macSocketPath: @Sendable (MacApp) throws -> String
        /// Gives the app's process id.
        public var launchMac: @Sendable (MacLaunch) async throws -> Int32
        public var isRunning: @Sendable (_ pid: Int32) -> Bool
        public var readFile: @Sendable (_ path: String) throws -> Data
        public var print: @Sendable (String) -> Void
        public var printError: @Sendable (String) -> Void
        public var now: @Sendable () -> Date

        public init(
            simulators: @escaping @Sendable () async throws -> [SimulatorDevice], folderExists: @escaping @Sendable (String) -> Bool,
            install: @escaping @Sendable (String, String) async throws -> String,
            listen: @escaping @Sendable (Listening) async throws -> AsyncStream<CommandInput>,
            launch: @escaping @Sendable (Launch) async throws -> Int32, findMacApp: @escaping @Sendable (String) -> String?,
            entitlements: @escaping @Sendable (String) async throws -> Data, macSocketPath: @escaping @Sendable (MacApp) throws -> String,
            launchMac: @escaping @Sendable (MacLaunch) async throws -> Int32, isRunning: @escaping @Sendable (Int32) -> Bool,
            readFile: @escaping @Sendable (String) throws -> Data, print: @escaping @Sendable (String) -> Void,
            printError: @escaping @Sendable (String) -> Void, now: @escaping @Sendable () -> Date
        ) {
            self.simulators = simulators
            self.folderExists = folderExists
            self.install = install
            self.listen = listen
            self.launch = launch
            self.findMacApp = findMacApp
            self.entitlements = entitlements
            self.macSocketPath = macSocketPath
            self.launchMac = launchMac
            self.isRunning = isRunning
            self.readFile = readFile
            self.print = print
            self.printError = printError
            self.now = now
        }
    }

    private let dependencies: Dependencies
    private let version: String
    private let locale: Locale
    private let timeZone: TimeZone

    public init(dependencies: Dependencies, version: String, locale: Locale, timeZone: TimeZone) {
        self.dependencies = dependencies
        self.version = version
        self.locale = locale
        self.timeZone = timeZone
    }

    public func run(arguments: [String]) async -> ExitCode {
        do {
            switch try command(arguments) {
            case .help(let topic):
                dependencies.print(CommandWording.help(for: topic, locale: locale))
                return .passed
            case .version:
                dependencies.print(version)
                return .passed
            case .run(let options): return try await run(options)
            case .watch(let options): return try await watch(options)
            case .compare(let options): return try compare(options)
            }
        } catch {
            dependencies.printError(CommandWording.failure(error, locale: locale))
            return .couldNotFinish
        }
    }

    private func command(_ arguments: [String]) throws(CommandFailure) -> BrimCommand {
        do {
            return try BrimCommand(arguments: arguments)
        } catch {
            throw .usage(error, topic: arguments.first.flatMap(BrimCommand.Topic.init))
        }
    }
}

extension CommandLineTool {
    private func run(_ options: BrimCommand.RunOptions) async throws -> ExitCode {
        // A bundle identifier may end in `.app` too, so only a path, or a folder that's there, is a built app.
        let isPath = options.app.contains("/") || dependencies.folderExists(options.app)
        let built = isPath ? try BuiltApp.read(at: options.app) { try? dependencies.readFile($0) } : nil
        if built?.platform == .mac || options.mac {
            guard options.device == nil else { throw CommandFailure.macAppOnSimulator(path: options.app) }
            return try await runOnMac(built, options)
        }
        let device = try SimulatorChoice.choose(options.device, from: try await dependencies.simulators())
        let bundleID = isPath ? try await dependencies.install(options.app, device.udid) : options.app
        // Listening first, so nothing the app does as it starts is missed.
        let inputs = try await dependencies.listen(.logAndProbe(socketPath: nil))
        let pid = try await launch(
            Launch(bundleID: bundleID, udid: device.udid, arguments: options.appArguments, captureText: options.includeText), on: device)
        let simulator = CommandWording.simulator(device, locale: locale)
        dependencies.printError(CommandWording.waiting(for: bundleID, requests: options.requests, on: simulator, locale: locale))
        let (report, _) = try await report(of: pid, from: inputs, options: options, device: device)
        return try finish(report, bundleID: bundleID, options: options)
    }

    /// `built` is the app read from its path, else it's found by its bundle identifier.
    private func runOnMac(_ built: BuiltApp?, _ options: BrimCommand.RunOptions) async throws -> ExitCode {
        let bundleID = built?.bundleID ?? options.app
        guard let path = built?.path ?? dependencies.findMacApp(bundleID) else { throw CommandFailure.macAppNotFound(bundleID: bundleID) }
        let app = try MacApp.checked(path: path, bundleID: bundleID, entitlements: try await dependencies.entitlements(path))
        let socketPath = try dependencies.macSocketPath(app)
        let inputs = try await dependencies.listen(.logAndProbe(socketPath: socketPath))
        let pid = try await launchOnMac(
            MacLaunch(app: app, socketPath: socketPath, arguments: options.appArguments, captureText: options.includeText))
        let thisMac = CommandWording.thisMac(locale: locale)
        dependencies.printError(CommandWording.waiting(for: bundleID, requests: options.requests, on: thisMac, locale: locale))
        let (report, heardProbe) = try await report(of: pid, from: inputs, options: options, device: nil)
        // A probe signed by another team is turned away without a word, so its silence is the only sign.
        if !heardProbe, !report.sessions.isEmpty {
            let name = report.sessions.lazy.compactMap(\.appName).first ?? bundleID
            dependencies.printError(CommandWording.probeNotLoaded(into: name, locale: locale))
        }
        return try finish(report, bundleID: bundleID, options: options)
    }

    private func launchOnMac(_ launch: MacLaunch) async throws -> Int32 {
        do {
            return try await dependencies.launchMac(launch)
        } catch MacAppLauncher.Failure.stillRunning(let pid) {
            throw CommandFailure.macAppWouldNotQuit(bundleID: launch.app.bundleID, pid: Int(pid))
        } catch MacAppLauncher.Failure.quitAtLaunch {
            throw CommandFailure.macAppQuitAtLaunch(bundleID: launch.app.bundleID)
        } catch let failure as MacAppLauncher.Failure {
            throw failure
        } catch {
            throw CommandFailure.notLaunchedOnMac(bundleID: launch.app.bundleID, reason: error.localizedDescription)
        }
    }

    private func finish(_ report: RunReport, bundleID: String, options: BrimCommand.RunOptions) throws -> ExitCode {
        if options.json {
            dependencies.print(String(decoding: try RunReportFile.encoded(report, exportedAt: dependencies.now()), as: UTF8.self).trimmingNewline)
        } else {
            dependencies.print(RunReportPresenter.text(of: report, bundleID: bundleID, includeText: options.includeText, locale: locale))
        }
        return report.verdict == .passed ? .passed : .didNotPass
    }

    private func launch(_ launch: Launch, on device: SimulatorDevice) async throws -> Int32 {
        do {
            return try await dependencies.launch(launch)
        } catch let exit as ProcessRunner.NonZeroExit {
            throw CommandFailure.notLaunched(
                bundleID: launch.bundleID, simulator: CommandWording.simulator(device, locale: locale),
                reason: exit.standardError.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }

    /// `device` is the simulator, absent for the Mac; `heardProbe` is whether the app's probe said anything.
    private func report(
        of pid: Int32, from inputs: AsyncStream<CommandInput>, options: BrimCommand.RunOptions, device: SimulatorDevice?
    ) async throws -> (RunReport, heardProbe: Bool) {
        var progress = RunProgress(pid: Int(pid), expectedRequests: options.requests, captureText: options.includeText)
        var time = Duration.zero
        var reportedProbe: SourceHealth.Problem?
        var heardProbe = false
        for await input in inputs {
            switch input {
            case .event(let event):
                progress.apply(event, at: time)
                heardProbe = heardProbe || (event.origin.pid == Int(pid) && event.source == .probe)
                if event.origin.pid == Int(pid), let problem = event.probeProblem, problem != reportedProbe {
                    reportedProbe = problem
                    dependencies.printError(CommandWording.problem(problem, locale: locale))
                }
            case .time(let now):
                time = now
                if let ending = progress.ending(at: time, appIsRunning: dependencies.isRunning(pid)) {
                    let finished = progress.finishedRequests
                    guard ending != .appQuit || finished >= options.requests ?? 1 else {
                        throw CommandFailure.appQuit(finished: finished, expected: options.requests)
                    }
                    return (RunReport(progress: progress, ending: ending, limit: options.maxContext, device: device), heardProbe)
                }
                guard time < .seconds(options.timeout) else {
                    throw CommandFailure.timedOut(seconds: options.timeout, finished: progress.finishedRequests, expected: options.requests)
                }
            }
        }
        throw CommandFailure.interrupted
    }
}

extension CommandLineTool {
    private func watch(_ options: BrimCommand.WatchOptions) async throws -> ExitCode {
        let policy = StoragePolicy(captureText: false)
        var sessions = SessionAggregator()
        var log = WatchLog(limit: options.maxContext, locale: locale, timeZone: timeZone)
        // Looked up once each, whether or not it's found.
        var simulators: [String: String?] = [:]
        for await case .event(let event) in try await dependencies.listen(.log) {
            guard options.app == nil || event.origin.bundleID == options.app, let event = policy.storable(event) else { continue }
            if options.json {
                dependencies.print(String(decoding: try EventEncoder.encode(event), as: UTF8.self))
                continue
            }
            guard let key = sessions.apply(event), let session = sessions.session(key) else { continue }
            if let udid = event.origin.udid, simulators[udid] == nil {
                simulators[udid] = .some(await simulatorName(udid))
            }
            let device = event.origin.udid.map { simulators[$0] ?? nil } ?? CommandWording.thisMac(locale: locale)
            for line in log.lines(for: event, in: session, device: device) { dependencies.print(line) }
        }
        return .passed
    }

    private func simulatorName(_ udid: String) async -> String? {
        let device = try? await dependencies.simulators().first { $0.udid == udid }
        return device.map { CommandWording.simulator($0, locale: locale) }
    }

    private func compare(_ options: BrimCommand.CompareOptions) throws -> ExitCode {
        let (before, after) = (try sessions(in: options.before), try sessions(in: options.after))
        if options.json {
            dependencies.print(String(decoding: try RunComparisonFile.encoded(before: before, after: after), as: UTF8.self).trimmingNewline)
        } else {
            dependencies.print(RunComparisonPresenter.text(before: before, after: after, locale: locale))
        }
        return .passed
    }

    private func sessions(in path: String) throws(CommandFailure) -> [Session] {
        guard let data = try? dependencies.readFile(path) else { throw .unreadableFile(path: path) }
        do {
            let sessions = try RunReportFile.sessions(in: data)
            guard !sessions.isEmpty else { throw RunReportFile.Unreadable.notARun }
            return sessions
        } catch RunReportFile.Unreadable.newerVersion {
            throw .newerRun(path: path)
        } catch {
            throw .notARun(path: path)
        }
    }
}

extension String {
    /// Printing adds a line's end, so the JSON's own goes.
    fileprivate var trimmingNewline: String {
        hasSuffix("\n") ? String(dropLast()) : self
    }
}

extension Event {
    /// What the app's probe says is wrong with itself.
    fileprivate var probeProblem: SourceHealth.Problem? {
        guard case .probeStatus(let status) = payload else { return nil }
        let app = origin.process ?? origin.bundleID
        return switch status.state {
        case .degraded: .probeDegraded(app: app, detail: status.detail)
        case .disabled: .probeOff(app: app, detail: status.detail)
        case .loaded, .hooked: nil
        }
    }
}
