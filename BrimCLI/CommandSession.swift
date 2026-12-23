import AppKit
import BrimCore
import Foundation
import FoundationModels
import Synchronization

/// What one use of the command opens, the log streams, the probe's socket and its folder, and closes as it ends.
final class CommandSession: Sendable {
    private struct Opened {
        var log: LogStreamSource?
        var server: ProbeServer?
    }

    private let runner = ProcessRunner()
    private let opened = Mutex(Opened())
    /// Its own, so the command can run beside the app, which listens on another. Short, as a socket's path has to be.
    private let socketFolder = URL(fileURLWithPath: "/tmp/brim-\(getuid())-\(getpid())", isDirectory: true)

    private var socketPath: String { socketFolder.appending(path: "probe.sock").path }

    static var version: String {
        appBundle?.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "development"
    }

    func dependencies() -> CommandLineTool.Dependencies {
        let runner = runner
        let run: ProbeLauncher.Run = { try await runner.output($0, $1, environment: $2, timeout: $3) }
        let installer = AppInstaller(run: run)
        let launcher = ProbeLauncher(probePath: Self.probePath, socketPath: socketPath, run: run)
        let macLauncher = MacAppLauncher(probePath: Self.macProbePath, system: Self.mac)
        return .init(
            simulators: simulators,
            folderExists: { path in
                var isFolder: ObjCBool = false
                return FileManager.default.fileExists(atPath: path, isDirectory: &isFolder) && isFolder.boolValue
            },
            install: { try await installer.install(app: $0, udid: $1) },
            listen: { [self] in try await listen(to: $0) },
            launch: { try await launcher.relaunch(bundleID: $0.bundleID, udid: $0.udid, captureText: $0.captureText, arguments: $0.arguments) },
            findMacApp: { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0)?.path },
            entitlements: { try await run("/usr/bin/codesign", ["-d", "--entitlements", "-", "--xml", $0], [:], .seconds(10)) },
            macSocketPath: { [socketPath] app in
                try MacSocketPath.path(
                    for: app, home: FileManager.default.homeDirectoryForCurrentUser.path, commandSocket: socketPath, processID: getpid(),
                    folderExists: { FileManager.default.fileExists(atPath: $0) })
            },
            launchMac: { try await macLauncher.relaunch($0.app, socketPath: $0.socketPath, captureText: $0.captureText, arguments: $0.arguments) },
            // A simulator's processes are the Mac's own. `kill` takes 0 and -1 for groups of processes.
            isRunning: { $0 > 0 && (kill($0, 0) == 0 || errno == EPERM) },
            readFile: { try Data(contentsOf: URL(fileURLWithPath: $0)) },
            print: { print($0) },
            printError: { FileHandle.standardError.write(Data("\($0)\n".utf8)) },
            now: { Date() })
    }

    /// Ends the command as Ctrl-C would, once what it opened is closed. The sources work for as long as they're kept.
    func endingOnSignals() -> [any DispatchSourceSignal] {
        [SIGINT, SIGTERM, SIGHUP].map { number in
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .global())
            source.setEventHandler { [self] in
                closeNow()
                exit(128 + number)
            }
            source.activate()
            return source
        }
    }

    func end() async {
        await opened.withLock { $0.log }?.stop()
        closeNow()
    }

    private func closeNow() {
        opened.withLock { $0.server }?.stopNow()
        runner.terminateAll()
        try? FileManager.default.removeItem(at: socketFolder)
    }

    private func listen(to listening: CommandLineTool.Listening) async throws -> AsyncStream<CommandInput> {
        let log = makeLog()
        var events = [log.events]
        opened.withLock { $0.log = log }
        await log.start()
        handHostContextSize(to: log)
        if case .logAndProbe(let socket) = listening {
            let server = ProbeServer(path: socket ?? socketPath)
            events.append(server.events)
            opened.withLock { $0.server = server }
            await server.start()
            if case .failed(let problem) = await server.health { throw problem }
            handHostContextSize(to: server)
        }
        return CommandInput.merging(events: events, times: Self.times())
    }

    private var simulators: @Sendable () async throws -> [SimulatorDevice] {
        let runner = runner
        return SimulatorMonitor.automatic { try await runner.output($0, $1, timeout: .seconds(10)) }
    }

    private func makeLog() -> LogStreamSource {
        let (runner, resolver, monitor) = (runner, BundleIdentifierResolver(), SimulatorMonitor(list: simulators))
        return LogStreamSource(
            deviceUpdates: { monitor.updates() },
            lines: { runner.lines(CoreSimulator.simctl, LogStreamCommand.arguments(udid: $0, predicate: $1)) },
            macLines: { runner.lines(LogStreamCommand.mac, LogStreamCommand.macArguments(predicate: $0)) },
            bundleIdentifier: { resolver.bundleIdentifier(forExecutable: $0) })
    }

    /// Without holding up the source, as reading the size can take seconds.
    private func handHostContextSize(to source: some HostContextSizeReceiving) {
        Task.detached {
            let reader = HostContextSizeReader(
                isAvailable: { SystemLanguageModel.default.isAvailable }, size: { SystemLanguageModel.default.contextSize },
                wait: { try? await Task.sleep(for: .milliseconds(500)) })
            if let size = await reader.read() { await source.setHostContextSize(size) }
        }
    }

    /// The time since it was called, five times a second.
    private static func times() -> AsyncStream<Duration> {
        let start = ContinuousClock.now
        return AsyncStream {
            try? await Task.sleep(for: .milliseconds(200))
            return Task.isCancelled ? nil : ContinuousClock.now - start
        }
    }

    /// Brim.app, which the command ships in, as `Contents/Helpers/brim`.
    private static var appBundle: Bundle? {
        guard let command = Bundle.main.executableURL?.resolvingSymlinksInPath() else { return nil }
        let app = command.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        return app.pathExtension == "app" ? Bundle(url: app) : nil
    }

    private static var probePath: String? {
        appBundle?.path(forResource: "libBrimProbe", ofType: "dylib", inDirectory: "Probe")
    }

    private static var macProbePath: String? {
        appBundle?.path(forResource: "libBrimProbe", ofType: "dylib", inDirectory: "Probe/macOS")
    }

    /// Running apps through Launch Services, as the Dock and Finder do.
    private static let mac = MacAppLauncher.System(
        running: { NSRunningApplication.runningApplications(withBundleIdentifier: $0).map(\.processIdentifier) },
        quit: { _ = NSRunningApplication(processIdentifier: $0)?.terminate() },
        forceQuit: { _ = NSRunningApplication(processIdentifier: $0)?.forceTerminate() },
        isRunning: { $0 > 0 && (kill($0, 0) == 0 || errno == EPERM) },
        wait: { try await Task.sleep(for: $0) },
        open: { path, environment, arguments in
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.environment = environment
            configuration.arguments = arguments
            configuration.createsNewApplicationInstance = true
            return try await NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: configuration).processIdentifier
        })
}
