import BrimCore
import XCTest

final class EmptyStatePresenterTests: XCTestCase {
    func test_map_withNoSimulatorBootedSaysThereIsNothingToWatch() {
        let cards = map(simulators: [device("iPhone", state: "Shutdown")])

        XCTAssertEqual(
            cards,
            [
                .nothingToWatch(
                    NothingToWatchViewModel(
                        title: "Ready, nothing to watch yet",
                        detail: "Boot a simulator and run your app. Brim picks up model sessions automatically.",
                        openSimulatorTitle: "Open Simulator"))
            ])
    }

    func test_map_withEverySourceOffSaysNothingIsListeningWhateverIsBooted() {
        let sourcesOff = EmptyStateCard.sourcesOff(
            SourcesOffViewModel(
                title: "Not listening",
                detail: "The log and the probe are both off. Turn one on in Settings to pick up model sessions.",
                openSettingsTitle: "Open Sources Settings…"))

        XCTAssertEqual(map(simulators: [], sourcesOff: true), [sourcesOff])
        XCTAssertEqual(map(simulators: [device("iPhone 17")], sourcesOff: true), [sourcesOff])
    }

    func test_map_withEverySourceOffKeepsTheProblemsFirst() {
        let cards = map(availability: .unavailable(.modelNotReady), simulators: [device("iPhone 16", runtime: "iOS-26-5")], sourcesOff: true)

        XCTAssertEqual(cards.count, 3)
        guard case .modelUnavailable = cards[0], case .versionMismatch = cards[1], case .sourcesOff = cards[2] else { return XCTFail("Got \(cards)") }
    }

    func test_map_listensOnTheOneBootedSimulator() {
        let cards = map(simulators: [device("iPhone 17"), device("iPad", state: "Shutdown")])

        XCTAssertEqual(
            cards,
            [
                .listening(
                    ListeningViewModel(
                        title: "Listening on iPhone 17",
                        detail: "Sessions appear as soon as your app calls the model.",
                        simulators: ["iPhone 17 · iOS 27.1"]))
            ])
    }

    func test_map_listensOnSeveralBootedSimulatorsListedByName() {
        let cards = map(simulators: [device("iPhone 17"), device("iPad Air"), device("Apple Watch", runtime: "watchOS-27-0")])

        guard case .listening(let listening) = cards.last else { return XCTFail("Got \(cards)") }
        XCTAssertEqual(listening.title, "Listening on 3 simulators")
        XCTAssertEqual(listening.simulators, ["Apple Watch · watchOS 27.0", "iPad Air · iOS 27.1", "iPhone 17 · iOS 27.1"])
    }

    func test_map_saysWhyTheModelIsUnavailableFirst() {
        let cases: [(HostModel.UnavailableReason, String, String)] = [
            (
                .modelNotReady, "Apple Intelligence is still downloading",
                "The on-device model isn't ready on this Mac, so the Simulator can't use it yet."
            ),
            (.appleIntelligenceNotEnabled, "Apple Intelligence is off", "Turn it on in System Settings: the Simulator uses this Mac's model."),
            (.deviceNotEligible, "This Mac can't run Apple Intelligence", "The Simulator uses this Mac's model, so model requests will fail here."),
            (.other, "The on-device model is unavailable", "The Simulator uses this Mac's model, so model requests will fail until it's available."),
        ]
        for (reason, title, detail) in cases {
            let cards = map(availability: .unavailable(reason), simulators: [])

            XCTAssertEqual(
                cards.first,
                .modelUnavailable(
                    ModelUnavailableViewModel(
                        title: title, detail: detail, settingsLinkTitle: "Open Apple Intelligence & Siri Settings")), "For \(reason)")
            XCTAssertEqual(cards.count, 2, "Expected the nothing to watch card after it")
        }
    }

    func test_map_comparesTheFirstMismatchedSimulatorByNameWithThisMac() {
        let cards = map(simulators: [device("iPhone 17"), device("iPhone 16", runtime: "iOS-26-5"), device("iPad", runtime: "iOS-26-2")])

        XCTAssertEqual(
            cards.first,
            .versionMismatch(
                VersionMismatchViewModel(
                    title: "The Simulator may not reach the model",
                    subtitle: "Mac and simulator major versions should match.",
                    hostCaption: "This Mac", hostValue: "macOS 27.1",
                    simulatorCaption: "iPad", simulatorValue: "iOS 26.2",
                    mismatchAccessibilityLabel: "doesn't match",
                    advice: "Install an iOS 27 simulator runtime in Xcode, then boot a simulator that uses it.")))
        XCTAssertEqual(cards.count, 2, "Expected the listening card after it")
    }

    func test_map_ignoresMismatchesOnSimulatorsThatArentBooted() {
        let cards = map(simulators: [device("iPhone 16", state: "Shutdown", runtime: "iOS-26-5")])

        XCTAssertEqual(cards.count, 1)
        guard case .nothingToWatch = cards.first else { return XCTFail("Got \(cards)") }
    }

    // MARK: - Helpers

    private func map(availability: HostModel.Availability = .available, simulators: [SimulatorDevice], sourcesOff: Bool = false) -> [EmptyStateCard] {
        EmptyStatePresenter.map(
            host: HostModel(majorVersion: 27, minorVersion: 1, availability: availability), simulators: simulators, sourcesOff: sourcesOff,
            locale: Locale(identifier: "en_US"))
    }

    private func device(_ name: String, state: String = "Booted", runtime: String = "iOS-27-1") -> SimulatorDevice {
        makeDevice(udid: name, name: name, state: state, runtime: SimulatorRuntime(identifier: "com.apple.CoreSimulator.SimRuntime.\(runtime)"))
    }
}
