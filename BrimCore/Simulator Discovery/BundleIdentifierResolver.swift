import Foundation
import Synchronization

/// Finds an app's bundle identifier from its executable's path. The path comes from log content, so only an
/// `Info.plist` directly inside a `.app` or `.appex`, or in a Mac app's `Contents`, is read, and only up to 1 MiB.
public final class BundleIdentifierResolver: Sendable {
    public typealias ReadFile = @Sendable (_ path: String) -> Data?

    private static let infoPlistLimit = 1 << 20
    /// The paths come from log content, so the cache starts afresh past this many bundles rather than grow for ever.
    private static let cacheLimit = 1024

    private let readFile: ReadFile
    private let cache = Mutex<[String: String?]>([:])

    public init(readFile: @escaping ReadFile = BundleIdentifierResolver.readSmallFile) {
        self.readFile = readFile
    }

    public func bundleIdentifier(forExecutable path: String) -> String? {
        guard let info = Self.infoPlistPath(forExecutable: path) else { return nil }
        // Held while reading, so each bundle is read once even when many streams ask at the same time.
        return cache.withLock { cache in
            if let cached = cache[info] {
                return cached
            }
            let identifier = readFile(info).flatMap(Self.bundleIdentifier(fromInfoPlist:))
            if cache.count >= Self.cacheLimit {
                cache.removeAll()
            }
            cache[info] = identifier
            return identifier
        }
    }

    private static func infoPlistPath(forExecutable path: String) -> String? {
        guard path.hasPrefix("/"), !path.split(separator: "/").contains("..") else { return nil }
        let folder = (path as NSString).deletingLastPathComponent
        if folder.hasSuffix(".app") || folder.hasSuffix(".appex") {
            return folder + "/Info.plist"
        }
        if folder.hasSuffix(".app/Contents/MacOS") {
            return (folder as NSString).deletingLastPathComponent + "/Info.plist"
        }
        return nil
    }

    private static func bundleIdentifier(fromInfoPlist data: Data) -> String? {
        let plist = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        return plist?["CFBundleIdentifier"] as? String
    }

    /// A regular file's contents when it is at most 1 MiB. Opened without blocking, so a pipe can't hold it up,
    /// and read no further than the limit, so a file that grows can't either.
    public static let readSmallFile: ReadFile = { path in
        let descriptor = open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC)
        guard descriptor >= 0 else { return nil }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG,
            let data = try? file.read(upToCount: infoPlistLimit + 1), data.count <= infoPlistLimit
        else { return nil }
        return data
    }
}
