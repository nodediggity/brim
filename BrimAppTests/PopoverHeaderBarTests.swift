@testable import BrimApp
import BrimCore
import Cocoa
import Testing

@MainActor
struct PopoverHeaderBarTests {
    @Test("The header shows the host model, with its availability as a tooltip") func hostModel() {
        let sut = PopoverHeaderBar()

        sut.display(header(host: HostModel(majorVersion: 27, minorVersion: 1, availability: .unavailable(.modelNotReady))))

        #expect(sut.hostModel.stringValue == "macOS 27.1 model")
        #expect(sut.hostModel.toolTip != nil)
    }

    @Test("Each source reads as one element with its full status") func sources() {
        let sut = PopoverHeaderBar()

        sut.display(header(sourceHealth: [.log: .running, .demo: .reconnecting(attempt: 2)]))

        let labels = sut.sources.arrangedSubviews.map { $0.accessibilityLabel() }
        #expect(labels == header(sourceHealth: [.log: .running, .demo: .reconnecting(attempt: 2)]).sources.map(\.accessibilityLabel))
        #expect(sut.sources.arrangedSubviews.allSatisfy { $0.isAccessibilityElement() })
    }

    @Test("A new header replaces the sources shown before") func replacedSources() {
        let sut = PopoverHeaderBar()

        sut.display(header(sourceHealth: [.demo: .running]))
        sut.display(header())

        #expect(sut.sources.arrangedSubviews.count == header().sources.count)
    }

    @Test("The pause button says what it does and asks to toggle") func pauseButton() {
        let sut = PopoverHeaderBar()
        var toggles = 0
        sut.onTogglePause = { toggles += 1 }

        sut.display(header(isPaused: true))
        sut.pauseButton.performClick(nil)

        let button = header(isPaused: true).pauseButton
        #expect(sut.pauseButton.toolTip == button.toolTip)
        #expect(sut.pauseButton.accessibilityLabel() == button.accessibilityLabel)
        #expect(sut.pauseButton.image != nil)
        #expect(toggles == 1)
    }

    private func header(
        host: HostModel = HostModel(majorVersion: 27, minorVersion: 1, availability: .available),
        sourceHealth: [Event.SourceKind: SourceHealth] = [:], isPaused: Bool = false
    ) -> PopoverHeaderViewModel {
        PopoverHeaderPresenter.map(host: host, sourceHealth: sourceHealth, isPaused: isPaused, locale: Locale(identifier: "en_US"))
    }
}
