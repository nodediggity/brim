import Darwin

/// Where the probe finds Brim's socket.
public enum ProbeSocketPath {
    /// `sun_path` holds 104 bytes, the terminating NUL included.
    static let maxLength = MemoryLayout.size(ofValue: sockaddr_un().sun_path) - 1

    /// `BRIM_SOCKET`, else Brim's container under the Mac user's home; `nil` when neither is set or the path doesn't fit a socket.
    public static func path(in environment: [String: String]) -> String? {
        let path: String
        if let socket = environment["BRIM_SOCKET"], !socket.isEmpty {
            path = socket
        } else if let home = environment["SIMULATOR_HOST_HOME"], !home.isEmpty {
            path = home + "/Library/Containers/sh.brim.macos/Data/Brim/probe.sock"
        } else {
            return nil
        }
        return path.utf8.count <= maxLength ? path : nil
    }
}
