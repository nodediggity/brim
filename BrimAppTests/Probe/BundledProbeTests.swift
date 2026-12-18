import Foundation
import MachO
import XCTest

final class BundledProbeTests: XCTestCase {
    func test_probe_isAnARM64LibraryForTheIOSSimulatorIOS26AtTheOldest() throws {
        let image = try loadProbe()

        XCTAssertEqual(image.magic, MH_MAGIC_64)
        XCTAssertEqual(image.cpuType, CPU_TYPE_ARM64)
        XCTAssertEqual(image.fileType, UInt32(MH_DYLIB))
        XCTAssertEqual(image.platform, UInt32(PLATFORM_IOSSIMULATOR))
        XCTAssertEqual(image.minimumOS, "26.0")
    }

    func test_probe_startsAsItIsLoaded() throws {
        XCTAssertEqual(try loadProbe().initialisers, ["_brim_probe_entry"])
    }

    func test_probe_loadsOnlySystemLibrariesSoAnAppGetsOneSelfContainedFile() throws {
        let loaded = try loadProbe().loadedLibraries

        XCTAssertFalse(loaded.isEmpty)
        XCTAssertTrue(loaded.allSatisfy { $0.hasPrefix("/usr/lib/") || $0.hasPrefix("/System/") }, "Loads \(loaded)")
    }

    func test_probe_carriesItsHooksAndItsStartUp() throws {
        let symbols = try loadProbe().definedSymbols
        let probe = try Data(contentsOf: XCTUnwrap(probeURL()))

        XCTAssertTrue(symbols.contains("_brim_probe_trampoline_0"))
        XCTAssertTrue(symbols.contains("_brim_probe_install"))
        XCTAssertNotNil(probe.range(of: Data("symbol not found: ".utf8)))
    }

    func test_probe_carriesTheShippedSymbolTableAsItIs() throws {
        let table = try Data(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()  // Probe
                .deletingLastPathComponent()  // BrimAppTests
                .deletingLastPathComponent()
                .appendingPathComponent("BrimProbe/SymbolTable.json"))
        let probe = try Data(contentsOf: XCTUnwrap(probeURL()))

        XCTAssertNotNil(probe.range(of: table.last == 0x0A ? table.dropLast() : table))
    }

    // MARK: - Helpers

    private func probeURL() -> URL? {
        Bundle.main.url(forResource: "libBrimProbe", withExtension: "dylib", subdirectory: "Probe")
    }

    private func loadProbe() throws -> MachOImage {
        try MachOImage(Data(contentsOf: XCTUnwrap(probeURL())))
    }
}
