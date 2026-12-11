import Foundation

/// Words a path under the home folder from `~`.
enum HomePathWording {
    static func path(_ path: String, home: URL) -> String {
        let path = URL(fileURLWithPath: path).standardizedFileURL.path
        let homePath = home.standardizedFileURL.path
        guard path == homePath || path.hasPrefix(homePath + "/") else { return path }
        return "~" + path.dropFirst(homePath.count)
    }
}
