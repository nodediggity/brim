//
//  AppDelegateTests.swift
//  BrimAppTests
//
//  Created by gordon on 22/11/2026.
//

import AppKit
import BrimCore
import Synchronization
import Testing
@testable import BrimApp

@MainActor
struct AppDelegateTests {

    @Test("Configure status item wires the button action to the delegate")
    func configuresStatusItemAction() throws {
        let (sut, statusItem, cleanup) = makeSUT()
        defer { cleanup() }

        let button = try #require(statusItem.button, "Expected a status item button")

        #expect(button.target === sut, "Expected the delegate to be the button target")
        #expect(button.action != nil, "Expected the button to have an action")
    }

    @Test("Configure sets the view controller as popover content")
    func configuresPopoverContent() {
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }

        #expect(sut.popover.contentViewController is ViewController, "Expected a 'view controller' as popover content, got \(String(describing: sut.popover.contentViewController)) instead")
    }

    @Test("Toggle popover shows the popover when it is hidden")
    func togglePopoverShowsWhenHidden() throws {
        let (sut, popover, statusItem, cleanup) = makeSUTWithPopoverSpy()
        defer { cleanup() }
        let button = try #require(statusItem.button)

        sut.togglePopover(button)

        #expect(popover.showCallCount == 1, "Expected the popover to be shown")
        #expect(popover.performCloseCallCount == 0, "Expected the popover not to be closed")
    }

    @Test("Toggle popover closes the popover when it is shown")
    func togglePopoverClosesWhenShown() throws {
        let (sut, popover, statusItem, cleanup) = makeSUTWithPopoverSpy()
        defer { cleanup() }
        let button = try #require(statusItem.button)
        popover.stubbedIsShown = true

        sut.togglePopover(button)

        #expect(popover.performCloseCallCount == 1, "Expected the popover to be closed")
        #expect(popover.showCallCount == 0, "Expected the popover not to be shown")
    }

    @Test("Start shows the idle glyph's image and label on the status item")
    func startShowsIdleGlyph() throws {
        let (sut, statusItem, cleanup) = makeSUT()
        defer { cleanup() }
        let button = try #require(statusItem.button)

        sut.start(environment: [:])

        #expect(button.image != nil)
        #expect(button.accessibilityLabel() == "Brim, no active session.")
    }

    @Test("The status item shows the glyph's image and label as sessions arrive")
    func showsGlyphImageAndLabel() throws {
        let (sut, statusItem, cleanup) = makeSUT()
        defer { cleanup() }
        let button = try #require(statusItem.button)
        sut.start(environment: [:])
        let idle = try #require(button.image)

        sut.model?.apply(makeSessionStarted("s1"))

        #expect(button.image !== idle, "Expected a new image for the new glyph")
        #expect(button.accessibilityLabel() == "Notes, context use unknown.")
    }

    @Test("SIGNAL_DEMO=1 starts the demo, and nothing else does")
    func demoFromEnvironment() {
        let cases: [([String: String], Bool)] = [(["SIGNAL_DEMO": "1"], true), (["SIGNAL_DEMO": "0"], false), (["SIGNAL_DEMO": "yes"], false), ([:], false)]
        for (environment, starts) in cases {
            let (sut, _, cleanup) = makeSUT()
            defer { cleanup() }

            sut.start(environment: environment)

            #expect(sut.model?.isDemoRunning == starts, "For \(environment)")
        }
    }

    @Test("The menu offers Start Demo, a disabled Stop Demo and Quit Brim while no demo runs")
    func menuWithoutDemo() throws {
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }
        sut.start(environment: [:])

        let menu = sut.makeMenu()

        try #require(menu.items.count == 4)
        #expect(menu.items.map(\.title) == ["Start Demo", "Stop Demo", "", "Quit Brim"])
        #expect(menu.items[2].isSeparatorItem)
        #expect(menu.items.filter { !$0.isSeparatorItem }.map(\.isEnabled) == [true, false, true])
    }

    @Test("The menu offers Restart Demo and an enabled Stop Demo while a demo runs")
    func menuWithDemo() {
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }
        sut.start(environment: ["SIGNAL_DEMO": "1"])

        let menu = sut.makeMenu()

        #expect(menu.items.prefix(2).map(\.title) == ["Restart Demo", "Stop Demo"])
        #expect(menu.items.prefix(2).map(\.isEnabled) == [true, true])
    }

    @Test("The menu's demo items start and stop the demo")
    func menuStartsAndStopsDemo() throws {
        let (sut, _, cleanup) = makeSUT()
        defer { cleanup() }
        sut.start(environment: [:])

        try perform(sut.makeMenu().item(withTitle: "Start Demo"))
        #expect(sut.model?.isDemoRunning == true)

        try perform(sut.makeMenu().item(withTitle: "Stop Demo"))
        #expect(sut.model?.isDemoRunning == false)
    }

    @Test("Start restores the history, then starts the log source once and hands it the host's context size")
    func startRestoresThenStartsTheLogSource() async {
        let recorder = Recorder()
        let (sut, _, cleanup) = makeSUT(recorder: recorder, hostContextSize: 4096)
        defer { cleanup() }

        sut.start(environment: [:])
        sut.start(environment: [:])
        await sut.launching?.value

        #expect(recorder.calls == ["retrieve", "make log source", "host context size 4096"])
    }

    @Test("Start hands the log source no size when the host's can't be read")
    func startWithoutHostContextSize() async {
        let recorder = Recorder()
        let (sut, _, cleanup) = makeSUT(recorder: recorder, hostContextSize: nil)
        defer { cleanup() }

        sut.start(environment: [:])
        await sut.launching?.value

        #expect(recorder.calls == ["retrieve", "make log source"])
    }

    @Test("Without a log source, start only restores the history")
    func startWithoutLogSource() async {
        let recorder = Recorder()
        let (sut, _, cleanup) = makeSUT(recorder: recorder, hostContextSize: 4096, withLogSource: false)
        defer { cleanup() }

        sut.start(environment: [:])
        await sut.launching?.value

        #expect(recorder.calls == ["retrieve"])
    }

    @Test("Start watches the simulators once")
    func startWatchesTheSimulators() async {
        let (updates, monitor) = AsyncStream<SimulatorMonitor.Update>.makeStream()
        let watched = Mutex(0)
        let dependencies = LiveDependencies(simulatorUpdates: { watched.withLock { $0 += 1 }; return updates })
        let (sut, _, _, cleanup) = makeSUTWithPopoverSpy(dependencies: dependencies)
        defer { cleanup() }
        let devices = [SimulatorDevice(
            udid: "A", name: "iPhone", state: "Booted", isAvailable: true, deviceTypeIdentifier: nil,
            runtime: SimulatorRuntime(identifier: "com.apple.CoreSimulator.SimRuntime.iOS-27-1"))]

        sut.start(environment: [:])
        sut.start(environment: [:])
        monitor.yield(.success(devices))

        #expect(await eventually { sut.model?.simulators == devices })
        #expect(watched.withLock { $0 } == 1)
    }

    @Test("SIGNAL_LOG_SOURCE=0 leaves the log source off, and nothing else does")
    func logSourceOffFromEnvironment() {
        let cases: [([String: String], Bool)] = [(["SIGNAL_LOG_SOURCE": "0"], false), (["SIGNAL_LOG_SOURCE": "1"], true), ([:], true)]
        for (environment, makesOne) in cases {
            #expect((LiveComposer.logSourceFactory(environment: environment, runner: ProcessRunner(), monitor: SimulatorMonitor(list: { [] })) != nil) == makesOne, "For \(environment)")
        }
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

    @Test("SIGTERM to the app sends every running child SIGTERM, then exits")
    func sigtermTerminatesChildren() async {
        let runner = ProcessRunner()
        let sut = AppDelegate(runner: runner)
        let exits = Mutex(0)
        let child = runner.lines("/bin/sleep", ["30"])
        defer { withExtendedLifetime(child) {}; signal(SIGTERM, SIG_DFL) }
        sut.listenForSIGTERM(exit: { exits.withLock { $0 += 1 } })

        kill(getpid(), SIGTERM)

        #expect(await eventually { exits.withLock { $0 } == 1 }, "Expected the app to exit")
        #expect(await eventually { runner.runningCount == 0 }, "Expected the child ended")
    }

    @Test("The event store is in Application Support, or in SIGNAL_EVENTS_DIR when set")
    func eventStoreLocation() {
        let applicationSupport = URL(fileURLWithPath: "/Users/someone/Library/Application Support")

        #expect(LiveComposer.eventStoreURL(environment: [:], applicationSupport: applicationSupport).path
            == "/Users/someone/Library/Application Support/Brim/events/events.sqlite")
        #expect(LiveComposer.eventStoreURL(environment: ["SIGNAL_EVENTS_DIR": "/tmp/run"], applicationSupport: applicationSupport).path
            == "/tmp/run/events.sqlite")
    }

    @Test("A relative SIGNAL_EVENTS_DIR is taken from the home directory, the app's container in the sandbox")
    func relativeEventsDirectory() {
        let home = URL(fileURLWithPath: "/Users/someone/Library/Containers/brim/Data", isDirectory: true)

        #expect(LiveComposer.eventStoreURL(environment: ["SIGNAL_EVENTS_DIR": "tmp/run"], home: home).path
            == "/Users/someone/Library/Containers/brim/Data/tmp/run/events.sqlite")
    }
}

