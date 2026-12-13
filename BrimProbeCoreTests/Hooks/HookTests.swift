import BrimProbeHooks
import Darwin
import XCTest

final class HookTests: XCTestCase {
    func test_hook_preparesASymbolToRouteThroughItsSlotsTrampoline() {
        var sut = brim_probe_rebinder()
        let slot = Int(BRIM_PROBE_SLOTS) - 1

        XCTAssertEqual(brim_probe_hook(&sut, "getpgrp", slot, 0), 0)

        let target = UInt(bitPattern: defaultSymbol("getpgrp"))
        XCTAssertEqual(entry(slot, of: sut.targets), target)
        XCTAssertEqual(entry(slot, of: sut.replacements), brim_probe_route(slot, target, 0))
    }

    func test_hook_refusesATakenSlotAndKeepsItsOriginal() {
        var sut = brim_probe_rebinder()
        let slot = Int(BRIM_PROBE_SLOTS) - 2
        _ = brim_probe_hook(&sut, "getpgrp", slot, 0)

        XCTAssertEqual(brim_probe_hook(&sut, "getppid", slot, 0), -1)

        XCTAssertEqual(unsafeBitCast(entry(slot, of: sut.replacements), to: (@convention(c) () -> pid_t).self)(), getpgrp())
    }

    func test_hook_refusesASymbolNotFoundAsSuchBeforeRoutingIt() {
        var routed = brim_probe_rebinder()
        let slot = Int(BRIM_PROBE_SLOTS) - 3
        _ = brim_probe_hook(&routed, "getpgrp", slot, 0)
        var sut = brim_probe_rebinder()

        XCTAssertEqual(brim_probe_hook(&sut, "brim_no_such_symbol", slot, 0), -2)

        XCTAssertEqual(unsafeBitCast(entry(slot, of: routed.replacements), to: (@convention(c) () -> pid_t).self)(), getpgrp())
    }

    func test_install_happensOncePerProcess() {
        _ = brim_probe_install("/nonexistent/Brim Tests.app")

        XCTAssertEqual(brim_probe_install("/nonexistent/Brim Tests.app"), -1)
    }

    func test_hook_refusesTheProcessesRebinderOnceInstalled() {
        _ = brim_probe_install("/nonexistent/Brim Tests.app")

        XCTAssertEqual(brim_probe_hook(brim_probe_process_rebinder(), "getpgrp", 0, 0), -1)
    }

    // MARK: - Helpers

    private func entry<Entries>(_ slot: Int, of entries: Entries) -> UInt {
        withUnsafeBytes(of: entries) { $0.load(fromByteOffset: slot * MemoryLayout<UInt>.stride, as: UInt.self) }
    }
}
