import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class StatusItemGlyphViewTests: XCTestCase {
    func test_display_showsATemplateImageForANeutralGlyph() throws {
        let (sut, button) = try makeSUT()

        sut.display(makeGlyph(tokens: 1556))

        XCTAssertEqual(button.image?.isTemplate, true)
        XCTAssertEqual(button.title, "")
        XCTAssertEqual(button.accessibilityLabel(), "App, 38% of context used.")
    }

    func test_display_showsAColourImageForAWarningGlyph() throws {
        let (sut, button) = try makeSUT()

        sut.display(makeGlyph(tokens: 2621))

        XCTAssertEqual(button.image?.isTemplate, false)
        XCTAssertEqual(button.accessibilityLabel(), "App, 64% of context used, warning.")
    }

    // MARK: - Helpers

    private func makeSUT() throws -> (StatusItemGlyphView, NSStatusBarButton) {
        let statusItem = NSStatusBar.offScreen.statusItem(withLength: NSStatusItem.variableLength)
        addTeardownBlock { @MainActor in NSStatusBar.offScreen.removeStatusItem(statusItem) }
        let button = try XCTUnwrap(statusItem.button)
        return (StatusItemGlyphView(statusItem: statusItem), button)
    }

    private func makeGlyph(tokens: Int) -> MenuBarGlyph {
        MenuBarPresenter.map(
            sessions: [makeSession(tokens: tokens)], budget: .default, isPaused: false, sourceProblem: false, locale: Locale(identifier: "en_GB"))
    }
}
