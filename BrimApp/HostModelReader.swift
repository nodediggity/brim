import BrimCore
import Foundation
import FoundationModels

/// The Mac's model: its macOS version and whether the system language model can be used.
enum HostModelReader {
    static func current() -> HostModel {
        map(version: ProcessInfo.processInfo.operatingSystemVersion, availability: SystemLanguageModel.default.availability)
    }

    static func map(version: OperatingSystemVersion, availability: SystemLanguageModel.Availability) -> HostModel {
        HostModel(majorVersion: version.majorVersion, minorVersion: version.minorVersion, availability: map(availability))
    }

    private static func map(_ availability: SystemLanguageModel.Availability) -> HostModel.Availability {
        switch availability {
        case .available: .available
        case .unavailable(.modelNotReady): .unavailable(.modelNotReady)
        case .unavailable(.appleIntelligenceNotEnabled): .unavailable(.appleIntelligenceNotEnabled)
        case .unavailable(.deviceNotEligible): .unavailable(.deviceNotEligible)
        case .unavailable: .unavailable(.other)
        }
    }
}

/// The app that shows the simulators: Simulator, or Xcode 27's DeviceHub when Simulator isn't installed.
enum SimulatorApp {
    static let bundleIdentifiers = ["com.apple.iphonesimulator", "com.apple.dt.Devices"]

    static func url(applicationURL: (String) -> URL?) -> URL? {
        bundleIdentifiers.lazy.compactMap(applicationURL).first
    }
}
