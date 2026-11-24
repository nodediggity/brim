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

    /// Throws when the directory can't be listed.
    public func devices() throws -> [SimulatorDevice] {
        let names = try FileManager.default.contentsOfDirectory(atPath: directory)
        return cache.withLock { cache in
            var seen: Set<String> = []
            var devices: [SimulatorDevice] = []
            for name in names where name.utf8.count == 36 && UUID(uuidString: name) != nil {
                let path = directory + "/" + name + "/device.plist"
                var info = stat()
                guard stat(path, &info) == 0 else { continue }
                seen.insert(name)
                let modified = info.st_mtimespec
                let device: SimulatorDevice?
                if let entry = cache[name], entry.modified.tv_sec == modified.tv_sec, entry.modified.tv_nsec == modified.tv_nsec {
                    device = entry.device
                } else {
                    device = FileManager.default.contents(atPath: path).flatMap(DeviceSetPlist.device(from:))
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
}
