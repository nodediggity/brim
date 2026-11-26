@testable import BrimApp
import AppKit
import BrimCore
import Synchronization
import Testing

@MainActor
struct PopoverUIIntegrationTests {
    @Test("Opening shows the model as it is, and while open the popover follows it")
    func followsTheModelWhileOpen() throws {
        let (_, popover, model, open, cleanup) = makeSUT()
        defer { cleanup() }

        try open()
        #expect(popover.content.arrangedSubviews.count == 1, "Expected the nothing to watch card")
        model.apply(makeSessionStarted("s1"))

        #expect(listedApps(in: popover) == ["Notes"])
    }

    @Test("While closed the popover isn't presented; opening catches it up")
    func presentsOnlyWhileOpen() throws {
        let (sut, popover, model, open, cleanup) = makeSUT()
        defer { cleanup() }
        try open()
        sut.close()

        model.apply(makeSessionStarted("s1"))
        guard case .live(.empty, _) = popover.content.shown else {
            Issue.record("Expected the empty state still, as when it closed, got \(String(describing: popover.content.shown))")
            return
        }

        try open()
        #expect(listedApps(in: popover) == ["Notes"])
    }

    @Test("An open panel grows with its content, its top edge staying under the status item")
    func growsFromItsTop() throws {
        let (sut, _, model, open, cleanup) = makeSUT()
        defer { cleanup() }
        model.apply(makeSessionStarted("s1"))
        model.apply(makeSessionStarted("s2"))
        try open()
        let before = sut.panel.frame

        model.apply(makeSessionStarted("s3"))

        #expect(sut.panel.frame.height > before.height)
        #expect(sut.panel.frame.maxY == before.maxY)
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
        let (sut, _, model, open, cleanup) = makeSUT()
        defer { cleanup() }
        try open()
        model.showEndedSessions()

        sut.panel.cancelOperation(nil)

        #expect(!model.isShowingEndedSessions)
        #expect(sut.isShown)
    }

    @Test("The pause button pauses and resumes, and the banner's Resume resumes")
    func pauseAndResume() throws {
        let (_, popover, model, open, cleanup) = makeSUT()
        defer { cleanup() }
        try open()

        popover.header.pauseButton.performClick(nil)
        #expect(model.isPaused)
        popover.header.pauseButton.performClick(nil)
        #expect(!model.isPaused)

        popover.header.pauseButton.performClick(nil)
        #expect(!popover.banner.isHidden)

        popover.banner.resume.performClick(nil)
        #expect(!model.isPaused)
        #expect(popover.banner.isHidden)
    }

    @Test("A session row selects its session, and the back button goes back")
    func selectAndGoBack() throws {
        let (_, popover, model, open, cleanup) = makeSUT()
        defer { cleanup() }
        model.apply(makeSessionStarted("s1"))
        model.apply(makeSessionStarted("s2"))
        try open()

        try #require(descendants(of: popover.content).compactMap { $0 as? SessionListRowView }.first).press()
        #expect(model.selectedSession != nil)

        try #require(popover.content.arrangedSubviews.first as? NSButton).performClick(nil)
        #expect(model.selectedSession == nil)
    }

