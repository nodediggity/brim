import BrimCore
import XCTest

final class EventRequestTextTests: XCTestCase {
    func test_limit_isFourThousandNinetySixCharacters() {
        XCTAssertEqual(Event.RequestText.limit, 4096)
    }
}
