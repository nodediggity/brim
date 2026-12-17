import BrimCore
import Cocoa
import Testing

@testable import BrimApp

@MainActor
struct SessionListViewTests {
    @Test("Each tile reads as one element with its count and caption") func tiles() {
        let overview = PopoverSamples.overview()

        let labels = elements(in: view(overview)).map { $0.accessibilityLabel() ?? "" }

        for tile in overview.tiles {
            #expect(labels.contains(tile.accessibilityLabel))
        }
    }

    @Test("A tile that filters is a button with its hint whose click chooses its filter; the others are text and do nothing")
    func tileFilters() {
        let overview = PopoverSamples.overview()
        let list = view(overview)
        var chosen: [SessionFilter?] = []
        list.onFilter = { chosen.append($0) }
        let tiles = descendants(of: list).compactMap { $0 as? SummaryTileView }

        for tile in tiles { tile.press() }

        #expect(chosen == [.critical, .ranOutOfContext])
        #expect(tiles.map { $0.accessibilityRole() } == [.staticText, .button, .button])
        #expect(tiles.map { $0.accessibilityHelp() } == overview.tiles.map(\.accessibilityHint))
    }

    @Test("The keyboard reaches only the tiles that filter") func tilesFromTheKeyboard() {
        PressableRow.keyboardReaches = { true }
        defer { PressableRow.keyboardReaches = PressableRow.systemKeyboardReach }
        let tiles = descendants(of: view(PopoverSamples.overview())).compactMap { $0 as? SummaryTileView }

        #expect(tiles.map(\.canBecomeKeyView) == [false, true, true])
    }

    @Test("The chosen tile is outlined, and the first tile then lists every session") func chosenTile() {
        let list = view(PopoverSamples.overview(filter: .critical))
        var chosen: [SessionFilter?] = []
        list.onFilter = { chosen.append($0) }
        let tiles = descendants(of: list).compactMap { $0 as? SummaryTileView }

        tiles.first?.press()

        #expect(tiles.map(\.isOutlined) == [false, true, false])
        #expect(chosen == [nil])
    }

