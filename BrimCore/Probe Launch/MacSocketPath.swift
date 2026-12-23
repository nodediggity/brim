/// Where the command listens for a Mac app's probe: a sandboxed app can only reach a socket inside its own container.
public enum MacSocketPath {
    public enum Failure: Error, Hashable {
        case invalidBundleID(String)
        /// The app hasn't been run yet, so the system hasn't made its container.
        case noContainer(bundleID: String)
        case tooLong(path: String)
    }

    /// `commandSocket` is the command's own, for an app without a sandbox; `processID` keeps two commands apart.
    public static func path(
        for app: MacApp, home: String, commandSocket: String, processID: Int32, folderExists: (String) -> Bool
    ) throws(Failure) -> String {
        // The bundle identifier comes from the app's own files, so it is checked before it becomes part of a path.
        guard ProbeLauncher.isValid(bundleID: app.bundleID) else { throw .invalidBundleID(app.bundleID) }
        guard app.isSandboxed else { return commandSocket }
        let folder = "\(home)/Library/Containers/\(app.bundleID)/Data/tmp"
        guard folderExists(folder) else { throw .noContainer(bundleID: app.bundleID) }
        let path = "\(folder)/brim-\(processID).sock"
        guard path.utf8.count <= UnixSocket.maxPathLength else { throw .tooLong(path: path) }
        return path
    }
}
