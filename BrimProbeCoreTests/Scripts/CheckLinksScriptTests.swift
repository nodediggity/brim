import XCTest

final class CheckLinksScriptTests: XCTestCase {
    func test_script_passesTheRepositorysDocs() throws {
        let result = try runRepositoryScript("scripts/check-links.sh", [])

        XCTAssertEqual(result.status, 0, result.errors)
    }

    func test_script_passesLinksToFilesFoldersAndHeadings() throws {
        let folder = try makeDocs([
            "README.md": """
            # Brim
            See [usage](docs/usage.md), [its Settings](docs/usage.md#settings-and-sources), [the docs](docs/),
            [below](#try-it) and ![a picture](docs/images/glyph.png "The glyph").
            ## Try it!
            """,
            "docs/usage.md": "# Usage\n## Settings and sources\n[Back](../README.md#brim)",
            "docs/images/glyph.png": "",
        ])

        let result = try runRepositoryScript("scripts/check-links.sh", [folder.path])

        XCTAssertEqual(result.status, 0, result.errors)
    }

    func test_script_failsABrokenLink_namingTheFileAndLine() throws {
        let folder = try makeDocs(["README.md": "# Brim\n\nSee [usage](docs/usage.md)."])

        let result = try runRepositoryScript("scripts/check-links.sh", [folder.path])

        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.errors.contains("README.md:3: docs/usage.md doesn't exist"), result.errors)
    }

    func test_script_failsAMissingAnchor_inTheSameFileOrAnother() throws {
        let folder = try makeDocs([
            "README.md": "# Brim\n[Gone](#install)\n[Gone too](docs/usage.md#settings)",
            "docs/usage.md": "# Usage",
        ])

        let result = try runRepositoryScript("scripts/check-links.sh", [folder.path])

        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.errors.contains("README.md:2: #install isn't a heading in README.md"), result.errors)
        XCTAssertTrue(result.errors.contains("README.md:3: #settings isn't a heading in docs/usage.md"), result.errors)
    }

    func test_script_ignoresWebLinksAndCode() throws {
        let folder = try makeDocs([
            "README.md": """
            # Brim
            [GitHub](https://github.com) [mail](mailto:a@b.c) `[not](a-link.md)`
            ```
            [not](a-link-either.md)
            ```
            """
        ])

        let result = try runRepositoryScript("scripts/check-links.sh", [folder.path])

        XCTAssertEqual(result.status, 0, result.errors)
    }

    // MARK: - Helpers

    private func makeDocs(_ files: [String: String]) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("CheckLinksScriptTests-\(UUID())")
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        for (path, text) in files {
            let url = folder.appendingPathComponent(path)
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: url, atomically: true, encoding: .utf8)
        }
        return folder
    }
}
