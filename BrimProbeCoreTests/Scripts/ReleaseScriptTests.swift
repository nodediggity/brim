import XCTest

final class ReleaseScriptTests: XCTestCase {
    func test_script_showsItsUsageForArgumentsItCantRun() throws {
        for arguments in [[], [projectVersion], [projectVersion, "out", "extra"]] {
            let result = try runScript(arguments)

            XCTAssertEqual(result.status, 64, "\(arguments)")
            XCTAssertTrue(result.errors.hasPrefix("Builds, signs and notarises"), "\(arguments): \(result.errors)")
            XCTAssertEqual(result.calls, [], "\(arguments)")
        }
    }

    func test_script_refusesAVersionThatIsntTheProjects_namingBoth() throws {
        let result = try runScript(version: "9.9.9")

        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.errors.contains("9.9.9") && result.errors.contains(projectVersion), result.errors)
        XCTAssertFalse(result.calls.contains { $0.first == "xcodebuild" })
    }

    func test_script_refusesATreeWithChanges() throws {
        let result = try runScript(fakes: ["FAKE_GIT_STATUS": " M README.md"])

        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.errors.contains("changes"), result.errors)
        XCTAssertFalse(result.calls.contains { $0.first == "xcodebuild" })
    }

    func test_script_refusesAFolderThatExists_orNoTeam() throws {
        let existing = try runScript(folderExists: true)

        XCTAssertEqual(existing.status, 1)
        XCTAssertTrue(existing.errors.contains("exists"), existing.errors)

        let noTeam = try runScript(environment: ["BRIM_TEAM": ""])

        XCTAssertEqual(noTeam.status, 1)
        XCTAssertTrue(noTeam.errors.contains("BRIM_TEAM"), noTeam.errors)
        XCTAssertFalse((existing.calls + noTeam.calls).contains { $0.first == "xcodebuild" })
    }

    func test_script_notarisesTheAppInADiskImage_staplesIt_thenNotarisesAndStaplesTheImageAroundIt_writingItsChecksum() throws {
        let result = try runScript()

        XCTAssertEqual(result.status, 0, result.errors)
        let dmg = result.folder.appendingPathComponent("Brim-\(projectVersion).dmg").path
        let build = try XCTUnwrap(result.calls.first { $0.first == "xcodebuild" })
        for setting in [
            "CODE_SIGN_IDENTITY=Developer ID Application", "DEVELOPMENT_TEAM=TEAM123456", "CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO",
            "OTHER_CODE_SIGN_FLAGS=--timestamp", "-configuration", "Release",
        ] {
            XCTAssertTrue(build.contains(setting), "\(setting) in \(build)")
        }
        let steps = result.calls.compactMap { call -> String? in
            switch Array(call.prefix(2)) {
            case ["xcodebuild", "build"]: "build"
            case ["hdiutil", "create"]: "disk image"
            case ["codesign", "--sign"] where call.last == dmg: "sign disk image"
            case ["xcrun", "notarytool"] where call.contains("submit") && call.contains(dmg): "notarise"
            case ["xcrun", "stapler"] where call.contains(dmg): "staple disk image"
            case ["xcrun", "stapler"] where call.last?.hasSuffix("/Brim.app") == true: "staple app"
            case ["spctl", "--assess"] where call.contains(dmg): "assess"
            default: nil
            }
        }
        XCTAssertEqual(
            steps,
            [
                "build", "disk image", "sign disk image", "notarise", "staple app",
                "disk image", "sign disk image", "notarise", "staple disk image", "assess",
            ])
        let sign = try XCTUnwrap(result.calls.first { Array($0.prefix(2)) == ["codesign", "--sign"] })
        XCTAssertTrue(sign.contains("Developer ID Application: Ada Lovelace (TEAM123456)") && sign.contains("--timestamp"), "\(sign)")
        let submit = try XCTUnwrap(result.calls.first { $0.contains("submit") })
        XCTAssertTrue(submit.contains("--keychain-profile") && submit.contains("brim-notary"), "\(submit)")

        let checksum = try String(contentsOfFile: dmg + ".sha256", encoding: .utf8)
        XCTAssertTrue(checksum.hasPrefix(try sha256(of: dmg)), checksum)
    }

    func test_script_notarisesWithAnAPIKeyWhenGivenOne() throws {
        let result = try runScript(environment: [
            "BRIM_NOTARY_KEY": "/keys/AuthKey.p8", "BRIM_NOTARY_KEY_ID": "KEY1", "BRIM_NOTARY_ISSUER": "ISSUER1",
        ])

        XCTAssertEqual(result.status, 0, result.errors)
        let submit = try XCTUnwrap(result.calls.first { $0.contains("submit") })
        XCTAssertTrue(submit.contains("/keys/AuthKey.p8") && submit.contains("KEY1") && submit.contains("ISSUER1"), "\(submit)")
        XCTAssertFalse(submit.contains("--keychain-profile"), "\(submit)")
    }

    func test_script_failsWhenTheNotaryRejectsIt_showingItsLog_andStaplesNothing() throws {
        let result = try runScript(fakes: ["FAKE_NOTARY_STATUS": "Invalid"])

        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.errors.contains("Invalid"), result.errors)
        XCTAssertTrue(result.errors.contains("the notary's log for N1"), result.errors)
        XCTAssertFalse(result.calls.contains { $0.contains("stapler") })
    }

    func test_script_failsAnAppCarryingTheDebuggingEntitlement_beforeMakingADiskImage() throws {
        let result = try runScript(fakes: ["FAKE_GET_TASK_ALLOW": "1"])

        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.errors.contains("get-task-allow"), result.errors)
        XCTAssertFalse(result.calls.contains { $0.first == "hdiutil" })
    }

    func test_script_failsCodeNotSignedWithDeveloperID_namingIt() throws {
        let result = try runScript(fakes: ["FAKE_UNSIGNED": "libBrimProbe.dylib"])

        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.errors.contains("libBrimProbe.dylib"), result.errors)
        XCTAssertTrue(result.errors.contains("Developer ID"), result.errors)
        XCTAssertFalse(result.calls.contains { $0.first == "hdiutil" })
    }

    // MARK: - Helpers

    /// `MARKETING_VERSION` from `Config/Base.xcconfig`.
    private let projectVersion: String = {
        let config = (try? String(contentsOf: RepositoryFiles.url("Config/Base.xcconfig"), encoding: .utf8)) ?? ""
        let line = config.split(separator: "\n").first { $0.hasPrefix("MARKETING_VERSION = ") }
        return line.map { String($0.dropFirst("MARKETING_VERSION = ".count)) } ?? ""
    }()

    private func sha256(of path: String) throws -> String {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/shasum")
        process.arguments = ["-a", "256", path]
        process.standardOutput = output
        try process.run()
        process.waitUntilExit()
        return String(String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).prefix(64))
    }

    /// Runs the script with `arguments`, or with `version` (the project's by default) and an output folder, and with fake build, signing and notarising tools, which record each call's arguments and behave as
    /// `fakes` says: `FAKE_GIT_STATUS`, `FAKE_NOTARY_STATUS`, `FAKE_GET_TASK_ALLOW`, `FAKE_UNSIGNED` (a path's ending).
    private func runScript(
        _ arguments: [String]? = nil, version: String? = nil, environment: [String: String] = [:], fakes: [String: String] = [:],
        folderExists: Bool = false
    ) throws -> (status: Int32, errors: String, calls: [[String]], folder: URL) {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("release-\(UUID().uuidString)")
        let bin = root.appendingPathComponent("bin")
        let folder = root.appendingPathComponent("out")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        if folderExists { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        let calls = root.appendingPathComponent("calls")

        let record = """
            #!/bin/bash
            { printf '%s\\n' "$(basename "$0")" "$@"; echo "--end--"; } >> "\(calls.path)"

            """
        let tools: [String: String] = [
            "git": #"[[ "$1" == status ]] && printf '%s' "${FAKE_GIT_STATUS:-}"; exit 0"#,
            "xcodebuild": #"""
            while [[ $# -gt 0 ]]; do [[ "$1" == -derivedDataPath ]] && derived=$2; shift; done
            app="$derived/Build/Products/Release/Brim.app"
            mkdir -p "$app/Contents/Frameworks/BrimCore.framework" "$app/Contents/Resources/Probe"
            touch "$app/Contents/Resources/Probe/libBrimProbe.dylib"
            """#,
            "codesign": #"""
            if [[ "$*" == *--entitlements* ]]; then
              extra=""; [[ -n "${FAKE_GET_TASK_ALLOW:-}" ]] && extra="<key>com.apple.security.get-task-allow</key><true/>"
              echo "<?xml version=\"1.0\"?><plist version=\"1.0\"><dict>$extra<key>com.apple.security.app-sandbox</key><true/><key>com.apple.security.files.user-selected.read-write</key><true/><key>com.apple.security.temporary-exception.files.absolute-path.read-only</key><array><string>/private/var/run/com.apple.security.cryptexd/mnt/</string></array><key>com.apple.security.temporary-exception.files.home-relative-path.read-only</key><array><string>/Library/Developer/CoreSimulator/Devices/</string></array></dict></plist>"
            elif [[ "$1" == -dv || "$1" == -dvv ]]; then
              if [[ -n "${FAKE_UNSIGNED:-}" && "${*: -1}" == *"$FAKE_UNSIGNED" ]]; then
                echo "CodeDirectory v=20400 size=1 flags=0x2(adhoc) hashes=1+1 location=embedded" >&2; echo "Signature=adhoc" >&2
              else
                echo "CodeDirectory v=20500 size=1 flags=0x10000(runtime) hashes=1+1 location=embedded" >&2
                echo "Authority=Developer ID Application: Ada Lovelace (TEAM123456)" >&2
                echo "Authority=Developer ID Certification Authority" >&2
                echo "Timestamp=17 Dec 2026 at 12:00:00" >&2
              fi
            fi
            exit 0
            """#,
            "hdiutil": #"[[ "$1" == create ]] && echo "disk image" > "${*: -1}"; exit 0"#,
            "xcrun": #"""
            if [[ "$1 $2" == "notarytool submit" ]]; then echo "{\"id\":\"N1\",\"status\":\"${FAKE_NOTARY_STATUS:-Accepted}\"}"
            elif [[ "$1 $2" == "notarytool log" ]]; then echo "the notary's log for $3"
            fi
            exit 0
            """#,
            "spctl": "exit 0",
        ]
        for (name, body) in tools {
            let tool = bin.appendingPathComponent(name)
            try (record + body + "\n").write(to: tool, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool.path)
        }

        let path = "\(bin.path):\(ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin")"
        let result = try runRepositoryScript(
            "scripts/release.sh", arguments ?? [version ?? projectVersion, folder.path],
            environment: ["PATH": path, "BRIM_TEAM": "TEAM123456", "LC_ALL": "en_US.UTF-8"].merging(environment) { $1 }.merging(fakes) { $1 })
        let recorded = (try? String(contentsOf: calls, encoding: .utf8)) ?? ""
        let split = recorded.components(separatedBy: "--end--\n").filter { !$0.isEmpty }.map { $0.split(separator: "\n").map(String.init) }
        return (result.status, result.errors, split, folder)
    }
}
