import Foundation

/// A Mac app to relaunch with the probe: where it is, and whether its own sandbox confines it.
public struct MacApp: Sendable, Hashable {
    public enum Failure: Error, Hashable {
        /// Signed without `get-task-allow`, as a Release build is, so the system won't load the probe into it.
        case notDebuggable(path: String)
    }

    public let path: String
    public let bundleID: String
    public let isSandboxed: Bool

    public init(path: String, bundleID: String, isSandboxed: Bool) {
        self.path = path
        self.bundleID = bundleID
        self.isSandboxed = isSandboxed
    }

    /// `entitlements` are the property list `codesign` prints, empty when the app has none.
    public static func checked(path: String, bundleID: String, entitlements: Data) throws(Failure) -> MacApp {
        let values = (try? PropertyListSerialization.propertyList(from: entitlements, format: nil)) as? [String: Any] ?? [:]
        guard values["com.apple.security.get-task-allow"] as? Bool == true else { throw .notDebuggable(path: path) }
        return MacApp(path: path, bundleID: bundleID, isSandboxed: values["com.apple.security.app-sandbox"] as? Bool == true)
    }
}
