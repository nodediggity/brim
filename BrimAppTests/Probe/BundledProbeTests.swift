import Foundation
import MachO
import Testing

struct BundledProbeTests {
    @Test("Brim carries the probe in its resources, under Probe")
    func bundled() throws {
        #expect(probeURL() != nil)
    }

    @Test("The probe is an arm64 library for the iOS Simulator, iOS 26.0 at the oldest")
    func builtForTheSimulator() throws {
        let image = try loadProbe()

        #expect(image.magic == MH_MAGIC_64)
        #expect(image.cpuType == CPU_TYPE_ARM64)
        #expect(image.fileType == UInt32(MH_DYLIB))
        #expect(image.platform == UInt32(PLATFORM_IOSSIMULATOR))
        #expect(image.minimumOS == "26.0")
    }

    @Test("The probe starts as it is loaded")
    func startsAsLoaded() throws {
        #expect(try loadProbe().initialisers == ["_brim_probe_entry"])
    }

    @Test("The probe loads only system libraries, so an app gets one self-contained file")
    func selfContained() throws {
        let loaded = try loadProbe().loadedLibraries

        #expect(!loaded.isEmpty)
        #expect(loaded.allSatisfy { $0.hasPrefix("/usr/lib/") || $0.hasPrefix("/System/") }, "Loads \(loaded)")
    }

    @Test("The probe carries the shipped symbol table as it is")
    func embedsTheSymbolTable() throws {
        let table = try Data(contentsOf: URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Probe
            .deletingLastPathComponent() // BrimAppTests
            .deletingLastPathComponent()
            .appendingPathComponent("BrimProbe/SymbolTable.json"))
        let probe = try Data(contentsOf: #require(probeURL()))

        #expect(probe.range(of: table.last == 0x0A ? table.dropLast() : table) != nil)
    }

    // MARK: - Helpers

    private func probeURL() -> URL? {
        Bundle.main.url(forResource: "libBrimProbe", withExtension: "dylib", subdirectory: "Probe")
    }

    private func loadProbe() throws -> MachOImage {
        try MachOImage(Data(contentsOf: #require(probeURL())))
    }
}
