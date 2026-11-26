@testable import BrimApp
import BrimCore
import Cocoa
import Testing

@MainActor
struct PopoverContentStackTests {
    @Test("The empty Live screen shows its cards, then the Ended today row, which opens the ended sessions") func emptyLive() throws {
        let sut = PopoverContentStack()
        var shown = 0
        sut.onShowEnded = { shown += 1 }

        sut.display(.live(.empty(cards()), endedToday: endedToday))

        #expect(sut.arrangedSubviews.count == 2)
        let row = try #require(sut.arrangedSubviews.last as? PressableRow)
        #expect(row.accessibilityLabel() == "Ended today, 3 sessions")
        #expect(row.accessibilityHelp() == "Lists today's ended sessions")
        #expect(row.accessibilityRole() == .button)
        row.press()
        #expect(shown == 1)
    }

    @Test("Without sessions ended today there's no Ended today row") func noEndedRow() {
        let sut = PopoverContentStack()

        sut.display(.live(.empty(cards()), endedToday: nil))

        #expect(sut.arrangedSubviews.count == 1)
    }

    @Test("An overview row selects its session, and its context menu's items name it") func overviewRow() throws {
        let sut = PopoverContentStack()
        var selected: [Session.Key] = []
        var actions: [SessionMenuItem.Action] = []
        var keys: [Session.Key] = []
        sut.onSelect = { selected.append($0) }
        sut.onSessionAction = { actions.append($0); keys.append($1) }
        let overview = PopoverSamples.overview()

        sut.display(.live(.overview(overview), endedToday: nil))
        let rows = descendants(of: sut).compactMap { $0 as? SessionListRowView }
        let row = try #require(rows.last)
        row.press()
        try #require(row.menu).performActionForItem(at: 0)

        let expected = overview.groups.flatMap(\.apps).flatMap(\.sessions)
        #expect(rows.map(\.key) == expected.map(\.key))
        #expect(selected == [row.key])
        #expect(actions == [.rename])
        #expect(keys == [row.key])
    }

    @Test("An overview tile reports the filter it chooses") func tileFilter() throws {
        let sut = PopoverContentStack()
        var chosen: [SessionFilter?] = []
        sut.onFilter = { chosen.append($0) }

        sut.display(.live(.overview(PopoverSamples.overview()), endedToday: nil))
        try #require(descendants(of: sut).compactMap { $0 as? SummaryTileView }.last).press()

        #expect(chosen == [.ranOutOfContext])
    }

    @Test("The session screen shows its layout, whose actions menu names the session") func focus() throws {
        let sut = PopoverContentStack()
        var actions: [SessionMenuItem.Action] = []
        var keys: [Session.Key] = []
        sut.onSessionAction = { actions.append($0); keys.append($1) }
        let focus = PopoverSamples.focus(.tripPlanner, name: "Trip planner chat")

        sut.display(.session(back: "All sessions", session: focus))
        let view = try #require(sut.arrangedSubviews.lazy.compactMap { $0 as? FocusView }.first)
        view.onAction(.clearName)

        #expect(actions == [.clearName])
        #expect(keys == [focus.session.header.key])
    }

    @Test("The Ended screen goes back, and says when there are no sessions") func endedScreen() throws {
        let sut = PopoverContentStack()
        var backs = 0
        sut.onBack = { backs += 1 }

        sut.display(.ended(back: "Active sessions", groups: [], emptyText: "No sessions"))
        let back = try #require(sut.arrangedSubviews.first as? NSButton)
        back.performClick(nil)

        #expect(sut.arrangedSubviews.count == 2)
        #expect(back.title == "Active sessions")
        #expect((sut.arrangedSubviews.last as? NSTextField)?.stringValue == "No sessions")
        #expect(backs == 1)
    }

    @Test("A selected session shows under its way back, replacing the screen before") func sessionScreen() {
        let sut = PopoverContentStack()
        sut.display(.live(.overview(PopoverSamples.overview()), endedToday: endedToday))

        sut.display(.session(back: "All sessions", session: PopoverSamples.focus(.overflowed)))

        #expect(sut.arrangedSubviews.count == 2)
        #expect((sut.arrangedSubviews.first as? NSButton)?.title == "All sessions")
        #expect(sut.arrangedSubviews.last is FocusView)
    }

    private let endedToday = EndedTodayRowViewModel(
        title: "Ended today", count: "3 sessions", accessibilityLabel: "Ended today, 3 sessions", accessibilityHint: "Lists today's ended sessions")
}
