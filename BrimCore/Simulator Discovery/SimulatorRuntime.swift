/// A simulator runtime, read from an identifier such as `com.apple.CoreSimulator.SimRuntime.iOS-27-1`.
public struct SimulatorRuntime: Sendable, Hashable, CustomStringConvertible {
    public let identifier: String
    /// `iOS`, `watchOS`, `xrOS` and so on; absent when the identifier isn't in the expected form.
    public let platform: String?
    /// Dotted, such as `27.1`; absent with the platform.
    public let version: String?

    public init(identifier: String) {
        self.identifier = identifier
        let prefix = "com.apple.CoreSimulator.SimRuntime."
        let parts = identifier.hasPrefix(prefix)
            ? identifier.dropFirst(prefix.count).split(separator: "-", omittingEmptySubsequences: false)
            : []
        guard parts.count >= 2, !parts[0].isEmpty, parts.dropFirst().allSatisfy(Self.isNumber) else {
            platform = nil
            version = nil
            return
        }
        platform = String(parts[0])
        version = parts.dropFirst().joined(separator: ".")
    }

    public var majorVersion: Int? {
        version?.split(separator: ".").first.flatMap { Int($0) }
    }

    /// `iOS 27.1`, or the identifier when it couldn't be read.
    public var description: String {
        guard let platform, let version else { return identifier }
        return "\(platform) \(version)"
    }

    private static func isNumber(_ part: Substring) -> Bool {
        !part.isEmpty && part.utf8.allSatisfy { (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0) }
    }
}
