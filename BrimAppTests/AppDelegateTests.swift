import AppKit
import BrimCore
import Synchronization
import XCTest

@testable import BrimApp

@MainActor
final class AppDelegateTests: XCTestCase {
    func test_letGoOnceStartedAndCleanedUp_releasesTheDelegateItsPanelItsWindowsAndItsTracking() async {
        weak var weakDelegate: AppDelegate?
        weak var weakPanel: MenuBarPanelController?
        weak var weakTracking: Tracking?
        weak var weakSettings: SettingsWindowController?
        weak var weakInspector: InspectorWindowController?
        weak var weakCompare: CompareWindowController?

        // AppKit keeps the windows' controllers in the autorelease pool as they're shown and closed, so each step drains
        // its own pool rather than leave them to whenever the main thread next drains.
        await {
            let sut = autoreleasepool {
                let (sut, _) = makeSUT()
                sut.start()
                sut.showSettings(nil)
                sut.showInspectorWindow()
                sut.showCompareWindow()
                return sut
            }
            await sut.launching?.value
            XCTAssertEqual(sut.notifier?.authorization, .denied, "Expected Settings' read of the permission done")
            autoreleasepool {
                sut.settingsWindow?.close()
                sut.inspectorWindow?.close()
                sut.compareWindow?.close()
                sut.panel?.close()
                (weakDelegate, weakPanel, weakTracking, weakSettings, weakInspector, weakCompare) =
                    (sut, sut.panel, sut.tracking, sut.settingsWindow, sut.inspectorWindow, sut.compareWindow)
            }
        }()

        XCTAssertNil(weakDelegate, "Expected the delegate released")
        XCTAssertNil(weakPanel, "Expected the panel released")
        XCTAssertNil(weakTracking, "Expected the tracking released")
        XCTAssertNil(weakSettings, "Expected the Settings window released")
        XCTAssertNil(weakInspector, "Expected the inspector window released")
        XCTAssertNil(weakCompare, "Expected the Compare window released")
    }

    func test_start_ticksTheTrackingEvery5SecondsSetUpOnceHoweverOftenItStarts() {
        var intervals: [TimeInterval] = []
        let (sut, _) = makeSUT(dependencies: AppDependencies(repeating: { interval, _ in intervals.append(interval) }))

        sut.start()
        sut.start()

        XCTAssertEqual(intervals, [5])
    }

