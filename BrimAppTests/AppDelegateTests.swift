import AppKit
import BrimCore
import Synchronization
import Testing

@testable import BrimApp

@MainActor
struct AppDelegateTests {

    @Test("Once started, cleaned up and let go, the delegate, its panel, its windows and its tracking are released")
    func releasedOnceLetGo() async {
        weak var weakDelegate: AppDelegate?
        weak var weakPanel: MenuBarPanelController?
        weak var weakTracking: Tracking?
        weak var weakSettings: SettingsWindowController?
        weak var weakInspector: InspectorWindowController?
        weak var weakCompare: CompareWindowController?
        await {
            let (sut, _, cleanup) = makeSUT()
            sut.start()
            sut.showSettings(nil)
            sut.showInspectorWindow()
            sut.showCompareWindow()
            await sut.launching?.value
            cleanup()
            (weakDelegate, weakPanel, weakTracking, weakSettings, weakInspector, weakCompare) =
                (sut, sut.panel, sut.tracking, sut.settingsWindow, sut.inspectorWindow, sut.compareWindow)
        }()

        let alive = {
            [
                ("delegate", weakDelegate != nil), ("panel", weakPanel != nil), ("tracking", weakTracking != nil),
                ("settings", weakSettings != nil), ("inspector", weakInspector != nil), ("compare", weakCompare != nil),
            ].filter(\.1).map(\.0)
        }
        #expect(await eventually { alive().isEmpty }, "Still alive: \(alive().joined(separator: ", "))")
    }

    @Test("Configure status item wires the button action to the delegate")
    func configuresStatusItemAction() throws {
        let (sut, statusItem, cleanup) = makeSUT()
        defer { cleanup() }

        let button = try #require(statusItem.button, "Expected a status item button")

        #expect(button.target === sut, "Expected the delegate to be the button target")
        #expect(button.action != nil, "Expected the button to have an action")
    }

    @Test("Configure puts the popover in the panel")
    func configuresPanelContent() {
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }

