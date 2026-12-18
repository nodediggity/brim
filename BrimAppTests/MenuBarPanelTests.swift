import AppKit
import BrimCore
import XCTest

@testable import BrimApp

@MainActor
final class MenuBarPanelTests: XCTestCase {
    func test_origin_hangsThePanelFromTheItemItsLeftEdgeUnderTheItems() {
        let origin = MenuBarPanelPlacement.origin(for: size, under: item(x: 900), in: visible)

        XCTAssertEqual(origin, CGPoint(x: 900, y: 1_070 - 300))
    }

    func test_origin_nearTheScreensRightEdgeSlidesLeft8FromIt() {
        let origin = MenuBarPanelPlacement.origin(for: size, under: item(x: 1_800), in: visible)

        XCTAssertEqual(origin.x, 1_920 - 8 - size.width)
    }

    func test_origin_neverStartsLeftOfTheScreensLeftEdgePlus8() {
        let wide = CGSize(width: 2_000, height: 300)

        let origin = MenuBarPanelPlacement.origin(for: wide, under: item(x: 100), in: visible)

        XCTAssertEqual(origin.x, 8)
    }

    func test_room_runsFromTheItemsBottomTo8AboveTheScreens() {
        let aboveTheDock = CGRect(x: 0, y: 80, width: 1_920, height: 990)

        let room = MenuBarPanelPlacement.room(under: item(x: 900), in: aboveTheDock)

        XCTAssertEqual(room, 1_070 - 80 - 8)
    }

    func test_show_putsThePanelInFrontAndCloseTakesItOff() {
        let (sut, screen, _) = makeSUT()

        sut.show(under: item(x: 900), in: visible)
        XCTAssertTrue(sut.isShown)
        XCTAssertEqual(screen.orderedFront, 1)

        sut.close()
        XCTAssertFalse(sut.isShown)
        XCTAssertEqual(screen.orderedOut, 1)
    }

    func test_windowDidResignKey_closesThePanelAsAfterAClickOutside() {
        let (sut, _, _) = makeSUT()
        sut.show(under: item(x: 900), in: visible)

        sut.windowDidResignKey(Notification(name: NSWindow.didResignKeyNotification, object: sut.panel))

        XCTAssertFalse(sut.isShown)
    }

    func test_show_isToldFirstWithTheRoomBelowTheItem() {
        let (sut, _, _) = makeSUT()
        var told: [(shown: Bool, room: CGFloat)] = []
        sut.onWillShow = { [unowned sut] room, _ in told.append((sut.isShown, room)) }

        sut.show(under: item(x: 900), in: visible)
        sut.close()
        sut.show(under: item(x: 900), in: visible)

        XCTAssertEqual(told.map(\.shown), [false, false])
        let room = MenuBarPanelPlacement.room(under: item(x: 900), in: visible)
        XCTAssertEqual(told.map(\.room), [room, room])
    }

    func test_cancelOperation_handsEscapeToTheController() {
        let (sut, _, _) = makeSUT()
        var escapes = 0
        sut.onEscape = { escapes += 1 }

        sut.panel.cancelOperation(nil)

        XCTAssertEqual(escapes, 1)
    }

    func test_fitToContent_forAChangeTheUserMadeAnimatesToTheContentsSizeKeepingTheTop() {
        let content = SizedContent(height: 300)
        let (sut, _, time) = makeSUT(content)
        sut.show(under: item(x: 900), in: visible)
        let top = sut.panel.frame.maxY
        content.height = 500

        sut.fitToContent(as: .layout)

        XCTAssertEqual(sut.panel.frame.height, 300)
        XCTAssertEqual(content.view.frame.maxY, sut.panel.contentView?.bounds.maxY)
        time.advance(by: 0.1)
        XCTAssertGreaterThan(sut.panel.frame.height, 300)
        XCTAssertLessThan(sut.panel.frame.height, 500)
        time.advance(by: 1)
        XCTAssertEqual(sut.panel.frame.height, 500)
        XCTAssertEqual(sut.panel.frame.maxY, top)
        XCTAssertEqual(content.view.frame.minY, 0)
    }

    func test_show_afterClosingWhileAnimatingTakesTheContentsSizeAtOnce() {
        let content = SizedContent(height: 300)
        let (sut, _, time) = makeSUT(content)
        sut.show(under: item(x: 900), in: visible)
        content.height = 500
        sut.fitToContent(as: .layout)

        sut.close()
        content.height = 200
        sut.show(under: item(x: 900), in: visible)

        XCTAssertEqual(sut.panel.frame.height, 200)
        time.advance(by: 1)
        XCTAssertEqual(sut.panel.frame.height, 200)
    }

