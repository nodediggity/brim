@testable import BrimApp
import BrimCore
import Cocoa
import XCTest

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

    // MARK: - Helpers

    private func toolTips(in view: NSView) -> [String] {
        view.subviews.flatMap { [$0.toolTip].compactMap { $0 } + toolTips(in: $0) }
    }
}

private extension NSMenuItem {
    func performAction() {
        _ = NSApp.sendAction(action!, to: target, from: self)
    }
}
