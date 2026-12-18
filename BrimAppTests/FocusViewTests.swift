import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class FocusViewTests: XCTestCase {
    func test_accessibility_readsTheFillBarLegendEntriesBadgesAndEachRequestAsOneElement() {
        let focus = PopoverSamples.focus(.tripPlanner, name: "Trip planner chat")

        let labels = elements(in: makeSUT(focus)).map { $0.accessibilityLabel() ?? "" }

        XCTAssertTrue(labels.contains(focus.session.fill.accessibilityLabel))
        XCTAssertTrue(labels.contains(focus.session.bar.accessibilityLabel))
        XCTAssertTrue(labels.contains(focus.session.fill.badge.accessibilityLabel))
        for entry in focus.session.legend?.entries ?? [] {
            XCTAssertTrue(labels.contains(entry.tokens.accessibilityLabel), "for \(entry.tokens.accessibilityLabel)")
        }
        if case .turnsLeft(let turnsLeft) = focus.outlook {
            XCTAssertTrue(labels.contains(turnsLeft.accessibilityLabel))
        } else {
            XCTFail("Expected the turns-left card, got \(String(describing: focus.outlook))")
        }
        for row in focus.requests?.rows ?? [] {
            XCTAssertTrue(labels.contains(row.accessibilityLabel), "for \(row.accessibilityLabel)")
        }
    }

    func test_accessibility_doesntReadTheTablesCellsOneByOneAsTheirRowReadsThem() {
        let focus = PopoverSamples.focus(.tripPlanner)

        let labels = elements(in: makeSUT(focus)).compactMap { ($0 as? NSTextField)?.stringValue }

        XCTAssertFalse(labels.contains(focus.requests?.columns.first ?? "?"))
        XCTAssertFalse(labels.contains(focus.requests?.rows.first?.input ?? "?"))
    }

    func test_toolTips_explainTheTitleTheCountsExactnessAndTheTokensLeft() {
        let focus = PopoverSamples.focus(.tripPlanner, name: "Trip planner chat")

        let toolTips = Set(descendants(of: makeSUT(focus)).compactMap(\.toolTip))

        XCTAssertTrue(toolTips.contains(focus.session.header.titleToolTip))
        XCTAssertTrue(toolTips.contains(focus.session.fill.badge.toolTip))
        XCTAssertEqual(focus.session.fill.tokensLeft.map { toolTips.contains($0.toolTip) }, true)
        XCTAssertEqual(focus.requests?.rows.compactMap(\.toolTip).first.map(toolTips.contains), true)
    }

    func test_overflowCard_saysWhatWasNeededOverByHowMuchAndWhatToDo() {
        let focus = PopoverSamples.focus(.overflowed)
        guard case .overflow(let overflow) = focus.outlook else { return XCTFail("Got \(String(describing: focus.outlook))") }

        let texts = descendants(of: makeSUT(focus)).compactMap { ($0 as? NSTextField)?.stringValue }

        XCTAssertTrue(texts.contains(overflow.title))
        XCTAssertEqual(overflow.needed.map { texts.contains($0.text.text) }, true)
        XCTAssertEqual(overflow.advice.map { texts.contains($0.text) }, true)
    }

    func test_actionsMenu_listsTheSessionsActionsAndRunsTheChosenOne() throws {
        let focus = PopoverSamples.focus(.tripPlanner, name: "Trip planner chat")
        let sut = makeSUT(focus)
        var chosen: [SessionMenuItem.Action] = []
        sut.onAction = { chosen.append($0) }
        let button = try XCTUnwrap(descendants(of: sut).compactMap { $0 as? SessionActionsButton }.first)

        let menu = button.actionsMenu()
        menu.performActionForItem(at: try XCTUnwrap(menu.items.firstIndex { $0.title == "Clear Name" }))

        XCTAssertEqual(menu.items.filter { !$0.isSeparatorItem }.map(\.title), focus.session.header.actions.map(\.title))
        XCTAssertEqual(chosen, [.clearName])
        XCTAssertEqual(button.accessibilityLabel(), focus.session.header.actionsAccessibilityLabel)
    }

    func test_actionsMenu_putsRelaunchWithProbeAfterADividerDisabledWhenItCantRun() throws {
        let sut = makeSUT(PopoverSamples.focus(.tripPlanner))
        let button = try XCTUnwrap(descendants(of: sut).compactMap { $0 as? SessionActionsButton }.first)

        let menu = button.actionsMenu()

        XCTAssertFalse(menu.autoenablesItems)
        XCTAssertEqual(menu.items.map(\.isSeparatorItem), [false, true, false])
        XCTAssertEqual(menu.items.last?.title, "Relaunch SignalSample with Probe")
        XCTAssertEqual(menu.items.last?.isEnabled, false)
        XCTAssertEqual(menu.items.first?.isEnabled, true)
    }

    func test_title_hasItsOwnLineUnderTheAppNameBothWholeAtThePopoversWidthAndTheRenameFieldTakesThatLine() throws {
        let focus = PopoverSamples.focus(.tripPlanner, name: "Trip planner chat")
        let view = laidOut(makeSUT(focus), width: 340)
        let texts = descendants(of: view).compactMap { $0 as? NSTextField }
        let appName = try XCTUnwrap(texts.first { $0.stringValue == focus.session.header.appName })
        let title = try XCTUnwrap(texts.first { $0 is SessionTitleLabel })
        let device = try XCTUnwrap(texts.first { $0.stringValue == focus.session.header.deviceLine })

        let renaming = laidOut(makeSUT(PopoverSamples.focus(.tripPlanner, name: "Trip planner chat", renaming: true)), width: 340)
        let field = try XCTUnwrap(renaming.renameField)

        XCTAssertGreaterThanOrEqual(frame(of: title, in: view).minY, frame(of: appName, in: view).maxY)
        XCTAssertGreaterThanOrEqual(frame(of: device, in: view).minY, frame(of: title, in: view).maxY)
        XCTAssertGreaterThanOrEqual(title.frame.width, title.intrinsicContentSize.width)
        XCTAssertGreaterThanOrEqual(appName.frame.width, appName.intrinsicContentSize.width)
        XCTAssertGreaterThanOrEqual(field.frame.width, 150)
    }

    // MARK: - Helpers

    private func makeSUT(_ focus: FocusViewModel, file: StaticString = #filePath, line: UInt = #line) -> FocusView {
        let sut = FocusView(focus)
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }

    private func laidOut<View: NSView>(_ view: View, width: CGFloat) -> View {
        view.translatesAutoresizingMaskIntoConstraints = false
        view.widthAnchor.constraint(equalToConstant: width).isActive = true
        view.layoutSubtreeIfNeeded()
        view.frame = NSRect(origin: .zero, size: NSSize(width: width, height: ceil(view.fittingSize.height)))
        view.layoutSubtreeIfNeeded()
        return view
    }

    /// The frame from the top, in `root`'s coordinates.
    private func frame(of view: NSView, in root: NSView) -> NSRect {
        let frame = view.convert(view.bounds, to: root)
        return root.isFlipped ? frame : NSRect(x: frame.minX, y: root.bounds.height - frame.maxY, width: frame.width, height: frame.height)
    }

    private func elements(in view: NSView) -> [NSView] {
        descendants(of: view).filter { $0.isAccessibilityElement() }
    }
}
