import XCTest

final class EmbedSymbolTableScriptTests: XCTestCase {
    func test_script_writesTheTableAsARawSwiftString() throws {
        let (input, output) = try makePaths()
        try Data(#"{"name": "a \"quoted\" \\ name"}"#.utf8 + [0x0A]).write(to: input)

        let result = try runScript(input, output)

        XCTAssertEqual(result.status, 0, result.errors)
        XCTAssertEqual(try String(contentsOf: output, encoding: .utf8), [
            "// Generated from BrimProbe/SymbolTable.json by scripts/embed-symbol-table.sh. Do not edit.",
            #"let embeddedSymbolTable = #""""#,
            #"{"name": "a \"quoted\" \\ name"}"#,
            "\"\"\"#",
            "",
        ].joined(separator: "\n"))
    }

    func test_script_refusesATableHoldingTheRawStringDelimiter() throws {
        let (input, output) = try makePaths()
        try Data(##"{"name": "a """# ending"}"##.utf8).write(to: input)

        let result = try runScript(input, output)

        XCTAssertEqual(result.status, 1)
        XCTAssertEqual(result.errors, "error: \(input.path) contains the raw-string delimiter \"\"\"#\n")
        XCTAssertFalse(FileManager.default.fileExists(atPath: output.path))
    }

    func test_script_endsATableWithoutAFinalNewlineBeforeTheDelimiter() throws {
        let (input, output) = try makePaths()
        try Data(#"{"runtimes": []}"#.utf8).write(to: input)

        let result = try runScript(input, output)

        XCTAssertEqual(result.status, 0, result.errors)
        XCTAssertEqual(try String(contentsOf: output, encoding: .utf8).split(separator: "\n").suffix(2), [#"{"runtimes": []}"#, "\"\"\"#"])
    }

    // MARK: - Helpers

    private func makePaths() throws -> (input: URL, output: URL) {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: directory) }
        return (directory.appendingPathComponent("table.json"), directory.appendingPathComponent("out/SymbolTableData.swift"))
    }

    private func runScript(_ input: URL, _ output: URL) throws -> (status: Int32, errors: String) {
        let process = Process()
        let errors = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [RepositoryFiles.url("scripts/embed-symbol-table.sh").path, input.path, output.path]
        process.standardError = errors
        try process.run()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self))
    }
}