        #expect(sut.panel?.panel.contentViewController?.children.first is PopoverViewController)
    }

    @Test("Toggling the panel shows it when hidden and closes it when shown")
    func togglesPanel() throws {
        let (sut, statusItem, cleanup) = makeSUT()
        defer { cleanup() }
        let button = try #require(statusItem.button)

        sut.togglePanel(button)
        #expect(sut.panel?.isShown == true)
        sut.togglePanel(button)

        #expect(sut.panel?.isShown == false)
    }

    @Test("The panel opens at the popover's size, 360 wide")
    func panelTakesThePopoversSize() throws {
        let (sut, statusItem, cleanup) = makeSUT()
        defer { cleanup() }
        sut.start()

        sut.togglePanel(try #require(statusItem.button))

        let panel = try #require(sut.panel)
        #expect(panel.panel.frame.width == 360)
        #expect(panel.panel.frame.height == panel.content.view.fittingSize.height)
    }

    @Test("Settings opens one window, kept for the run")
    func settingsWindow() throws {
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }

        sut.showSettings(nil)
        let window = try #require(sut.settingsWindow)
        sut.showSettings(nil)

        #expect(sut.settingsWindow === window)
        #expect(window.window?.isVisible == true)
    }

    @Test("The popover's Settings… row opens Settings")
    func settingsFromThePopover() throws {
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }
        let popover = try #require(sut.panel?.content as? PopoverViewController)

        popover.menuRows.rows[3].press()

        #expect(sut.settingsWindow?.window?.isVisible == true)
    }

    @Test("With every source off, the popover's Open Sources Settings… opens Settings on its Sources tab")
    func sourcesSettingsFromThePopover() throws {
        let (sut, statusItem, cleanup) = makeSUT()
        defer { cleanup() }
        sut.tracking?.updateSettings {
            $0.setLogSourceEnabled(false)
            $0.setProbeSourceEnabled(false)
        }
        let popover = try #require(sut.panel?.content as? PopoverViewController)
        sut.togglePanel(try #require(statusItem.button))

        try #require(button(titled: "Open Sources Settings…", in: popover.content)).performClick(nil)

        let settings = try #require(sut.settingsWindow)
        #expect(settings.window?.isVisible == true)
        #expect(settings.tabs.selectedTabViewItemIndex == 1)
    }

    @Test("The inspector window's Open Privacy Settings opens Settings on Privacy & data")
    func privacySettingsFromTheInspectorWindow() throws {
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }
        let tracking = try #require(sut.tracking)
        tracking.apply(makeSessionStarted("s1"))
        tracking.openInspector()
        tracking.inspector.moveToWindow()
        sut.showInspectorWindow()
        let inspector = try #require(sut.inspectorWindow)

        try #require(button(titled: "Open Privacy Settings", in: inspector.content)).performClick(nil)

        let settings = try #require(sut.settingsWindow)
        #expect(settings.window?.isVisible == true)
        #expect(settings.tabs.selectedTabViewItemIndex == 2)
    }

    @Test("The popover's inspector's Open Privacy Settings opens Settings on Privacy & data")
    func privacySettingsFromThePopover() throws {
        let (sut, statusItem, cleanup) = makeSUT()
        defer { cleanup() }
        let tracking = try #require(sut.tracking)
        let popover = try #require(sut.panel?.content as? PopoverViewController)
        sut.togglePanel(try #require(statusItem.button))
        tracking.apply(makeSessionStarted("s1"))
        tracking.openInspector()

        try #require(button(titled: "Open Privacy Settings", in: popover.inspectorContent)).performClick(nil)

        let settings = try #require(sut.settingsWindow)
        #expect(settings.window?.isVisible == true)
        #expect(settings.tabs.selectedTabViewItemIndex == 2)
    }

    @Test("A session reaching critical is posted as a notification")
    func postsANotification() async {
        let delivery = NotificationDeliverySpy(authorization: .authorized)
        let (sut, _, cleanup) = makeSUT(dependencies: AppDependencies(notifications: delivery))
        defer { cleanup() }

        sut.tracking?.apply(makeCritical("s1"))

        #expect(await eventually { delivery.delivered.map(\.identifier) == ["host/4242/s1-critical"] })
    }

    @Test("A notification the user hasn't allowed is handed on to be logged")
    func dropsANotification() async {
        let dropped = DroppedSpy()
        let (sut, _, cleanup) = makeSUT(
            dependencies: AppDependencies(
                notifications: NotificationDeliverySpy(authorization: .denied),
                notificationDropped: { [dropped] in dropped.received.append(($0.identifier, $1)) }))
        defer { cleanup() }

        sut.tracking?.apply(makeCritical("s1"))

        #expect(await eventually { dropped.received.map { $0.identifier } == ["host/4242/s1-critical"] })
        #expect(dropped.received.map { $0.drop } == [.notAuthorized])
    }

    @Test("Clicking a notification opens the popover on its session")
    func clickOpensTheSession() async throws {
        let clicks = ClickListener()
        let (sut, _, cleanup) = makeSUT(dependencies: AppDependencies(listenForNotificationClicks: { [clicks] in clicks.open = $0 }))
        defer { cleanup() }
        sut.start()
        sut.tracking?.apply(makeSessionStarted("s1"))
        sut.tracking?.apply(makeSessionStarted("s2"))
        let key = Session.Key(pid: 4242, session: "s1")

        let open = try #require(clicks.open)
        open(key)

        #expect(await eventually { sut.panel?.isShown == true })
        #expect(sut.tracking?.popover.navigation.selectedSession == key)
    }

    @Test("Clicking a notification while the popover shows the inspector opens the popover on its session at its own size")
    func clickLeavesTheInspector() async throws {
        let clicks = ClickListener()
        let (sut, _, cleanup) = makeSUT(dependencies: AppDependencies(listenForNotificationClicks: { [clicks] in clicks.open = $0 }))
        defer { cleanup() }
        sut.start()
        sut.tracking?.apply(makeSessionStarted("s1"))
        sut.tracking?.apply(makeSessionStarted("s2"))
        sut.tracking?.openInspector()
        let key = Session.Key(pid: 4242, session: "s1")

        let open = try #require(clicks.open)
        open(key)

        #expect(await eventually { sut.panel?.isShown == true })
        #expect(sut.tracking?.popoverState.inspected == nil)
        #expect((sut.panel?.content as? PopoverViewController)?.isGrown == false)
    }

    @Test("A click that arrives while the launch restores the history opens its session once it's restored")
    func clickDuringTheRestore() async throws {
        let clicks = ClickListener()
        let archive = EventArchiveStub(restored: [makeSessionStarted("s1"), makeSessionStarted("s2")], holdsRestore: true)
        let (sut, _, cleanup) = makeSUT(
            dependencies: AppDependencies(history: archive, listenForNotificationClicks: { [clicks] in clicks.open = $0 }))
        defer { cleanup() }
        let key = Session.Key(pid: 4242, session: "s1")
        sut.start()
        #expect(await eventually { archive.isRestoring })

        let open = try #require(clicks.open)
        open(key)
        archive.finishRestoring()

        #expect(await eventually { sut.tracking?.popover.navigation.selectedSession == key })
        #expect(sut.panel?.isShown == true)
    }

    @Test("Clicking a notification whose session is gone opens the popover as it was")
    func clickForAGoneSession() async throws {
        let clicks = ClickListener()
        let (sut, _, cleanup) = makeSUT(dependencies: AppDependencies(listenForNotificationClicks: { [clicks] in clicks.open = $0 }))
        defer { cleanup() }
        sut.start()

        let open = try #require(clicks.open)
        open(Session.Key(pid: 4242, session: "gone"))

        #expect(await eventually { sut.panel?.isShown == true })
        #expect(sut.tracking?.popover.navigation.selectedSession == nil)
    }

    @Test("Start shows the idle glyph's image and label on the status item")
    func startShowsIdleGlyph() throws {
        let (sut, statusItem, cleanup) = makeSUT()
        defer { cleanup() }
        let button = try #require(statusItem.button)

        sut.start()

        #expect(button.image != nil)
        #expect(button.accessibilityLabel() == "Brim, no active session.")
    }

    @Test("The status item shows the glyph's image and label as sessions arrive")
    func showsGlyphImageAndLabel() throws {
        let (sut, statusItem, cleanup) = makeSUT()
        defer { cleanup() }
        let button = try #require(statusItem.button)
        sut.start()
        let idle = try #require(button.image)

        sut.tracking?.apply(makeSessionStarted("s1"))

        #expect(button.image !== idle, "Expected a new image for the new glyph")
        #expect(button.accessibilityLabel() == "Notes, context use unknown.")
    }

    @Test("Start restores the history, then makes the sources once")
    func startRestoresThenMakesTheSources() async {
        let recorder = Recorder()
        let (sut, _, cleanup) = makeSUT(recorder: recorder)
        defer { cleanup() }

        sut.start()
        sut.start()
        await sut.launching?.value

        #expect(recorder.calls == ["retrieve", "make sources"])
    }

    @Test("The log source is handed the host's context size once it's read, and nothing when it can't be")
    func logSourceGetsTheHostContextSize() async {
        for (size, expected) in [(4096, ["host context size 4096"]), (nil, [])] as [(Int?, [String])] {
            let recorder = Recorder()

            _ = AppComposer.withHostContextSize(LogSourceSpy(recorder: recorder), read: { size })

            #expect(await eventually { recorder.calls == expected }, "For \(String(describing: size))")
            try? await Task.sleep(for: .milliseconds(20))
            #expect(recorder.calls == expected, "For \(String(describing: size))")
        }
    }

    @Test("The simulator updates are the monitor's lists, a failed poll leaving the last one standing")
    func simulatorUpdatesAreTheMonitorsLists() async {
        let (updates, monitor) = AsyncStream<SimulatorMonitor.Update>.makeStream()
        let first = [device("iPhone")]
        let second = [device("iPad")]
        var lists = AppComposer.devices(in: updates).makeAsyncIterator()

        monitor.yield(.success(first))
        monitor.yield(.failure(CancellationError()))
        monitor.yield(.success(second))
        monitor.finish()

        #expect(await lists.next() == first)
        #expect(await lists.next() == second)
        #expect(await lists.next() == nil)
    }

    @Test("Start loads the session names its store kept, and renaming saves to it")
    func startLoadsTheSessionNames() {
        let key = Session.Key(pid: 1, session: "s1")
        let store = SessionNamesStoreStub()
        store.names.setName("Checkout", for: key, at: Date().timeIntervalSince1970 * 1000)
        let (sut, _, cleanup) = makeSUT(dependencies: AppDependencies(sessionNames: store))
        defer { cleanup() }

        sut.start()
        #expect(sut.tracking?.popover.name(for: key) == "Checkout")
        sut.tracking?.popover.rename(key, to: "Payments")

        #expect(store.names.name(for: key) == "Payments")
    }

    @Test("Start watches the simulators once")
    func startWatchesTheSimulators() async {
        let (updates, monitor) = AsyncStream<[SimulatorDevice]>.makeStream()
        let watched = Mutex(0)
        let dependencies = AppDependencies(simulatorUpdates: {
            watched.withLock { $0 += 1 }
            return updates
        })
        let (sut, _, cleanup) = makeSUT(dependencies: dependencies)
        defer { cleanup() }
        let devices = [device("iPhone")]

        sut.start()
        sut.start()
        monitor.yield(devices)

        #expect(await eventually { sut.tracking?.popoverState.simulators == devices })
        #expect(watched.withLock { $0 } == 1)
    }

    @Test("BRIM_LOG_SOURCE=0 leaves the log source out and BRIM_PROBE_SERVER=0 the probe server, and nothing else does")
    func sourcesLeftOutFromEnvironment() {
        let cases: [([String: String], [Event.SourceKind])] = [
            ([:], [.log, .probe]), (["BRIM_LOG_SOURCE": "0"], [.probe]), (["BRIM_PROBE_SERVER": "0"], [.log]),
            (["BRIM_LOG_SOURCE": "0", "BRIM_PROBE_SERVER": "0"], []), (["BRIM_LOG_SOURCE": "1", "BRIM_PROBE_SERVER": "1"], [.log, .probe]),
            (["SIGNAL_LOG_SOURCE": "0", "SIGNAL_PROBE_SERVER": "0"], [.log, .probe]),
        ]
        for (environment, kinds) in cases {
            let makeSources = AppComposer.sourcesFactory(
                environment: environment, runner: ProcessRunner(), monitor: SimulatorMonitor(list: { [] }), readHostContextSize: { nil })
            #expect(makeSources().map(\.kind) == kinds, "For \(environment)")
        }
    }

    @Test("The host's context size is read once for both sources, and the probe server's requests get it")
    func hostContextSizeReadOnce() async throws {
        let relative = "brim-\(UUID().uuidString.prefix(8))/probe.sock"
        let path = AppComposer.probeSocketPath(environment: ["BRIM_SOCKET": relative])
        defer { try? FileManager.default.removeItem(atPath: (path as NSString).deletingLastPathComponent) }
        let recorder = Recorder()
        let makeSources = AppComposer.sourcesFactory(
            environment: ["BRIM_SOCKET": relative], runner: ProcessRunner(), monitor: SimulatorMonitor(list: { [] }),
            readHostContextSize: {
                recorder.record("read host context size")
                return 4096
            })
        let sources = makeSources()
        let probe = try #require(sources.last as? ProbeServer)
        await probe.start()
        let connection = try #require(ProbeConnection(path: path))
        var events = probe.events.makeAsyncIterator()

        let completed = Event(
            timestamp: 1_760_178_000_123, source: .probe, origin: Event.Origin(pid: 4242),
            payload: .requestCompleted(.init(session: "1-1", request: "1-1-1")))
        var contextSize: Int?
        // The size arrives without holding up the start, so a request sent first may go without it.
        for _ in 0..<100 where contextSize == nil {
            try connection.send([completed])
            guard case .requestCompleted(let received)? = await events.next()?.payload else { break }
            contextSize = received.contextSize
        }

        #expect(contextSize == 4096)
        #expect(recorder.calls == ["read host context size"])
        #expect(sources.count == 2)
        await probe.stop()
    }

    @Test("With both sources left out, the host's context size isn't read")
    func hostContextSizeNotReadWithoutSources() async {
        let recorder = Recorder()
        let makeSources = AppComposer.sourcesFactory(
            environment: ["BRIM_LOG_SOURCE": "0", "BRIM_PROBE_SERVER": "0"], runner: ProcessRunner(), monitor: SimulatorMonitor(list: { [] }),
            readHostContextSize: {
                recorder.record("read host context size")
                return 4096
            })

        let sources = makeSources()

        #expect(sources.isEmpty)
        #expect(await !eventually(timeout: .seconds(1)) { !recorder.calls.isEmpty })
    }

    @Test("The probe server listens at the socket path")
    func probeServerAtTheSocketPath() async throws {
        let relative = "brim-\(UUID().uuidString.prefix(8))/probe.sock"
        let path = AppComposer.probeSocketPath(environment: ["BRIM_SOCKET": relative])
        defer { try? FileManager.default.removeItem(atPath: (path as NSString).deletingLastPathComponent) }
        let makeSources = AppComposer.sourcesFactory(
            environment: ["BRIM_SOCKET": relative, "BRIM_LOG_SOURCE": "0"], runner: ProcessRunner(), monitor: SimulatorMonitor(list: { [] }),
            readHostContextSize: { nil })
        let probe = try #require(makeSources().first)

        await probe.start()

        #expect(ProbeConnection(path: path) != nil)
        await probe.stop()
    }

    @Test("A directory BRIM_SOCKET names is used as it is, not made private")
    func probeServerLeavesTheNamedDirectory() async throws {
        let relative = "brim-\(UUID().uuidString.prefix(8))/probe.sock"
        let directory = (AppComposer.probeSocketPath(environment: ["BRIM_SOCKET": relative]) as NSString).deletingLastPathComponent
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let makeSources = AppComposer.sourcesFactory(
            environment: ["BRIM_SOCKET": relative, "BRIM_LOG_SOURCE": "0"], runner: ProcessRunner(), monitor: SimulatorMonitor(list: { [] }),
            readHostContextSize: { nil })
        let probe = try #require(makeSources().first)

        await probe.start()

        #expect(try FileManager.default.attributesOfItem(atPath: directory)[.posixPermissions] as? Int == 0o755)
        await probe.stop()
    }

    @Test("The probe's socket is Brim/probe.sock in the home directory, the app's container in the sandbox, or BRIM_SOCKET when set")
    func probeSocketLocation() {
        let home = URL(fileURLWithPath: "/Users/someone/Library/Containers/sh.brim.macos/Data", isDirectory: true)

        #expect(AppComposer.probeSocketPath(environment: [:], home: home) == "/Users/someone/Library/Containers/sh.brim.macos/Data/Brim/probe.sock")
        #expect(AppComposer.probeSocketPath(environment: ["BRIM_SOCKET": "/tmp/p.sock"], home: home) == "/tmp/p.sock")
        #expect(
            AppComposer.probeSocketPath(environment: ["BRIM_SOCKET": "tmp/p.sock"], home: home)
                == "/Users/someone/Library/Containers/sh.brim.macos/Data/tmp/p.sock")
        #expect(
            AppComposer.probeSocketPath(environment: ["SIGNAL_SOCKET": "/tmp/p.sock"], home: home)
                == "/Users/someone/Library/Containers/sh.brim.macos/Data/Brim/probe.sock")
    }

    @Test("Relaunching needs the probe server, which BRIM_PROBE_SERVER=0 leaves out, and the probe in Brim's bundle")
    func relaunchingNeedsTheServerAndTheProbe() {
        let on = AppComposer.relaunching(environment: [:], runner: ProcessRunner(), probePath: "/Probe/libBrimProbe.dylib") { _, _ in }
        let off = AppComposer.relaunching(environment: ["BRIM_PROBE_SERVER": "0"], runner: ProcessRunner(), probePath: nil) { _, _ in }

        #expect(on.probeServerIsOn && on.probeIsBundled)
        #expect(!off.probeServerIsOn && !off.probeIsBundled)
    }

    @Test("The bundled probe is Brim's resource Probe/libBrimProbe.dylib")
    func bundledProbe() throws {
        let path = try #require(AppComposer.bundledProbePath())

        #expect(path.hasSuffix(".app/Contents/Resources/Probe/libBrimProbe.dylib"))
        #expect(FileManager.default.fileExists(atPath: path))
    }

    @Test("A relaunch is checked by the launcher, with the probe and the server's socket")
    func relaunchingLaunchesWithTheLauncher() async {
        let socket = "/tmp/" + String(repeating: "s", count: 100) + ".sock"
        let relaunching = AppComposer.relaunching(
            environment: ["BRIM_SOCKET": socket], runner: ProcessRunner(), probePath: AppComposer.bundledProbePath()
        ) { _, _ in }
        let missing = AppComposer.relaunching(environment: [:], runner: ProcessRunner(), probePath: "/nowhere/libBrimProbe.dylib") { _, _ in }

        await #expect(throws: ProbeLauncher.Failure.socketPathTooLong(bytes: socket.utf8.count)) {
            try await relaunching.launch("com.example.App", "3AC75E3C-D6ED-4E8E-B42E-09A1A9D63B0A", false)
        }
        await #expect(throws: ProbeLauncher.Failure.probeMissing) {
            try await missing.launch("com.example.App", "3AC75E3C-D6ED-4E8E-B42E-09A1A9D63B0A", false)
        }
    }

    @Test("The tracking relaunches with what the dependencies give")
    func trackingRelaunchesWithTheDependencies() {
        let relaunching = ProbeRelaunchConfiguration(probeServerIsOn: true, probeIsBundled: true, launch: { _, _, _ in 1 }, relaunched: { _, _ in })
        let (sut, _, cleanup) = makeSUT(dependencies: AppDependencies(relaunching: relaunching))
        defer { cleanup() }

        #expect(sut.tracking?.popoverState.relaunches.probeServerIsOn == true)
        #expect(sut.tracking?.popoverState.relaunches.probeIsBundled == true)
    }

    @Test("Quitting sends every running child SIGTERM")
    func quittingTerminatesChildren() async {
        let runner = ProcessRunner()
        let sut = AppDelegate(runner: runner)
        let child = runner.lines("/bin/sleep", ["30"])
        defer { withExtendedLifetime(child) {} }
        #expect(runner.runningCount == 1)

        sut.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))

        #expect(await eventually { runner.runningCount == 0 }, "Expected the child ended")
    }

    @Test("Quitting stops the sources at once")
    func quittingStopsTheSources() {
        let recorder = Recorder()
        let (sut, _, cleanup) = makeSUT(dependencies: AppDependencies(stopSourcesNow: { recorder.record("stop sources now") }))
        defer { cleanup() }

        sut.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))

        #expect(recorder.calls == ["stop sources now"])
    }

    @Test("SIGTERM to the app stops the sources at once, then exits")
    func sigtermStopsTheSources() async {
        let recorder = Recorder()
        let (sut, _, cleanup) = makeSUT(dependencies: AppDependencies(stopSourcesNow: { recorder.record("stop sources now") }))
        defer {
            cleanup()
            signal(SIGTERM, SIG_DFL)
        }
        sut.listenForSIGTERM(exit: { recorder.record("exit") })

        kill(getpid(), SIGTERM)

        #expect(await eventually { recorder.calls == ["stop sources now", "exit"] })
    }

    @Test("Stopping now stops the probe server the factory made, so its socket goes before Brim does")
    func stopNowStopsTheMadeProbeServer() async throws {
        let relative = "brim-\(UUID().uuidString.prefix(8))/probe.sock"
        let path = AppComposer.probeSocketPath(environment: ["BRIM_SOCKET": relative])
        defer { try? FileManager.default.removeItem(atPath: (path as NSString).deletingLastPathComponent) }
        let (makeSources, stopNow) = AppComposer.quittable(
            AppComposer.sourcesFactory(
                environment: ["BRIM_SOCKET": relative], runner: ProcessRunner(), monitor: SimulatorMonitor(list: { [] }),
                readHostContextSize: { nil }))
        let probe = try #require(makeSources().last)
        await probe.start()

        stopNow()

        #expect(!FileManager.default.fileExists(atPath: path))
    }

    @Test("SIGTERM to the app sends every running child SIGTERM, then exits")
    func sigtermTerminatesChildren() async {
        let runner = ProcessRunner()
        let sut = AppDelegate(runner: runner)
        let exits = Mutex(0)
        let child = runner.lines("/bin/sleep", ["30"])
        defer {
            withExtendedLifetime(child) {}
            signal(SIGTERM, SIG_DFL)
        }
        sut.listenForSIGTERM(exit: { exits.withLock { $0 += 1 } })

        kill(getpid(), SIGTERM)

        #expect(await eventually { exits.withLock { $0 } == 1 }, "Expected the app to exit")
        #expect(await eventually { runner.runningCount == 0 }, "Expected the child ended")
    }

    @Test("The event store is in Application Support, or in BRIM_EVENTS_DIR when set")
    func eventStoreLocation() {
        let applicationSupport = URL(fileURLWithPath: "/Users/someone/Library/Application Support")

        #expect(
            AppComposer.eventStoreURL(environment: [:], applicationSupport: applicationSupport).path
                == "/Users/someone/Library/Application Support/Brim/events/events.sqlite")
        #expect(
            AppComposer.eventStoreURL(environment: ["BRIM_EVENTS_DIR": "/tmp/run"], applicationSupport: applicationSupport).path
                == "/tmp/run/events.sqlite")
        #expect(
            AppComposer.eventStoreURL(environment: ["SIGNAL_EVENTS_DIR": "/tmp/run"], applicationSupport: applicationSupport).path
                == "/Users/someone/Library/Application Support/Brim/events/events.sqlite")
    }

    @Test("A relative BRIM_EVENTS_DIR is taken from the home directory, the app's container in the sandbox")
    func relativeEventsDirectory() {
        let home = URL(fileURLWithPath: "/Users/someone/Library/Containers/brim/Data", isDirectory: true)

        #expect(
            AppComposer.eventStoreURL(environment: ["BRIM_EVENTS_DIR": "tmp/run"], home: home).path
                == "/Users/someone/Library/Containers/brim/Data/tmp/run/events.sqlite")
    }
}