    func test_configureStatusItem_wiresTheButtonActionToTheDelegate() throws {
        let (sut, statusItem) = makeSUT()

        let button = try XCTUnwrap(statusItem.button, "Expected a status item button")

        XCTAssertTrue(button.target === sut, "Expected the delegate to be the button target")
        XCTAssertEqual(button.action, #selector(AppDelegate.togglePanel(_:)), "Expected the button to toggle the panel")
    }

    func test_showSettings_opensOneWindowKeptForTheRun() throws {
        let (sut, _) = makeSUT()

        sut.showSettings(nil)
        let window = try XCTUnwrap(sut.settingsWindow)
        sut.showSettings(nil)

        XCTAssertTrue(sut.settingsWindow === window)
        XCTAssertTrue(window.isShown)
    }

    func test_popoversSettingsRow_opensSettings() throws {
        let (sut, _) = makeSUT()
        let popover = try XCTUnwrap(sut.panel?.content as? PopoverViewController)

        popover.menuRows.rows[3].press()

        XCTAssertEqual(sut.settingsWindow?.isShown, true)
    }

    func test_popoversOpenSourcesSettingsWithEverySourceOff_opensSettingsOnItsSourcesTab() throws {
        let (sut, statusItem) = makeSUT()
        sut.tracking?.updateSettings {
            $0.setLogSourceEnabled(false)
            $0.setProbeSourceEnabled(false)
        }
        let popover = try XCTUnwrap(sut.panel?.content as? PopoverViewController)
        sut.togglePanel(try XCTUnwrap(statusItem.button))

        try XCTUnwrap(button(titled: "Open Sources Settings…", in: popover.content)).performClick(nil)

        let settings = try XCTUnwrap(sut.settingsWindow)
        XCTAssertTrue(settings.isShown)
        XCTAssertEqual(settings.tabs.selectedTabViewItemIndex, 1)
    }

    func test_inspectorWindowsOpenPrivacySettings_opensSettingsOnPrivacyAndData() throws {
        let (sut, _) = makeSUT()
        let tracking = try XCTUnwrap(sut.tracking)
        tracking.apply(makeSessionStarted("s1"))
        tracking.openInspector()
        tracking.inspector.moveToWindow()
        sut.showInspectorWindow()
        let inspector = try XCTUnwrap(sut.inspectorWindow)

        try XCTUnwrap(button(titled: "Open Privacy Settings", in: inspector.content)).performClick(nil)

        let settings = try XCTUnwrap(sut.settingsWindow)
        XCTAssertTrue(settings.isShown)
        XCTAssertEqual(settings.tabs.selectedTabViewItemIndex, 2)
    }

    func test_popoversInspectorsOpenPrivacySettings_opensSettingsOnPrivacyAndData() throws {
        let (sut, statusItem) = makeSUT()
        let tracking = try XCTUnwrap(sut.tracking)
        let popover = try XCTUnwrap(sut.panel?.content as? PopoverViewController)
        sut.togglePanel(try XCTUnwrap(statusItem.button))
        tracking.apply(makeSessionStarted("s1"))
        tracking.openInspector()

        try XCTUnwrap(button(titled: "Open Privacy Settings", in: popover.inspectorContent)).performClick(nil)

        let settings = try XCTUnwrap(sut.settingsWindow)
        XCTAssertTrue(settings.isShown)
        XCTAssertEqual(settings.tabs.selectedTabViewItemIndex, 2)
    }

    func test_sessionReachingCritical_isPostedAsANotification() {
        let delivery = NotificationDeliverySpy(authorization: .authorized)
        let (sut, _) = makeSUT(dependencies: AppDependencies(notifications: delivery))

        sut.tracking?.apply(makeCritical("s1"))

        XCTAssertEqual(delivery.delivered.map(\.identifier), ["host/4242/s1-critical"])
    }

    func test_notificationTheUserHasNotAllowed_isHandedOnToBeLogged() {
        let dropped = DroppedSpy()
        let (sut, _) = makeSUT(
            dependencies: AppDependencies(
                notifications: NotificationDeliverySpy(authorization: .denied),
                notificationDropped: { [dropped] in dropped.received.append(($0.identifier, $1)) }))

        sut.tracking?.apply(makeCritical("s1"))

        XCTAssertEqual(dropped.received.map { $0.identifier }, ["host/4242/s1-critical"])
        XCTAssertEqual(dropped.received.map { $0.drop }, [.notAuthorized])
    }

    func test_clickingANotification_opensThePopoverOnItsSession() async throws {
        let (clicks, shown) = (ClickListener(), expectation(description: "Wait for the panel to be shown"))
        let (sut, _) = makeSUT(dependencies: AppDependencies(orderFront: { _ in shown.fulfill() }, listenForNotificationClicks: { clicks.open = $0 }))
        sut.start()
        sut.tracking?.apply(makeSessionStarted("s1"))
        sut.tracking?.apply(makeSessionStarted("s2"))
        let key = Session.Key(pid: 4242, session: "s1")

        let open = try XCTUnwrap(clicks.open)
        open(key)

        await fulfillment(of: [shown], timeout: 5)
        XCTAssertEqual(sut.panel?.isShown, true)
        XCTAssertEqual(sut.tracking?.popover.navigation.selectedSession, key)
    }

    func test_clickingANotificationWhileThePopoverShowsTheInspector_opensThePopoverOnItsSessionAtItsOwnSize() async throws {
        let (clicks, shown) = (ClickListener(), expectation(description: "Wait for the panel to be shown"))
        let (sut, _) = makeSUT(dependencies: AppDependencies(orderFront: { _ in shown.fulfill() }, listenForNotificationClicks: { clicks.open = $0 }))
        sut.start()
        sut.tracking?.apply(makeSessionStarted("s1"))
        sut.tracking?.apply(makeSessionStarted("s2"))
        sut.tracking?.openInspector()
        let key = Session.Key(pid: 4242, session: "s1")

        let open = try XCTUnwrap(clicks.open)
        open(key)

        await fulfillment(of: [shown], timeout: 5)
        XCTAssertEqual(sut.panel?.isShown, true)
        XCTAssertNil(sut.tracking?.popoverState.inspected)
        XCTAssertEqual((sut.panel?.content as? PopoverViewController)?.isGrown, false)
    }

    func test_clickArrivingWhileTheLaunchRestoresTheHistory_opensItsSessionOnceRestored() async throws {
        let (clicks, shown) = (ClickListener(), expectation(description: "Wait for the panel to be shown"))
        let archive = EventArchiveStub(restored: [makeSessionStarted("s1"), makeSessionStarted("s2")], holdsRestore: true)
        let (sut, _) = makeSUT(
            dependencies: AppDependencies(
                history: archive, orderFront: { _ in shown.fulfill() }, listenForNotificationClicks: { clicks.open = $0 }))
        let key = Session.Key(pid: 4242, session: "s1")
        sut.start()
        await fulfillment(of: [archive.restoring], timeout: 5)

        let open = try XCTUnwrap(clicks.open)
        open(key)
        archive.finishRestoring()

        await fulfillment(of: [shown], timeout: 5)
        XCTAssertEqual(sut.tracking?.popover.navigation.selectedSession, key)
        XCTAssertEqual(sut.panel?.isShown, true)
    }

    func test_clickingANotificationWhoseSessionIsGone_opensThePopoverAsItWas() async throws {
        let (clicks, shown) = (ClickListener(), expectation(description: "Wait for the panel to be shown"))
        let (sut, _) = makeSUT(dependencies: AppDependencies(orderFront: { _ in shown.fulfill() }, listenForNotificationClicks: { clicks.open = $0 }))
        sut.start()

        let open = try XCTUnwrap(clicks.open)
        open(Session.Key(pid: 4242, session: "gone"))

        await fulfillment(of: [shown], timeout: 5)
        XCTAssertEqual(sut.panel?.isShown, true)
        XCTAssertNil(sut.tracking?.popover.navigation.selectedSession)
    }

    func test_sessionsArriving_showTheGlyphsImageAndLabelOnTheStatusItem() throws {
        let (sut, statusItem) = makeSUT()
        let button = try XCTUnwrap(statusItem.button)
        sut.start()
        let idle = try XCTUnwrap(button.image)

        sut.tracking?.apply(makeSessionStarted("s1"))

        XCTAssertFalse(button.image === idle, "Expected a new image for the new glyph")
        XCTAssertEqual(button.accessibilityLabel(), "Notes, context use unknown.")
    }

    func test_start_restoresTheHistoryThenMakesTheSourcesOnce() async {
        let recorder = Recorder()
        let (sut, _) = makeSUT(recorder: recorder)

        sut.start()
        sut.start()
        await sut.launching?.value

        XCTAssertEqual(recorder.calls, ["retrieve", "make sources"])
    }

    func test_setHostContextSize_handsTheLogSourceTheSizeOnceReadAndNothingWhenItCannotBe() async {
        for (size, expected) in [(4096, ["host context size 4096"]), (nil, [])] as [(Int?, [String])] {
            let recorder = Recorder()

            await AppComposer.setHostContextSize(of: LogSourceSpy(recorder: recorder), read: { size }).value

            XCTAssertEqual(recorder.calls, expected, "For \(String(describing: size))")
        }
    }

    func test_simulatorUpdates_areTheMonitorsListsAFailedPollLeavingTheLastOneStanding() async {
        let (updates, monitor) = AsyncStream<SimulatorMonitor.Update>.makeStream()
        let first = [device("iPhone")]
        let second = [device("iPad")]
        var lists = AppComposer.devices(in: updates).makeAsyncIterator()

        monitor.yield(.success(first))
        monitor.yield(.failure(CancellationError()))
        monitor.yield(.success(second))
        monitor.finish()

        let received = [await lists.next(), await lists.next(), await lists.next()]
        XCTAssertEqual(received, [first, second, nil])
    }

    func test_start_loadsTheSessionNamesItsStoreKeptAndRenamingSavesToIt() {
        let key = Session.Key(pid: 1, session: "s1")
        let store = SessionNamesStoreStub()
        store.names.setName("Checkout", for: key, at: Date().timeIntervalSince1970 * 1000)
        let (sut, _) = makeSUT(dependencies: AppDependencies(sessionNames: store))

        sut.start()
        XCTAssertEqual(sut.tracking?.popover.name(for: key), "Checkout")
        sut.tracking?.popover.rename(key, to: "Payments")

        XCTAssertEqual(store.names.name(for: key), "Payments")
    }

    func test_start_watchesTheSimulatorsOnce() async {
        let devices = [device("iPhone")]
        let read = expectation(description: "Wait for the first list to be read")
        let watched = Mutex(0)
        let asked = Mutex(0)
        // A stream is asked for its next list only once the last is handled.
        let updates = AsyncStream<[SimulatorDevice]> {
            let count = asked.withLock {
                $0 += 1
                return $0
            }
            guard count == 1 else {
                read.fulfill()
                return nil
            }
            return devices
        }
        let (sut, _) = makeSUT(
            dependencies: AppDependencies(simulatorUpdates: {
                watched.withLock { $0 += 1 }
                return updates
            }))

        sut.start()
        sut.start()

        await fulfillment(of: [read], timeout: 5)
        XCTAssertEqual(sut.tracking?.popoverState.simulators, devices)
        XCTAssertEqual(watched.withLock { $0 }, 1)
    }

    func test_sourcesFactory_leavesTheLogSourceOutForBRIM_LOG_SOURCE0AndTheProbeServerForBRIM_PROBE_SERVER0AndNothingElse() {
        let cases: [([String: String], [Event.SourceKind])] = [
            ([:], [.log, .probe]), (["BRIM_LOG_SOURCE": "0"], [.probe]), (["BRIM_PROBE_SERVER": "0"], [.log]),
            (["BRIM_LOG_SOURCE": "0", "BRIM_PROBE_SERVER": "0"], []), (["BRIM_LOG_SOURCE": "1", "BRIM_PROBE_SERVER": "1"], [.log, .probe]),
            (["SIGNAL_LOG_SOURCE": "0", "SIGNAL_PROBE_SERVER": "0"], [.log, .probe]),
        ]
        for (environment, kinds) in cases {
            let makeSources = AppComposer.sourcesFactory(
                environment: environment, runner: ProcessRunner(), monitor: SimulatorMonitor(list: { [] }), readHostContextSize: { nil })
            XCTAssertEqual(makeSources().map(\.kind), kinds, "For \(environment)")
        }
    }

    func test_sourcesFactory_readsTheHostsContextSizeOnceForBothSourcesAndTheProbeServersRequestsGetIt() async throws {
        let relative = "brim-\(UUID().uuidString.prefix(8))/probe.sock"
        let path = AppComposer.probeSocketPath(environment: ["BRIM_SOCKET": relative])
        defer { try? FileManager.default.removeItem(atPath: (path as NSString).deletingLastPathComponent) }
        let recorder = Recorder()
        var handing: [Task<Void, Never>] = []
        let makeSources = AppComposer.sourcesFactory(
            environment: ["BRIM_SOCKET": relative], runner: ProcessRunner(), monitor: SimulatorMonitor(list: { [] }),
            readHostContextSize: {
                recorder.record("read host context size")
                return 4096
            }, handingHostContextSize: { handing.append($0) })
        let sources = makeSources()
        let probe = try XCTUnwrap(sources.last as? ProbeServer)
        await probe.start()
        let connection = try XCTUnwrap(ProbeConnection(path: path))
        var events = probe.events.makeAsyncIterator()
        for task in handing { await task.value }

        try connection.send([
            Event(
                timestamp: 1_760_178_000_123, source: .probe, origin: Event.Origin(pid: 4242),
                payload: .requestCompleted(.init(session: "1-1", request: "1-1-1")))
        ])

        guard case .requestCompleted(let received)? = await events.next()?.payload else { return XCTFail("Expected the request") }
        XCTAssertEqual(received.contextSize, 4096)
        XCTAssertEqual(recorder.calls, ["read host context size"])
        XCTAssertEqual(sources.count, 2)
        XCTAssertEqual(handing.count, 2, "Expected the size handed to both sources")
        await probe.stop()
    }

    func test_sourcesFactoryWithBothSourcesLeftOut_doesNotReadTheHostsContextSize() {
        let recorder = Recorder()
        let makeSources = AppComposer.sourcesFactory(
            environment: ["BRIM_LOG_SOURCE": "0", "BRIM_PROBE_SERVER": "0"], runner: ProcessRunner(), monitor: SimulatorMonitor(list: { [] }),
            readHostContextSize: {
                recorder.record("read host context size")
                return 4096
            })

        let sources = makeSources()

        XCTAssertTrue(sources.isEmpty)
        XCTAssertEqual(recorder.calls, [], "Expected no read started, as there's no source to hand the size to")
    }

    func test_probeServer_listensAtTheSocketPath() async throws {
        let relative = "brim-\(UUID().uuidString.prefix(8))/probe.sock"
        let path = AppComposer.probeSocketPath(environment: ["BRIM_SOCKET": relative])
        defer { try? FileManager.default.removeItem(atPath: (path as NSString).deletingLastPathComponent) }
        let makeSources = AppComposer.sourcesFactory(
            environment: ["BRIM_SOCKET": relative, "BRIM_LOG_SOURCE": "0"], runner: ProcessRunner(), monitor: SimulatorMonitor(list: { [] }),
            readHostContextSize: { nil })
        let probe = try XCTUnwrap(makeSources().first)

        await probe.start()

        XCTAssertNotNil(ProbeConnection(path: path))
        await probe.stop()
    }

    func test_probeServer_usesADirectoryBRIM_SOCKETNamesAsItIsNotMadePrivate() async throws {
        let relative = "brim-\(UUID().uuidString.prefix(8))/probe.sock"
        let directory = (AppComposer.probeSocketPath(environment: ["BRIM_SOCKET": relative]) as NSString).deletingLastPathComponent
        try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])
        defer { try? FileManager.default.removeItem(atPath: directory) }
        let makeSources = AppComposer.sourcesFactory(
            environment: ["BRIM_SOCKET": relative, "BRIM_LOG_SOURCE": "0"], runner: ProcessRunner(), monitor: SimulatorMonitor(list: { [] }),
            readHostContextSize: { nil })
        let probe = try XCTUnwrap(makeSources().first)

