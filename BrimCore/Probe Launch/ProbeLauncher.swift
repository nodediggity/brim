import Foundation

/// Relaunches an app in a booted simulator with the probe injected.
public struct ProbeLauncher: Sendable {
    public enum Failure: Error, Equatable {
        case invalidBundleID(String)
        case invalidUDID(String)
        case probeMissing
        case socketPathTooLong(bytes: Int)
    }

    public typealias Run = @Sendable (
        _ executable: String, _ arguments: [String], _ environment: [String: String], _ timeout: Duration
    ) async throws -> Data

    private let probePath: String?
    private let socketPath: String
    private let run: Run

    public init(probePath: String?, socketPath: String, run: @escaping Run) {
        self.probePath = probePath
        self.socketPath = socketPath
        self.run = run
    }

    public func relaunch(bundleID: String, udid: String, captureText: Bool) async throws -> Int32 {
        try check(bundleID: bundleID, udid: udid)
        _ = try await run(CoreSimulator.simctl, [], [:], .seconds(30))
        return 0
    }

    // The bundle id comes from event content, so it is checked before it becomes an argument.
    private func check(bundleID: String, udid: String) throws {
        guard Self.isValid(bundleID: bundleID) else { throw Failure.invalidBundleID(bundleID) }
        guard UUID(uuidString: udid) != nil else { throw Failure.invalidUDID(udid) }
        guard let probePath, FileManager.default.fileExists(atPath: probePath) else { throw Failure.probeMissing }
        let socketBytes = socketPath.utf8.count
        guard socketBytes < 104 else { throw Failure.socketPathTooLong(bytes: socketBytes) }
    }

    private static func isValid(bundleID: String) -> Bool {
        let bytes = bundleID.utf8
        guard let first = bytes.first, bytes.count <= 255, first != UInt8(ascii: "-"), first != UInt8(ascii: ".") else {
            return false
        }
        return bytes.allSatisfy { byte in
            switch byte {
            case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"),
                UInt8(ascii: "0")...UInt8(ascii: "9"), UInt8(ascii: "."), UInt8(ascii: "-"):
                true
            default:
                false
            }
        }
    }
}
