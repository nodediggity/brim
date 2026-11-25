@testable import BrimApp
import BrimCore
import Cocoa
import Testing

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

    @Test("The mismatch reads as the two versions and that they don't match") func mismatchAccessibility() {
        let card = EmptyStateCardViews.make(cards(simulators: [device("iPhone 17", runtime: "iOS-26-5")])[0], actions: EmptyStateActions())

        let labels = descendants(of: card).filter { $0.isAccessibilityElement() }.compactMap { $0.accessibilityLabel() }
        #expect(labels == ["This Mac, macOS 27.1", "doesn't match", "iPhone 17, iOS 26.5"])
    }

    private func button(titled title: String, in view: NSView) -> NSButton? {
        descendants(of: view).compactMap { $0 as? NSButton }.first { $0.title == title }
    }

    private func descendants(of view: NSView) -> [NSView] {
        view.subviews.flatMap { [$0] + descendants(of: $0) }
    }
}

@MainActor
func cards(host availability: HostModel.Availability = .available, simulators: [SimulatorDevice] = []) -> [EmptyStateCard] {
    EmptyStatePresenter.map(
        host: HostModel(majorVersion: 27, minorVersion: 1, availability: availability), simulators: simulators, locale: Locale(identifier: "en_US"))
}

func device(_ name: String, runtime: String = "iOS-27-1", booted: Bool = true) -> SimulatorDevice {
    SimulatorDevice(
        udid: name, name: name, state: booted ? "Booted" : "Shutdown", isAvailable: true, deviceTypeIdentifier: nil,
        runtime: SimulatorRuntime(identifier: "com.apple.CoreSimulator.SimRuntime.\(runtime)"))
}
