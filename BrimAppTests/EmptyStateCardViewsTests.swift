import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class EmptyStateCardViewsTests: XCTestCase {
    func test_modelUnavailableCardsLink_opensTheSettings() throws {
        var opened = 0
        let card = EmptyStateCardViews.make(cards(host: .unavailable(.modelNotReady))[0], actions: EmptyStateActions(openSettings: { opened += 1 }))

        try XCTUnwrap(button(titled: "Open Apple Intelligence & Siri Settings", in: card)).performClick(nil)

        XCTAssertEqual(opened, 1)
    }

    func test_openSimulator_opensTheSimulators() throws {
        var opened = 0
        let card = EmptyStateCardViews.make(cards()[0], actions: EmptyStateActions(openSimulator: { opened += 1 }))

        try XCTUnwrap(button(titled: "Open Simulator", in: card)).performClick(nil)

        XCTAssertEqual(opened, 1)
    }

    func test_openSourcesSettings_opensSettingsOnItsSourcesTab() throws {
        var opened = 0
        let card = EmptyStateCardViews.make(cards(sourcesOff: true)[0], actions: EmptyStateActions(openSourcesSettings: { opened += 1 }))

        try XCTUnwrap(button(titled: "Open Sources Settings…", in: card)).performClick(nil)

        XCTAssertEqual(opened, 1)
    }

    func test_versionMismatch_readsAsTheTwoVersionsAndThatTheyDontMatch() {
        let card = EmptyStateCardViews.make(cards(simulators: [device("iPhone 17", runtime: "iOS-26-5")])[0], actions: EmptyStateActions())

        let labels = descendants(of: card).filter { $0.isAccessibilityElement() }.compactMap { $0.accessibilityLabel() }
        XCTAssertEqual(labels, ["This Mac, macOS 27.1", "doesn't match", "iPhone 17, iOS 26.5"])
    }
}
