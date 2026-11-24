import Foundation

/// Reads a simulator's `device.plist` from CoreSimulator's device set. The format is private to CoreSimulator;
/// it is read because listing simulators with `simctl` costs too much CPU to poll every few seconds.
public enum DeviceSetPlist {
    public static func device(from data: Data) -> SimulatorDevice? {
        guard let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let udid = plist["UDID"] as? String,
              let name = plist["name"] as? String,
              let runtime = plist["runtime"] as? String
        else { return nil }
        return SimulatorDevice(
            udid: udid,
            name: name,
            state: (plist["state"] as? Int).map(stateName) ?? "Unknown",
            isAvailable: !(plist["isDeleted"] as? Bool ?? false),
            deviceTypeIdentifier: plist["deviceType"] as? String,
            runtime: SimulatorRuntime(identifier: runtime))
    }

    /// Only 1 and 3 have been seen; the others are CoreSimulator's own names for its states.
    private static func stateName(_ code: Int) -> String {
        switch code {
        case 0: "Creating"
        case 1: "Shutdown"
        case 2: "Booting"
        case 3: "Booted"
        case 4: "Shutting Down"
        default: "Unknown (\(code))"
        }
    }
}
