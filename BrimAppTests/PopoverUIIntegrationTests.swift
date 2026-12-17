import AppKit
import BrimCore
import Synchronization
import Testing

@testable import BrimApp

@MainActor
struct PopoverUIIntegrationTests {
    @Test("Opening shows the sessions as they are, and while open the popover follows them")
    func followsTheModelWhileOpen() throws {
        let (_, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }

        try open()
        #expect(popover.content.arrangedSubviews.count == 1, "Expected the nothing to watch card")
        tracking.apply(makeSessionStarted("s1"))

        #expect(listedApps(in: popover) == ["Notes"])
    }

    @Test("While closed the popover isn't presented; opening catches it up")
    func presentsOnlyWhileOpen() throws {
        let (sut, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        try open()
        sut.close()

        tracking.apply(makeSessionStarted("s1"))
        guard case .live(.empty, _) = popover.content.shown else {
            Issue.record("Expected the empty state still, as when it closed, got \(String(describing: popover.content.shown))")
            return
        }

        try open()
        #expect(listedApps(in: popover) == ["Notes"])
    }

    @Test("An open panel grows with its content, its top edge staying under the status item")
    func growsFromItsTop() throws {
        let (sut, _, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        tracking.apply(makeSessionStarted("s1"))
        tracking.apply(makeSessionStarted("s2"))
        try open()
        let before = sut.panel.frame

        tracking.apply(makeSessionStarted("s3"))

        #expect(sut.panel.frame.height > before.height)
        #expect(sut.panel.frame.maxY == before.maxY)
    }

    @Test("Navigating animates the panel to the new screen's height, its top edge staying under the status item")
    func navigationAnimatesTheHeight() async throws {
        let (sut, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        tracking.apply(makeSessionStarted("s1"))
        tracking.apply(makeSessionStarted("s2"))
        try open()
        let before = sut.panel.frame

        try #require(descendants(of: popover.content).compactMap { $0 as? SessionListRowView }.first).press()

        let height = sut.panel.frameRect(forContentRect: NSRect(origin: .zero, size: popover.view.fittingSize)).height
        #expect(height != before.height)
        #expect(sut.panel.frame == before)
        #expect(await eventually { sut.panel.frame.height == height })
        #expect(sut.panel.frame.maxY == before.maxY)
    }

    @Test("After navigating, a change on the same screen sizes the panel at once")
    func sameScreenAfterNavigating() async throws {
        let (sut, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        tracking.apply(makeSessionStarted("s1"))
        tracking.apply(makeSessionStarted("s2"))
        try open()
        try #require(descendants(of: popover.content).compactMap { $0 as? SessionListRowView }.first).press()
        #expect(
            await eventually {
                sut.panel.frame.size == sut.panel.frameRect(forContentRect: NSRect(origin: .zero, size: popover.view.fittingSize)).size
            })
        // Until the spring has settled, a new size becomes its end.
        #expect(await eventually { !sut.isAnimating })
        let before = sut.panel.frame

        tracking.togglePause()

        #expect(sut.panel.frame.height > before.height)
        #expect(sut.panel.frame.height == sut.panel.frameRect(forContentRect: NSRect(origin: .zero, size: popover.view.fittingSize)).height)
    }

    @Test("Escape closes the panel on the live screen")
    func escapeOnLiveCloses() throws {
        let (sut, _, _, open, cleanup) = makeSUT()
        defer { cleanup() }
        try open()

        sut.panel.cancelOperation(nil)

        #expect(!sut.isShown)
    }

    @Test("Escape goes back from the ended sessions and leaves the panel open")
    func escapeOnEndedGoesBack() throws {
        let (sut, _, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        try open()
        tracking.popover.showEndedSessions()

        sut.panel.cancelOperation(nil)

        #expect(!tracking.popover.navigation.isShowingEndedSessions)
        #expect(sut.isShown)
    }

    @Test("The pause button pauses and resumes, and the banner's Resume resumes")
    func pauseAndResume() async throws {
        let (_, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        try open()

        popover.header.pauseButton.performClick(nil)
        #expect(tracking.popoverState.pausedAt != nil)
        popover.header.pauseButton.performClick(nil)
        #expect(tracking.popoverState.pausedAt == nil)

        popover.header.pauseButton.performClick(nil)
        #expect(!popover.banner.isHidden)

        popover.banner.resume.performClick(nil)
        #expect(tracking.popoverState.pausedAt == nil)
        #expect(await eventually { popover.banner.isHidden })
    }

    @Test("A session row selects its session, and the back button goes back")
    func selectAndGoBack() throws {
        let (_, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        tracking.apply(makeSessionStarted("s1"))
        tracking.apply(makeSessionStarted("s2"))
        try open()

        try #require(descendants(of: popover.content).compactMap { $0 as? SessionListRowView }.first).press()
        #expect(tracking.popover.navigation.selectedSession != nil)

        try #require(popover.content.arrangedSubviews.first as? NSButton).performClick(nil)
        #expect(tracking.popover.navigation.selectedSession == nil)
    }

    @Test("Clear Name in the shown session's menu clears the name the user gave it")
    func clearName() throws {
        let (_, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        tracking.apply(makeSessionStarted("s1"))
        let key = try #require(tracking.popoverState.sessions.screen.sessions.first?.key)
        tracking.popover.rename(key, to: "Checkout")
        tracking.popover.select(key)
        try open()

        let focus = try #require(focusView(in: popover))
        let menu = try #require(descendants(of: focus).compactMap { $0 as? SessionActionsButton }.first).actionsMenu()
        menu.performActionForItem(at: try #require(menu.items.firstIndex { $0.title == "Clear Name" }))

        #expect(tracking.popover.name(for: key) == nil)
    }

    @Test("Rename Session… in a row's menu opens the session editing its title; typing and Return name it")
    func renameFromARow() throws {
        let (sut, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        tracking.apply(makeSessionStarted("s1"))
        tracking.apply(makeSessionStarted("s2"))
        try open()

        let row = try #require(descendants(of: popover.content).compactMap { $0 as? SessionListRowView }.last)
        try #require(row.menu).performActionForItem(at: 0)
        let editor = try #require(sut.panel.firstResponder as? NSTextView)
        #expect(editor.delegate === renameField(in: popover))
        editor.insertText("Checkout", replacementRange: NSRange(location: 0, length: 0))
        editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))

        #expect(tracking.popover.navigation.selectedSession == row.key)
        #expect(tracking.popover.name(for: row.key) == "Checkout")
        #expect(tracking.popover.navigation.renamingSession == nil)
        #expect(renameField(in: popover) == nil)
    }

    @Test("Escape while renaming cancels the edit and leaves the panel open on its screen")
    func escapeWhileRenaming() throws {
        let (sut, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        tracking.apply(makeSessionStarted("s1"))
        tracking.popover.select(try #require(tracking.popoverState.sessions.screen.sessions.first).key)
        try open()
        try #require(focusView(in: popover)).onAction(.rename)

        let editor = try #require(sut.panel.firstResponder as? NSTextView)
        editor.insertText("Draft", replacementRange: NSRange(location: 0, length: 0))
        editor.doCommand(by: #selector(NSResponder.cancelOperation(_:)))

        #expect(sut.isShown)
        #expect(tracking.popover.navigation.renamingSession == nil)
        #expect(tracking.popover.name(for: try #require(tracking.popoverState.sessions.screen.sessions.first).key) == nil)
        #expect(focusView(in: popover) != nil)
        #expect(renameField(in: popover) == nil)
    }

    @Test("The first tile ends the list's filter, and each opening starts unfiltered")
    func tileFilter() throws {
        let (sut, popover, tracking, open, cleanup) = makeSUT()
        defer { cleanup() }
        tracking.apply(makeSessionStarted("s1"))
        try open()
        tracking.popover.filter(.critical)

        try #require(descendants(of: popover.content).compactMap { $0 as? SummaryTileView }.first).press()
        #expect(tracking.popover.navigation.sessionFilter == nil)

        tracking.popover.filter(.critical)
        sut.close()
        try open()
        #expect(tracking.popover.navigation.sessionFilter == nil)
    }

    @Test("The empty state's cards read the host model and hand their links to the system")
    func emptyStateActions() throws {
        let opened = Mutex<[String]>([])
        let dependencies = AppDependencies(
            hostModel: { HostModel(majorVersion: 27, minorVersion: 1, availability: .unavailable(.modelNotReady)) },
            openAppleIntelligenceSettings: { opened.withLock { $0.append("settings") } },
            openSimulator: { opened.withLock { $0.append("simulator") } })
        let (_, popover, _, open, cleanup) = makeSUT(dependencies: dependencies)
        defer { cleanup() }
        try open()

        try #require(button(titled: "Open Apple Intelligence & Siri Settings", in: popover.content)).performClick(nil)
        try #require(button(titled: "Open Simulator", in: popover.content)).performClick(nil)

        #expect(opened.withLock { $0 } == ["settings", "simulator"])
        #expect(popover.header.hostModel.stringValue == "macOS 27.1 model")
    }

    @Test("Once closed and let go, the panel, its popover and the tracking are released")
    func releasesEverythingOnceLetGo() throws {
        weak var weakPanel: MenuBarPanelController?
        weak var weakPopover: PopoverViewController?
        weak var weakTracking: Tracking?
        try autoreleasepool {
            let (sut, popover, tracking, open, cleanup) = makeSUT()
            try open()
            tracking.apply(makeSessionStarted("s1"))
            tracking.popover.select(try #require(tracking.popoverState.sessions.screen.sessions.first).key)
            popover.content.onBack()
            cleanup()
            (weakPanel, weakPopover, weakTracking) = (sut, popover, tracking)
        }

        #expect(weakPanel == nil, "Expected the panel released")
        #expect(weakPopover == nil, "Expected the popover released")
        #expect(weakTracking == nil, "Expected the tracking released")
    }

    @Test("An app card's relaunch button relaunches the app with the probe; a failure shows under its head until Dismiss")
    func relaunchFromTheAppCard() async throws {
        let launched = Launches()
        let (_, popover, tracking, open, cleanup) = makeSUT(relaunching: failingRelaunch(recording: launched))
        defer { cleanup() }
        try await startSessionOnABootedSimulator(tracking)
        try open()

        try #require(relaunchButton(in: popover)).performClick(nil)

        #expect(await eventually { relaunchFailure(in: popover) != nil })
        #expect(launched.calls == ["com.example.Notes \(simulatorUDID) false"])
        try #require(relaunchFailure(in: popover).flatMap { descendants(of: $0).compactMap { $0 as? NSButton }.first }).performClick(nil)
        #expect(relaunchFailure(in: popover) == nil)
        #expect(relaunchButton(in: popover)?.isEnabled == true)
    }

    @Test("Relaunch with Probe in the shown session's menu relaunches its app")
    func relaunchFromTheMenu() async throws {
        let launched = Launches()
        let (_, popover, tracking, open, cleanup) = makeSUT(relaunching: failingRelaunch(recording: launched))
        defer { cleanup() }
        try await startSessionOnABootedSimulator(tracking)
        tracking.popover.select(try #require(tracking.popoverState.sessions.screen.sessions.first?.key))
        try open()

        let focus = try #require(focusView(in: popover))
        let menu = try #require(descendants(of: focus).compactMap { $0 as? SessionActionsButton }.first).actionsMenu()
        menu.performActionForItem(at: try #require(menu.items.firstIndex { $0.title == "Relaunch Notes with Probe" }))

        #expect(await eventually { !launched.calls.isEmpty })
        #expect(launched.calls == ["com.example.Notes \(simulatorUDID) false"])
    }

    // MARK: - Helpers

    private func makeSUT(dependencies: AppDependencies = AppDependencies(), relaunching: ProbeRelaunchConfiguration = .unavailable) -> (
        sut: MenuBarPanelController, popover: PopoverViewController, tracking: Tracking, open: () throws -> Void, cleanup: () -> Void
    ) {
        let tracking = Tracking(
            menuBar: MenuBarGlyphViewDummy(), history: NullEventArchive(), names: NullSessionNamesStore(), settings: NullSettingsStore(),
            inspectorView: NullInspectorViewStore(), exportFiles: AtomicFileWriter(), relaunching: relaunching, storeFailed: { _ in })
        let sut = PopoverComposer.panel(tracking: tracking, dependencies: dependencies)
        sut.motion = MotionPlayer(reduceMotion: { false })
        tracking.onChange = { [weak sut] in sut?.refresh() }
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        placeUnderTheMenuBar(statusItem)
        let open = {
            let button = try #require(statusItem.button)
            if !sut.isShown { sut.toggle(under: button) }
        }
        return (
            sut, sut.content as! PopoverViewController, tracking, open,
            {
                // The panel holds the tracking weakly, as the app delegate owns it.
                withExtendedLifetime(tracking) { sut.close() }
                NSStatusBar.system.removeStatusItem(statusItem)
            }
        )
    }

    private final class Launches: Sendable {
        private let recorded = Mutex<[String]>([])

        var calls: [String] { recorded.withLock { $0 } }

        func record(_ launch: String) {
            recorded.withLock { $0.append(launch) }
        }
    }

    private let simulatorUDID = "3AC75E3C-D6ED-4E8E-B42E-09A1A9D63B0A"

    /// The probe ready, each launch recorded and then failing.
    private func failingRelaunch(recording launched: Launches) -> ProbeRelaunchConfiguration {
        ProbeRelaunchConfiguration(
            probeServerIsOn: true, probeIsBundled: true,
            launch: { bundleID, udid, captureText in
                launched.record("\(bundleID) \(udid) \(captureText)")
                throw CancellationError()
            },
            relaunched: { _, _ in })
    }

    /// A session of Notes on a simulator the tracking sees booted.
    private func startSessionOnABootedSimulator(_ tracking: Tracking) async throws {
        let (updates, monitor) = AsyncStream<[SimulatorDevice]>.makeStream()
        tracking.watchSimulators(updates)
        monitor.yield([
            SimulatorDevice(
                udid: simulatorUDID, name: "iPhone 17 Pro", state: "Booted", isAvailable: true, deviceTypeIdentifier: nil,
                runtime: SimulatorRuntime(identifier: "com.apple.CoreSimulator.SimRuntime.iOS-27-1"))
        ])
        try #require(await eventually { !tracking.popoverState.simulators.isEmpty })
        tracking.apply(
            Event(
                timestamp: Date().timeIntervalSince1970 * 1000, source: .probe,
                origin: Event.Origin(udid: simulatorUDID, pid: 4242, bundleID: "com.example.Notes", process: "Notes"),
                payload: .sessionStarted(.init(session: "s1"))))
    }

    private func relaunchButton(in popover: PopoverViewController) -> RelaunchButton? {
        descendants(of: popover.content).lazy.compactMap { $0 as? RelaunchButton }.first
    }

    private func relaunchFailure(in popover: PopoverViewController) -> RelaunchFailureLine? {
        descendants(of: popover.content).lazy.compactMap { $0 as? RelaunchFailureLine }.first
    }

    private func renameField(in popover: PopoverViewController) -> RenameField? {
        popover.content.arrangedSubviews.lazy.compactMap { ($0 as? FocusView)?.renameField }.first
    }

    private func listedApps(in popover: PopoverViewController) -> [String] {
        guard case .live(.overview(let overview), _) = popover.content.shown, popover.content.arrangedSubviews.first is SessionListView else {
            return []
        }
        return overview.groups.flatMap(\.apps).map(\.appName)
    }

    private func focusView(in popover: PopoverViewController) -> FocusView? {
        popover.content.arrangedSubviews.lazy.compactMap { $0 as? FocusView }.first
    }
}
