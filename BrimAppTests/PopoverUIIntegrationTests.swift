import AppKit
import BrimCore
import Synchronization
import XCTest

@testable import BrimApp

@MainActor
final class PopoverUIIntegrationTests: XCTestCase {
    func test_open_showsTheSessionsAsTheyAreAndFollowsThemWhileOpen() {
        let (sut, popover, tracking, _) = makeSUT()

        sut.open()
        XCTAssertEqual(popover.content.arrangedSubviews.count, 1, "Expected the nothing to watch card")
        tracking.apply(makeSessionStarted("s1"))

        XCTAssertEqual(listedApps(in: popover), ["Notes"])
    }

    func test_close_stopsPresentingTheChangesUntilOpeningCatchesUp() {
        let (sut, popover, tracking, _) = makeSUT()
        sut.open()
        sut.close()

        tracking.apply(makeSessionStarted("s1"))
        guard case .live(.empty, _) = popover.content.shown else {
            return XCTFail("Expected the empty state still, as when it closed, got \(String(describing: popover.content.shown))")
        }

        sut.open()
        XCTAssertEqual(listedApps(in: popover), ["Notes"])
    }

    func test_newSession_growsTheOpenPanelKeepingItsTopUnderTheItem() {
        let (sut, _, tracking, _) = makeSUT()
        tracking.apply(makeSessionStarted("s1"))
        tracking.apply(makeSessionStarted("s2"))
        sut.open()
        let before = sut.panel.frame

        tracking.apply(makeSessionStarted("s3"))

        XCTAssertGreaterThan(sut.panel.frame.height, before.height)
        XCTAssertEqual(sut.panel.frame.maxY, before.maxY)
    }

    func test_navigating_animatesThePanelToTheNewScreensHeightKeepingItsTopUnderTheItem() throws {
        let (sut, popover, tracking, time) = makeSUT()
        tracking.apply(makeSessionStarted("s1"))
        tracking.apply(makeSessionStarted("s2"))
        sut.open()
        let before = sut.panel.frame

        try XCTUnwrap(sessionRows(in: popover).first).press()

        let height = fittingFrame(of: sut, popover).height
        XCTAssertNotEqual(height, before.height)
        XCTAssertEqual(sut.panel.frame, before)
        time.advance(by: 1)
        XCTAssertEqual(sut.panel.frame.height, height)
        XCTAssertEqual(sut.panel.frame.maxY, before.maxY)
    }

    func test_changeOnTheSameScreen_afterNavigatingSizesThePanelAtOnce() throws {
        let (sut, popover, tracking, time) = makeSUT()
        tracking.apply(makeSessionStarted("s1"))
        tracking.apply(makeSessionStarted("s2"))
        sut.open()
        try XCTUnwrap(sessionRows(in: popover).first).press()
        time.advance(by: 1)
        XCTAssertEqual(sut.panel.frame.size, fittingFrame(of: sut, popover).size)
        XCTAssertFalse(sut.isAnimating, "Expected the spring settled, as until then a new size becomes its end")
        let before = sut.panel.frame

        tracking.togglePause()

        XCTAssertGreaterThan(sut.panel.frame.height, before.height)
        XCTAssertEqual(sut.panel.frame.height, fittingFrame(of: sut, popover).height)
    }

    func test_escape_onTheLiveScreenClosesThePanel() {
        let (sut, _, tracking, _) = makeSUT()
        sut.open()

        withExtendedLifetime(tracking) { sut.panel.cancelOperation(nil) }

        XCTAssertFalse(sut.isShown)
    }

    func test_escape_onTheEndedSessionsGoesBackAndLeavesThePanelOpen() {
        let (sut, _, tracking, _) = makeSUT()
        sut.open()
        tracking.popover.showEndedSessions()

        sut.panel.cancelOperation(nil)

        XCTAssertFalse(tracking.popover.navigation.isShowingEndedSessions)
        XCTAssertTrue(sut.isShown)
    }

    func test_pauseButton_pausesAndResumesAndTheBannersResumeResumes() {
        let (sut, popover, tracking, _) = makeSUT()
        sut.open()

        popover.header.pauseButton.performClick(nil)
        XCTAssertNotNil(tracking.popoverState.pausedAt)
        popover.header.pauseButton.performClick(nil)
        XCTAssertNil(tracking.popoverState.pausedAt)

        popover.header.pauseButton.performClick(nil)
        XCTAssertFalse(popover.banner.isHidden)

        popover.banner.resume.performClick(nil)
        XCTAssertNil(tracking.popoverState.pausedAt)
        XCTAssertTrue(popover.banner.isHidden)
    }

