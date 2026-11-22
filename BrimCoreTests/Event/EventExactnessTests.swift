import XCTest
import BrimCore

final class EventExactnessTests: XCTestCase {
    func test_ordering_ranksEstimatedBelowCountedBelowExact() {
        XCTAssertLessThan(Event.Exactness.estimated, .counted)
        XCTAssertLessThan(Event.Exactness.counted, .exact)
        XCTAssertLessThan(Event.Exactness.estimated, .exact)
    }

    func test_max_picksTheHighestExactness() {
        XCTAssertEqual([Event.Exactness.counted, .exact, .estimated].max(), .exact)
        XCTAssertEqual([Event.Exactness.counted, .estimated].max(), .counted)
    }
}
