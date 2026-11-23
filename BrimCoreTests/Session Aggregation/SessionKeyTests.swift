import XCTest
import BrimCore

final class SessionKeyTests: XCTestCase {
    func test_description_isUDIDOrHostThenPIDThenSession() {
        XCTAssertEqual(String(describing: Session.Key(udid: "SIM-A", pid: 100, session: "100-1")), "SIM-A/100/100-1")
        XCTAssertEqual(String(describing: Session.Key(pid: 400, session: "400-1")), "host/400/400-1")
    }

    func test_keys_sortByTheirText() {
        let keys = [
            Session.Key(pid: 400, session: "400-1"),
            Session.Key(udid: "SIM-B", pid: 7, session: "7-1"),
            Session.Key(udid: "SIM-A", pid: 100, session: "100-2"),
            Session.Key(udid: "SIM-A", pid: 100, session: "100-1"),
        ]

        XCTAssertEqual(keys.sorted().map(\.description), ["SIM-A/100/100-1", "SIM-A/100/100-2", "SIM-B/7/7-1", "host/400/400-1"])
    }
}
