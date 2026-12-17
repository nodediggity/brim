import XCTest

final class CaskScriptTests: XCTestCase {
    private let sha256 = String(repeating: "ab12", count: 16)

    func test_script_showsItsUsageForArgumentsItCantRun() throws {
        for arguments in [[], ["0.9.0"], ["0.9.0", sha256, "extra"]] {
            let result = try runScript(arguments)

            XCTAssertEqual(result.status, 64, "\(arguments)")
            XCTAssertTrue(result.errors.hasPrefix("Writes Brim's Homebrew cask"), "\(arguments): \(result.errors)")
        }
    }

    func test_script_refusesAVersionOrChecksumThatIsntWellFormed() throws {
        for (arguments, problem) in [
            (["v0.9.0", sha256], "v0.9.0"), (["0.9", sha256], "0.9"), (["0.9.0", "abc"], "abc"), (["0.9.0", sha256.uppercased()], "AB12"),
        ] {
            let result = try runScript(arguments)

            XCTAssertEqual(result.status, 1, "\(arguments)")
            XCTAssertTrue(result.errors.contains(problem), "\(arguments): \(result.errors)")
            XCTAssertEqual(result.output, "", "\(arguments)")
        }
    }

    func test_script_writesTheCaskForTheReleasesDiskImage() throws {
        let result = try runScript(["0.9.0", sha256])

        XCTAssertEqual(result.status, 0, result.errors)
        XCTAssertEqual(
            result.output,
            """
            cask "brim" do
              version "0.9.0"
              sha256 "\(sha256)"

              url "https://github.com/nodediggity/brim/releases/download/v#{version}/Brim-#{version}.dmg"
              name "Brim"
              desc "Menu bar meter for the on-device model's context window in the iOS Simulator"
              homepage "https://github.com/nodediggity/brim"

              livecheck do
                url :url
                strategy :github_latest
              end

              depends_on macos: :golden_gate

              app "Brim.app"

              zap trash: "~/Library/Containers/sh.brim.app"
            end

            """)
    }

    // MARK: - Helpers

    private func runScript(_ arguments: [String]) throws -> (status: Int32, errors: String, output: String) {
        let process = Process()
        let errors = Pipe()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [RepositoryFiles.url("scripts/cask.sh").path] + arguments
        process.environment = ProcessInfo.processInfo.environment.merging(["LC_ALL": "en_US.UTF-8"]) { $1 }
        process.standardError = errors
        process.standardOutput = output
        try process.run()
        let written = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (
            process.terminationStatus, String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self),
            String(decoding: written, as: UTF8.self)
        )
    }
}
