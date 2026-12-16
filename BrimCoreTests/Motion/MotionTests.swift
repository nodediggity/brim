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
