import XCTest
import BrimCore

final class SessionKeyTests: XCTestCase {
    func test_description_isUDIDOrHostThenPIDThenSession() {
        XCTAssertEqual(String(describing: Session.Key(udid: "SIM-A", pid: 100, session: "100-1")), "SIM-A/100/100-1")
        XCTAssertEqual(String(describing: Session.Key(pid: 400, session: "400-1")), "host/400/400-1")
    }
}
