import BrimCore
import Cocoa
import FoundationModels
import os

enum AppComposer {
    static func dependencies(environment: [String: String], runner: ProcessRunner) -> AppDependencies {
        let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Brim", category: "ingest")
        let storeFailed: @MainActor (any Error) -> Void = { error in
            logger.error("Event store failed: \(String(describing: error), privacy: .public)")
        }
        let listSimulators = SimulatorMonitor.automatic { try await runner.output($0, $1, timeout: .seconds(10)) }
        let monitor = SimulatorMonitor(list: listSimulators)
        let storeURL = eventStoreURL(environment: environment)
        if environment["BRIM_EVENTS_DIR"] == nil { bringOverEarlierInstall(storeDirectory: storeURL.deletingLastPathComponent()) }
        let sources = quittable(
            sourcesFactory(
                environment: environment, runner: runner, monitor: monitor, readHostContextSize: { await readHostContextSize() }))
        let checker = predicateChecker(runner: runner, listSimulators: listSimulators)
        let notifications = UserNotificationDelivery()
        let notificationLogger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Brim", category: "notifications")
        return AppDependencies(
            history: makeHistory(at: storeURL, storeFailed: storeFailed),
            sessionNames: UserDefaultsSessionNamesStore(),
            settings: UserDefaultsSettingsStore(),
            inspectorView: UserDefaultsInspectorViewStore(),
            storeFailed: storeFailed,
            makeSources: sources.makeSources,
            stopSourcesNow: sources.stopNow,
            simulatorUpdates: { devices(in: monitor.updates()) },
            hostModel: { HostModelReader.current() },
            storeDirectory: storeURL.deletingLastPathComponent(),
            checkPredicate: { text throws(CancellationError) in try await checker.check(text) },
            revealInFinder: { NSWorkspace.shared.activateFileViewerSelecting([$0]) },
            openAppleIntelligenceSettings: { openAppleIntelligenceSettings() },
            openSimulator: { openSimulatorApp() },
            exportView: { SavePanelExportView(window: $0) },
            relaunching: relaunching(environment: environment, runner: runner),
            notifications: notifications,
            notificationDropped: { notification, drop in
                notificationLogger.notice(
                    "Notification \(notification.identifier, privacy: .public) not shown: \(String(describing: drop), privacy: .public)")
            },
            repeating: { interval, action in repeating(every: interval, action) },
            orderFront: AppDependencies.orderFrontActive,
            listenForNotificationClicks: { notifications.onOpen = $0 })
    }

    /// A second's leeway lets the system batch the wake-up; the common modes keep it ticking while a menu is open.
    static func repeating(every interval: TimeInterval, _ action: @escaping @MainActor () -> Void) {
        let timer = Timer(timeInterval: interval, repeats: true) { _ in MainActor.assumeIsolated { action() } }
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
    }

    /// Posts each alert as it's due, worded with its session as it is then.
    static func notifier(for tracking: Tracking, dependencies: AppDependencies) -> AlertNotifier {
        let notifier = AlertNotifier(delivery: dependencies.notifications, dropped: dependencies.notificationDropped)
        tracking.onAlert = { [weak tracking, weak notifier] alert in
            guard let notification = tracking?.notification(for: alert, locale: .current) else { return }
            // Runs at once, so a delivery that answers at once has posted before the alert returns.
            Task.immediate { await notifier?.post(notification) { tracking?.isDue(alert) ?? false } }
        }
        return notifier
    }

    static func tracking(statusItem: NSStatusItem, dependencies: AppDependencies) -> Tracking {
        Tracking(
            menuBar: StatusItemGlyphView(statusItem: statusItem), history: dependencies.history, names: dependencies.sessionNames,
            settings: dependencies.settings, inspectorView: dependencies.inspectorView, exportFiles: dependencies.exportFiles,
            relaunching: dependencies.relaunching, storeFailed: dependencies.storeFailed)
    }