        await probe.start()

        XCTAssertEqual(try FileManager.default.attributesOfItem(atPath: directory)[.posixPermissions] as? Int, 0o755)
        await probe.stop()
    }

    func test_probeSocketPath_isBrimProbeSockInTheHomeDirectoryTheAppsContainerInTheSandboxOrBRIM_SOCKETWhenSet() {
        let home = URL(fileURLWithPath: "/Users/someone/Library/Containers/sh.brim.app/Data", isDirectory: true)

        XCTAssertEqual(
            AppComposer.probeSocketPath(environment: [:], home: home), "/Users/someone/Library/Containers/sh.brim.app/Data/Brim/probe.sock")
        XCTAssertEqual(AppComposer.probeSocketPath(environment: ["BRIM_SOCKET": "/tmp/p.sock"], home: home), "/tmp/p.sock")
        XCTAssertEqual(
            AppComposer.probeSocketPath(environment: ["BRIM_SOCKET": "tmp/p.sock"], home: home),
            "/Users/someone/Library/Containers/sh.brim.app/Data/tmp/p.sock")
        XCTAssertEqual(
            AppComposer.probeSocketPath(environment: ["SIGNAL_SOCKET": "/tmp/p.sock"], home: home),
            "/Users/someone/Library/Containers/sh.brim.app/Data/Brim/probe.sock")
    }

    func test_relaunching_needsTheProbeServerWhichBRIM_PROBE_SERVER0LeavesOutAndTheProbeInBrimsBundle() {
        let on = AppComposer.relaunching(environment: [:], runner: ProcessRunner(), probePath: "/Probe/libBrimProbe.dylib") { _, _ in }
        let off = AppComposer.relaunching(environment: ["BRIM_PROBE_SERVER": "0"], runner: ProcessRunner(), probePath: nil) { _, _ in }

        XCTAssertTrue(on.probeServerIsOn && on.probeIsBundled)
        XCTAssertTrue(!off.probeServerIsOn && !off.probeIsBundled)
    }

    func test_bundledProbePath_isBrimsResourceProbeLibBrimProbeDylib() throws {
        let path = try XCTUnwrap(AppComposer.bundledProbePath())

        XCTAssertTrue(path.hasSuffix(".app/Contents/Resources/Probe/libBrimProbe.dylib"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: path))
    }

    func test_relaunch_isCheckedByTheLauncherWithTheProbeAndTheServersSocket() async {
        let socket = "/tmp/" + String(repeating: "s", count: 100) + ".sock"
        let relaunching = AppComposer.relaunching(
            environment: ["BRIM_SOCKET": socket], runner: ProcessRunner(), probePath: AppComposer.bundledProbePath()
        ) { _, _ in }
        let missing = AppComposer.relaunching(environment: [:], runner: ProcessRunner(), probePath: "/nowhere/libBrimProbe.dylib") { _, _ in }

        await assertLaunch(relaunching, failsWith: .socketPathTooLong(bytes: socket.utf8.count))
        await assertLaunch(missing, failsWith: .probeMissing)
    }

    func test_tracking_relaunchesWithWhatTheDependenciesGive() {
        let relaunching = ProbeRelaunchConfiguration(probeServerIsOn: true, probeIsBundled: true, launch: { _, _, _ in 1 }, relaunched: { _, _ in })
        let (sut, _) = makeSUT(dependencies: AppDependencies(relaunching: relaunching))

        XCTAssertEqual(sut.tracking?.popoverState.relaunches.probeServerIsOn, true)
        XCTAssertEqual(sut.tracking?.popoverState.relaunches.probeIsBundled, true)
    }

    func test_quitting_sendsEveryRunningChildSIGTERM() {
        let runner = ProcessRunner()
        let sut = AppDelegate(runner: runner)
        let child = runner.lines("/bin/sleep", ["30"])
        defer { withExtendedLifetime(child) {} }
        XCTAssertEqual(runner.runningCount, 1)

        sut.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))

        XCTAssertEqual(runner.runningCount, 0, "Expected the child ended, as quitting waits for it")
    }

    func test_quitting_stopsTheSourcesAtOnce() {
        let recorder = Recorder()
        let (sut, _) = makeSUT(dependencies: AppDependencies(stopSourcesNow: { recorder.record("stop sources now") }))

        sut.applicationWillTerminate(Notification(name: NSApplication.willTerminateNotification))

        XCTAssertEqual(recorder.calls, ["stop sources now"])
    }

    func test_SIGTERM_sendsEveryRunningChildSIGTERMAndStopsTheSourcesAtOnceThenExits() async {
        let runner = ProcessRunner()
        let recorder = Recorder()
        let exited = expectation(description: "Wait for the exit")
        let (sut, _) = makeSUT(runner: runner, dependencies: AppDependencies(stopSourcesNow: { recorder.record("stop sources now") }))
        let child = runner.lines("/bin/sleep", ["30"])
        defer {
            withExtendedLifetime(child) {}
            signal(SIGTERM, SIG_DFL)
        }
        sut.listenForSIGTERM(exit: {
            recorder.record("exit")
            exited.fulfill()
        })

        kill(getpid(), SIGTERM)

        await fulfillment(of: [exited], timeout: 5)
        XCTAssertEqual(recorder.calls, ["stop sources now", "exit"])
        XCTAssertEqual(runner.runningCount, 0, "Expected the child ended before the exit")
    }

    func test_stopNow_stopsTheProbeServerTheFactoryMadeSoItsSocketGoesBeforeBrimDoes() async throws {
        let relative = "brim-\(UUID().uuidString.prefix(8))/probe.sock"
        let path = AppComposer.probeSocketPath(environment: ["BRIM_SOCKET": relative])
        defer { try? FileManager.default.removeItem(atPath: (path as NSString).deletingLastPathComponent) }
        let (makeSources, stopNow) = AppComposer.quittable(
            AppComposer.sourcesFactory(
                environment: ["BRIM_SOCKET": relative], runner: ProcessRunner(), monitor: SimulatorMonitor(list: { [] }),
                readHostContextSize: { nil }))
        let probe = try XCTUnwrap(makeSources().last)
        await probe.start()

        stopNow()

        XCTAssertFalse(FileManager.default.fileExists(atPath: path))
    }

    func test_eventStoreURL_isInApplicationSupportOrInBRIM_EVENTS_DIRWhenSet() {
        let applicationSupport = URL(fileURLWithPath: "/Users/someone/Library/Application Support")

        XCTAssertEqual(
            AppComposer.eventStoreURL(environment: [:], applicationSupport: applicationSupport).path,
            "/Users/someone/Library/Application Support/Brim/events/events.sqlite")
        XCTAssertEqual(
            AppComposer.eventStoreURL(environment: ["BRIM_EVENTS_DIR": "/tmp/run"], applicationSupport: applicationSupport).path,
            "/tmp/run/events.sqlite")
        XCTAssertEqual(
            AppComposer.eventStoreURL(environment: ["SIGNAL_EVENTS_DIR": "/tmp/run"], applicationSupport: applicationSupport).path,
            "/Users/someone/Library/Application Support/Brim/events/events.sqlite")
    }

    func test_eventStoreURL_takesARelativeBRIM_EVENTS_DIRFromTheHomeDirectoryTheAppsContainerInTheSandbox() {
        let home = URL(fileURLWithPath: "/Users/someone/Library/Containers/brim/Data", isDirectory: true)

        XCTAssertEqual(
            AppComposer.eventStoreURL(environment: ["BRIM_EVENTS_DIR": "tmp/run"], home: home).path,
            "/Users/someone/Library/Containers/brim/Data/tmp/run/events.sqlite")
    }

    // MARK: - Helpers

    /// A delegate on an off-screen status item, its windows closed and its item removed after the test.
    private func makeSUT(
        runner: ProcessRunner = ProcessRunner(), dependencies: AppDependencies = AppDependencies(), file: StaticString = #filePath,
        line: UInt = #line
    ) -> (sut: AppDelegate, statusItem: NSStatusItem) {
        let sut = AppDelegate(runner: runner)
        let statusItem = NSStatusBar.offScreen.statusItem(withLength: NSStatusItem.variableLength)
        placeUnderTheMenuBar(statusItem)
        sut.configure(statusItem: statusItem, dependencies: dependencies)
        trackForMemoryLeaks(sut, file: file, line: line)
        addTeardownBlock { [weak sut] in
            sut?.settingsWindow?.close()
            sut?.inspectorWindow?.close()
            sut?.compareWindow?.close()
            sut?.panel?.close()
            NSStatusBar.offScreen.removeStatusItem(statusItem)
        }
        return (sut, statusItem)
    }

    private func makeSUT(recorder: Recorder, file: StaticString = #filePath, line: UInt = #line) -> (sut: AppDelegate, statusItem: NSStatusItem) {
        let dependencies = AppDependencies(
            history: EventHistory(store: EventStoreStub(recorder: recorder)),
            makeSources: {
                recorder.record("make sources")
                return [LogSourceSpy(recorder: recorder)]
            })
        return makeSUT(dependencies: dependencies, file: file, line: line)
    }

    private func assertLaunch(
        _ relaunching: ProbeRelaunchConfiguration, failsWith expected: ProbeLauncher.Failure, file: StaticString = #filePath, line: UInt = #line
    ) async {
        do {
            _ = try await relaunching.launch("com.example.App", "3AC75E3C-D6ED-4E8E-B42E-09A1A9D63B0A", false)
            XCTFail("Expected \(expected), but the launch succeeded", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? ProbeLauncher.Failure, expected, file: file, line: line)
        }
    }

    /// A request that leaves Notes' session at 88% of a 4,096-token context.
    private func makeCritical(_ session: SessionID) -> Event {
        let usage = Event.TokenUsage(input: 3_600, output: 0, total: 3_600, exactness: .exact)
        return Event(
            timestamp: Date().timeIntervalSince1970 * 1000, source: .probe, origin: Event.Origin(pid: 4242, process: "Notes"),
            payload: .requestCompleted(.init(session: session, request: "r1", usage: usage, contextSize: 4_096)))
    }

    private final class DroppedSpy {
        var received: [(identifier: String, drop: AlertNotifier.Drop)] = []
    }

    private final class ClickListener {
        var open: (@MainActor (Session.Key) -> Void)?
    }

    /// What the store and the log source were asked to do, in order.
    private final class Recorder: Sendable {
        private let recorded = Mutex<[String]>([])

        var calls: [String] { recorded.withLock { $0 } }

        func record(_ call: String) {
            recorded.withLock { $0.append(call) }
        }
    }

    /// An empty store that records its retrievals.
    private final class EventStoreStub: EventStore {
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
    private final class SessionNamesStoreStub: SessionNamesStore {
        var names = SessionNames()

        func load() -> SessionNames { names }
        func save(_ names: SessionNames) { self.names = names }
    }

    /// A log source that sends nothing and records the context sizes it's given.
    private final class LogSourceSpy: HostContextSizeReceiving {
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
