import Foundation
import Synchronization

/// Finds a simulator app's bundle identifier from its executable's path, as the log gives it. Simulator apps live on
/// the Mac's file system, so the app's `Info.plist` sits next to its executable. The path comes from log content, so
/// only an `Info.plist` directly inside a `.app` or `.appex` is read, and only up to 1 MiB. Results, misses included,
/// are kept for the resolver's life.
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
        guard let bundle = Self.bundlePath(forExecutable: path) else { return nil }
        // Held while reading, so each bundle is read once even when many streams ask at the same time.
        return cache.withLock { cache in
            if let cached = cache[bundle] {
                return cached
            }
            let identifier = readFile(bundle + "/Info.plist").flatMap(Self.bundleIdentifier(fromInfoPlist:))
            if cache.count >= Self.cacheLimit {
                cache.removeAll()
            }
            cache[bundle] = identifier
            return identifier
        }
    }

    private static func bundlePath(forExecutable path: String) -> String? {
        guard path.hasPrefix("/"), !path.split(separator: "/").contains("..") else { return nil }
        let bundle = (path as NSString).deletingLastPathComponent
        guard bundle.hasSuffix(".app") || bundle.hasSuffix(".appex") else { return nil }
        return bundle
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
