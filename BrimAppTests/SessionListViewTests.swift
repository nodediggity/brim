@testable import BrimApp
import BrimCore
import Cocoa
import Testing

@MainActor
struct SessionListViewTests {
    @Test("Each tile reads as one element with its count and caption") func tiles() {
        let overview = PopoverSamples.overview()

        let labels = elements(in: view(overview)).map { $0.accessibilityLabel() ?? "" }

        for tile in overview.tiles {
            #expect(labels.contains(tile.accessibilityLabel))
        }
    }

    @Test("Each row is a button read as one sentence, with a hint, its caption's exactness as a tooltip") func rows() {
        let overview = PopoverSamples.overview()
        let expected = overview.groups.flatMap(\.apps).flatMap(\.sessions)

        let rows = descendants(of: view(overview)).compactMap { $0 as? SessionListRowView }

        #expect(rows.map { $0.accessibilityLabel() } == expected.map(\.accessibilityLabel))
        #expect(rows.allSatisfy { $0.accessibilityRole() == .button && $0.accessibilityHelp() == "Shows this session" })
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

    // MARK: - Helpers

    private func view(_ overview: OverviewViewModel) -> SessionListView {
        SessionListView(tiles: overview.tiles, groups: overview.groups)
    }

    private func elements(in view: NSView) -> [NSView] {
        descendants(of: view).filter { $0.isAccessibilityElement() }
    }
}
