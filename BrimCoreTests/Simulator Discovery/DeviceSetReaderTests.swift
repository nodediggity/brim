import XCTest
import BrimCore

final class DeviceSetReaderTests: XCTestCase {
    func test_devices_readsEachSimulatorsDevicePlistSorted() throws {
        let root = try makeTemporaryDirectory()
        try writeDevice(udid: udidB, name: "iPhone Duo", state: 3, runtime: "iOS-27-1", in: root)
        try writeDevice(udid: udidA, name: "iPad Pro", state: 1, runtime: "iOS-27-1", in: root)
        try writeDevice(udid: udidC, name: "iPhone 17", state: 1, runtime: "iOS-26-5", in: root)

        let devices = try DeviceSetReader(directory: root).devices()

        XCTAssertEqual(devices.map(\.udid), [udidC, udidA, udidB])
        XCTAssertEqual(devices.map(\.state), ["Shutdown", "Shutdown", "Booted"])
    }

    func test_devices_considersOnlyDirectoriesNamedByAUUID() throws {
        let root = try makeTemporaryDirectory()
        try writeDevice(udid: udidA, name: "Kept", state: 3, runtime: "iOS-27-1", in: root)
        try writeDevice(udid: "not-a-uuid", name: "Other", state: 3, runtime: "iOS-27-1", in: root)
        try writeDevice(udid: "ZZZZZZZZ-ZZZZ-ZZZZ-ZZZZ-ZZZZZZZZZZZZ", name: "Other", state: 3, runtime: "iOS-27-1", in: root)
        try writeDevice(udid: "{\(udidB)}", name: "Other", state: 3, runtime: "iOS-27-1", in: root)
        try Data().write(to: root.appendingPathComponent("device_set.plist"))

        XCTAssertEqual(try DeviceSetReader(directory: root).devices().map(\.name), ["Kept"])
    }

    func test_devices_skipsDirectoriesWithoutAReadableDevice() throws {
        let root = try makeTemporaryDirectory()
        try writeDevice(udid: udidA, name: "Kept", state: 3, runtime: "iOS-27-1", in: root)
        try FileManager.default.createDirectory(at: root.appendingPathComponent(udidB), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: root.appendingPathComponent(udidC), withIntermediateDirectories: true)
        try Data("not a plist".utf8).write(to: devicePlist(udidC, in: root))

        XCTAssertEqual(try DeviceSetReader(directory: root).devices().map(\.name), ["Kept"])
    }

    func test_devices_throwsWhenTheDirectoryCannotBeListed() throws {
        let missing = try makeTemporaryDirectory().appendingPathComponent("missing")

        XCTAssertThrowsError(try DeviceSetReader(directory: missing).devices())
    }

    func test_devices_throwsWhenADevicePlistCannotBeReachedForPermission() throws {
        let root = try makeTemporaryDirectory()
        try writeDevice(udid: udidA, name: "Kept", state: 3, runtime: "iOS-27-1", in: root)
        try writeDevice(udid: udidB, name: "Locked", state: 3, runtime: "iOS-27-1", in: root)
        try lock(root.appendingPathComponent(udidB))

        XCTAssertThrowsError(try DeviceSetReader(directory: root).devices())
    }

    func test_devices_throwsWhenADevicePlistCannotBeReadForPermission() throws {
        let root = try makeTemporaryDirectory()
        try writeDevice(udid: udidA, name: "Kept", state: 3, runtime: "iOS-27-1", in: root)
        try writeDevice(udid: udidB, name: "Locked", state: 3, runtime: "iOS-27-1", in: root)
        try lock(devicePlist(udidB, in: root))

        XCTAssertThrowsError(try DeviceSetReader(directory: root).devices())
    }

    func test_devices_rereadsAFileWhoseModificationTimeChanged() throws {
        let root = try makeTemporaryDirectory()
        let reader = DeviceSetReader(directory: root)
        try writeDevice(udid: udidA, name: "A", state: 1, runtime: "iOS-27-1", in: root, modified: 1_000)
        XCTAssertEqual(try reader.devices().map(\.state), ["Shutdown"])

        try writeDevice(udid: udidA, name: "A", state: 3, runtime: "iOS-27-1", in: root, modified: 1_000.000_000_001)

        XCTAssertEqual(try reader.devices().map(\.state), ["Booted"])
    }