    func test_sessionRow_selectsItsSessionAndTheBackButtonGoesBack() throws {
        let (sut, popover, tracking, _) = makeSUT()
        tracking.apply(makeSessionStarted("s1"))
        tracking.apply(makeSessionStarted("s2"))
        sut.open()

        try XCTUnwrap(sessionRows(in: popover).first).press()
        XCTAssertNotNil(tracking.popover.navigation.selectedSession)

        try XCTUnwrap(popover.content.arrangedSubviews.first as? NSButton).performClick(nil)
        XCTAssertNil(tracking.popover.navigation.selectedSession)
    }

    func test_clearName_inTheShownSessionsMenuClearsTheNameTheUserGaveIt() throws {
        let (sut, popover, tracking, _) = makeSUT()
        tracking.apply(makeSessionStarted("s1"))
        let key = try XCTUnwrap(tracking.popoverState.sessions.screen.sessions.first?.key)
        tracking.popover.rename(key, to: "Checkout")
        tracking.popover.select(key)
        sut.open()

        let menu = try actionsMenu(in: popover)
        menu.performActionForItem(at: try XCTUnwrap(menu.items.firstIndex { $0.title == "Clear Name" }))

        XCTAssertNil(tracking.popover.name(for: key))
    }

    func test_renameSession_inARowsMenuOpensTheSessionEditingItsTitleAndTypingAndReturnNameIt() throws {
        let (sut, popover, tracking, _) = makeSUT()
        tracking.apply(makeSessionStarted("s1"))
        tracking.apply(makeSessionStarted("s2"))
        sut.open()

        let row = try XCTUnwrap(sessionRows(in: popover).last)
        try XCTUnwrap(row.menu).performActionForItem(at: 0)
        let editor = try XCTUnwrap(sut.panel.firstResponder as? NSTextView)
        XCTAssertTrue(editor.delegate === renameField(in: popover))
        editor.insertText("Checkout", replacementRange: NSRange(location: 0, length: 0))
        editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))

        XCTAssertEqual(tracking.popover.navigation.selectedSession, row.key)
        XCTAssertEqual(tracking.popover.name(for: row.key), "Checkout")
        XCTAssertNil(tracking.popover.navigation.renamingSession)
        XCTAssertNil(renameField(in: popover))
    }

    func test_escape_whileRenamingCancelsTheEditAndLeavesThePanelOpenOnItsScreen() throws {
        let (sut, popover, tracking, _) = makeSUT()
        tracking.apply(makeSessionStarted("s1"))
        let key = try XCTUnwrap(tracking.popoverState.sessions.screen.sessions.first?.key)
        tracking.popover.select(key)
        sut.open()
        try XCTUnwrap(focusView(in: popover)).onAction(.rename)

        let editor = try XCTUnwrap(sut.panel.firstResponder as? NSTextView)
        editor.insertText("Draft", replacementRange: NSRange(location: 0, length: 0))
        editor.doCommand(by: #selector(NSResponder.cancelOperation(_:)))

        XCTAssertTrue(sut.isShown)
        XCTAssertNil(tracking.popover.navigation.renamingSession)
        XCTAssertNil(tracking.popover.name(for: key))
        XCTAssertNotNil(focusView(in: popover))
        XCTAssertNil(renameField(in: popover))
    }

    func test_firstTile_endsTheListsFilterAndEachOpeningStartsUnfiltered() throws {
        let (sut, popover, tracking, _) = makeSUT()
        tracking.apply(makeSessionStarted("s1"))
        sut.open()
        tracking.popover.filter(.critical)

        try XCTUnwrap(descendants(of: popover.content).compactMap { $0 as? SummaryTileView }.first).press()
        XCTAssertNil(tracking.popover.navigation.sessionFilter)

        tracking.popover.filter(.critical)
        sut.close()
        sut.open()
        XCTAssertNil(tracking.popover.navigation.sessionFilter)
    }

    func test_emptyStateCards_readTheHostModelAndHandTheirLinksToTheSystem() throws {
        let opened = Mutex<[String]>([])
        let dependencies = AppDependencies(
            hostModel: { HostModel(majorVersion: 27, minorVersion: 1, availability: .unavailable(.modelNotReady)) },
            openAppleIntelligenceSettings: { opened.withLock { $0.append("settings") } },
            openSimulator: { opened.withLock { $0.append("simulator") } })
        let (sut, popover, tracking, _) = makeSUT(dependencies: dependencies)

        try withExtendedLifetime(tracking) {
            sut.open()
            try XCTUnwrap(button(titled: "Open Apple Intelligence & Siri Settings", in: popover.content)).performClick(nil)
            try XCTUnwrap(button(titled: "Open Simulator", in: popover.content)).performClick(nil)
        }

        XCTAssertEqual(opened.withLock { $0 }, ["settings", "simulator"])
        XCTAssertEqual(popover.header.hostModel.stringValue, "macOS 27.1 model")
    }

    func test_close_letsThePanelItsPopoverAndTheTrackingBeReleasedOnceLetGo() throws {
        let (sut, popover, tracking, _) = makeSUT()
        sut.open()
        tracking.apply(makeSessionStarted("s1"))
        tracking.popover.select(try XCTUnwrap(tracking.popoverState.sessions.screen.sessions.first).key)
        popover.content.onBack()

        sut.close()
    }

    func test_relaunchButton_onAnAppCardRelaunchesTheAppWithTheProbeShowingAFailureUnderItsHeadUntilDismiss() async throws {
        let launched = Launches()
        let (sut, popover, tracking, _) = makeSUT(dependencies: AppDependencies(relaunching: failingRelaunch(recording: launched)))
        await startSessionOnABootedSimulator(tracking)
        sut.open()

        try XCTUnwrap(relaunchButton(in: popover)).performClick(nil)

        // The launch runs in a task of its own, off the main actor, and its failure comes back on a later turn.
        let failed = await eventually { relaunchFailure(in: popover) != nil }
        XCTAssertTrue(failed, "Expected the relaunch's failure shown")
        XCTAssertEqual(launched.calls, ["com.example.Notes \(simulatorUDID) false"])
        try XCTUnwrap(relaunchFailure(in: popover).flatMap { descendants(of: $0).compactMap { $0 as? NSButton }.first }).performClick(nil)
        XCTAssertNil(relaunchFailure(in: popover))
        XCTAssertEqual(relaunchButton(in: popover)?.isEnabled, true)
    }

    func test_relaunchWithProbe_inTheShownSessionsMenuRelaunchesItsApp() async throws {
        let launched = Launches()
        let (sut, popover, tracking, _) = makeSUT(dependencies: AppDependencies(relaunching: failingRelaunch(recording: launched)))
        await startSessionOnABootedSimulator(tracking)
        tracking.popover.select(try XCTUnwrap(tracking.popoverState.sessions.screen.sessions.first?.key))
        sut.open()

        let menu = try actionsMenu(in: popover)
        menu.performActionForItem(at: try XCTUnwrap(menu.items.firstIndex { $0.title == "Relaunch Notes with Probe" }))

        // The launch runs in a task of its own, off the main actor.
        let called = await eventually { !launched.calls.isEmpty }
        XCTAssertTrue(called, "Expected the app launched")
        XCTAssertEqual(launched.calls, ["com.example.Notes \(simulatorUDID) false"])
    }

    // MARK: - Helpers

    private func makeSUT(
        dependencies: AppDependencies = AppDependencies(), file: StaticString = #filePath, line: UInt = #line
    ) -> (sut: MenuBarPanelController, popover: PopoverViewController, tracking: Tracking, time: ManualAnimationClock) {
        let (sut, popover, tracking, time) = makePopoverPanel(dependencies: dependencies, file: file, line: line)
        trackForMemoryLeaks(tracking, file: file, line: line)
        return (sut, popover, tracking, time)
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
    private func startSessionOnABootedSimulator(_ tracking: Tracking, file: StaticString = #filePath, line: UInt = #line) async {
        let (updates, monitor) = AsyncStream<[SimulatorDevice]>.makeStream()
        tracking.watchSimulators(updates)
        monitor.yield([
            SimulatorDevice(
                udid: simulatorUDID, name: "iPhone 17 Pro", state: "Booted", isAvailable: true, deviceTypeIdentifier: nil,
                runtime: SimulatorRuntime(identifier: "com.apple.CoreSimulator.SimRuntime.iOS-27-1"))
        ])
        // The tracking reads the simulators in a task of its own.
        let watched = await eventually { !tracking.popoverState.simulators.isEmpty }
        XCTAssertTrue(watched, "Expected the simulator watched", file: file, line: line)
        tracking.apply(
            Event(
                timestamp: Date().timeIntervalSince1970 * 1000, source: .probe,
                origin: Event.Origin(udid: simulatorUDID, pid: 4242, bundleID: "com.example.Notes", process: "Notes"),
                payload: .sessionStarted(.init(session: "s1"))))
    }

    private func fittingFrame(of sut: MenuBarPanelController, _ popover: PopoverViewController) -> NSRect {
        sut.panel.frameRect(forContentRect: NSRect(origin: .zero, size: popover.view.fittingSize))
    }

    private func sessionRows(in popover: PopoverViewController) -> [SessionListRowView] {
        descendants(of: popover.content).compactMap { $0 as? SessionListRowView }
    }

    private func actionsMenu(in popover: PopoverViewController) throws -> NSMenu {
        let focus = try XCTUnwrap(focusView(in: popover))
        return try XCTUnwrap(descendants(of: focus).compactMap { $0 as? SessionActionsButton }.first).actionsMenu()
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
