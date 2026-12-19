import Foundation

/// Installs a built app on a booted simulator.
public struct AppInstaller: Sendable {
    public enum Failure: Error, Equatable {
        case notAnApp(path: String)
    }

    private let run: ProbeLauncher.Run
    /// A large app takes far longer to copy than to launch.
    private static let timeout: Duration = .seconds(120)

    public init(run: @escaping ProbeLauncher.Run) {
        self.run = run
    }

    /// Gives the app's bundle identifier.
    public func install(app path: String, udid: String) async throws -> String {
        guard let bundleID = Self.bundleID(ofApp: path) else { throw Failure.notAnApp(path: path) }
        _ = try await run(CoreSimulator.simctl, ["install", udid, path], [:], Self.timeout)
        return bundleID
    }

    private static func bundleID(ofApp path: String) -> String? {
        guard let info = BundleIdentifierResolver.readSmallFile(path + "/Info.plist"),
            let plist = try? PropertyListSerialization.propertyList(from: info, format: nil) as? [String: Any]
        else { return nil }
        return plist["CFBundleIdentifier"] as? String
    }
}
