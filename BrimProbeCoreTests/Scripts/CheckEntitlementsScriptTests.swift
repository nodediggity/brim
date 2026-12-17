import XCTest

final class CheckEntitlementsScriptTests: XCTestCase {
    func test_script_showsItsUsageForArgumentsItCantRun() throws {
        for arguments in [[], ["/no/such/Brim.app"], ["/tmp", "/tmp"]] {
            let result = try runScript(arguments)

            XCTAssertEqual(result.status, 64, "\(arguments)")
            XCTAssertTrue(result.errors.hasPrefix("Checks that a built Brim"), "\(arguments): \(result.errors)")
        }
    }

    func test_script_passesBrimsEntitlementsWithTheHardenedRuntime() throws {
        let result = try runScript(entitlements: shipped)

        XCTAssertEqual(result.status, 0, result.errors)
    }

    func test_script_leavesOutTheDebuggingEntitlementThatSigningForThisMacAdds() throws {
        let result = try runScript(entitlements: shipped + [("com.apple.security.get-task-allow", "<true/>")])

        XCTAssertEqual(result.status, 0, result.errors)
    }

    func test_script_failsAnEntitlementItDoesntShipWith_showingTheDifference() throws {
        let result = try runScript(entitlements: shipped + [("com.apple.security.network.client", "<true/>")])

        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.errors.contains("isn't signed with the expected entitlements"), result.errors)
        XCTAssertTrue(result.errors.contains("com.apple.security.network.client"), result.errors)
    }

    func test_script_failsABuildWithoutTheHardenedRuntime() throws {
        let result = try runScript(entitlements: shipped, flags: "0x2(adhoc)")

        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.errors.contains("isn't signed with the hardened runtime"), result.errors)
        XCTAssertTrue(result.errors.contains("0x2(adhoc)"), result.errors)
    }

    // MARK: - Helpers

    private let shipped = [
        ("com.apple.security.app-sandbox", "<true/>"),
        ("com.apple.security.files.user-selected.read-write", "<true/>"),
        (
            "com.apple.security.temporary-exception.files.absolute-path.read-only",
            "<array><string>/private/var/run/com.apple.security.cryptexd/mnt/</string></array>"
        ),
        (
            "com.apple.security.temporary-exception.files.home-relative-path.read-only",
            "<array><string>/Library/Developer/CoreSimulator/Devices/</string></array>"
        ),
    ]

    /// Runs the script on an empty `BrimApp.app` with a `codesign` that reports `entitlements` and the signature's `flags`.
    private func runScript(
        _ arguments: [String]? = nil, entitlements: [(String, String)] = [], flags: String = "0x10000(runtime)"
    ) throws -> (status: Int32, errors: String) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("entitlements-\(UUID().uuidString)")
        let app = folder.appendingPathComponent("BrimApp.app")
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }

        let plist = entitlements.map { "<key>\($0.0)</key>\($0.1)" }.joined()
        let codesign = folder.appendingPathComponent("codesign")
        try """
        #!/bin/bash
        if [[ "$*" == *"--entitlements"* ]]; then
          echo '<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict>\(plist)</dict></plist>'
        else
          echo "CodeDirectory v=20500 size=5369 flags=\(flags) hashes=157+7 location=embedded" >&2
        fi
        """.write(to: codesign, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: codesign.path)

        let path = "\(folder.path):\(ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin")"
        return try runRepositoryScript("scripts/check-entitlements.sh", arguments ?? [app.path], environment: ["PATH": path])
    }
}
