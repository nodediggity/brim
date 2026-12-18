import Foundation

/// Decodes `simctl list devices -j`.
public enum SimctlDeviceList {
    private struct Root: Decodable {
        let devices: [String: [Entry]]
    }

    private struct Entry: Decodable {
        let udid: String
        let name: String
        let state: String
    }

    public static func decode(_ data: Data) throws -> [SimulatorDevice] {
        let root = try JSONDecoder().decode(Root.self, from: data)
        let devices = root.devices.flatMap { identifier, entries in
            let runtime = SimulatorRuntime(identifier: identifier)
            return entries.map {
                SimulatorDevice(
                    udid: $0.udid,
                    name: $0.name,
                    state: $0.state,
                    runtime: runtime)
            }
        }
        return devices.sortedForListing()
    }
}
