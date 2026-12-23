import Foundation

/// Relaunches a Mac app with the probe injected, quitting any copy of it that's running first.
public struct MacAppLauncher: Sendable {
    public enum Failure: Error, Equatable {
        case probeMissing
        case socketPathTooLong(bytes: Int)
        /// A running copy that wouldn't quit, even when forced.
        case stillRunning(pid: Int32)
        case quitAtLaunch
    }

    /// What the launcher needs from the Mac.
    public struct System: Sendable {
        public var running: @Sendable (_ bundleID: String) -> [Int32]
        public var quit: @Sendable (_ pid: Int32) -> Void
        public var forceQuit: @Sendable (_ pid: Int32) -> Void
        public var isRunning: @Sendable (_ pid: Int32) -> Bool
        public var wait: @Sendable (Duration) async throws -> Void
        /// Opens a new instance of the app through Launch Services and gives its pid.
        public var open: @Sendable (_ path: String, _ environment: [String: String], _ arguments: [String]) async throws -> Int32

        public init(
            running: @escaping @Sendable (String) -> [Int32], quit: @escaping @Sendable (Int32) -> Void,
            forceQuit: @escaping @Sendable (Int32) -> Void, isRunning: @escaping @Sendable (Int32) -> Bool,
            wait: @escaping @Sendable (Duration) async throws -> Void,
            open: @escaping @Sendable (String, [String: String], [String]) async throws -> Int32
        ) {
            self.running = running
            self.quit = quit
            self.forceQuit = forceQuit
            self.isRunning = isRunning
            self.wait = wait
            self.open = open
        }
    }

    private let probePath: String?
    private let system: System
    /// As long as an app gets to save its work when asked to quit.
    private static let politeQuit: Duration = .seconds(5)
    private static let forcedQuit: Duration = .seconds(2)
    private static let poll: Duration = .milliseconds(100)

    public init(probePath: String?, system: System) {
        self.probePath = probePath
        self.system = system
    }

    /// `arguments` are the app's own.
    public func relaunch(_ app: MacApp, socketPath: String, captureText: Bool, arguments: [String] = []) async throws -> Int32 {
        guard let probePath, FileManager.default.fileExists(atPath: probePath) else { throw Failure.probeMissing }
        let socketBytes = socketPath.utf8.count
        guard socketBytes <= UnixSocket.maxPathLength else { throw Failure.socketPathTooLong(bytes: socketBytes) }
        try await quitRunningCopies(of: app.bundleID)
        let environment = ["DYLD_INSERT_LIBRARIES": probePath, "BRIM_SOCKET": socketPath, "BRIM_CAPTURE_TEXT": captureText ? "1" : "0"]
        // Launch Services gives -1 for an app that ended as it opened.
        let pid = try await system.open(app.path, environment, arguments)
        guard pid > 0 else { throw Failure.quitAtLaunch }
        return pid
    }

    private func quitRunningCopies(of bundleID: String) async throws {
        let running = system.running(bundleID)
        guard !running.isEmpty else { return }
        running.forEach(system.quit)
        if try await waitUntilQuit(running, for: Self.politeQuit) { return }
        running.filter(system.isRunning).forEach(system.forceQuit)
        if try await waitUntilQuit(running, for: Self.forcedQuit) { return }
        throw Failure.stillRunning(pid: running.first(where: system.isRunning) ?? running[0])
    }

    private func waitUntilQuit(_ pids: [Int32], for limit: Duration) async throws -> Bool {
        var waited = Duration.zero
        while pids.contains(where: system.isRunning) {
            guard waited < limit else { return false }
            try await system.wait(Self.poll)
            waited += Self.poll
        }
        return true
    }
}
