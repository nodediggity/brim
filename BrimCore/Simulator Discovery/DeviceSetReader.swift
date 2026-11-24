import Foundation
import Synchronization

/// Reads the simulators in a CoreSimulator device set, one `<udid>/device.plist` each, re-reading only the files
/// whose modification time changed since the last call. It is polled every few seconds, so it builds paths as
/// strings and checks them with `stat`: URLs and `FileManager`'s attributes touch the file system far more.
public final class DeviceSetReader: Sendable {
    private struct Entry {
        let modified: timespec
        let device: SimulatorDevice?
    }

    private let directory: String
    private let cache = Mutex<[String: Entry]>([:])

    public init(directory: URL) {
        self.directory = directory.path
    }

    /// Throws when the directory can't be listed, or a simulator's `device.plist` can't be reached or read for
    /// lack of permission, so a caller can list simulators another way rather than see none.
    public func devices() throws -> [SimulatorDevice] {
        let names = try FileManager.default.contentsOfDirectory(atPath: directory)
        return try cache.withLock { cache in
            var seen: Set<String> = []
            var devices: [SimulatorDevice] = []
            for name in names where name.utf8.count == 36 && UUID(uuidString: name) != nil {
                let path = directory + "/" + name + "/device.plist"
                var info = stat()
                guard stat(path, &info) == 0 else {
                    if errno == EACCES || errno == EPERM {
                        throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EACCES)
                    }
                    continue
                }
                seen.insert(name)
                let modified = info.st_mtimespec
                let device: SimulatorDevice?
                if let entry = cache[name], entry.modified.tv_sec == modified.tv_sec, entry.modified.tv_nsec == modified.tv_nsec {
                    device = entry.device
                } else {
                    device = try Self.contents(of: path).flatMap(DeviceSetPlist.device(from:))
                    cache[name] = Entry(modified: modified, device: device)
                }
                if let device {
                    devices.append(device)
                }
            }
            cache = cache.filter { seen.contains($0.key) }
            return devices.sortedForListing()
        }
    }

    /// The file's contents, none when it can't be read, throwing only when permission is denied.
    private static func contents(of path: String) throws -> Data? {
        do {
            return try Data(contentsOf: URL(fileURLWithPath: path))
        } catch let error as CocoaError where error.code == .fileReadNoPermission {
            throw error
        } catch {
            return nil
        }
    }
}
