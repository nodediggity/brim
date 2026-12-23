import BrimCore
import XCTest

final class MacSocketPathTests: XCTestCase {
    func test_path_isTheCommandsOwnForAnAppWithoutASandbox() throws {
        XCTAssertEqual(try path(for: app(sandboxed: false), folders: []), "/tmp/brim-501-77/probe.sock")
    }

    func test_path_isInTheContainerOfASandboxedApp() throws {
        let folders: Set = ["/Users/me/Library/Containers/com.example.Notes/Data/tmp"]

        XCTAssertEqual(try path(for: app(sandboxed: true), folders: folders), "/Users/me/Library/Containers/com.example.Notes/Data/tmp/brim-77.sock")
    }

    func test_path_needsTheContainerToBeThere() {
        XCTAssertThrowsError(try path(for: app(sandboxed: true), folders: [])) { error in
            XCTAssertEqual(error as? MacSocketPath.Failure, .noContainer(bundleID: "com.example.Notes"))
        }
    }

    func test_path_refusesAPathTooLongForASocket() {
        let home = "/Users/" + String(repeating: "m", count: 60)
        let folder = home + "/Library/Containers/com.example.Notes/Data/tmp"

        XCTAssertThrowsError(try path(for: app(sandboxed: true), home: home, folders: [folder])) { error in
            XCTAssertEqual(error as? MacSocketPath.Failure, .tooLong(path: folder + "/brim-77.sock"))
        }
    }

    func test_path_refusesABundleIdentifierThatIsNotOne() {
        for bundleID in ["../Notes", "com.example/Notes", ""] {
            let app = MacApp(path: "/build/Notes.app", bundleID: bundleID, isSandboxed: true)

            XCTAssertThrowsError(try path(for: app, folders: [])) { error in
                XCTAssertEqual(error as? MacSocketPath.Failure, .invalidBundleID(bundleID), bundleID)
            }
        }
    }

    // MARK: - Helpers

    private func app(sandboxed: Bool) -> MacApp {
        MacApp(path: "/build/Notes.app", bundleID: "com.example.Notes", isSandboxed: sandboxed)
    }

    private func path(for app: MacApp, home: String = "/Users/me", folders: Set<String>) throws -> String {
        try MacSocketPath.path(
            for: app, home: home, commandSocket: "/tmp/brim-501-77/probe.sock", processID: 77, folderExists: folders.contains)
    }
}
