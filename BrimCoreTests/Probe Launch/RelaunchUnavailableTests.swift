import BrimCore
import XCTest

final class RelaunchUnavailableTests: XCTestCase {
    func test_reason_isNoneForAnAppOnABootedSimulatorWithTheProbe() {
        XCTAssertNil(reason())
    }

    func test_reason_isNotOnASimulatorForAnAppOnTheMac() {
        XCTAssertEqual(reason(udid: nil), .notOnASimulator)
    }

    func test_reason_isBundleIDUnknownWithoutOneOrWithAnEmptyOne() {
        XCTAssertEqual(reason(bundleID: nil), .bundleIDUnknown)
        XCTAssertEqual(reason(bundleID: ""), .bundleIDUnknown)
    }

    func test_reason_isSimulatorNotRunningWhenItIsShutDownOrNotKnown() {
        XCTAssertEqual(reason(simulators: [makeDevice(udid: bootedUDID, state: "Shutdown")]), .simulatorNotRunning)
        XCTAssertEqual(reason(simulators: [makeDevice(udid: "OTHER", state: "Booted")]), .simulatorNotRunning)
        XCTAssertEqual(reason(simulators: []), .simulatorNotRunning)
    }

    func test_reason_isProbeServerOffWhenTheServerWasNotStarted() {
        XCTAssertEqual(reason(probeServerIsOn: false), .probeServerOff)
    }

    func test_reason_isProbeNotBundledWithoutTheProbeInBrim() {
        XCTAssertEqual(reason(probeIsBundled: false), .probeNotBundled)
    }

    func test_reason_isTheFirstThatApplies() {
        let shutDown = [makeDevice(udid: bootedUDID, state: "Shutdown")]

        XCTAssertEqual(reason(udid: nil, bundleID: nil, simulators: [], probeServerIsOn: false, probeIsBundled: false), .notOnASimulator)
        XCTAssertEqual(reason(bundleID: nil, simulators: shutDown, probeServerIsOn: false, probeIsBundled: false), .bundleIDUnknown)
        XCTAssertEqual(reason(simulators: shutDown, probeServerIsOn: false, probeIsBundled: false), .simulatorNotRunning)
        XCTAssertEqual(reason(probeServerIsOn: false, probeIsBundled: false), .probeServerOff)
    }

    // MARK: - Helpers

    private func reason(
        udid: String? = bootedUDID, bundleID: String? = "com.example.App",
        simulators: [SimulatorDevice] = [makeDevice(udid: bootedUDID, state: "Booted")], probeServerIsOn: Bool = true,
        probeIsBundled: Bool = true
    ) -> RelaunchUnavailable? {
        AppRelaunches(probeServerIsOn: probeServerIsOn, probeIsBundled: probeIsBundled)
            .unavailability(of: ProcessID(udid: udid, pid: 42), bundleID: bundleID, simulators: simulators)
    }
}

private let bootedUDID = "3AC75E3C-D6ED-4E8E-B42E-09A1A9D63B0A"
