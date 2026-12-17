import BrimCore
import Cocoa
import Testing

@testable import BrimApp

@MainActor
struct PopoverHeaderBarTests {
    @Test("A source failing is announced as its line appears") func announcesFailure() {
        let sut = PopoverHeaderBar()
        var announced: [String] = []
        sut.postAccessibility = { _, notification, info in
            if notification == .announcementRequested, let text = info?[.announcement] as? String { announced.append(text) }
        }
        let failed = header(sourceHealth: [.probe: .failed(.anotherBrimListening(path: "/Users/someone/Brim/probe.sock"))])

        sut.display(header())
        sut.display(failed)
        sut.display(failed)

        #expect(announced == ["Probe failed: Another Brim is already listening on ~/Brim/probe.sock."])
    }

    @Test("Sources failing together are one announcement, as each would cut off the one before")
    func announcesTogether() {
        let sut = PopoverHeaderBar()
        var announced: [String] = []
        sut.postAccessibility = { _, notification, info in
            if notification == .announcementRequested, let text = info?[.announcement] as? String { announced.append(text) }
        }

        sut.display(header())
        sut.display(
            header(sourceHealth: [
                .log: .failed(.simulatorsNotListed(reason: "simctl failed")),
                .probe: .failed(.anotherBrimListening(path: "/Users/someone/Brim/probe.sock")),
            ]))

        #expect(announced.count == 1)
        #expect(announced.first?.components(separatedBy: "\n").count == 2)
    }

    @Test("An announcement is posted to the window, as VoiceOver doesn't speak one posted to a view; outside a window, to the app")
    func announcesThroughTheWindow() {
        let sut = PopoverHeaderBar()
        var elements: [AnyObject] = []
        sut.postAccessibility = { element, _, _ in elements.append(element as AnyObject) }
        let failed = header(sourceHealth: [.probe: .failed(.anotherBrimListening(path: "/Users/someone/Brim/probe.sock"))])
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 60), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false

        sut.display(header())
        sut.display(failed)
        window.contentView = sut
        sut.display(header())
        sut.display(failed)

