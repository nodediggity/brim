import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class SessionListViewTests: XCTestCase {
    func test_tiles_readAsOneElementWithTheirCountAndCaption() {
        let overview = PopoverSamples.overview()

        let labels = elements(in: makeSUT(overview)).map { $0.accessibilityLabel() ?? "" }

        for tile in overview.tiles {
            XCTAssertTrue(labels.contains(tile.accessibilityLabel), "for \(tile.accessibilityLabel)")
        }
    }

    func test_tiles_thatFilterAreButtonsWithTheirHintWhoseClickChoosesTheirFilterAndTheOthersAreTextAndDoNothing() {
        let overview = PopoverSamples.overview()
        let sut = makeSUT(overview)
        var chosen: [SessionFilter?] = []
        sut.actions.onFilter = { chosen.append($0) }
        let tiles = descendants(of: sut).compactMap { $0 as? SummaryTileView }

        for tile in tiles { tile.press() }

        XCTAssertEqual(chosen, [.critical, .ranOutOfContext])
        XCTAssertEqual(tiles.map { $0.accessibilityRole() }, [.staticText, .button, .button])
        XCTAssertEqual(tiles.map { $0.accessibilityHelp() }, overview.tiles.map(\.accessibilityHint))
    }

    func test_tiles_reachedByTheKeyboardAreOnlyThoseThatFilter() {
        PressableRow.keyboardReaches = { true }
        defer { PressableRow.keyboardReaches = PressableRow.systemKeyboardReach }
        let tiles = descendants(of: makeSUT(PopoverSamples.overview())).compactMap { $0 as? SummaryTileView }

        XCTAssertEqual(tiles.map(\.canBecomeKeyView), [false, true, true])
    }

    func test_chosenTile_isOutlinedAndTheFirstTileThenListsEverySession() {
        let sut = makeSUT(PopoverSamples.overview(filter: .critical))
        var chosen: [SessionFilter?] = []
        sut.actions.onFilter = { chosen.append($0) }
        let tiles = descendants(of: sut).compactMap { $0 as? SummaryTileView }

        tiles.first?.press()

        XCTAssertEqual(tiles.map(\.isOutlined), [false, true, false])
        XCTAssertEqual(chosen, [nil])
    }

    func test_rows_areButtonsReadAsOneSentenceWithAHintAndTheirCaptionsExactnessAsHelpAndAsTheCaptionsTooltip() {
        let overview = PopoverSamples.overview()
        let expected = overview.groups.flatMap(\.apps).flatMap(\.sessions)
        let sut = makeSUT(overview)

        let rows = descendants(of: sut).compactMap { $0 as? SessionListRowView }

        XCTAssertEqual(rows.map { $0.accessibilityLabel() }, expected.map(\.accessibilityLabel))
        XCTAssertTrue(rows.allSatisfy { $0.accessibilityRole() == .button })
        XCTAssertEqual(
            rows.map { $0.accessibilityHelp() },
            expected.map { ["Shows this session", $0.captionToolTip].compactMap { $0 }.joined(separator: " ") })
        let toolTips = Set(descendants(of: sut).compactMap(\.toolTip))
        XCTAssertTrue(expected.compactMap(\.captionToolTip).allSatisfy(toolTips.contains))
    }

    func test_groupHeader_tooltipIsTheSimulatorsIdentifier() {
        let groups = PopoverSamples.ended()

        let toolTips = Set(descendants(of: makeSUT(groups: groups)).compactMap(\.toolTip))

        XCTAssertTrue(groups.map(\.toolTip).allSatisfy(toolTips.contains))
    }

    func test_rowsContextMenu_listsItsActionsAndNamesItsSessionAndAClickSelectsIt() throws {
        let overview = PopoverSamples.overview()
        let sut = makeSUT(overview)
        var actions: [(SessionMenuItem.Action, Session.Key)] = []
        var selected: [Session.Key] = []
        sut.actions.onAction = { actions.append(($0, $1)) }
        sut.actions.onSelect = { selected.append($0) }
        let named = try XCTUnwrap(overview.groups.flatMap(\.apps).flatMap(\.sessions).first { $0.title == "Trip planner chat" })
        let row = try XCTUnwrap(descendants(of: sut).compactMap { $0 as? SessionListRowView }.first { $0.key == named.key })

        let last = try XCTUnwrap(descendants(of: sut).compactMap { $0 as? SessionListRowView }.last)

        let menu = try XCTUnwrap(row.menu)
        menu.performActionForItem(at: 1)
        try XCTUnwrap(last.menu).performActionForItem(at: 0)
        row.press()

        XCTAssertEqual(menu.items.map(\.title), named.menu.map(\.title))
        XCTAssertEqual(actions.map(\.0), [.clearName, .rename])
        XCTAssertEqual(actions.map(\.1), [named.key, last.key])
        XCTAssertEqual(selected, [named.key])
    }

    func test_relaunchButton_isItsSymbolLabelledWithItsTooltipEnabledWhenItCanRunAndAPressAsksToRelaunchTheApp() {
        let groups = PopoverSamples.ended(relaunches: PopoverSamples.probeReady)
        let apps = groups.flatMap(\.apps)
        let sut = makeSUT(groups: groups)
        var relaunched: [AppRelaunchTarget] = []
        sut.actions.onRelaunch = { relaunched.append($0) }

        let buttons = descendants(of: sut).compactMap { $0 as? RelaunchButton }
        for button in buttons { button.performClick(nil) }

        XCTAssertEqual(buttons.map { $0.accessibilityLabel() }, apps.map(\.relaunch.accessibilityLabel))
        XCTAssertEqual(buttons.map(\.toolTip), apps.map(\.relaunch.toolTip))
        XCTAssertEqual(buttons.map(\.isEnabled), apps.map { $0.relaunch.state == .available })
        XCTAssertEqual(buttons.map(\.contentTintColor), apps.map { $0.relaunch.state == .available ? .secondaryLabelColor : .tertiaryLabelColor })
        XCTAssertEqual(relaunched, apps.filter { $0.relaunch.state == .available }.map(\.relaunch.target))
    }

    func test_relaunchRunning_showsALabelledMiniSpinnerInTheButtonsPlace() {
        let groups = PopoverSamples.ended(relaunches: PopoverSamples.relaunchRunning)
        let sut = makeSUT(groups: groups)

        let spinners = descendants(of: sut).compactMap { $0 as? NSProgressIndicator }
        let buttons = descendants(of: sut).compactMap { $0 as? RelaunchButton }

        XCTAssertEqual(spinners.count, 1)
        XCTAssertEqual(spinners.first?.controlSize, .mini)
        XCTAssertEqual(spinners.first?.accessibilityLabel(), "Relaunching with Probe")
        XCTAssertEqual(buttons.count, groups.flatMap(\.apps).count - 1)
    }

    func test_relaunchFailed_showsItsMessageUnderTheAppsHeadAndDismissAsksToClearIt() throws {
        let groups = PopoverSamples.ended(relaunches: PopoverSamples.relaunchFailed)
        let failed = try XCTUnwrap(groups.flatMap(\.apps).first { $0.relaunch.failure != nil })
        let sut = makeSUT(groups: groups)
        var dismissed: [ProcessID] = []
        sut.actions.onDismissRelaunch = { dismissed.append($0) }

        let lines = descendants(of: sut).compactMap { $0 as? RelaunchFailureLine }
        let texts = lines.flatMap { descendants(of: $0).compactMap { ($0 as? NSTextField)?.stringValue } }
        let dismiss = try XCTUnwrap(lines.first.flatMap { descendants(of: $0).compactMap { $0 as? NSButton }.first })
        dismiss.performClick(nil)

        XCTAssertEqual(lines.count, 1)
        XCTAssertEqual(texts, [failed.relaunch.failure])
        XCTAssertEqual(dismiss.title, failed.relaunch.dismissTitle)
        XCTAssertEqual(dismissed, [failed.relaunch.target.process])
    }

    func test_failureLinesDismiss_isTitledAsItsViewModelSays() throws {
        let line = RelaunchFailureLine(message: "Relaunch failed: the device is busy", dismissTitle: "Ignorer")
        trackForMemoryLeaks(line)

        let dismiss = try XCTUnwrap(descendants(of: line).compactMap { $0 as? NSButton }.first)

        XCTAssertEqual(dismiss.title, "Ignorer")
    }

    // MARK: - Helpers

    private func makeSUT(_ overview: OverviewViewModel, file: StaticString = #filePath, line: UInt = #line) -> SessionListView {
        makeSUT(tiles: overview.tiles, groups: overview.groups, file: file, line: line)
    }

    private func makeSUT(
        tiles: [SummaryTileViewModel] = [], groups: [SimulatorGroupViewModel], file: StaticString = #filePath, line: UInt = #line
    ) -> SessionListView {
        let sut = SessionListView(tiles: tiles, groups: groups)
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }

    private func elements(in view: NSView) -> [NSView] {
        descendants(of: view).filter { $0.isAccessibilityElement() }
    }
}
