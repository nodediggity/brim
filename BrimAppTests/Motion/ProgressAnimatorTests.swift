import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class ProgressAnimatorTests: XCTestCase {
    func test_run_startsAt0AndStepsAlongTheTimingEachFrame() {
        let (sut, time) = makeSUT()
        var steps: [Double] = []
        let timing = Motion.Timing(.easeOut, 0.4)

        sut.run(on: NSView(), timing) { steps.append($0) }
        time.advance(by: 0.1)

        XCTAssertEqual(steps, [0, timing.progress(after: 0.1)])
        XCTAssertTrue(sut.isRunning)
    }

    func test_run_endsOn1AtTheFrameAfterTheTimingsLength() {
        let (sut, time) = makeSUT()
        var steps: [Double] = []

        sut.run(on: NSView(), Motion.Timing(.easeOut, 0.1)) { steps.append($0) }
        time.advance(by: 0.1)

        XCTAssertEqual(sut.progress, 1)
        XCTAssertEqual(steps.last, 1)
        XCTAssertFalse(sut.isRunning)
        XCTAssertFalse(time.isTicking)
    }

    func test_run_withNoFrameDrawnLandsOn1OnceTheTimingsLengthHasPassed() {
        let (sut, time) = makeSUT()
        var steps: [Double] = []
        sut.clock.frames = { _, _ in {} }

        sut.run(on: NSView(), Motion.Timing(.easeOut, 0.1)) { steps.append($0) }
        time.advance(by: 0.2)

        XCTAssertEqual(steps, [0, 1])
        XCTAssertFalse(sut.isRunning)
    }

    func test_run_carryingOnARunThatBeganEarlierStartsPartWay() {
        let (sut, time) = makeSUT()
        var steps: [Double] = []
        let timing = Motion.Timing(.easeOut, 0.4)

        sut.run(on: NSView(), timing, startedAt: time.time - 0.2) { steps.append($0) }

        XCTAssertEqual(steps, [timing.progress(after: 0.2)])
        time.advance(by: 0.2)
        XCTAssertEqual(sut.progress, 1)
    }

    func test_stop_goesToTheEndAtOnce() {
        let (sut, _) = makeSUT()
        var steps: [Double] = []
        sut.run(on: NSView(), Motion.Timing(.easeOut, 0.1)) { steps.append($0) }

        sut.stop()

        XCTAssertEqual(sut.progress, 1)
        XCTAssertEqual(steps, [0, 1])
        XCTAssertFalse(sut.isRunning)
    }

    func test_cancel_stopsWhereItIsWithNoLastStep() {
        let (sut, time) = makeSUT()
        var steps: [Double] = []
        sut.run(on: NSView(), Motion.Timing(.easeOut, 0.1)) { steps.append($0) }

        sut.cancel()
        time.advance(by: 1)

        XCTAssertEqual(steps, [0])
        XCTAssertFalse(sut.isRunning)
    }

    func test_run_againLeavesTheRunBeforeWhereItWas() {
        let (sut, time) = makeSUT()
        var first: [Double] = []
        sut.run(on: NSView(), Motion.Timing(.easeOut, 0.1)) { first.append($0) }

        sut.run(on: NSView(), Motion.Timing(.easeOut, 1)) { _ in }
        time.advance(by: 0.5)

        XCTAssertEqual(first, [0])
        XCTAssertTrue(sut.isRunning)
    }

    func test_init_isAtItsEnd() {
        XCTAssertEqual(ProgressAnimator().progress, 1)
    }

    // MARK: - Helpers

    private func makeSUT() -> (ProgressAnimator, ManualAnimationClock) {
        let time = ManualAnimationClock()
        let sut = ProgressAnimator()
        sut.clock = time.clock
        return (sut, time)
    }
}