        #expect(elements.count == 2)
        #expect(elements.first === NSApp)
        #expect(elements.last === window)
    }

    @Test("The header shows the host model, with its availability as a tooltip") func hostModel() {
        let sut = PopoverHeaderBar()

        sut.display(header(host: HostModel(majorVersion: 27, minorVersion: 1, availability: .unavailable(.modelNotReady))))

        #expect(sut.hostModel.stringValue == "macOS 27.1 model")
        #expect(sut.hostModel.toolTip != nil)
    }

    @Test("Each source reads as one element with its full status") func sources() {
        let sut = PopoverHeaderBar()

        sut.display(header(sourceHealth: [.log: .running, .probe: .reconnecting(attempt: 2)]))

        let labels = sut.sources.arrangedSubviews.map { $0.accessibilityLabel() }
        #expect(labels == header(sourceHealth: [.log: .running, .probe: .reconnecting(attempt: 2)]).sources.map(\.accessibilityLabel))
        #expect(sut.sources.arrangedSubviews.allSatisfy { $0.isAccessibilityElement() })
    }

    @Test("A source whose health changed fades in with live timing; one unchanged doesn't move") func sourceFades() throws {
        let sut = PopoverHeaderBar()
        sut.motion = MotionPlayer(reduceMotion: { false })
        sut.display(header(sourceHealth: [.log: .running, .probe: .running]))

        sut.display(header(sourceHealth: [.log: .running, .probe: .reconnecting(attempt: 1)]))

        let faded = sut.sources.arrangedSubviews.map { $0.layer?.animation(forKey: MotionPlayer.opacityKey) as? CABasicAnimation }
        #expect(faded[0] == nil)
        #expect(faded[1]?.duration == 0.2)
    }

    @Test("The sources come in without moving the first time the header shows") func firstShowing() {
        let sut = PopoverHeaderBar()
        sut.motion = MotionPlayer(reduceMotion: { false })

        sut.display(header(sourceHealth: [.log: .running, .probe: .running]))

        #expect(sut.sources.arrangedSubviews.allSatisfy { $0.layer?.animation(forKey: MotionPlayer.opacityKey) == nil })
    }

    @Test("A source is known by which it is, not its place") func sourceKeys() {
        let sut = PopoverHeaderBar()
        sut.display(header(sourceHealth: [.log: .running, .probe: .running]))

        let keys = sut.sources.arrangedSubviews.compactMap { ($0 as? any ShownElement)?.elementKey }

        #expect(keys == ["source log running", "source probe running"])
    }

    @Test("A new header replaces the sources shown before") func replacedSources() {
        let sut = PopoverHeaderBar()

        sut.display(header(sourceHealth: [.probe: .reconnecting(attempt: 1)]))
        sut.display(header())

        #expect(sut.sources.arrangedSubviews.count == header().sources.count)
    }

    @Test("Each source with a problem gets a line with its reason, in red when it failed; none hides the lines") func problems() {
        let sut = PopoverHeaderBar()
        let failing = header(sourceHealth: [
            .log: .degraded(.logFormatNotUnderstood), .probe: .failed(.unreadableFile(name: "a.jsonl", reason: "Gone.")),
        ])

        sut.display(failing)
        let lines = sut.problems.arrangedSubviews.compactMap { $0 as? NSTextField }

        #expect(lines.map(\.stringValue) == failing.problems.map(\.text))
        #expect(lines.map { $0.attributedStringValue.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor } == [.brimAmber, .brimRed])
        #expect(!sut.problems.isHidden)

        sut.display(header())
        #expect(sut.problems.arrangedSubviews.isEmpty)
        #expect(sut.problems.isHidden)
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

    @Test("At 360 wide the host model shows beside two sources") func hostModelFits() {
        let sut = laidOut(header(), width: 360)

        #expect(isShown(sut.hostModel))
    }

    @Test("With too many sources the host model gives way whole, and the sources keep their text") func hostModelGivesWay() {
        let crowded = header(sourceHealth: [.log: .reconnecting(attempt: 1), .probe: .reconnecting(attempt: 1)])

        let sut = laidOut(crowded, width: 360)

        #expect(sut.hostModel.superview == nil || sut.hostModel.isHidden, "Expected it gone, not clipped")
        for case let text as NSTextField in sut.sources.arrangedSubviews.flatMap(\.subviews) {
            #expect(text.frame.width >= text.intrinsicContentSize.width, "Expected \(text.stringValue) whole")
        }
    }

    @Test("In a window, the host model comes back once the sources take less room") func hostModelReturnsInAWindow() {
        let sut = PopoverHeaderBar()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 60), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let content = NSView()
        content.addPinned(sut)
        window.contentView = content
        sut.display(header(sourceHealth: [.log: .reconnecting(attempt: 1), .probe: .reconnecting(attempt: 1)]))
        window.layoutIfNeeded()
        #expect(!isShown(sut.hostModel), "Expected it hidden beside two reconnecting sources")

        sut.display(header())
        window.layoutIfNeeded()

        #expect(isShown(sut.hostModel))
    }

    private func laidOut(_ viewModel: PopoverHeaderViewModel, width: CGFloat) -> PopoverHeaderBar {
        let sut = PopoverHeaderBar()
        sut.display(viewModel)
        sut.frame = CGRect(x: 0, y: 0, width: width, height: sut.fittingSize.height)
        sut.layoutSubtreeIfNeeded()
        return sut
    }

    /// In the header, not hidden, and wider than a letter or two.
    private func isShown(_ view: NSView) -> Bool {
        view.superview != nil && !view.isHidden && view.frame.width >= 40
    }

    private func header(
        host: HostModel = HostModel(majorVersion: 27, minorVersion: 1, availability: .available),
        sourceHealth: [Event.SourceKind: SourceHealth] = [:], isPaused: Bool = false
    ) -> PopoverHeaderViewModel {
        PopoverHeaderPresenter.map(
            host: host, sourceHealth: sourceHealth, isPaused: isPaused, locale: Locale(identifier: "en_US"),
            home: URL(fileURLWithPath: "/Users/someone", isDirectory: true))
    }
}
