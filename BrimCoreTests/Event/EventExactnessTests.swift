import BrimCore
import XCTest

final class EventExactnessTests: XCTestCase {
    func test_ordering_ranksEstimatedBelowCountedBelowExact() {
        XCTAssertEqual([Event.Exactness.exact, .estimated, .counted].sorted(), [.estimated, .counted, .exact])
    }
}