    /// `BRIM_EVENTS_DIR` moves the store for development and test runs. A relative path is taken from the home
    /// directory, which in the sandbox is the app's container, the only place the store can be written.
    nonisolated static func eventStoreURL(
        environment: [String: String], applicationSupport: URL = .applicationSupportDirectory, home: URL = .homeDirectory
    ) -> URL {
        let directory =
            environment["BRIM_EVENTS_DIR"].map { URL(fileURLWithPath: $0, isDirectory: true, relativeTo: home).absoluteURL }
            ?? applicationSupport.appending(path: "Brim/events", directoryHint: .isDirectory)
        return directory.appending(path: "events.sqlite")
    }

    /// The earlier install's container is under the Mac user's home, which the sandbox's home isn't.
    private static func bringOverEarlierInstall(storeDirectory: URL) {
        let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Brim", category: "earlier-install")
        guard let home = getpwuid(getuid())?.pointee.pw_dir else { return }
        let container = URL(fileURLWithPath: String(cString: home), isDirectory: true)
            .appending(path: "Library/Containers/\(EarlierInstall.bundleIdentifier)", directoryHint: .isDirectory)
        do {
            let outcome = try EarlierInstall.bringOver(from: container, storeDirectory: storeDirectory, defaults: .standard)
            logger.notice("Earlier install: \(String(describing: outcome), privacy: .public)")
        } catch {
            logger.error("Couldn't bring over the earlier install: \(String(describing: error), privacy: .public)")
        }
    }

    private static func makeHistory(at storeURL: URL, storeFailed: @MainActor (any Error) -> Void) -> any EventArchive {
        do {
            return EventHistory(store: try CoreDataEventStore(storeURL: storeURL))
        } catch {
            storeFailed(error)
            return NullEventArchive()
        }
    }

    /// `BRIM_LOG_SOURCE=0` leaves the log source out, and `BRIM_PROBE_SERVER=0` the probe server. Each source is handed
    /// the host's context size by a task of its own, given to `handingHostContextSize`, which ends once the source has it.
    nonisolated static func sourcesFactory(
        environment: [String: String], runner: ProcessRunner, monitor: SimulatorMonitor,
        readHostContextSize: @escaping @Sendable () async -> Int?,
        handingHostContextSize: @escaping @MainActor (Task<Void, Never>) -> Void = { _ in }
    ) -> @MainActor () -> [any EventSource] {
        let withLog = environment["BRIM_LOG_SOURCE"] != "0"
        let socketPath = probeServerSocketPath(environment: environment)
        return {
            guard withLog || socketPath != nil else { return [] }
            let size = Task { await readHostContextSize() }
            let read: @Sendable () async -> Int? = { await size.value }
            @MainActor func withHostContextSize<Source: HostContextSizeReceiving>(_ source: Source) -> Source {
                handingHostContextSize(setHostContextSize(of: source, read: read))
                return source
            }
            var sources: [any EventSource] = []
            if withLog { sources.append(withHostContextSize(makeLogSource(runner: runner, monitor: monitor))) }
            if let socketPath {
                sources.append(withHostContextSize(ProbeServer(path: socketPath, ownsDirectory: environment["BRIM_SOCKET"] == nil)))
            }
            return sources
        }
    }

    /// Keeps what `makeSources` makes, so quitting can stop the probe servers at once and take their sockets with them.
    nonisolated static func quittable(
        _ makeSources: @escaping @MainActor () -> [any EventSource]
    ) -> (makeSources: @MainActor () -> [any EventSource], stopNow: @MainActor () -> Void) {
        let made = MadeSources()
        return (
            {
                made.sources = makeSources()
                return made.sources
            },
            {
                for server in made.sources.compactMap({ $0 as? ProbeServer }) { server.stopNow() }
            }
        )
    }

    /// Hands the source the host's context size once it's read, without holding up its start. The task ends once the
    /// source has the size, or the size couldn't be read.
    @discardableResult
    static func setHostContextSize<Source: HostContextSizeReceiving>(
        of source: Source, read: @escaping @Sendable () async -> Int?
    ) -> Task<Void, Never> {
        Task {
            guard let size = await read() else { return }
            await source.setHostContextSize(size)
        }
    }

