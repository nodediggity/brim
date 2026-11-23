import XCTest
import BrimCore

final class ProcessIDTests: XCTestCase {
    func test_description_isUDIDOrHostThenPID() {
        XCTAssertEqual(String(describing: ProcessID(udid: "SIM-A", pid: 100)), "SIM-A/100")
        XCTAssertEqual(String(describing: ProcessID(pid: 400)), "host/400")
    }
}
