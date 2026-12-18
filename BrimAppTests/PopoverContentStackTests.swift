import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class PopoverContentStackTests: XCTestCase {
    func test_display_ofTheEmptyLiveScreenShowsItsCardsThenTheEndedTodayRowWhichOpensTheEndedSessions() throws {
        let sut = makeSUT()
        var shown = 0
        sut.onShowEnded = { shown += 1 }

        sut.display(.live(.empty(cards()), endedToday: endedToday))

        XCTAssertEqual(sut.arrangedSubviews.count, 2)
        let row = try XCTUnwrap(sut.arrangedSubviews.last as? PressableRow)
        XCTAssertEqual(row.accessibilityLabel(), "Ended today, 3 sessions")
        XCTAssertEqual(row.accessibilityHelp(), "Lists today's ended sessions")
        XCTAssertEqual(row.accessibilityRole(), .button)
        row.press()
        XCTAssertEqual(shown, 1)
    }

    func test_display_withoutSessionsEndedTodayShowsNoEndedTodayRow() {
        let sut = makeSUT()

        sut.display(.live(.empty(cards()), endedToday: nil))

        XCTAssertEqual(sut.arrangedSubviews.count, 1)
    }

    func test_overviewRow_selectsItsSessionAndItsContextMenusItemsNameIt() throws {
        let sut = makeSUT()
        var selected: [Session.Key] = []
        var actions: [SessionMenuItem.Action] = []
        var keys: [Session.Key] = []
        sut.listActions.onSelect = { selected.append($0) }
        sut.listActions.onAction = {
            actions.append($0)
            keys.append($1)
        }
        let overview = PopoverSamples.overview()

        sut.display(.live(.overview(overview), endedToday: nil))
        let rows = descendants(of: sut).compactMap { $0 as? SessionListRowView }
        let row = try XCTUnwrap(rows.last)
        row.press()
        try XCTUnwrap(row.menu).performActionForItem(at: 0)

        let expected = overview.groups.flatMap(\.apps).flatMap(\.sessions)
        XCTAssertEqual(rows.map(\.key), expected.map(\.key))
        XCTAssertEqual(selected, [row.key])
        XCTAssertEqual(actions, [.rename])
        XCTAssertEqual(keys, [row.key])
    }

    func test_overviewTile_reportsTheFilterItChooses() throws {
        let sut = makeSUT()
        var chosen: [SessionFilter?] = []
        sut.listActions.onFilter = { chosen.append($0) }

        sut.display(.live(.overview(PopoverSamples.overview()), endedToday: nil))
        try XCTUnwrap(descendants(of: sut).compactMap { $0 as? SummaryTileView }.last).press()

        XCTAssertEqual(chosen, [.ranOutOfContext])
    }

    func test_display_ofTheSessionScreenShowsItsLayoutWhoseActionsMenuNamesTheSession() throws {
        let sut = makeSUT()
        var actions: [SessionMenuItem.Action] = []
        var keys: [Session.Key] = []
        sut.listActions.onAction = {
            actions.append($0)
            keys.append($1)
        }
        let focus = PopoverSamples.focus(.tripPlanner, name: "Trip planner chat")

        sut.display(.session(back: "All sessions", session: focus))
        let view = try XCTUnwrap(sut.arrangedSubviews.lazy.compactMap { $0 as? FocusView }.first)
        view.onAction(.clearName)

        XCTAssertEqual(actions, [.clearName])
        XCTAssertEqual(keys, [focus.session.header.key])
    }

    func test_display_ofTheEndedScreenGoesBackAndSaysWhenThereAreNoSessions() throws {
        let sut = makeSUT()
        var backs = 0
        sut.onBack = { backs += 1 }

        sut.display(.ended(back: "Active sessions", groups: [], emptyText: "No sessions"))
        let back = try XCTUnwrap(sut.arrangedSubviews.first as? NSButton)
        back.performClick(nil)

        XCTAssertEqual(sut.arrangedSubviews.count, 2)
        XCTAssertEqual(back.title, "Active sessions")
        XCTAssertEqual((sut.arrangedSubviews.last as? NSTextField)?.stringValue, "No sessions")
        XCTAssertEqual(backs, 1)
    }

    func test_display_ofASelectedSessionShowsItUnderItsWayBackReplacingTheScreenBefore() {
        let sut = makeSUT()
        sut.display(.live(.overview(PopoverSamples.overview()), endedToday: endedToday))

        sut.display(.session(back: "All sessions", session: PopoverSamples.focus(.overflowed)))

        XCTAssertEqual(sut.arrangedSubviews.count, 2)
        XCTAssertEqual((sut.arrangedSubviews.first as? NSButton)?.title, "All sessions")
        XCTAssertTrue(sut.arrangedSubviews.last is FocusView)
    }

    func test_display_ofTheSameScreenKeepsTheKeyboardFocusOnARow() throws {
        PressableRow.keyboardReaches = { true }
        defer { PressableRow.keyboardReaches = PressableRow.systemKeyboardReach }
        let (sut, window) = inWindow(makeSUT())
        defer { window.close() }
        let overview = PopoverContentViewModel.live(.overview(PopoverSamples.overview()), endedToday: endedToday)
        sut.display(overview)

        let row = try XCTUnwrap(descendants(of: sut).compactMap { $0 as? SessionListRowView }.last)
        window.makeFirstResponder(row)
        sut.display(overview)
        let focusedRow = try XCTUnwrap(window.firstResponder as? SessionListRowView)
        XCTAssertFalse(focusedRow === row)
        XCTAssertEqual(focusedRow.key, row.key)

        let tile = try XCTUnwrap(descendants(of: sut).compactMap { $0 as? SummaryTileView }.last)
        window.makeFirstResponder(tile)
        sut.display(overview)
        XCTAssertEqual((window.firstResponder as? SummaryTileView)?.accessibilityLabel(), "1 ran out of context")

        let endedRow = try XCTUnwrap(descendants(of: sut).last { $0.accessibilityLabel() == endedToday.accessibilityLabel })
        window.makeFirstResponder(endedRow)
        sut.display(overview)
        XCTAssertEqual((window.firstResponder as? NSView)?.accessibilityLabel(), endedToday.accessibilityLabel)
    }

    func test_display_ofANavigationTellsVoiceOverTheLayoutChangedNamingTheNewScreensFirstElementAndAnUpdateTellsNothing() {
        let sut = makeSUT()
        var posted: [(NSAccessibility.Notification, [Any])] = []
        sut.postAccessibility = { _, notification, info in posted.append((notification, info?[.uiElements] as? [Any] ?? [])) }
        let overview = PopoverContentViewModel.live(.overview(PopoverSamples.overview()), endedToday: endedToday)
        sut.display(overview)
        sut.display(overview)
        XCTAssertTrue(posted.isEmpty)

        sut.display(.session(back: "All sessions", session: PopoverSamples.focus(.overflowed)))

        XCTAssertEqual(posted.map(\.0), [.layoutChanged])
        XCTAssertTrue(posted.first?.1.first as? NSView === sut.arrangedSubviews.first)
    }

    func test_display_announcesARelaunchFailingAsItsLineAppearsOnTheSameScreenNotAgainWhenShownOnceMore() {
        let sut = makeSUT()
        var announced: [String] = []
        sut.postAccessibility = { _, notification, info in
            if notification == .announcementRequested, let text = info?[.announcement] as? String { announced.append(text) }
        }
        let failed = PopoverContentViewModel.ended(
            back: "Active sessions", groups: PopoverSamples.ended(relaunches: PopoverSamples.relaunchFailed), emptyText: nil)

        sut.display(.ended(back: "Active sessions", groups: PopoverSamples.ended(relaunches: PopoverSamples.probeReady), emptyText: nil))
        sut.display(failed)
        sut.display(.session(back: "All sessions", session: PopoverSamples.focus(.overflowed)))
        sut.display(failed)

        XCTAssertEqual(announced, ["Relaunch failed: libBrimProbe.dylib isn't in Brim's bundle"])
    }

    // MARK: - Helpers

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> PopoverContentStack {
        let sut = PopoverContentStack()
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }

    private let endedToday = EndedTodayRowViewModel(
        title: "Ended today", count: "3 sessions", accessibilityLabel: "Ended today, 3 sessions", accessibilityHint: "Lists today's ended sessions")
}
