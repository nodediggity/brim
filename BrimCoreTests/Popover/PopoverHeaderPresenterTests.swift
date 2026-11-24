import BrimCore
import XCTest

final class PopoverHeaderPresenterTests: XCTestCase {
    func test_map_namesTheHostModelAndSaysWhetherAppleIntelligenceIsOn() {
        let sut = map(host: HostModel(majorVersion: 27, minorVersion: 0, availability: .available))

        XCTAssertEqual(sut.hostModel, "macOS 27.0 model")
        XCTAssertEqual(sut.hostModelToolTip, "Simulator requests run on this Mac's model. Apple Intelligence on")
    }

    func test_map_saysWhyAppleIntelligenceIsUnavailable() {
        let cases: [(HostModel.UnavailableReason, String)] = [
            (.modelNotReady, "the model is still downloading"),
            (.appleIntelligenceNotEnabled, "Apple Intelligence is off"),
            (.deviceNotEligible, "this Mac can't run Apple Intelligence"),
            (.other, "the model can't be used"),
        ]
        for (reason, wording) in cases {
            let sut = map(host: HostModel(majorVersion: 27, minorVersion: 1, availability: .unavailable(reason)))

            XCTAssertEqual(sut.hostModelToolTip, "Simulator requests run on this Mac's model. Apple Intelligence unavailable: \(wording)", "For \(reason)")
        }
    }

    func test_map_showsTheLogAndProbeAlwaysAndTheDemoOnlyWithAHealth() {
        XCTAssertEqual(map().sources.map(\.text), ["Log", "Counter"])
        XCTAssertEqual(map(health: [.demo: .finished]).sources.map(\.text), ["Log", "Counter", "Demo"])
    }

    func test_map_showsEachHealthWithItsMarkToneTextAndStatus() {
        let problem = SourceHealth.Problem.logFormatNotUnderstood
        let detail = problem.description(locale: locale)
        let cases: [(SourceHealth?, SourceStatusViewModel)] = [
            (.running, status(.dot, .running, "Log", "running")),
            (.reconnecting(attempt: 3), status(.reconnecting, .reconnecting, "Log reconnecting", "reconnecting (attempt 3)")),
            (.degraded(problem), status(.problem, .problem, "Log", "degraded: \(detail)")),
            (.failed(problem), status(.problem, .problem, "Log", "failed: \(detail)")),
            (.finished, status(.ring, .off, "Log", "finished")),
            (.idle, status(.ring, .off, "Log", "off")),
            (nil, status(.ring, .off, "Log", "off")),
        ]
        for (health, expected) in cases {
            let sut = map(health: health.map { [.log: $0] } ?? [:])

            XCTAssertEqual(sut.sources.first, expected, "For \(String(describing: health))")
        }
    }

    func test_map_namesEachSourceInFullInItsStatus() {
        let sut = map(health: [.log: .running, .probe: .running, .demo: .running])

        XCTAssertEqual(sut.sources.map(\.accessibilityLabel), ["Unified log (tier A): running", "Probe (tier C): running", "Demo replay: running"])
    }

    func test_map_offersToPauseWhileTrackingAndToResumeWhilePaused() {
        XCTAssertEqual(map(isPaused: false).pauseButton, PauseButtonViewModel(symbol: "pause.fill", toolTip: "Pause tracking: numbers freeze until you resume", accessibilityLabel: "Pause tracking"))
        XCTAssertEqual(map(isPaused: true).pauseButton, PauseButtonViewModel(symbol: "play.fill", toolTip: "Resume tracking", accessibilityLabel: "Resume tracking"))
    }

    // MARK: - Helpers

    private let locale = Locale(identifier: "en_US")

    private func map(
        host: HostModel = HostModel(majorVersion: 27, minorVersion: 0, availability: .available),
        health: [Event.SourceKind: SourceHealth] = [:], isPaused: Bool = false
    ) -> PopoverHeaderViewModel {
        PopoverHeaderPresenter.map(host: host, sourceHealth: health, isPaused: isPaused, locale: locale)
    }

    private func status(_ mark: SourceStatusViewModel.Mark, _ tone: SourceStatusViewModel.Tone, _ text: String, _ word: String) -> SourceStatusViewModel {
        SourceStatusViewModel(mark: mark, tone: tone, text: text, accessibilityLabel: "Unified log (tier A): \(word)")
    }
}
