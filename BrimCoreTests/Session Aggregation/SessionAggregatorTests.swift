import XCTest
import BrimCore

final class SessionAggregatorTests: XCTestCase {
    func test_apply_ignoresEventsThatTargetNoSession() {
        var sut = SessionAggregator()

        XCTAssertNil(sut.apply(makeEvent(.probeStatus(.init(state: .hooked)))))
        XCTAssertNil(sut.apply(makeEvent(.unknown(type: "session.paused"))))
    }
}
