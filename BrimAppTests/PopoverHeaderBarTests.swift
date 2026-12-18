import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class PopoverHeaderBarTests: XCTestCase {
    func test_display_announcesASourceFailingAsItsLineAppears() {
        let sut = makeSUT()
        var announced: [String] = []
        sut.postAccessibility = { _, notification, info in
            if notification == .announcementRequested, let text = info?[.announcement] as? String { announced.append(text) }
        }
        let failed = header(sourceHealth: [.probe: .failed(.anotherBrimListening(path: "/Users/someone/Brim/probe.sock"))])

        sut.display(header())
        sut.display(failed)
        sut.display(failed)

        XCTAssertEqual(announced, ["Probe failed: Another Brim is already listening on ~/Brim/probe.sock."])
    }

    func test_display_announcesSourcesFailingTogetherOnceAsEachWouldCutOffTheOneBefore() {
        let sut = makeSUT()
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

        XCTAssertEqual(announced.count, 1)
        XCTAssertEqual(announced.first?.components(separatedBy: "\n").count, 2)
    }

    func test_display_postsAnAnnouncementToTheWindowAsVoiceOverDoesntSpeakOnePostedToAViewAndOutsideAWindowToTheApp() {
        let sut = makeSUT()
        var elements: [ObjectIdentifier] = []
        sut.postAccessibility = { element, _, _ in elements.append(ObjectIdentifier(element as AnyObject)) }
        let failed = header(sourceHealth: [.probe: .failed(.anotherBrimListening(path: "/Users/someone/Brim/probe.sock"))])
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 60), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false

        sut.display(header())
        sut.display(failed)
        window.contentView = sut
        sut.display(header())
        sut.display(failed)

        XCTAssertEqual(elements.count, 2)
        XCTAssertEqual(elements.first, ObjectIdentifier(NSApp))
        XCTAssertEqual(elements.last, ObjectIdentifier(window))
    }

    func test_display_showsTheHostModelWithItsAvailabilityAsATooltip() {
        let sut = makeSUT()

        sut.display(header(host: HostModel(majorVersion: 27, minorVersion: 1, availability: .unavailable(.modelNotReady))))

        XCTAssertEqual(sut.hostModel.stringValue, "macOS 27.1 model")
        XCTAssertNotNil(sut.hostModel.toolTip)
    }

    func test_sources_readAsOneElementEachWithTheirFullStatus() {
        let sut = makeSUT()

        sut.display(header(sourceHealth: [.log: .running, .probe: .reconnecting(attempt: 2)]))

        let labels = sut.sources.arrangedSubviews.map { $0.accessibilityLabel() }
        XCTAssertEqual(labels, header(sourceHealth: [.log: .running, .probe: .reconnecting(attempt: 2)]).sources.map(\.accessibilityLabel))
        XCTAssertTrue(sut.sources.arrangedSubviews.allSatisfy { $0.isAccessibilityElement() })
    }

    func test_display_fadesInASourceWhoseHealthChangedWithLiveTimingAndLeavesOneUnchanged() {
        let sut = makeSUT()
        sut.motion = MotionPlayer(reduceMotion: { false })
        sut.display(header(sourceHealth: [.log: .running, .probe: .running]))

        sut.display(header(sourceHealth: [.log: .running, .probe: .reconnecting(attempt: 1)]))

        let faded = sut.sources.arrangedSubviews.map { $0.layer?.animation(forKey: MotionPlayer.opacityKey) as? CABasicAnimation }
        XCTAssertNil(faded[0])
        XCTAssertEqual(faded[1]?.duration, 0.2)
    }

    func test_display_theFirstTimeBringsTheSourcesInWithoutMoving() {
        let sut = makeSUT()
        sut.motion = MotionPlayer(reduceMotion: { false })

        sut.display(header(sourceHealth: [.log: .running, .probe: .running]))

        XCTAssertTrue(sut.sources.arrangedSubviews.allSatisfy { $0.layer?.animation(forKey: MotionPlayer.opacityKey) == nil })
    }

    func test_sources_areKnownByWhichTheyAreNotTheirPlace() {
        let sut = makeSUT()
        sut.display(header(sourceHealth: [.log: .running, .probe: .running]))

        let keys = sut.sources.arrangedSubviews.compactMap { ($0 as? any ShownElement)?.elementKey }

        XCTAssertEqual(keys, ["source log running", "source probe running"])
    }

    func test_display_ofANewHeaderReplacesTheSourcesShownBefore() {
        let sut = makeSUT()

        sut.display(header(sourceHealth: [.probe: .reconnecting(attempt: 1)]))
        sut.display(header())

        XCTAssertEqual(sut.sources.arrangedSubviews.count, header().sources.count)
    }

    func test_problems_giveEachSourceWithAProblemALineWithItsReasonInRedWhenItFailedAndNoneHidesTheLines() {
        let sut = makeSUT()
        let failing = header(sourceHealth: [
            .log: .degraded(.logFormatNotUnderstood), .probe: .failed(.unreadableFile(name: "a.jsonl", reason: "Gone.")),
        ])

        sut.display(failing)
        let lines = sut.problems.arrangedSubviews.compactMap { $0 as? NSTextField }

        XCTAssertEqual(lines.map(\.stringValue), failing.problems.map(\.text))
        XCTAssertEqual(
            lines.map { $0.attributedStringValue.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor }, [.brimAmber, .brimRed])
        XCTAssertFalse(sut.problems.isHidden)

        sut.display(header())
        XCTAssertTrue(sut.problems.arrangedSubviews.isEmpty)
        XCTAssertTrue(sut.problems.isHidden)
    }

    func test_pauseButton_saysWhatItDoesAndAsksToToggle() {
        let sut = makeSUT()
        var toggles = 0
        sut.onTogglePause = { toggles += 1 }

        sut.display(header(isPaused: true))
        sut.pauseButton.performClick(nil)

        let button = header(isPaused: true).pauseButton
        XCTAssertEqual(sut.pauseButton.toolTip, button.toolTip)
        XCTAssertEqual(sut.pauseButton.accessibilityLabel(), button.accessibilityLabel)
        XCTAssertNotNil(sut.pauseButton.image)
        XCTAssertEqual(toggles, 1)
    }

    func test_hostModel_at360WideShowsBesideTwoSources() {
        let sut = laidOut(header(), width: 360)

        XCTAssertTrue(isShown(sut.hostModel))
    }

    func test_hostModel_withTooManySourcesGivesWayWholeAndTheSourcesKeepTheirText() {
        let crowded = header(sourceHealth: [.log: .reconnecting(attempt: 1), .probe: .reconnecting(attempt: 1)])

        let sut = laidOut(crowded, width: 360)

        XCTAssertTrue(sut.hostModel.superview == nil || sut.hostModel.isHidden, "Expected it gone, not clipped")
        for case let text as NSTextField in sut.sources.arrangedSubviews.flatMap(\.subviews) {
            XCTAssertGreaterThanOrEqual(text.frame.width, text.intrinsicContentSize.width, "Expected \(text.stringValue) whole")
        }
    }

    func test_hostModel_inAWindowComesBackOnceTheSourcesTakeLessRoom() {
        let sut = makeSUT()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 60), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let content = NSView()
        content.addPinned(sut)
        window.contentView = content
        sut.display(header(sourceHealth: [.log: .reconnecting(attempt: 1), .probe: .reconnecting(attempt: 1)]))
        window.layoutIfNeeded()
        XCTAssertFalse(isShown(sut.hostModel), "Expected it hidden beside two reconnecting sources")

        sut.display(header())
        window.layoutIfNeeded()

        XCTAssertTrue(isShown(sut.hostModel))
    }

    // MARK: - Helpers

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> PopoverHeaderBar {
        let sut = PopoverHeaderBar()
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }

    private func laidOut(_ viewModel: PopoverHeaderViewModel, width: CGFloat, file: StaticString = #filePath, line: UInt = #line) -> PopoverHeaderBar
    {
        let sut = makeSUT(file: file, line: line)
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