// MARK: - Helpers

private extension AppDelegateTests {
    typealias Cleanup = () -> Void

    func makeSUT() -> (AppDelegate, NSStatusItem, Cleanup) {
        let (sut, _, statusItem, cleanup) = makeSUTWithPopoverSpy()
        return (sut, statusItem, cleanup)
    }

    func makeSUT(recorder: Recorder, hostContextSize: Int?, withLogSource: Bool = true) -> (AppDelegate, NSStatusItem, Cleanup) {
        var makeLogSource: (@MainActor () -> any HostContextSizeReceiving)?
        if withLogSource {
            makeLogSource = { recorder.record("make log source"); return LogSourceSpy(recorder: recorder) }
        }
        let dependencies = LiveDependencies(
            history: EventHistory(store: EventStoreStub(recorder: recorder)),
            makeLogSource: makeLogSource,
            readHostContextSize: { hostContextSize })
        let (sut, _, statusItem, cleanup) = makeSUTWithPopoverSpy(dependencies: dependencies)
        return (sut, statusItem, cleanup)
    }

    func makeSUTWithPopoverSpy(dependencies: LiveDependencies = LiveDependencies()) -> (AppDelegate, NSPopoverSpy, NSStatusItem, Cleanup) {
        let sut = AppDelegate()
        let popover = NSPopoverSpy()
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        sut.configure(statusItem: statusItem, popover: popover, makeDemo: { EventSourceStub() }, dependencies: dependencies)

        return (sut, popover, statusItem, { NSStatusBar.system.removeStatusItem(statusItem) })
    }

