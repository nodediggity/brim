import BrimCore
import Foundation
import FoundationModels
import Testing

@testable import BrimApp

struct HostModelReaderTests {
    @Test("The host model is the macOS version with the system model's availability")
    func mapsVersionAndAvailability() {
        let version = OperatingSystemVersion(majorVersion: 27, minorVersion: 1, patchVersion: 2)
        let cases: [(SystemLanguageModel.Availability, HostModel.Availability)] = [
            (.available, .available),
            (.unavailable(.modelNotReady), .unavailable(.modelNotReady)),
            (.unavailable(.appleIntelligenceNotEnabled), .unavailable(.appleIntelligenceNotEnabled)),
            (.unavailable(.deviceNotEligible), .unavailable(.deviceNotEligible)),
        ]
        for (availability, expected) in cases {
            #expect(
                HostModelReader.map(version: version, availability: availability)
                    == HostModel(majorVersion: 27, minorVersion: 1, availability: expected))
        }
    }

    @Test("Open Simulator opens Simulator, else DeviceHub, else nothing")
    func simulatorApp() {
        let simulator = URL(fileURLWithPath: "/Applications/Simulator.app")
        let deviceHub = URL(fileURLWithPath: "/Applications/Devices.app")

        #expect(SimulatorApp.url { ["com.apple.iphonesimulator": simulator, "com.apple.dt.Devices": deviceHub][$0] } == simulator)
        #expect(SimulatorApp.url { ["com.apple.dt.Devices": deviceHub][$0] } == deviceHub)
        #expect(SimulatorApp.url { _ in nil } == nil)
    }
}
