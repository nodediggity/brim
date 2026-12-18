import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class SettingsWindowControllerTests: XCTestCase {
    func test_display_showsThreeToolbarTabsOpeningOnTheFirst() {
        let sut = makeSUT()

        sut.display(makeSettingsViewModel())

        let tabs = sut.tabs.tabViewItems
        XCTAssertEqual(tabs.map(\.label), ["Context budget", "Sources", "Privacy & data"])
        XCTAssertEqual(tabs.map { $0.image != nil }, [true, true, true])
        XCTAssertEqual(sut.tabs.tabStyle, .toolbar)
        XCTAssertEqual(sut.tabs.selectedTabViewItemIndex, 0)
    }

    func test_window_isTitledWithTheTabShownAsVoiceOverNamesIt() throws {
        let sut = makeSUT()
        sut.display(makeSettingsViewModel())
        let window = try XCTUnwrap(sut.window)
        XCTAssertEqual(window.title, "Context budget")

        sut.showPrivacy()

        XCTAssertEqual(window.title, "Privacy & data")
    }

    func test_window_is520PointsWideAndFitsTheTabShown() throws {
        let sut = makeSUT()
        sut.display(makeSettingsViewModel())
        let window = try XCTUnwrap(sut.window)

        sut.tabs.selectedTabViewItemIndex = 0
        let budget = window.contentRect(forFrameRect: window.frame).size
        sut.tabs.selectedTabViewItemIndex = 1
        let sources = window.contentRect(forFrameRect: window.frame).size

        XCTAssertEqual(budget.width, 520)
        XCTAssertEqual(sources.width, 520)
        XCTAssertGreaterThan(sources.height, budget.height)
    }

    // MARK: - Helpers

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> SettingsWindowController {
        let sut = SettingsWindowController()
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }
}
