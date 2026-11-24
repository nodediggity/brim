import XCTest
import BrimCore

final class DeviceSetPlistTests: XCTestCase {
    func test_device_readsTheDevice() throws {
        let data = try plist([
            "UDID": "A1B2", "name": "iPhone Duo", "runtime": "com.apple.CoreSimulator.SimRuntime.iOS-27-1", "state": 3,
            "deviceType": "com.apple.CoreSimulator.SimDeviceType.iPhone-Duo", "isDeleted": false,
        ])

        XCTAssertEqual(DeviceSetPlist.device(from: data), SimulatorDevice(
            udid: "A1B2", name: "iPhone Duo", state: "Booted", isAvailable: true,
            deviceTypeIdentifier: "com.apple.CoreSimulator.SimDeviceType.iPhone-Duo",
            runtime: SimulatorRuntime(identifier: "com.apple.CoreSimulator.SimRuntime.iOS-27-1")))
    }

    func test_device_readsAnyPropertyListFormat() throws {
        for format in [PropertyListSerialization.PropertyListFormat.xml, .binary] {
            let data = try plist(requiredKeys, format: format)

            XCTAssertEqual(DeviceSetPlist.device(from: data)?.udid, "A1B2", "\(format)")
        }
    }

    func test_device_isAbsentWithoutARequiredKey() throws {
        for key in ["UDID", "name", "runtime"] {
            var keys = requiredKeys
            keys[key] = nil
            XCTAssertNil(DeviceSetPlist.device(from: try plist(keys)), key)

            keys[key] = 1
            XCTAssertNil(DeviceSetPlist.device(from: try plist(keys)), "\(key) not a string")
        }
    }

    func test_device_isAbsentForDataThatIsNotADictionaryPlist() throws {
        XCTAssertNil(DeviceSetPlist.device(from: Data()))
        XCTAssertNil(DeviceSetPlist.device(from: Data("not a plist".utf8)))
        XCTAssertNil(DeviceSetPlist.device(from: try PropertyListSerialization.data(fromPropertyList: ["A1B2"], format: .xml, options: 0)))
    }

    func test_device_namesTheStateCodes() throws {
        let names = [0: "Creating", 1: "Shutdown", 2: "Booting", 3: "Booted", 4: "Shutting Down", 5: "Unknown (5)", -1: "Unknown (-1)"]

        for (code, name) in names {
            var keys = requiredKeys
            keys["state"] = code
            XCTAssertEqual(DeviceSetPlist.device(from: try plist(keys))?.state, name, "\(code)")
        }
    }

    func test_device_stateIsUnknownWhenMissingOrNotANumber() throws {
        XCTAssertEqual(DeviceSetPlist.device(from: try plist(requiredKeys))?.state, "Unknown")

        var keys = requiredKeys
        keys["state"] = "Booted"
        XCTAssertEqual(DeviceSetPlist.device(from: try plist(keys))?.state, "Unknown")
    }

    func test_device_isUnavailableOnlyWhenDeleted() throws {
        XCTAssertEqual(DeviceSetPlist.device(from: try plist(requiredKeys))?.isAvailable, true)

        var keys = requiredKeys
        keys["isDeleted"] = true
        XCTAssertEqual(DeviceSetPlist.device(from: try plist(keys))?.isAvailable, false)
        keys["isDeleted"] = false
        XCTAssertEqual(DeviceSetPlist.device(from: try plist(keys))?.isAvailable, true)
    }

    func test_device_hasNoDeviceTypeWhenMissing() throws {
        let device = DeviceSetPlist.device(from: try plist(requiredKeys))

        XCTAssertNotNil(device)
        XCTAssertNil(device?.deviceTypeIdentifier)
    }

    // MARK: - Helpers

    private let requiredKeys: [String: Any] = [
        "UDID": "A1B2", "name": "iPhone Duo", "runtime": "com.apple.CoreSimulator.SimRuntime.iOS-27-1",
    ]

    private func plist(_ keys: [String: Any], format: PropertyListSerialization.PropertyListFormat = .binary) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: keys, format: format, options: 0)
    }
}
