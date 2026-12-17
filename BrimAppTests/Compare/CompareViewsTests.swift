import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class CompareViewsTests: XCTestCase {
    func test_pickers_offerEveryRunWithItsDetailAndTellWhichWasPicked() throws {
        let viewModel = PopoverSamples.compareContent().pickers
        let sut = ComparePickersView()
        var picked: [String] = []
        sut.onPickA = { picked.append("A \($0.session.rawValue)") }
        sut.onPickB = { picked.append("B \($0.session.rawValue)") }
        sut.display(viewModel)

        XCTAssertEqual(sut.a.menuOfRuns.items.map(\.title), viewModel.entries.map(\.title))
        XCTAssertEqual(sut.b.menuOfRuns.items.map(\.subtitle), viewModel.entries.map(\.detail))
        try XCTUnwrap(sut.a.menuOfRuns.items.last).performAction()
        try XCTUnwrap(sut.b.menuOfRuns.items.first).performAction()

        XCTAssertEqual(picked, ["A 4242-1", "B 4343-1"])
    }

    func test_pickers_tickTheChosenRunInTheirMenus() {
        let viewModel = PopoverSamples.compareContent().pickers
        let sut = ComparePickersView()
        sut.display(viewModel)

        XCTAssertEqual(sut.a.menuOfRuns.items.map(\.state), [.off, .on])
        XCTAssertEqual(sut.b.menuOfRuns.items.map(\.state), [.on, .off])
    }

    func test_picker_isReachedByTabAndOpensItsMenuFromTheKeyboard() throws {
        let sut = ComparePickersView()
        sut.display(PopoverSamples.compareContent().pickers)
        var shown: [NSMenu] = []
        sut.b.showMenu = { menu, _ in shown.append(menu) }

        for keyCode: UInt16 in [49, 36, 125, 0] { sut.b.keyDown(with: try key(keyCode)) }

        XCTAssertTrue(sut.b.acceptsFirstResponder)
        XCTAssertTrue(sut.b.canBecomeKeyView)
        XCTAssertEqual(shown.count, 3)
        XCTAssertTrue(shown.allSatisfy { $0 === sut.b.menuOfRuns })
    }

    func test_picker_opensOnceForAHeldKeyAndNotForAModifiedOne() throws {
        let sut = ComparePickersView()
        sut.display(PopoverSamples.compareContent().pickers)
        var shown = 0
        sut.b.showMenu = { _, _ in shown += 1 }

        sut.b.keyDown(with: try key(125, modifiers: [.numericPad, .function]))
        sut.b.keyDown(with: try key(125, isARepeat: true, modifiers: [.numericPad, .function]))
        sut.b.keyDown(with: try key(49, modifiers: .control))

        XCTAssertEqual(shown, 1)
    }

    func test_picker_isPassedByTabWhileHidden() {
        let pane = NSView()
        let sut = ComparePickersView()
        pane.addSubview(sut)

        pane.isHidden = true

        XCTAssertFalse(sut.b.canBecomeKeyView)
    }

    func test_pickers_readAsPopUpButtonsNamingTheirRuns() {
        let viewModel = PopoverSamples.compareContent().pickers
        let sut = ComparePickersView()
        sut.display(viewModel)

        XCTAssertEqual(sut.b.accessibilityRole(), .popUpButton)
        XCTAssertEqual(sut.b.accessibilityLabel(), viewModel.b.accessibilityLabel)
        XCTAssertEqual(sut.b.accessibilityValue() as? String, viewModel.b.accessibilityValue)
    }

    func test_swap_isNamedAndTellsOfAPress() {
        let viewModel = PopoverSamples.compareContent().pickers
        let sut = ComparePickersView()
        var swaps = 0
        sut.onSwap = { swaps += 1 }
        sut.display(viewModel)

        sut.swap.performClick(nil)

        XCTAssertEqual(swaps, 1)
        XCTAssertEqual(sut.swap.toolTip, viewModel.swapToolTip)
        XCTAssertEqual(sut.swap.accessibilityLabel(), viewModel.swapAccessibilityLabel)
    }

    func test_runFillBar_drawsInThePopoversVibrantAppearanceAsInAWindow() throws {
        let sut = RunFillBarView(fraction: 0.3, warning: 0.6, color: .runA)
        let size = NSSize(width: 200, height: 14)
        sut.frame = NSRect(origin: .zero, size: size)

        let drawings = try [NSAppearance.Name.vibrantDark, .darkAqua].map { name in
            snapshot(size: size, appearance: try XCTUnwrap(NSAppearance(named: name))) { sut.draw($0) }
        }

        XCTAssertEqual(drawings[0], drawings[1])
    }

    func test_bannerAndCards_readAsOneSentenceEach() throws {
        let comparison = try XCTUnwrap(PopoverSamples.compareContent().comparison)
        let banner = CompareBannerView()
        let cards = CompareCardsView()
        banner.display(comparison.banner)
        cards.display(comparison)

        XCTAssertEqual(banner.accessibilityLabel(), comparison.banner.accessibilityLabel)
        XCTAssertEqual(
            [cards.a, cards.b, cards.difference].map { $0.accessibilityLabel() },
            [comparison.a.accessibilityLabel, comparison.b.accessibilityLabel, comparison.difference.accessibilityLabel])
        XCTAssertTrue([banner, cards.a, cards.b, cards.difference].allSatisfy { $0.accessibilityChildren()?.isEmpty == true })
    }

    func test_cards_giveTheirNumbersExactnessAsATooltip() throws {
        let comparison = try XCTUnwrap(PopoverSamples.compareContent().comparison)
        let cards = CompareCardsView()
        cards.display(comparison)

        XCTAssertEqual(toolTips(in: cards.a), [comparison.a.contextToolTip])
        XCTAssertEqual(toolTips(in: cards.difference), [comparison.difference.valueToolTip])
    }

    func test_table_readsEachRowAsOneSentenceAndGivesEachNumbersExactness() async throws {
        let table = try XCTUnwrap(PopoverSamples.compareContent().comparison).table
        let sut = CompareTableView()
        sut.display(table)

        let sentences = await spokenElements(in: sut).flatMap(\.all).filter { $0.role == NSAccessibility.Role.staticText.rawValue }.map(\.name)

        XCTAssertEqual(sentences.filter { $0.hasPrefix("Request") }, table.rows.map(\.accessibilityLabel))
        XCTAssertEqual(toolTips(in: sut), table.rows.flatMap { [$0.aToolTip, $0.bToolTip, $0.deltaToolTip].compactMap(\.self) })
    }

    func test_content_showsTheComparisonOrTheNote() throws {
        let sut = CompareContentView()
        let compared = PopoverSamples.compareContent()

        sut.display(compared)
        XCTAssertFalse(sut.banner.isHidden)
        XCTAssertTrue(sut.note.isHiddenOrHasHiddenAncestor)

        sut.display(
            CompareContentPresenter.map(
                ComparedRuns(runs: [], a: nil, b: nil, names: [:]), numbers: [:], simulators: [], budget: .default,
                locale: Locale(identifier: "en_US"),
                calendar: Calendar(identifier: .gregorian)))
        XCTAssertTrue([sut.banner, sut.cards, sut.table].allSatisfy(\.isHidden))
        XCTAssertFalse(sut.note.isHiddenOrHasHiddenAncestor)
        XCTAssertEqual(sut.note.stringValue, "Compare needs two runs with token counts. Run your app twice, before and after a change.")
    }

    // MARK: - Helpers

    private func key(_ keyCode: UInt16, isARepeat: Bool = false, modifiers: NSEvent.ModifierFlags = []) throws -> NSEvent {
        try XCTUnwrap(
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0, windowNumber: 0, context: nil, characters: " ",
                charactersIgnoringModifiers: " ", isARepeat: isARepeat, keyCode: keyCode))
    }

    private func toolTips(in view: NSView) -> [String] {
        view.subviews.flatMap { [$0.toolTip].compactMap { $0 } + toolTips(in: $0) }
    }
}