    func test_devices_keepsTheCachedDeviceWhileTheModificationTimeIsUnchanged() throws {
        let root = try makeTemporaryDirectory()
        let reader = DeviceSetReader(directory: root)
        try writeDevice(udid: udidA, name: "A", state: 1, runtime: "iOS-27-1", in: root, modified: 1_000)
        _ = try reader.devices()

        try writeDevice(udid: udidA, name: "A", state: 3, runtime: "iOS-27-1", in: root, modified: 1_000)

        XCTAssertEqual(try reader.devices().map(\.state), ["Shutdown"])
    }

    func test_devices_cachesAFailedReadUntilTheFileChanges() throws {
        let root = try makeTemporaryDirectory()
        let reader = DeviceSetReader(directory: root)
        try FileManager.default.createDirectory(at: root.appendingPathComponent(udidA), withIntermediateDirectories: true)
        try Data("not a plist".utf8).write(to: devicePlist(udidA, in: root))
        try setModified(1_000, of: devicePlist(udidA, in: root))
        XCTAssertEqual(try reader.devices(), [])

        try writeDevice(udid: udidA, name: "A", state: 3, runtime: "iOS-27-1", in: root, modified: 1_000)
        XCTAssertEqual(try reader.devices(), [])

        try setModified(2_000, of: devicePlist(udidA, in: root))
        XCTAssertEqual(try reader.devices().map(\.name), ["A"])
    }

    func test_devices_forgetsSimulatorsWhoseDirectoryWent() throws {
        let root = try makeTemporaryDirectory()
        let reader = DeviceSetReader(directory: root)
        try writeDevice(udid: udidA, name: "Before", state: 3, runtime: "iOS-27-1", in: root, modified: 1_000)
        try writeDevice(udid: udidB, name: "Other", state: 3, runtime: "iOS-27-1", in: root)
        _ = try reader.devices()

        try FileManager.default.removeItem(at: root.appendingPathComponent(udidA))
        XCTAssertEqual(try reader.devices().map(\.name), ["Other"])

        try writeDevice(udid: udidA, name: "After", state: 3, runtime: "iOS-27-1", in: root, modified: 1_000)
        XCTAssertEqual(try reader.devices().map(\.name), ["After", "Other"])
    }

    // MARK: - Helpers

    private let udidA = "4AB3B4F5-1F00-42D4-A17D-480D089EDA41"
    private let udidB = "500CC19C-9EE4-452D-A727-B67A05A660D7"
    private let udidC = "71703D90-562B-432F-BA16-7D7D1EE1C94B"

    private func devicePlist(_ udid: String, in root: URL) -> URL {
        root.appendingPathComponent(udid).appendingPathComponent("device.plist")
    }

    private func writeDevice(
        udid: String, name: String, state: Int, runtime: String, in root: URL, modified: TimeInterval? = nil
    ) throws {
        let plist: [String: Any] = [
            "UDID": udid, "name": name, "state": state, "runtime": "com.apple.CoreSimulator.SimRuntime.\(runtime)",
        ]
        let url = devicePlist(udid, in: root)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0).write(to: url)
        if let modified {
            try setModified(modified, of: url)
        }
    }

    /// Removes every permission until the test ends.
    private func lock(_ url: URL) throws {
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: url.path)
        addTeardownBlock {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        }
    }

    /// Sets the modification time to the nanosecond, which `FileManager` can't.
    private func setModified(_ seconds: TimeInterval, of url: URL) throws {
        let whole = seconds.rounded(.down)
        let time = timespec(tv_sec: Int(whole), tv_nsec: Int(((seconds - whole) * 1e9).rounded()))
        let times = [time, time]
        guard utimensat(AT_FDCWD, url.path, times, 0) == 0 else {
            throw CocoaError(.fileWriteUnknown)
        }
    }
}
