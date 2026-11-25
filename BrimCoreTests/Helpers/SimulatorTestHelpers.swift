import BrimCore
import Foundation

func anyRuntime() -> SimulatorRuntime {
    SimulatorRuntime(identifier: "com.apple.CoreSimulator.SimRuntime.iOS-27-1")
}

func makeDevice(udid: String = "A1B2", name: String? = nil, state: String, runtime: SimulatorRuntime = anyRuntime()) -> SimulatorDevice {
    SimulatorDevice(udid: udid, name: name ?? "Device \(udid)", state: state, isAvailable: true, deviceTypeIdentifier: nil, runtime: runtime)
}

func plistData(_ plist: Any, format: PropertyListSerialization.PropertyListFormat = .xml) throws -> Data {
    try PropertyListSerialization.data(fromPropertyList: plist, format: format, options: 0)
}

/// Writes `<udid>/device.plist` in a device set and returns its location.
@discardableResult
func writeDevicePlist(udid: String, name: String, state: Int, runtime: String = "iOS-27-1", in deviceSet: URL) throws -> URL {
    let url = deviceSet.appendingPathComponent(udid).appendingPathComponent("device.plist")
    let plist: [String: Any] = [
        "UDID": udid, "name": name, "state": state, "runtime": "com.apple.CoreSimulator.SimRuntime.\(runtime)",
    ]
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try plistData(plist, format: .binary).write(to: url)
    return url
}