    /// A failed poll leaves the last list standing.
    static func devices(in updates: AsyncStream<SimulatorMonitor.Update>) -> AsyncStream<[SimulatorDevice]> {
        AsyncStream { continuation in
            let task = Task {
                for await update in updates {
                    if case .success(let devices) = update { continuation.yield(devices) }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private static func makeLogSource(runner: ProcessRunner, monitor: SimulatorMonitor) -> LogStreamSource {
        let resolver = BundleIdentifierResolver()
        return LogStreamSource(
            deviceUpdates: { monitor.updates() },
            lines: { udid, predicate in runner.lines(CoreSimulator.simctl, LogStreamCommand.arguments(udid: udid, predicate: predicate)) },
            bundleIdentifier: { resolver.bundleIdentifier(forExecutable: $0) })
    }

    /// The probe server's socket, or `nil` when `BRIM_PROBE_SERVER=0` leaves the server out.
    nonisolated static func probeServerSocketPath(environment: [String: String]) -> String? {
        environment["BRIM_PROBE_SERVER"] == "0" ? nil : probeSocketPath(environment: environment)
    }

    /// Relaunches through CoreSimulator's `simctl` with the probe in Brim's bundle and the server's socket.
    nonisolated static func relaunching(
        environment: [String: String], runner: ProcessRunner, probePath: String? = bundledProbePath()
    ) -> ProbeRelaunchConfiguration {
        let socketPath = probeServerSocketPath(environment: environment)
        let launcher = ProbeLauncher(probePath: probePath, socketPath: socketPath ?? "") {
            try await runner.output($0, $1, environment: $2, timeout: $3)
        }
        let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "Brim", category: "probe")
        return ProbeRelaunchConfiguration(
            probeServerIsOn: socketPath != nil, probeIsBundled: probePath != nil,
            launch: { bundleID, udid, captureText in
                let pid = try await launcher.relaunch(bundleID: bundleID, udid: udid, captureText: captureText)
                logger.notice("Relaunched \(bundleID, privacy: .public) with the probe, pid \(pid)")
                return pid
            })
    }

    nonisolated static func bundledProbePath(bundle: Bundle = .main) -> String? {
        bundle.path(forResource: "libBrimProbe", ofType: "dylib", inDirectory: "Probe")
    }

    /// In the sandbox the home is the app's container, whose Application Support is too deep for a socket's path.
    /// `BRIM_SOCKET` moves it, a relative path taken from the home.
    nonisolated static func probeSocketPath(environment: [String: String], home: URL = .homeDirectory) -> String {
        environment["BRIM_SOCKET"].map { URL(fileURLWithPath: $0, relativeTo: home).absoluteURL.path }
            ?? home.appending(path: "Brim/probe.sock").path
    }

    nonisolated static func predicateChecker(runner: ProcessRunner, listSimulators: @escaping SimulatorMonitor.List) -> LogPredicateChecker {
        LogPredicateChecker(devices: listSimulators) { _ = try await runner.output(CoreSimulator.simctl, $0, timeout: .seconds(10)) }
    }

    private static func openAppleIntelligenceSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.Siri-Settings.extension") else { return }
        NSWorkspace.shared.open(url)
    }

    /// Does nothing when neither app is found.
    private static func openSimulatorApp() {
        guard let url = SimulatorApp.url(applicationURL: { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    /// Reading the size can block for seconds, so it runs off the main actor at low priority.
    private nonisolated static func readHostContextSize() async -> Int? {
        let reader = HostContextSizeReader(
            isAvailable: { SystemLanguageModel.default.isAvailable },
            size: { SystemLanguageModel.default.contextSize },
            wait: { try? await Task.sleep(for: .milliseconds(500)) })
        return await Task.detached(priority: .utility) { await reader.read() }.value
    }
}

@MainActor
private final class MadeSources {
    var sources: [any EventSource] = []

    nonisolated init() {}
}
