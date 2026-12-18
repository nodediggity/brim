import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class WindowFrameAnimatorTests: XCTestCase {
    func test_animate_movesTheWindowAlongTheTimingKeepingItsTop() {
        let (sut, window, time) = makeSUT()
        let end = NSRect(x: 0, y: 0, width: 100, height: 300)

        sut.animate(window, to: end, Motion.Timing(.easeOut, 0.4))
        time.advance(by: 0.1)

        XCTAssertGreaterThan(window.frame.height, 100)
        XCTAssertLessThan(window.frame.height, 300)
        XCTAssertEqual(window.frame.maxY, 300)
    }

    func test_animate_endsOnTheFrame() {
        let (sut, window, time) = makeSUT()
        let end = NSRect(x: 0, y: 0, width: 100, height: 300)

        sut.animate(window, to: end, Motion.Timing(.easeOut, 0.1))
        time.advance(by: 0.1)

        XCTAssertEqual(window.frame, end)
        XCTAssertFalse(sut.isRunning)
    }

    func test_retarget_endsOnTheNewFrame() {
        let (sut, window, time) = makeSUT()
        sut.animate(window, to: NSRect(x: 0, y: 0, width: 100, height: 300), Motion.Timing(.easeOut, 0.4))

        let end = NSRect(x: 0, y: 0, width: 100, height: 250)
        sut.retarget(to: end)
        time.advance(by: 0.4)

        XCTAssertEqual(window.frame, end)
    }

    func test_stop_leavesTheWindowWhereItIs() {
        let (sut, window, time) = makeSUT()
        sut.animate(window, to: NSRect(x: 0, y: 0, width: 100, height: 300), Motion.Timing(.easeOut, 0.4))
        time.advance(by: 0.1)
        let stopped = window.frame

        sut.stop()
        time.advance(by: 1)

        XCTAssertEqual(window.frame, stopped)
        XCTAssertFalse(sut.isRunning)
    }

    // MARK: - Helpers

    private func makeSUT() -> (WindowFrameAnimator, NSWindow, ManualAnimationClock) {
        let window = NSWindow(contentRect: CGRect(x: 0, y: 200, width: 100, height: 100), styleMask: [], backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let time = ManualAnimationClock()
        let sut = WindowFrameAnimator()
        sut.clock = time.clock
        return (sut, window, time)
    }
}
