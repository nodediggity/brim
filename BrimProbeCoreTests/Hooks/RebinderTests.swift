import BrimProbeHooks
import Darwin
import MachO
import XCTest

final class RebinderTests: XCTestCase {
    func test_prepare_takesASymbolTheRuntimeExportsIntoAFreeSlot() {
        var sut = brim_probe_rebinder()

        XCTAssertEqual(brim_probe_prepare(&sut, "getpgrp", 0, 1), 0)
        XCTAssertEqual(brim_probe_prepare(&sut, "getppid", 7, 2), 0)
    }

    func test_prepare_refusesASlotOutOfRange() {
        var sut = brim_probe_rebinder()

        XCTAssertEqual(brim_probe_prepare(&sut, "getpgrp", -1, 1), -1)
        XCTAssertEqual(brim_probe_prepare(&sut, "getpgrp", Int(BRIM_PROBE_SLOTS), 1), -1)
    }

    func test_prepare_refusesASlotAlreadyTaken() {
        var sut = brim_probe_rebinder()
        _ = brim_probe_prepare(&sut, "getpgrp", 0, 1)

        XCTAssertEqual(brim_probe_prepare(&sut, "getppid", 0, 2), -1)
    }

    func test_prepare_refusesASymbolNotFoundAndLeavesItsSlotFree() {
        var sut = brim_probe_rebinder()

        XCTAssertEqual(brim_probe_prepare(&sut, "brim_no_such_symbol", 0, 1), -1)
        XCTAssertEqual(brim_probe_prepare(&sut, nil, 0, 1), -1)
        XCTAssertEqual(brim_probe_prepare(&sut, "getpgrp", 0, 1), 0)
    }

    func test_isAppImage_takesImagesUnderTheBundle() {
        XCTAssertEqual(brim_probe_is_app_image("/apps/Notes.app/Notes", "/apps/Notes.app", nil), 1)
        XCTAssertEqual(brim_probe_is_app_image("/apps/Notes.app/Notes.debug.dylib", "/apps/Notes.app", nil), 1)
        XCTAssertEqual(brim_probe_is_app_image("/apps/Notes.app/Frameworks/Kit.framework/Kit", "/apps/Notes.app", "/brim/libBrimProbe.dylib"), 1)
    }

    func test_isAppImage_refusesEverythingElse() {
        XCTAssertEqual(brim_probe_is_app_image("/apps/Notes.app2/Notes", "/apps/Notes.app", nil), 0, "A sibling")
        XCTAssertEqual(brim_probe_is_app_image("/apps/Notes.app", "/apps/Notes.app", nil), 0, "The bundle itself")
        XCTAssertEqual(brim_probe_is_app_image("/usr/lib/libSystem.B.dylib", "/apps/Notes.app", nil), 0, "A system image")
        XCTAssertEqual(brim_probe_is_app_image("/apps/Notes.app/libBrimProbe.dylib", "/apps/Notes.app", "/apps/Notes.app/libBrimProbe.dylib"), 0, "The probe")
        XCTAssertEqual(brim_probe_is_app_image(nil, "/apps/Notes.app", nil), 0, "No path")
    }

    func test_patchImage_redirectsTheImagesImportsOfEachTarget() throws {
        let (real, image) = (Imports(), try testImage())
        var sut = brim_probe_rebinder()
        _ = brim_probe_prepare(&sut, "getpgrp", 0, address(of: fakeProcessGroup))
        _ = brim_probe_prepare(&sut, "getppid", 1, address(of: fakeParent))
        defer { restore(image) }

        brim_probe_patch_image(&sut, image.header, image.slide)

        XCTAssertEqual(Imports(), Imports(processGroup: 4242, parent: 4343, process: real.process))
        XCTAssertGreaterThan(brim_probe_patched(&sut, 0), 0)
        XCTAssertGreaterThan(brim_probe_patched(&sut, 1), 0)
        XCTAssertEqual(brim_probe_patched(&sut, 2), 0)
    }

    func test_patchImage_leavesTheImagesConstantDataReadOnly() throws {
        let image = try testImage()
        var sut = brim_probe_rebinder()
        _ = brim_probe_prepare(&sut, "getpgrp", 0, address(of: fakeProcessGroup))
        defer { restore(image) }

        brim_probe_patch_image(&sut, image.header, image.slide)

        XCTAssertEqual(Imports().processGroup, 4242)
        XCTAssertFalse(try isWritable(section: "__got", in: "__DATA_CONST", of: image))
    }

    func test_patched_ofASlotOutOfRangeIsNone() {
        var sut = brim_probe_rebinder()

        XCTAssertEqual(brim_probe_patched(&sut, -1), 0)
        XCTAssertEqual(brim_probe_patched(&sut, Int(BRIM_PROBE_SLOTS)), 0)
    }

    // MARK: - Helpers

    /// What this test bundle's imports of three system functions give.
    private struct Imports: Equatable {
        var processGroup = getpgrp()
        var parent = getppid()
        var process = getpid()
    }

    private struct Image {
        var header: UnsafePointer<mach_header_64>
        var slide: Int
    }

    private let fakeProcessGroup: @convention(c) () -> pid_t = { 4242 }
    private let fakeParent: @convention(c) () -> pid_t = { 4343 }

    private func address(of function: @convention(c) () -> pid_t) -> UInt {
        unsafeBitCast(function, to: UInt.self)
    }

    private func testImage() throws -> Image {
        let header = UnsafeRawPointer(#dsohandle)
        let index = try XCTUnwrap((0..<_dyld_image_count()).first { UnsafeRawPointer(_dyld_get_image_header($0)) == header })
        return Image(header: header.assumingMemoryBound(to: mach_header_64.self), slide: _dyld_get_image_vmaddr_slide(index))
    }

    /// Points the fakes back at the real functions.
    private func restore(_ image: Image) {
        var undo = brim_probe_rebinder()
        undo.targets.0 = address(of: fakeProcessGroup)
        undo.replacements.0 = UInt(bitPattern: dlsym(UnsafeMutableRawPointer(bitPattern: -2), "getpgrp"))
        undo.targets.1 = address(of: fakeParent)
        undo.replacements.1 = UInt(bitPattern: dlsym(UnsafeMutableRawPointer(bitPattern: -2), "getppid"))
        brim_probe_patch_image(&undo, image.header, image.slide)
    }

    private func isWritable(section: String, in segment: String, of image: Image) throws -> Bool {
        var size: UInt = 0
        let data = try XCTUnwrap(getsectiondata(image.header, segment, section, &size))
        var address = mach_vm_address_t(UInt(bitPattern: data))
        var regionSize: mach_vm_size_t = 0
        var info = vm_region_basic_info_data_64_t()
        var count = mach_msg_type_number_t(MemoryLayout<vm_region_basic_info_data_64_t>.size / MemoryLayout<integer_t>.size)
        var object: mach_port_t = 0
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                mach_vm_region(mach_task_self_, &address, &regionSize, VM_REGION_BASIC_INFO_64, $0, &count, &object)
            }
        }
        XCTAssertEqual(result, KERN_SUCCESS)
        return info.protection & VM_PROT_WRITE != 0
    }
}

final class HookTests: XCTestCase {
    func test_hook_preparesASymbolToRouteThroughItsSlotsTrampoline() {
        var sut = brim_probe_rebinder()
        let slot = Int(BRIM_PROBE_SLOTS) - 1

        XCTAssertEqual(brim_probe_hook(&sut, "getpgrp", slot, 0), 0)

        let target = UInt(bitPattern: dlsym(UnsafeMutableRawPointer(bitPattern: -2), "getpgrp"))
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
