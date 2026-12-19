import XCTest

final class SiteScriptTests: XCTestCase {
    func test_script_buildsTheCatalogsWithWarningsAsErrors() throws {
        let result = try runScript(["site", "derived"])

        XCTAssertEqual(result.status, 0, result.errors)
        let build = try XCTUnwrap(result.calls.first)
        XCTAssertTrue(build.hasPrefix("xcodebuild docbuild -project BrimApp.xcodeproj -scheme CI_macOS"), build)
        XCTAssertTrue(build.contains("-derivedDataPath \(result.folder.path)/derived"), build)
        XCTAssertTrue(build.contains("OTHER_DOCC_FLAGS=--warnings-as-errors"), build)
    }

    func test_script_mergesBothCatalogsUnderALandingPage_underReference() throws {
        let result = try runScript(["site", "derived"])

        XCTAssertEqual(result.status, 0, result.errors)
        let products = "\(result.folder.path)/derived/Build/Products/Debug"
        let merge = try XCTUnwrap(result.calls.first { $0.hasPrefix("xcrun docc merge") })
        XCTAssertTrue(merge.hasPrefix("xcrun docc merge \(products)/BrimCore.doccarchive \(products)/BrimProbeCore.doccarchive "), merge)
        XCTAssertTrue(merge.contains("--synthesized-landing-page-name Brim"), merge)
        let transform = try XCTUnwrap(result.calls.last)
        XCTAssertTrue(transform.hasPrefix("xcrun docc process-archive transform-for-static-hosting"), transform)
        XCTAssertTrue(transform.contains("--output-path \(result.folder.path)/site/reference"), transform)
        XCTAssertTrue(transform.contains("--hosting-base-path reference"), transform)
    }

    func test_script_sendsTheReferencesAddressToItsLandingPage() throws {
        let result = try runScript(["site", "derived"])

        XCTAssertEqual(result.status, 0, result.errors)
        let index = try String(contentsOf: result.folder.appendingPathComponent("site/reference/index.html"), encoding: .utf8)
        XCTAssertTrue(index.contains(#"<meta http-equiv="refresh" content="0; url=documentation/">"#), index)
        XCTAssertTrue(index.contains(#"<a href="documentation/">"#), index)
    }

    func test_script_putsTheWebsiteAndItsPicturesAtTheRoot() throws {
        let result = try runScript(["site", "derived"])

        XCTAssertEqual(result.status, 0, result.errors)
        for page in [
            "index.html", "download.html", "privacy.html", "404.html", "assets/site.css", "images/popover-light.png", "images/link-preview.png",
        ] {
            XCTAssertTrue(FileManager.default.fileExists(atPath: "\(result.folder.path)/site/\(page)"), page)
        }
    }

    func test_script_leavesNoBrokenLinkOnTheWebsite() throws {
        let result = try runScript(["site", "derived"])

        XCTAssertEqual(result.status, 0, result.errors)
        let site = result.folder.appendingPathComponent("site")
        let pages = try FileManager.default.contentsOfDirectory(atPath: site.path).filter { $0.hasSuffix(".html") }
        XCTAssertFalse(pages.isEmpty)
        for page in pages {
            let html = try String(contentsOf: site.appendingPathComponent(page), encoding: .utf8)
            let links = html.matches(of: /(?:href|src|srcset)="([^"#]+)/).map { String($0.1) }
            for link in links where !link.contains(":") {
                XCTAssertTrue(FileManager.default.fileExists(atPath: site.appendingPathComponent(link).path), "\(page) links to \(link)")
            }
        }
    }

    func test_script_writesNoSiteWhenTheBuildFails() throws {
        let result = try runScript(["site", "derived"], buildStatus: 65)

        XCTAssertNotEqual(result.status, 0)
        XCTAssertEqual(result.calls.filter { $0.hasPrefix("xcrun") }, [])
        XCTAssertFalse(FileManager.default.fileExists(atPath: "\(result.folder.path)/site"))
    }

    func test_script_refusesASiteFolderThatExists_ratherThanReplaceIt() throws {
        let result = try runScript(["site", "derived"], siteExists: true)

        XCTAssertNotEqual(result.status, 0)
        XCTAssertTrue(result.errors.contains("already exists"), result.errors)
        XCTAssertEqual(result.calls, [])
    }

    // MARK: - Helpers

    /// Runs the script in a temporary folder, the given paths inside it, with an `xcodebuild` and an `xcrun` that record
    /// their arguments, one call a line. The build makes empty archives; `docc` makes the folders it's asked for, and, like
    /// the real one, fails when the static site's parent folder is missing.
    private func runScript(
        _ arguments: [String], buildStatus: Int32 = 0, siteExists: Bool = false
    ) throws -> (status: Int32, errors: String, calls: [String], folder: URL) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("site-\(UUID().uuidString)")
        let tools = folder.appendingPathComponent("tools")
        try FileManager.default.createDirectory(at: tools, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        if siteExists { try FileManager.default.createDirectory(at: folder.appendingPathComponent("site"), withIntermediateDirectories: true) }
        let calls = folder.appendingPathComponent("calls")
        try writeTool(
            "xcodebuild", in: tools,
            """
            echo "xcodebuild $*" >> "\(calls.path)"
            while [[ $# -gt 0 ]]; do [[ "$1" == -derivedDataPath ]] && derived=$2; shift; done
            for name in BrimApp BrimCore BrimProbeCore; do mkdir -p "$derived/Build/Products/Debug/$name.doccarchive"; done
            exit \(buildStatus)
            """)
        try writeTool(
            "xcrun", in: tools,
            """
            echo "xcrun $*" >> "\(calls.path)"
            while [[ $# -gt 0 ]]; do
              case "$1" in
                -o) mkdir -p "$2" ;;
                --output-path) [[ -d "$(dirname "$2")" ]] || { echo "Error: The file doesn't exist." >&2; exit 1; }
                  mkdir -p "$2" && touch "$2/index.html" ;;
              esac
              shift
            done
            """)

        let path = "\(tools.path):\(ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin")"
        let paths = arguments.map { folder.appendingPathComponent($0).path }
        let result = try runRepositoryScript("scripts/site.sh", paths, environment: ["PATH": path])
        let recorded = (try? String(contentsOf: calls, encoding: .utf8)) ?? ""
        return (result.status, result.errors, recorded.split(separator: "\n").map(String.init), folder)
    }

    private func writeTool(_ name: String, in folder: URL, _ body: String) throws {
        let tool = folder.appendingPathComponent(name)
        try "#!/bin/bash\n\(body)\n".write(to: tool, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool.path)
    }
}
