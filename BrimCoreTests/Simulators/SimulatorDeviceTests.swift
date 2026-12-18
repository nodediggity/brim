import BrimCore
import XCTest

final class SimulatorDeviceTests: XCTestCase {
    func test_isBooted_onlyWhenTheStateIsExactlyBooted() {
        XCTAssertTrue(makeDevice(state: "Booted").isBooted)

        for state in ["Shutdown", "Booting", "Shutting Down", "booted", "Booted ", "Unknown (3)", ""] {
            XCTAssertFalse(makeDevice(state: state).isBooted, state)
        }
    }

    func test_init_keepsWhatItIsGiven() {
        let runtime = anyRuntime()
        let device = SimulatorDevice(
            udid: "A1B2", name: "iPhone Duo", state: "Shutdown", runtime: runtime)

        XCTAssertEqual(device.udid, "A1B2")
        XCTAssertEqual(device.name, "iPhone Duo")
        XCTAssertEqual(device.state, "Shutdown")
        XCTAssertEqual(device.runtime, runtime)
    }
}
