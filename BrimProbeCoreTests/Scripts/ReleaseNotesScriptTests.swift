import XCTest

final class ReleaseNotesScriptTests: XCTestCase {
    func test_script_printsTheVersionsNotes() throws {
        let folder = try makeFolder(["0.12.0.md": "Mac apps in the brim command.\n"])

        let result = try runScript(["0.12.0", folder.path])

        XCTAssertEqual(result.status, 0, result.errors)
        XCTAssertEqual(result.output, "Mac apps in the brim command.\n")
    }

    func test_script_printsNothingForAVersionWithoutNotes() throws {
        let folder = try makeFolder(["0.12.0.md": "Mac apps in the brim command.\n"])

        let result = try runScript(["0.12.1", folder.path])

        XCTAssertEqual(result.status, 0, result.errors)
        XCTAssertEqual(result.output, "")
    }

    func test_script_refusesAVersionThatIsntWellFormed() throws {
        for version in ["v0.12.0", "0.12", "../0.12.0"] {
            let result = try runScript([version])

            XCTAssertEqual(result.status, 1, version)
            XCTAssertTrue(result.errors.contains(version), "\(version): \(result.errors)")
            XCTAssertEqual(result.output, "", version)
        }
    }

    // MARK: - Helpers

    private func makeFolder(_ files: [String: String]) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("notes-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        for (name, text) in files { try text.write(to: folder.appendingPathComponent(name), atomically: true, encoding: .utf8) }
        return folder
    }

    private func runScript(_ arguments: [String]) throws -> (status: Int32, output: String, errors: String) {
        let process = Process()
        let output = Pipe()
        let errors = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [RepositoryFiles.url("scripts/release-notes.sh").path] + arguments
        process.standardOutput = output
        process.standardError = errors
        try process.run()
        let printed = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (
            process.terminationStatus, String(decoding: printed, as: UTF8.self),
            String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        )
    }
}
