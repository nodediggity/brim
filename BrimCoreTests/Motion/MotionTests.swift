import XCTest
import BrimCore

final class MotionTests: XCTestCase {
    func test_timing_isEachCategorysCurveAndDuration() {
        XCTAssertEqual(Motion.data.timing(reduceMotion: false), Motion.Timing(.spring, 0.45))
        XCTAssertEqual(Motion.live.timing(reduceMotion: false), Motion.Timing(.easeOut, 0.2))
        XCTAssertEqual(Motion.layout.timing(reduceMotion: false), Motion.Timing(.spring, 0.3))
        XCTAssertEqual(Motion.expand.timing(reduceMotion: false), Motion.Timing(.spring, 0.4))
        XCTAssertEqual(Motion.hover.timing(reduceMotion: false), Motion.Timing(.easeOut, 0.12))
    }

    func test_timing_withReduceMotion_stopsDataAndShortensWhatTheUserDoes() {
        XCTAssertNil(Motion.data.timing(reduceMotion: true))
        XCTAssertEqual(Motion.live.timing(reduceMotion: true), Motion.Timing(.easeOut, 0.2))
        XCTAssertEqual(Motion.layout.timing(reduceMotion: true), Motion.Timing(.easeInOut, 0.15))
        XCTAssertEqual(Motion.expand.timing(reduceMotion: true), Motion.Timing(.easeInOut, 0.15))
        XCTAssertEqual(Motion.hover.timing(reduceMotion: true), Motion.Timing(.easeOut, 0.12))
    }
}

final class MotionTimingTests: XCTestCase {
    func test_progress_ofASpring_followsACriticallyDampedSpringOfItsPerceptualDuration() {
        let timing = Motion.Timing(.spring, 0.3)

        XCTAssertEqual(timing.progress(after: 0), 0)
        XCTAssertEqual(timing.progress(after: 0.075), 1 - (1 + .pi / 2) * exp(-.pi / 2), accuracy: 1e-9)
        XCTAssertEqual(timing.progress(after: 0.3), 1 - (1 + 2 * .pi) * exp(-2 * .pi), accuracy: 1e-9)
    }

    func test_length_ofASpring_isWhenItsWithinAThousandthOfItsEnd() {
        let timing = Motion.Timing(.spring, 0.3)

        XCTAssertEqual(timing.progress(after: timing.length - 1e-9), 0.999, accuracy: 1e-6)
    }

    func test_progress_ofTheEasedCurves_startsSlowOrEndsSlow() {
        let easeOut = Motion.Timing(.easeOut, 0.2)
        let easeInOut = Motion.Timing(.easeInOut, 0.15)

        XCTAssertEqual(easeOut.progress(after: 0), 0)
        XCTAssertEqual(easeOut.progress(after: 0.1), 0.75, accuracy: 1e-9)
        XCTAssertEqual(easeOut.length, 0.2)
        XCTAssertEqual(easeInOut.progress(after: 0.0375), 0.125, accuracy: 1e-9)
        XCTAssertEqual(easeInOut.progress(after: 0.075), 0.5, accuracy: 1e-9)
        XCTAssertEqual(easeInOut.progress(after: 0.1125), 0.875, accuracy: 1e-9)
        XCTAssertEqual(easeInOut.length, 0.15)
    }

    func test_progress_isWholeFromItsLengthOn() {
        for timing in [Motion.Timing(.spring, 0.3), Motion.Timing(.easeOut, 0.2), Motion.Timing(.easeInOut, 0.15)] {
            XCTAssertEqual(timing.progress(after: timing.length), 1)
            XCTAssertEqual(timing.progress(after: timing.length + 1), 1)
        }
    }
}
