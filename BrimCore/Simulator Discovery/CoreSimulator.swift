import Foundation

/// Where CoreSimulator keeps its tools and simulators.
public enum CoreSimulator {
    /// CoreSimulator's own `simctl`. `xcrun` refuses to run in the App Sandbox; this one runs.
    public static let simctl = "/Library/Developer/PrivateFrameworks/CoreSimulator.framework/Versions/A/Resources/bin/simctl"

    /// The user's device set, under the real home directory: in the sandbox `NSHomeDirectory()` is the app's container.
    public static var deviceSet: URL {
        URL(fileURLWithPath: realHomeDirectory + "/Library/Developer/CoreSimulator/Devices", isDirectory: true)
    }

    private static var realHomeDirectory: String {
        guard let entry = getpwuid(getuid()), let directory = entry.pointee.pw_dir else { return NSHomeDirectory() }
        return String(cString: directory)
    }
}