    @Test("Clear Name in the shown session's menu clears the name the user gave it")
    func clearName() throws {
        let (_, popover, model, open, cleanup) = makeSUT()
        defer { cleanup() }
        model.apply(makeSessionStarted("s1"))
        let key = try #require(model.aggregator.sessionsByRecentActivity.first?.key)
        model.rename(key, to: "Checkout")
        model.select(key)
        try open()

        let focus = try #require(focusView(in: popover))
        let menu = try #require(descendants(of: focus).compactMap { $0 as? SessionActionsButton }.first).actionsMenu()
        menu.performActionForItem(at: try #require(menu.items.firstIndex { $0.title == "Clear Name" }))

        #expect(model.name(for: key) == nil)
    }

    @Test("Rename Session… in a row's menu opens the session editing its title; typing and Return name it")
    func renameFromARow() throws {
        let (sut, popover, model, open, cleanup) = makeSUT()
        defer { cleanup() }
        model.apply(makeSessionStarted("s1"))
        model.apply(makeSessionStarted("s2"))
        try open()

        let row = try #require(descendants(of: popover.content).compactMap { $0 as? SessionListRowView }.last)
        try #require(row.menu).performActionForItem(at: 0)
        let editor = try #require(sut.panel.firstResponder as? NSTextView)
        #expect(editor.delegate === renameField(in: popover))
        editor.insertText("Checkout", replacementRange: NSRange(location: 0, length: 0))
        editor.doCommand(by: #selector(NSResponder.insertNewline(_:)))

        #expect(model.selectedSession == row.key)
        #expect(model.name(for: row.key) == "Checkout")
        #expect(model.renamingSession == nil)
        #expect(renameField(in: popover) == nil)
    }

    @Test("Escape while renaming cancels the edit and leaves the panel open on its screen")
    func escapeWhileRenaming() throws {
        let (sut, popover, model, open, cleanup) = makeSUT()
        defer { cleanup() }
        model.apply(makeSessionStarted("s1"))
        model.select(try #require(model.aggregator.sessionsByRecentActivity.first).key)
        try open()
        try #require(focusView(in: popover)).onAction(.rename)

        let editor = try #require(sut.panel.firstResponder as? NSTextView)
        editor.insertText("Draft", replacementRange: NSRange(location: 0, length: 0))
        editor.doCommand(by: #selector(NSResponder.cancelOperation(_:)))

        #expect(sut.isShown)
        #expect(model.renamingSession == nil)
        #expect(model.name(for: try #require(model.aggregator.sessionsByRecentActivity.first).key) == nil)
        #expect(focusView(in: popover) != nil)
        #expect(renameField(in: popover) == nil)
    }

    @Test("The first tile ends the list's filter, and each opening starts unfiltered")
    func tileFilter() throws {
        let (sut, popover, model, open, cleanup) = makeSUT()
        defer { cleanup() }
        model.apply(makeSessionStarted("s1"))
        try open()
        model.filter(.critical)

        try #require(descendants(of: popover.content).compactMap { $0 as? SummaryTileView }.first).press()
        #expect(model.sessionFilter == nil)

        model.filter(.critical)
        sut.close()
        try open()
        #expect(model.sessionFilter == nil)
    }

    @Test("Debug's demo items start and stop the demo")
    func debugStartsAndStopsTheDemo() throws {
        let (_, popover, model, open, cleanup) = makeSUT()
        defer { cleanup() }
        try open()

        popover.menuRows.debugMenu.performActionForItem(at: 0)
        #expect(model.isDemoRunning)
        #expect(popover.menuRows.debugMenu.items.first?.title == "Restart Demo")

        popover.menuRows.debugMenu.performActionForItem(at: 1)
        #expect(!model.isDemoRunning)
    }

    @Test("The empty state's cards read the host model and hand their links to the system")
    func emptyStateActions() throws {
        let opened = Mutex<[String]>([])
        let dependencies = LiveDependencies(
            hostModel: { HostModel(majorVersion: 27, minorVersion: 1, availability: .unavailable(.modelNotReady)) },
            openSettings: { opened.withLock { $0.append("settings") } },
            openSimulator: { opened.withLock { $0.append("simulator") } })
        let (_, popover, _, open, cleanup) = makeSUT(dependencies: dependencies)
        defer { cleanup() }
        try open()

        try #require(button(titled: "Open Apple Intelligence & Siri Settings", in: popover.content)).performClick(nil)
        try #require(button(titled: "Open Simulator", in: popover.content)).performClick(nil)

        #expect(opened.withLock { $0 } == ["settings", "simulator"])
        #expect(popover.header.hostModel.stringValue == "macOS 27.1 model")
    }

    // MARK: - Helpers

    private func makeSUT(dependencies: LiveDependencies = LiveDependencies()) -> (
        sut: MenuBarPanelController, popover: PopoverViewController, model: LiveModel, open: () throws -> Void, cleanup: () -> Void
    ) {
        let model = LiveModel(menuBar: GlyphViewStub(), makeDemo: { EventSourceStub() })
        let sut = PopoverComposer.panel(model: model, dependencies: dependencies)
        let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        placeUnderTheMenuBar(statusItem)
        let open = {
            let button = try #require(statusItem.button)
            if !sut.isShown { sut.toggle(under: button) }
        }
        return (sut, sut.content as! PopoverViewController, model, open, {
            // The panel holds the model weakly, as the app delegate owns it.
            withExtendedLifetime(model) { sut.close() }
            NSStatusBar.system.removeStatusItem(statusItem)
        })
    }

    private func renameField(in popover: PopoverViewController) -> RenameField? {
        popover.content.arrangedSubviews.lazy.compactMap { ($0 as? FocusView)?.renameField }.first
    }

    /// The app names of the listed sessions' cards.
    private func listedApps(in popover: PopoverViewController) -> [String] {
        guard case let .live(.overview(overview), _) = popover.content.shown, popover.content.arrangedSubviews.first is SessionListView else { return [] }
        return overview.groups.flatMap(\.apps).map(\.appName)
    }

    private func focusView(in popover: PopoverViewController) -> FocusView? {
        popover.content.arrangedSubviews.lazy.compactMap { $0 as? FocusView }.first
    }
}

private final class GlyphViewStub: MenuBarGlyphView {
    func display(_ glyph: MenuBarGlyph) {}
}
