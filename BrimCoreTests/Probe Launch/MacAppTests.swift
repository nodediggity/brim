import BrimCore
import XCTest

final class MacAppTests: XCTestCase {
    func test_checked_takesADebugBuildAndWhetherItIsSandboxed() throws {
        let sandboxed = entitlements(["com.apple.security.get-task-allow": true, "com.apple.security.app-sandbox": true])
        let open = entitlements(["com.apple.security.get-task-allow": true])

        XCTAssertEqual(try checked(sandboxed), MacApp(path: "/build/Notes.app", bundleID: "com.example.Notes", isSandboxed: true))
        XCTAssertEqual(try checked(open), MacApp(path: "/build/Notes.app", bundleID: "com.example.Notes", isSandboxed: false))
    }

    func test_checked_refusesABuildTheProbeCannotLoadInto() {
        let cases: [(String, Data)] = [
            ("a Release build", entitlements(["com.apple.security.app-sandbox": true])),
            ("debugging turned off", entitlements(["com.apple.security.get-task-allow": false])),
            ("no entitlements", Data()),
            ("not a property list", Data("Executable=/build/Notes.app".utf8)),
        ]
        for (name, data) in cases {
            XCTAssertThrowsError(try checked(data), name) { error in
                XCTAssertEqual(error as? MacApp.Failure, .notDebuggable(path: "/build/Notes.app"), name)
            }
        }
    }

    // MARK: - Helpers

    private func checked(_ entitlements: Data) throws -> MacApp {
        try MacApp.checked(path: "/build/Notes.app", bundleID: "com.example.Notes", entitlements: entitlements)
    }

    private func entitlements(_ values: [String: Bool]) -> Data {
        try! PropertyListSerialization.data(fromPropertyList: values, format: .xml, options: 0)
    }
}