// MARK: - Helpers

extension AppDelegateTests {
    fileprivate typealias Cleanup = () -> Void

    fileprivate func makeSUT(dependencies: AppDependencies = AppDependencies()) -> (AppDelegate, NSStatusItem, Cleanup) {
        let sut = AppDelegate()
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        placeUnderTheMenuBar(statusItem)
        sut.configure(statusItem: statusItem, dependencies: dependencies)
        return (
            sut, statusItem,
            {
                sut.settingsWindow?.close()
                sut.inspectorWindow?.close()
                sut.compareWindow?.close()
                sut.panel?.close()
                NSStatusBar.system.removeStatusItem(statusItem)
            }
        )
    }

    fileprivate func makeSUT(recorder: Recorder) -> (AppDelegate, NSStatusItem, Cleanup) {
        let dependencies = AppDependencies(
            history: EventHistory(store: EventStoreStub(recorder: recorder)),
            makeSources: {
                recorder.record("make sources")
                return [LogSourceSpy(recorder: recorder)]
            })
        return makeSUT(dependencies: dependencies)
    }

    /// A request that leaves Notes' session at 88% of a 4,096-token context.
    fileprivate func makeCritical(_ session: SessionID) -> Event {
        let usage = Event.TokenUsage(input: 3_600, output: 0, total: 3_600, exactness: .exact)
        return Event(
            timestamp: Date().timeIntervalSince1970 * 1000, source: .probe, origin: Event.Origin(pid: 4242, process: "Notes"),
            payload: .requestCompleted(.init(session: session, request: "r1", usage: usage, contextSize: 4_096)))
    }

