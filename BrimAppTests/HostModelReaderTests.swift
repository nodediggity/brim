import BrimCore
import Foundation
import FoundationModels
import XCTest

@testable import BrimApp

final class HostModelReaderTests: XCTestCase {
    func test_map_givesTheMacOSVersionWithTheSystemModelsAvailability() {
        let version = OperatingSystemVersion(majorVersion: 27, minorVersion: 1, patchVersion: 2)
        let cases: [(SystemLanguageModel.Availability, HostModel.Availability)] = [
            (.available, .available),
            (.unavailable(.modelNotReady), .unavailable(.modelNotReady)),
            (.unavailable(.appleIntelligenceNotEnabled), .unavailable(.appleIntelligenceNotEnabled)),
            (.unavailable(.deviceNotEligible), .unavailable(.deviceNotEligible)),
        ]
        for (availability, expected) in cases {
            XCTAssertEqual(
                HostModelReader.map(version: version, availability: availability),
                HostModel(majorVersion: 27, minorVersion: 1, availability: expected), "for \(availability)")
        }
    }

    func test_simulatorAppURL_isSimulatorElseDeviceHubElseNothing() {
        let simulator = URL(fileURLWithPath: "/Applications/Simulator.app")
        let deviceHub = URL(fileURLWithPath: "/Applications/Devices.app")

        XCTAssertEqual(SimulatorApp.url { ["com.apple.iphonesimulator": simulator, "com.apple.dt.Devices": deviceHub][$0] }, simulator)
        XCTAssertEqual(SimulatorApp.url { ["com.apple.dt.Devices": deviceHub][$0] }, deviceHub)
        XCTAssertNil(SimulatorApp.url { _ in nil })
    }
}
