import BrimProbeCore
import XCTest

final class ProbeSymbolTableTests: XCTestCase {
    func test_init_decodesEachRuntimeAndItsSymbols() throws {
        let sut = try ProbeSymbolTable(
            json: Data(
                """
                {
                  "schema": 2,
                  "note": "Ignored.",
                  "runtimes": [{
                    "runtime": "27.0", "build": "24A5279h", "source": "runtime binary exports",
                    "symbols": [
                      {"name": "a", "mangled": "$sA", "demangled": "A()", "since": "26.0", "generic": false, "throws": true, "hook": true},
                      {"name": "b", "mangled": "$sB", "generic": true, "throws": false, "hook": false}
                    ]
                  }]
                }
                """.utf8))

        XCTAssertEqual(sut.schema, 2)
        XCTAssertEqual(sut.runtimes.count, 1)
        let runtime = try XCTUnwrap(sut.runtimes.first)
        XCTAssertEqual(runtime.runtime, "27.0")
        XCTAssertEqual(runtime.build, "24A5279h")
        XCTAssertEqual(runtime.source, "runtime binary exports")
        XCTAssertEqual(
            runtime.symbols,
            [
                .init(name: "a", mangled: "$sA", demangled: "A()", since: "26.0", generic: false, canThrow: true, hook: true),
                .init(name: "b", mangled: "$sB", demangled: nil, since: nil, generic: true, canThrow: false, hook: false),
            ])
    }

    func test_hooked_isTheSymbolsToRebindInTableOrder() throws {
        let sut = try ProbeSymbolTable(
            json: Data(
                """
                {"schema": 2, "runtimes": [{"runtime": "27.0", "symbols": [
                  {"name": "c", "mangled": "$sC", "generic": false, "throws": false, "hook": true},
                  {"name": "b", "mangled": "$sB", "generic": true, "throws": false, "hook": false},
                  {"name": "a", "mangled": "$sA", "generic": false, "throws": false, "hook": true}
                ]}]}
                """.utf8))

        XCTAssertEqual(sut.runtimes.first?.hooked.map(\.name), ["c", "a"])
    }

    func test_init_refusesAnotherSchemaBeforeReadingItsLayout() {
        XCTAssertThrowsError(try ProbeSymbolTable(json: Data(#"{"schema": 1, "runtimes": {"iOS 26.5": {"symbols": []}}}"#.utf8))) { error in
            XCTAssertEqual((error as? ProbeSymbolTable.UnsupportedSchema)?.schema, 1)
            XCTAssertEqual("\(error)", "symbol table schema 1 (this build reads 2)")
        }
    }

    func test_init_refusesANewerSchemaEvenInThisLayout() {
        XCTAssertThrowsError(try ProbeSymbolTable(json: Data(#"{"schema": 3, "runtimes": []}"#.utf8))) { error in
            XCTAssertEqual((error as? ProbeSymbolTable.UnsupportedSchema)?.schema, 3)
        }
    }

    func test_select_takesTheEntryForExactlyTheVersion() throws {
        let sut = try makeTable(["27.0", "26.5", "26.2"])

        XCTAssertEqual(selected(sut, "26.5"), "26.5 exact")
    }

    func test_select_takesAWholeVersionAsItsPointZero() throws {
        XCTAssertEqual(selected(try makeTable(["27.0", "26.5"]), "27"), "27.0 exact")
        XCTAssertEqual(selected(try makeTable(["27", "26.5"]), "27.0"), "27 exact")
    }

    func test_select_otherwiseTakesTheNewestOlderEntry() throws {
        let sut = try makeTable(["26.2", "27.0", "26.5"])

        XCTAssertEqual(selected(sut, "26.6"), "26.5")
        XCTAssertEqual(selected(sut, "28.0"), "27.0")
    }

    func test_select_comparesVersionsAsNumbers() throws {
        let sut = try makeTable(["26.9", "26.5", "26.10"])

        XCTAssertEqual(selected(sut, "26.11"), "26.10")
        XCTAssertEqual(selected(sut, "26.9.1"), "26.9")
    }

    func test_select_forAVersionOlderThanEveryEntryTakesTheOldest() throws {
        XCTAssertEqual(selected(try makeTable(["27.0", "26.2", "26.5"]), "26.0"), "26.2")
    }

    func test_select_ignoresABuildAfterTheVersion() throws {
        let sut = try makeTable(["27.0", "26.5"])

        XCTAssertEqual(selected(sut, "27.0 (24A94232)"), "27.0 exact")
        XCTAssertEqual(selected(sut, "27.1 (24A94232)"), "27.0")
    }

    func test_select_fromAnEmptyTableIsNothing() throws {
        XCTAssertNil(try makeTable([]).select(runtime: "27.0"))
    }

    // MARK: - Helpers

    private func makeTable(_ versions: [String]) throws -> ProbeSymbolTable {
        let runtimes = versions.map { #"{"runtime": "\#($0)", "symbols": []}"# }.joined(separator: ", ")
        return try ProbeSymbolTable(json: Data(#"{"schema": 2, "runtimes": [\#(runtimes)]}"#.utf8))
    }

    /// The selected entry's version, marked when it's for exactly the version asked for.
    private func selected(_ table: ProbeSymbolTable, _ version: String) -> String? {
        table.select(runtime: version).map { $0.runtime.runtime + ($0.isExact ? " exact" : "") }
    }
}