    fileprivate final class DroppedSpy {
        var received: [(identifier: String, drop: AlertNotifier.Drop)] = []
    }

    fileprivate final class ClickListener {
        var open: (@MainActor (Session.Key) -> Void)?
    }

    /// What the store and the log source were asked to do, in order.
    fileprivate final class Recorder: Sendable {
        private let recorded = Mutex<[String]>([])

        var calls: [String] { recorded.withLock { $0 } }

        func record(_ call: String) {
            recorded.withLock { $0.append(call) }
        }
    }

    /// An empty store that records its retrievals.
    fileprivate final class EventStoreStub: EventStore {
        private let recorder: Recorder

        init(recorder: Recorder) {
            self.recorder = recorder
        }

        func insert(_ events: [Event]) throws {}
        func retrieve(since timestamp: Double) throws -> StoredEvents {
            recorder.record("retrieve")
            return StoredEvents(events: [])
        }
        func deleteEvents(before timestamp: Double) throws {}
        func deleteAll() throws {}
        func removeCapturedText() throws -> Int { 0 }
    }

    /// Keeps the names it is given, in memory.
    fileprivate final class SessionNamesStoreStub: SessionNamesStore {
        var names = SessionNames()

        func load() -> SessionNames { names }
        func save(_ names: SessionNames) { self.names = names }
    }

    /// A log source that sends nothing and records the context sizes it's given.
    fileprivate final class LogSourceSpy: HostContextSizeReceiving {
        let kind = Event.SourceKind.log
        let events = AsyncStream<Event> { _ in }
        let healthUpdates = AsyncStream<SourceHealth> { _ in }
        private let recorder: Recorder

        init(recorder: Recorder) {
            self.recorder = recorder
        }

        func start() async {}
        func stop() async {}

        func setHostContextSize(_ size: Int?) async {
            recorder.record("host context size \(size.map(String.init) ?? "nil")")
        }
    }
}
