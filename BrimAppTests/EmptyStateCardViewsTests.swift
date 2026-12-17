import BrimCore
import Cocoa
import Testing

@testable import BrimApp

@MainActor
struct EmptyStateCardViewsTests {
    @Test("The model unavailable card's link opens the settings") func settingsLink() throws {
        var opened = 0
        let card = EmptyStateCardViews.make(cards(host: .unavailable(.modelNotReady))[0], actions: EmptyStateActions(openSettings: { opened += 1 }))

        try #require(button(titled: "Open Apple Intelligence & Siri Settings", in: card)).performClick(nil)

        #expect(opened == 1)
    }

    @Test("Open Simulator opens the simulators") func openSimulator() throws {
        var opened = 0
        let card = EmptyStateCardViews.make(cards()[0], actions: EmptyStateActions(openSimulator: { opened += 1 }))

        try #require(button(titled: "Open Simulator", in: card)).performClick(nil)

        #expect(opened == 1)
    }

    @Test("Open Sources Settings… opens Settings on its Sources tab") func openSourcesSettings() throws {
        var opened = 0
        let card = EmptyStateCardViews.make(cards(sourcesOff: true)[0], actions: EmptyStateActions(openSourcesSettings: { opened += 1 }))

        try #require(button(titled: "Open Sources Settings…", in: card)).performClick(nil)

        #expect(opened == 1)
    }

    @Test("The mismatch reads as the two versions and that they don't match") func mismatchAccessibility() {
        let card = EmptyStateCardViews.make(cards(simulators: [device("iPhone 17", runtime: "iOS-26-5")])[0], actions: EmptyStateActions())

        let labels = descendants(of: card).filter { $0.isAccessibilityElement() }.compactMap { $0.accessibilityLabel() }
        #expect(labels == ["This Mac, macOS 27.1", "doesn't match", "iPhone 17, iOS 26.5"])
    }
}
