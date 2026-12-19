import BrimCore
import XCTest

/// The command as it ships, inside Brim.app, doing what needs no simulator.
final class BuiltCommandTests: XCTestCase {
    func test_helpComesFromTheAppsStringCatalog() async throws {
        let help = try await brim("run", "--help")

        XCTAssertTrue(help.contains("brim run <app>"), help)
    }

    func test_versionIsTheApps() async throws {
        let app = try XCTUnwrap(Bundle(url: try appURL()))

        let version = try await brim("--version")

        XCTAssertEqual(version, "\(try XCTUnwrap(app.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String))\n")
    }

    func test_worksThroughASymbolicLinkLikeHomebrews() async throws {
        let link = try makeTemporaryDirectory().appending(path: "brim")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: try commandURL())

        let version = try await ProcessRunner().output(link.path, ["--version"], timeout: .seconds(30))

        let expected = try await brim("--version")
        XCTAssertEqual(String(decoding: version, as: UTF8.self), expected)
        XCTAssertNotEqual(expected, "development\n")
    }

    func test_comparesTwoSavedRuns() async throws {
        let folder = try makeTemporaryDirectory()
        let paths = try [("before", 1000), ("after", 800)].map { name, input in
            let session = makeMeasuredSession(tokens: input + 100, exactness: .exact, requests: makeCompletedRequests([exact(input, 100)]))
            let file = folder.appending(path: "\(name).json")
            try SessionSummary.encoded(session, foldedKeys: [], title: name, device: nil, budget: .default, exportedAt: .now).write(to: file)
            return file.path
        }

        let json = try await brim("compare", paths[0], paths[1], "--json")

        XCTAssertTrue(json.contains(#""difference" : -200"#), json)
    }

    func test_wrongArgumentsExitWithTwo() async throws {
        do {
            _ = try await brim("sessions")
            XCTFail("Expected a failure")
        } catch let exit as ProcessRunner.NonZeroExit {
            XCTAssertEqual(exit.status, 2)
            XCTAssertTrue(exit.standardError.hasPrefix("brim: "), exit.standardError)
        }
    }

    /// macOS stops a program that claims an application identifier without a provisioning profile, which Brim has none of.
    func test_claimsNoApplicationIdentifier() async throws {
        let entitlements = try await ProcessRunner().output(
            "/usr/bin/codesign", ["-d", "--entitlements", "-", "--xml", try commandURL().path], timeout: .seconds(30))

        XCTAssertFalse(String(decoding: entitlements, as: UTF8.self).contains("application-identifier"))
    }

    // MARK: - Helpers

    private func brim(_ arguments: String...) async throws -> String {
        String(decoding: try await ProcessRunner().output(try commandURL().path, arguments, timeout: .seconds(30)), as: UTF8.self)
    }

    private func commandURL() throws -> URL {
        let command = try appURL().appending(path: "Contents/Helpers/brim")
        return try XCTUnwrap(FileManager.default.isExecutableFile(atPath: command.path) ? command : nil, "\(command.path) isn't built")
    }

    /// Built beside this test bundle.
    private func appURL() throws -> URL {
        Bundle(for: Self.self).bundleURL.deletingLastPathComponent().appending(path: "Brim.app")
    }
}
