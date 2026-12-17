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

            XCTAssertEqual(
                sut.hostModelToolTip, "Simulator requests run on this Mac's model. Apple Intelligence unavailable: \(wording)", "For \(reason)")
        }
    }

    func test_map_wordsASocketsPathFromTheHome() {
        let problems = map(health: [.probe: .failed(.anotherBrimListening(path: "/Users/someone/Brim/probe.sock"))]).problems

        XCTAssertEqual(problems.map(\.text), ["Probe failed: Another Brim is already listening on ~/Brim/probe.sock."])
    }

    func test_map_showsTheLogAndTheProbeOnly() {
        XCTAssertEqual(map().sources.map(\.text), ["Log", "Probe"])
        XCTAssertEqual(map().sources.map(\.source), [.log, .probe])
        XCTAssertEqual(map(health: [.trace: .finished]).sources.map(\.text), ["Log", "Probe"])
    }

    func test_map_showsEachHealthWithItsMarkToneTextAndStatus() {
        let problem = SourceHealth.Problem.logFormatNotUnderstood
        let detail = SourceProblemWording.description(of: problem, locale: locale, home: home)
        let cases: [(SourceHealth?, SourceStatusViewModel)] = [
            (.running, status(.running, "Log", "running")),
            (.reconnecting(attempt: 3), status(.reconnecting, "Log reconnecting", "reconnecting (attempt 3)")),
            (.degraded(problem), status(.problem, "Log", "degraded: \(detail)")),
            (.failed(problem), status(.problem, "Log", "failed: \(detail)")),
            (.finished, status(.off, "Log", "finished")),
            (.idle, status(.off, "Log", "off")),
            (nil, status(.off, "Log", "off")),
        ]
        for (health, expected) in cases {
            let sut = map(health: health.map { [.log: $0] } ?? [:])

            XCTAssertEqual(sut.sources.first, expected, "For \(String(describing: health))")
        }
    }

    func test_map_givesALineForEachSourceThatFailedOrIsDegradedInTheHeadersOrder() {
        let unreadable = SourceHealth.Problem.unreadableFile(name: "events.ndjson", reason: "No such file")
        let unknownFormat = SourceHealth.Problem.logFormatNotUnderstood

        let sut = map(health: [.probe: .failed(unreadable), .log: .degraded(unknownFormat)])

        XCTAssertEqual(
            sut.problems,
            [
                SourceProblemViewModel(
                    severity: .degraded, text: "Log degraded: \(SourceProblemWording.description(of: unknownFormat, locale: locale, home: home))"),
                SourceProblemViewModel(
                    severity: .failed, text: "Probe failed: \(SourceProblemWording.description(of: unreadable, locale: locale, home: home))"),
            ])
    }

    func test_announcements_tellOfASourceFailingWhenItStartsToFail() {
        let failed = map(health: [.probe: .failed(.anotherBrimListening(path: "/Users/someone/Brim/probe.sock"))])

        XCTAssertEqual(failed.announcements(since: map()), ["Probe failed: Another Brim is already listening on ~/Brim/probe.sock."])
        XCTAssertEqual(failed.announcements(since: failed), [])
        XCTAssertEqual(failed.announcements(since: nil), [])
        XCTAssertEqual(map(health: [.log: .degraded(.logFormatNotUnderstood)]).announcements(since: map()), [])
    }

    func test_map_givesNoLineForAHealthWithoutAReason() {
        let healths: [SourceHealth] = [.idle, .running, .reconnecting(attempt: 2), .finished]

        for health in healths {
            XCTAssertEqual(map(health: [.log: health, .probe: health]).problems, [], "For \(health)")
        }
    }

    func test_map_namesEachSourceInFullInItsStatus() {
        let sut = map(health: [.log: .running, .probe: .running])

        XCTAssertEqual(sut.sources.map(\.accessibilityLabel), ["Unified log (tier A): running", "Probe (tier C): running"])
    }

    func test_map_offersToPauseWhileTrackingAndToResumeWhilePaused() {
        XCTAssertEqual(
            map(isPaused: false).pauseButton,
            PauseButtonViewModel(action: .pause, toolTip: "Pause tracking: numbers freeze until you resume", accessibilityLabel: "Pause tracking"))
        XCTAssertEqual(
            map(isPaused: true).pauseButton, PauseButtonViewModel(action: .resume, toolTip: "Resume tracking", accessibilityLabel: "Resume tracking"))
    }

    // MARK: - Helpers

    private let locale = Locale(identifier: "en_US")
    private let home = URL(fileURLWithPath: "/Users/someone", isDirectory: true)

    private func map(
        host: HostModel = HostModel(majorVersion: 27, minorVersion: 0, availability: .available),
        health: [Event.SourceKind: SourceHealth] = [:], isPaused: Bool = false
    ) -> PopoverHeaderViewModel {
        PopoverHeaderPresenter.map(host: host, sourceHealth: health, isPaused: isPaused, locale: locale, home: home)
    }

    private func status(_ state: SourceStatusViewModel.State, _ text: String, _ word: String) -> SourceStatusViewModel {
        SourceStatusViewModel(source: .log, state: state, text: text, accessibilityLabel: "Unified log (tier A): \(word)")
    }
}
