import BrimCore
import XCTest

final class SimctlDeviceListTests: XCTestCase {
    func test_decode_readsEveryDeviceWithItsRuntime() throws {
        let devices = try SimctlDeviceList.decode(Data(listing.utf8))

        XCTAssertEqual(
            devices,
            [
                SimulatorDevice(
                    udid: "500CC19C-9EE4-452D-A727-B67A05A660D7", name: "iPhone 17 Pro", state: "Shutdown", isAvailable: true,
                    deviceTypeIdentifier: "com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro",
                    runtime: SimulatorRuntime(identifier: "com.apple.CoreSimulator.SimRuntime.iOS-26-5")),
                SimulatorDevice(
                    udid: "71703D90-562B-432F-BA16-7D7D1EE1C94B", name: "iPhone 17 Pro Max", state: "Shutdown", isAvailable: false,
                    deviceTypeIdentifier: nil,
                    runtime: SimulatorRuntime(identifier: "com.apple.CoreSimulator.SimRuntime.iOS-26-5")),
                SimulatorDevice(
                    udid: "4AB3B4F5-1F00-42D4-A17D-480D089EDA41", name: "iPhone Duo", state: "Booted", isAvailable: true,
                    deviceTypeIdentifier: "com.apple.CoreSimulator.SimDeviceType.iPhone-Duo",
                    runtime: SimulatorRuntime(identifier: "com.apple.CoreSimulator.SimRuntime.iOS-27-1")),
            ])
    }

    func test_decode_keepsTheStateAsListed() throws {
        let data = Data(#"{"devices":{"r":[{"udid":"u","name":"n","state":"Shutting Down"}]}}"#.utf8)

        XCTAssertEqual(try SimctlDeviceList.decode(data).first?.state, "Shutting Down")
    }

    func test_decode_isAvailableWhenNotSaid() throws {
        let data = Data(#"{"devices":{"r":[{"udid":"u","name":"n","state":"Booted"}]}}"#.utf8)

        XCTAssertEqual(try SimctlDeviceList.decode(data).first?.isAvailable, true)
    }

    func test_decode_givesNothingForNoDevices() throws {
        XCTAssertEqual(try SimctlDeviceList.decode(Data(#"{"devices":{}}"#.utf8)), [])
        XCTAssertEqual(try SimctlDeviceList.decode(Data(#"{"devices":{"r":[]}}"#.utf8)), [])
    }

    func test_decode_sortsByRuntimeThenNameThenUDID() throws {
        let data = Data(
            #"""
            {"devices":{
              "b":[{"udid":"2","name":"Same","state":"Booted"},{"udid":"1","name":"Same","state":"Booted"},{"udid":"0","name":"A","state":"Booted"}],
              "a":[{"udid":"3","name":"Z","state":"Booted"}]
            }}
            """#.utf8)

        XCTAssertEqual(try SimctlDeviceList.decode(data).map(\.udid), ["3", "0", "1", "2"])
    }

    func test_decode_throwsForAnyEntryMissingARequiredKey() {
        for key in ["udid", "name", "state"] {
            var entry = ["udid": #""u""#, "name": #""n""#, "state": #""Booted""#]
            entry[key] = nil
            let fields = entry.map { "\"\($0.key)\":\($0.value)" }.joined(separator: ",")
            let data = Data(#"{"devices":{"r":[{"udid":"ok","name":"ok","state":"Booted"},{\#(fields)}]}}"#.utf8)

            XCTAssertThrowsError(try SimctlDeviceList.decode(data), key)
        }
    }

    func test_decode_throwsForAnotherShape() {
        for json in ["nope", "", "[]", "{}", #"{"devices":[]}"#, #"{"devices":{"r":{}}}"#, #"{"devices":{"r":[{"udid":1,"name":"n","state":"s"}]}}"#]
        {
            XCTAssertThrowsError(try SimctlDeviceList.decode(Data(json.utf8)), json)
        }
    }

    // MARK: - Helpers

    /// `simctl list devices -j` from Xcode 27.0, trimmed, with paths anonymised.
    private let listing = #"""
        {
          "devices" : {
            "com.apple.CoreSimulator.SimRuntime.iOS-27-1" : [
              {
                "dataPath" : "/Users/dev/Library/Developer/CoreSimulator/Devices/4AB3B4F5-1F00-42D4-A17D-480D089EDA41/data",
                "dataPathSize" : 2947043328,
                "logPath" : "/Users/dev/Library/Logs/CoreSimulator/4AB3B4F5-1F00-42D4-A17D-480D089EDA41",
                "udid" : "4AB3B4F5-1F00-42D4-A17D-480D089EDA41",
                "lastUsedAt" : "2026-10-11T12:43:24Z",
                "isAvailable" : true,
                "deviceTypeIdentifier" : "com.apple.CoreSimulator.SimDeviceType.iPhone-Duo",
                "state" : "Booted",
                "name" : "iPhone Duo"
              }
            ],
            "com.apple.CoreSimulator.SimRuntime.iOS-26-5" : [
              {
                "udid" : "500CC19C-9EE4-452D-A727-B67A05A660D7",
                "isAvailable" : true,
                "deviceTypeIdentifier" : "com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro",
                "state" : "Shutdown",
                "name" : "iPhone 17 Pro"
              },
              {
                "udid" : "71703D90-562B-432F-BA16-7D7D1EE1C94B",
                "isAvailable" : false,
                "availabilityError" : "runtime profile not found",
                "state" : "Shutdown",
                "name" : "iPhone 17 Pro Max"
              }
            ],
            "com.apple.CoreSimulator.SimRuntime.watchOS-12-0" : [ ]
          }
        }
        """#
}