    @Test("Each row is a button read as one sentence, with a hint and its caption's exactness as help, the exactness its caption's tooltip")
    func rows() {
        let overview = PopoverSamples.overview()
        let expected = overview.groups.flatMap(\.apps).flatMap(\.sessions)

        let rows = descendants(of: view(overview)).compactMap { $0 as? SessionListRowView }

        #expect(rows.map { $0.accessibilityLabel() } == expected.map(\.accessibilityLabel))
        #expect(rows.allSatisfy { $0.accessibilityRole() == .button })
        #expect(
            rows.map { $0.accessibilityHelp() }
                == expected.map { ["Shows this session", $0.captionToolTip].compactMap { $0 }.joined(separator: " ") })
        let toolTips = Set(descendants(of: view(overview)).compactMap(\.toolTip))
        #expect(expected.compactMap(\.captionToolTip).allSatisfy(toolTips.contains))
    }

    @Test("A group header's tooltip is the simulator's identifier") func groupHeader() {
        let groups = PopoverSamples.ended()

        let toolTips = Set(descendants(of: SessionListView(tiles: [], groups: groups)).compactMap(\.toolTip))

        #expect(groups.map(\.toolTip).allSatisfy(toolTips.contains))
    }

    @Test("A row's context menu lists its actions and names its session; a click selects it") func contextMenu() throws {
        let overview = PopoverSamples.overview()
        let sut = view(overview)
        var actions: [(SessionMenuItem.Action, Session.Key)] = []
        var selected: [Session.Key] = []
        sut.onAction = { actions.append(($0, $1)) }
        sut.onSelect = { selected.append($0) }
        let named = try #require(overview.groups.flatMap(\.apps).flatMap(\.sessions).first { $0.title == "Trip planner chat" })
        let row = try #require(descendants(of: sut).compactMap { $0 as? SessionListRowView }.first { $0.key == named.key })

        let last = try #require(descendants(of: sut).compactMap { $0 as? SessionListRowView }.last)

        let menu = try #require(row.menu)
        menu.performActionForItem(at: 1)
        try #require(last.menu).performActionForItem(at: 0)
        row.press()

        #expect(menu.items.map(\.title) == named.menu.map(\.title))
        #expect(actions.map(\.0) == [.clearName, .rename])
        #expect(actions.map(\.1) == [named.key, last.key])
        #expect(selected == [named.key])
    }

    @Test("An app card's relaunch button is its symbol, labelled with its tooltip, enabled when it can run; a press asks to relaunch the app")
    func relaunchButton() throws {
        let groups = PopoverSamples.ended(relaunches: PopoverSamples.probeReady)
        let apps = groups.flatMap(\.apps)
        let list = SessionListView(tiles: [], groups: groups)
        var relaunched: [AppRelaunchTarget] = []
        list.onRelaunch = { relaunched.append($0) }

        let buttons = descendants(of: list).compactMap { $0 as? RelaunchButton }
        for button in buttons { button.performClick(nil) }

        #expect(buttons.map { $0.accessibilityLabel() } == apps.map(\.relaunch.accessibilityLabel))
        #expect(buttons.map(\.toolTip) == apps.map(\.relaunch.toolTip))
        #expect(buttons.map(\.isEnabled) == apps.map { $0.relaunch.state == .available })
        #expect(buttons.map(\.contentTintColor) == apps.map { $0.relaunch.state == .available ? .secondaryLabelColor : .tertiaryLabelColor })
        #expect(relaunched == apps.filter { $0.relaunch.state == .available }.map(\.relaunch.target))
    }

    @Test("A relaunch running shows a mini spinner, labelled for it, in the button's place") func relaunchRunning() throws {
        let groups = PopoverSamples.ended(relaunches: PopoverSamples.relaunchRunning)
        let list = SessionListView(tiles: [], groups: groups)

        let spinners = descendants(of: list).compactMap { $0 as? NSProgressIndicator }
        let buttons = descendants(of: list).compactMap { $0 as? RelaunchButton }

        #expect(spinners.count == 1)
        #expect(spinners.first?.controlSize == .mini)
        #expect(spinners.first?.accessibilityLabel() == "Relaunching with Probe")
        #expect(buttons.count == groups.flatMap(\.apps).count - 1)
    }

    @Test("A failed relaunch shows its message under the app's head, and Dismiss asks to clear it") func relaunchFailed() throws {
        let groups = PopoverSamples.ended(relaunches: PopoverSamples.relaunchFailed)
        let failed = try #require(groups.flatMap(\.apps).first { $0.relaunch.failure != nil })
        let list = SessionListView(tiles: [], groups: groups)
        var dismissed: [ProcessID] = []
        list.onDismissRelaunch = { dismissed.append($0) }

        let lines = descendants(of: list).compactMap { $0 as? RelaunchFailureLine }
        let texts = lines.flatMap { descendants(of: $0).compactMap { ($0 as? NSTextField)?.stringValue } }
        let dismiss = try #require(lines.first.flatMap { descendants(of: $0).compactMap { $0 as? NSButton }.first })
        dismiss.performClick(nil)

        #expect(lines.count == 1)
        #expect(texts == [failed.relaunch.failure])
        #expect(dismiss.title == failed.relaunch.dismissTitle)
        #expect(dismissed == [failed.relaunch.target.process])
    }

    @Test("The failure line's Dismiss is titled as its view model says") func dismissTitle() throws {
        let line = RelaunchFailureLine(message: "Relaunch failed: the device is busy", dismissTitle: "Ignorer")

        let dismiss = try #require(descendants(of: line).compactMap { $0 as? NSButton }.first)

        #expect(dismiss.title == "Ignorer")
    }

    // MARK: - Helpers

    private func view(_ overview: OverviewViewModel) -> SessionListView {
        SessionListView(tiles: overview.tiles, groups: overview.groups)
    }

    private func elements(in view: NSView) -> [NSView] {
        descendants(of: view).filter { $0.isAccessibilityElement() }
    }
}
