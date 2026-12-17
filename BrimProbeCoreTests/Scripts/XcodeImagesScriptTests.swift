import XCTest

final class XcodeImagesScriptTests: XCTestCase {
    func test_script_showsItsUsageForArgumentsItCantRun() throws {
        for arguments in [[], ["27"], ["xcode-27", "README.md", "extra"]] {
            let result = try runScript(arguments)

            XCTAssertEqual(result.status, 64, "\(arguments)")
            XCTAssertTrue(result.errors.hasPrefix("Checks GitHub's runner images for an Xcode image newer"), "\(arguments): \(result.errors)")
        }
    }

    func test_script_passesWhenNoImageIsNewer() throws {
        let readme = try write(
            "| Xcode 27 | arm64 | `xcode-27` or `xcode-27-xlarge` | [xcode-27] |\n| macOS 26 | arm64 | `macos-latest`, `macos-26` |\n")

        let result = try runScript(["xcode-27", readme])

        XCTAssertEqual(result.status, 0, result.errors)
    }

    func test_script_failsNamingANewerImage() throws {
        let readme = try write("| Xcode 28 | arm64 | `xcode-28` or `xcode-28-xlarge` |\n| Xcode 27 | arm64 | `xcode-27` |\n")

        let result = try runScript(["xcode-27", readme])

        XCTAssertEqual(result.status, 1)
        XCTAssertEqual(result.errors, "error: GitHub has an xcode-28 image, newer than xcode-27: add it to the nightly's images\n")
    }

    func test_script_failsWhenItFindsNoXcodeImage() throws {
        let readme = try write("| macOS 26 | arm64 | `macos-latest`, `macos-26` |\n")

        let result = try runScript(["xcode-27", readme])

        XCTAssertEqual(result.status, 1)
        XCTAssertEqual(result.errors, "error: no Xcode image in the list; has its format changed?\n")
    }

    // MARK: - Helpers

    private func write(_ readme: String) throws -> String {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("runner-images-\(UUID().uuidString).md")
        try readme.write(to: url, atomically: true, encoding: .utf8)
        addTeardownBlock { try? FileManager.default.removeItem(at: url) }
        return url.path
    }

    private func runScript(_ arguments: [String]) throws -> (status: Int32, errors: String) {
        try runRepositoryScript("scripts/check-xcode-images.sh", arguments)
    }
}
