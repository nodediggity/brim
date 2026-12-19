import Foundation

/// Relaunches an app in a booted simulator with the probe injected.
public struct ProbeLauncher: Sendable {
    public enum Failure: Error, Equatable {
        case invalidBundleID(String)
        case invalidUDID(String)
        case probeMissing
        case socketPathTooLong(bytes: Int)
        case unexpectedOutput(String)
    }

    public typealias Run =
        @Sendable (
            _ executable: String, _ arguments: [String], _ environment: [String: String], _ timeout: Duration
        ) async throws -> Data

    private let probePath: String?
    private let socketPath: String
    private let run: Run
    private static let timeout: Duration = .seconds(30)

    public init(probePath: String?, socketPath: String, run: @escaping Run) {
        self.probePath = probePath
        self.socketPath = socketPath
        self.run = run
    }

    /// `arguments` are the app's own.
    public func relaunch(bundleID: String, udid: String, captureText: Bool, arguments: [String] = []) async throws -> Int32 {
        let probePath = try check(bundleID: bundleID, udid: udid)
        let environment = [
            "SIMCTL_CHILD_DYLD_INSERT_LIBRARIES": probePath, "SIMCTL_CHILD_BRIM_SOCKET": socketPath,
            "SIMCTL_CHILD_BRIM_CAPTURE_TEXT": captureText ? "1" : "0",
        ]
        let output = try await run(
            CoreSimulator.simctl, ["launch", "--terminate-running-process", udid, bundleID] + arguments, environment, Self.timeout)
        return try Self.pid(in: String(decoding: output, as: UTF8.self))
    }

    /// `simctl launch` ends its output with `<bundle id>: <pid>`.
    private static func pid(in output: String) throws -> Int32 {
        let lastLine = output.split(whereSeparator: \.isNewline).last ?? ""
        let afterColon = lastLine.split(separator: ":", omittingEmptySubsequences: false).last ?? ""
        guard lastLine.contains(":"), let pid = Int32(afterColon.trimmingCharacters(in: .whitespaces)), pid > 0 else {
            throw Failure.unexpectedOutput(String(output.prefix(200)))
        }
        return pid
    }

    /// Gives the probe's path once every check has passed. The bundle id comes from event content, so it is checked
    /// before it becomes an argument.
    private func check(bundleID: String, udid: String) throws -> String {
        guard Self.isValid(bundleID: bundleID) else { throw Failure.invalidBundleID(bundleID) }
        guard UUID(uuidString: udid) != nil else { throw Failure.invalidUDID(udid) }
        guard let probePath, FileManager.default.fileExists(atPath: probePath) else { throw Failure.probeMissing }
        let socketBytes = socketPath.utf8.count
        guard socketBytes <= UnixSocket.maxPathLength else { throw Failure.socketPathTooLong(bytes: socketBytes) }
        return probePath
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