    func test_fitToContent_atOnceWhileAnimatingBecomesTheAnimationsEnd() {
        let content = SizedContent(height: 300)
        let (sut, _, time) = makeSUT(content)
        sut.show(under: item(x: 900), in: visible)
        content.height = 500
        sut.fitToContent(as: .layout)

        content.height = 400
        sut.fitToContent()

        XCTAssertEqual(sut.panel.frame.height, 300)
        time.advance(by: 1)
        XCTAssertFalse(sut.isAnimating)
        XCTAssertEqual(sut.panel.frame.height, 400)
    }

    func test_fitToContent_withReduceMotionTakesTheNewSizeAtOnce() {
        let content = SizedContent(height: 300)
        let (sut, _, _) = makeSUT(content)
        sut.motion = MotionPlayer(reduceMotion: { true })
        sut.show(under: item(x: 900), in: visible)
        content.height = 500

        sut.fitToContent(as: .expand)

        XCTAssertEqual(sut.panel.frame.height, 500)
    }

    func test_close_stopsThePanelWhereItIs() {
        let content = SizedContent(height: 300)
        let (sut, _, time) = makeSUT(content)
        sut.show(under: item(x: 900), in: visible)
        content.height = 500
        sut.fitToContent(as: .layout)
        time.advance(by: 0.05)

        sut.close()
        let closed = sut.panel.frame
        time.advance(by: 1)

        XCTAssertEqual(sut.panel.frame, closed)
        XCTAssertLessThan(closed.height, 500)
    }

    func test_deinit_releasesThePanelThoughItWasAnimating() {
        let content = SizedContent(height: 300)
        let (sut, _, _) = makeSUT(content)
        sut.show(under: item(x: 900), in: visible)
        content.height = 500

        sut.fitToContent(as: .layout)

        XCTAssertTrue(sut.isAnimating)
    }

    func test_fitToContent_forAnythingElseTakesTheContentsSizeAtOnceKeepingTheTop() {
        let content = SizedContent(height: 300)
        let (sut, _, _) = makeSUT(content)
        sut.show(under: item(x: 900), in: visible)
        let top = sut.panel.frame.maxY
        content.height = 200

        sut.fitToContent()

        XCTAssertEqual(sut.panel.frame.height, 200)
        XCTAssertEqual(sut.panel.frame.maxY, top)
        XCTAssertEqual(content.view.frame, sut.panel.contentView?.bounds)
    }

    func test_fitToContent_whileClosedDoesNothing() {
        let content = SizedContent(height: 300)
        let (sut, _, _) = makeSUT(content)
        sut.show(under: item(x: 900), in: visible)
        sut.close()
        content.height = 200

        sut.fitToContent()

        XCTAssertEqual(sut.panel.frame.height, 300)
    }

    // MARK: - Helpers

    private let size = CGSize(width: 360, height: 300)
    /// A 1920 by 1080 screen whose menu bar is 10 tall.
    private let visible = CGRect(x: 0, y: 0, width: 1_920, height: 1_070)

    private func item(x: CGFloat) -> CGRect {
        CGRect(x: x, y: 1_070, width: 40, height: 10)
    }

    private func makeSUT(
        _ content: NSViewController? = nil, file: StaticString = #filePath, line: UInt = #line
    ) -> (MenuBarPanelController, ScreenSpy, ManualAnimationClock) {
        let sut = MenuBarPanelController(content: content ?? .empty)
        let screen = ScreenSpy()
        let time = ManualAnimationClock()
        sut.motion = MotionPlayer(reduceMotion: { false })
        sut.animationClock = time.clock
        sut.orderFront = { _ in screen.orderedFront += 1 }
        sut.orderOut = { _ in screen.orderedOut += 1 }
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(sut.panel, file: file, line: line)
        return (sut, screen, time)
    }

    private final class ScreenSpy {
        var orderedFront = 0
        var orderedOut = 0
    }
}

extension NSViewController {
    fileprivate static var empty: NSViewController {
        let controller = NSViewController()
        controller.view = NSView(frame: CGRect(x: 0, y: 0, width: 360, height: 300))
        return controller
    }
}

/// Content whose height is set by a constraint, so its fitting size follows it.
private final class SizedContent: NSViewController {
    private let heightConstraint: NSLayoutConstraint

    var height: CGFloat {
        get { heightConstraint.constant }
        set { heightConstraint.constant = newValue }
    }

    init(height: CGFloat) {
        let view = NSView()
        heightConstraint = view.heightAnchor.constraint(equalToConstant: height)
        super.init(nibName: nil, bundle: nil)
        self.view = view
        NSLayoutConstraint.activate([view.widthAnchor.constraint(equalToConstant: 360), heightConstraint])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}