    func makeSessionStarted(_ session: SessionID) -> Event {
        Event(timestamp: Date().timeIntervalSince1970 * 1000, source: .probe, origin: Event.Origin(pid: 4242, process: "Notes"), payload: .sessionStarted(.init(session: session)))
    }

    /// Whether `condition` holds within a second, checking every few milliseconds.
    func eventually(_ condition: () -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + .seconds(1)
        while !condition() {
            guard ContinuousClock.now < deadline else { return false }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return true
    }

    func perform(_ item: NSMenuItem?) throws {
        let item = try #require(item)
        let action = try #require(item.action)
        #expect(NSApp.sendAction(action, to: item.target, from: item), "Expected \(item.title) to be handled")
    }

    /// What the store and the log source were asked to do, in order.
    final class Recorder: Sendable {
        private let recorded = Mutex<[String]>([])

        var calls: [String] { recorded.withLock { $0 } }

        func record(_ call: String) {
            recorded.withLock { $0.append(call) }
        }
    }

    /// An empty store that records its retrievals.
    final class EventStoreStub: EventStore {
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

    /// A log source that sends nothing and records the context sizes it's given.
    final class LogSourceSpy: HostContextSizeReceiving {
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

    /// A source that sends nothing.
    final class EventSourceStub: EventSource {
        let kind = Event.SourceKind.demo
        let events = AsyncStream<Event> { _ in }
        let healthUpdates = AsyncStream<SourceHealth> { _ in }

        func start() async {}
        func stop() async {}
    }

    class NSPopoverSpy: NSPopover {
        var showCallCount = 0
        var performCloseCallCount = 0
        var stubbedIsShown = false

        override var isShown: Bool { stubbedIsShown }

        override func show(relativeTo positioningRect: NSRect, of positioningView: NSView, preferredEdge: NSRectEdge) {
            showCallCount += 1
        }

        override func performClose(_ sender: Any?) {
            performCloseCallCount += 1
        }
    }
}
