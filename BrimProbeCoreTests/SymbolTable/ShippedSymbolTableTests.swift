import BrimProbeCore
import XCTest

final class ShippedSymbolTableTests: XCTestCase {
    func test_shippedTable_fitsTheTrampolines() throws {
        let table = try shippedTable()

        XCTAssertFalse(table.runtimes.isEmpty)
        for runtime in table.runtimes {
            XCTAssertFalse(runtime.hooked.isEmpty, "\(runtime.runtime) rebinds nothing")
            XCTAssertLessThanOrEqual(runtime.hooked.count, 8, "\(runtime.runtime) needs more trampolines than there are")
            XCTAssertEqual(Set(runtime.symbols.map(\.mangled)).count, runtime.symbols.count, "Duplicate symbols in \(runtime.runtime)")
            for symbol in runtime.symbols {
                XCTAssertTrue(symbol.mangled.hasPrefix("$s16FoundationModels20LanguageModelSessionC"), symbol.name)
                XCTAssertTrue(symbol.mangled.hasSuffix("fC"), "\(symbol.name) isn't an allocating initialiser")
                XCTAssertFalse(symbol.generic && symbol.hook, "\(symbol.name) is generic and hooked")
            }
        }
    }

    func test_shippedTable_hooksTheFourNonGenericInitialisersOnEveryRuntime() throws {
        for runtime in try shippedTable().runtimes {
            XCTAssertEqual(
                runtime.hooked.map(\.name),
                [
                    "init(model:SystemLanguageModel,tools:,instructions:String?)",
                    "init(model:SystemLanguageModel,tools:,instructions:Instructions?)",
                    "init(model:SystemLanguageModel,tools:,instructions:()throws)",
                    "init(model:SystemLanguageModel,tools:,transcript:)",
                ], runtime.runtime)
            XCTAssertEqual(
                runtime.hooked.first?.mangled,
                "$s16FoundationModels20LanguageModelSessionC5model5tools12instructionsAcA06SystemcD0C_SayAA4Tool_pGSSSgtcfC")
            XCTAssertEqual(
                runtime.hooked.filter(\.canThrow).map(\.name), ["init(model:SystemLanguageModel,tools:,instructions:()throws)"], runtime.runtime)
        }
    }

    func test_shippedTable_coversTheTestedRuntimes() throws {
        let table = try shippedTable()

        XCTAssertEqual(table.select(runtime: "26.5")?.isExact, true)
        XCTAssertEqual(table.select(runtime: "27.0")?.isExact, true)
        XCTAssertEqual(table.select(runtime: "27.1")?.runtime.runtime, "27.0")
        XCTAssertEqual(table.select(runtime: "27.1")?.isExact, false)
    }

    // MARK: - Helpers

    private func shippedTable() throws -> ProbeSymbolTable {
        try ProbeSymbolTable(json: Data(contentsOf: RepositoryFiles.url("BrimProbe/SymbolTable.json")))
    }
}
