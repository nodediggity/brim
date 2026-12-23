import Foundation

/// A built app, and the platform it was built for, read from its `Info.plist`.
public struct BuiltApp: Sendable, Hashable {
    public enum Platform: Sendable, Hashable {
        case simulator
        case mac
    }

    public enum Failure: Error, Hashable {
        case notAnApp(path: String)
        /// Built for somewhere Brim can't run it, such as a device.
        case unsupportedPlatform(path: String, platforms: [String])
    }

    public let path: String
    public let bundleID: String
    public let platform: Platform

    public init(path: String, bundleID: String, platform: Platform) {
        self.path = path
        self.bundleID = bundleID
        self.platform = platform
    }

    public static func read(
        at path: String, readFile: BundleIdentifierResolver.ReadFile = BundleIdentifierResolver.readSmallFile
    ) throws(Failure) -> BuiltApp {
        // A Mac app keeps its Info.plist in Contents, an iOS app at its top.
        let layouts: [(file: String, platform: String)] = [("/Contents/Info.plist", "MacOSX"), ("/Info.plist", "iPhoneSimulator")]
        for layout in layouts {
            guard let data = readFile(path + layout.file),
                let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                let bundleID = info["CFBundleIdentifier"] as? String
            else { continue }
            let platforms = info["CFBundleSupportedPlatforms"] as? [String] ?? [layout.platform]
            if platforms.contains("MacOSX") {
                return BuiltApp(path: path, bundleID: bundleID, platform: .mac)
            }
            if platforms.contains("iPhoneSimulator") {
                return BuiltApp(path: path, bundleID: bundleID, platform: .simulator)
            }
            throw .unsupportedPlatform(path: path, platforms: platforms)
        }
        throw .notAnApp(path: path)
    }
}
