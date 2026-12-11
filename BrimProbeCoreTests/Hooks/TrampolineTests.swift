import BrimProbeHooks
import Darwin
import Synchronization
import XCTest

final class TrampolineTests: XCTestCase {
    override func setUp() {
        super.setUp()
        brim_probe_set_create_callback { object, slot in
            created.withLock { $0.append(Created(object: UInt(bitPattern: object), slot: slot)) }
        }
        created.withLock { $0 = [] }
        harness.seen.pointee = Registers()
        harness.result.pointee = 0
        harness.error.pointee = 0
    }

    override func tearDown() {
        brim_probe_set_create_callback(nil)
        super.tearDown()
    }

    func test_trampoline_callsTheOriginalWithItsRegistersUntouched() throws {
        let trampoline = try route(slot: 0)
        let registers = Registers(arguments: (0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16, 0x17), indirectResult: 0x18, swiftSelf: 0x20, swiftError: 0x21)

        _ = call(trampoline, with: registers)

        XCTAssertEqual(harness.seen.pointee, registers)
    }

    func test_trampoline_returnsWhatTheOriginalReturned() throws {
        let trampoline = try route(slot: 0)
        harness.result.pointee = 0xABC0

        XCTAssertEqual(call(trampoline).arguments.0, 0xABC0)
    }

    func test_trampoline_reportsTheResultWithItsSlot() throws {
        let trampoline = try route(slot: 3)
        harness.result.pointee = 0xABC0

        _ = call(trampoline)

        XCTAssertEqual(created.withLock { $0 }, [Created(object: 0xABC0, slot: 3)])
    }

    func test_trampoline_reportsEachSlotAsItsOwn() throws {
        for slot in 0..<Int(BRIM_PROBE_SLOTS) {
            harness.result.pointee = UInt(0x1000 + slot)
            _ = call(try route(slot: slot))
        }

        XCTAssertEqual(created.withLock { $0 }, (0..<Int(BRIM_PROBE_SLOTS)).map { Created(object: UInt(0x1000 + $0), slot: $0) })
    }

    func test_trampoline_ofAThrowingFunctionThatThrewReportsNothingAndKeepsTheError() throws {
        let trampoline = try route(slot: 2, throwing: true)
        harness.result.pointee = 0xABC0
        harness.error.pointee = 0xE0

        let returned = call(trampoline)

        XCTAssertEqual(returned.swiftError, 0xE0)
        XCTAssertEqual(created.withLock { $0 }, [])
    }

    func test_trampoline_ofAThrowingFunctionThatDidntThrowReportsTheResult() throws {
        let trampoline = try route(slot: 2, throwing: true)
        harness.result.pointee = 0xABC0

        let returned = call(trampoline)

        XCTAssertEqual(returned.swiftError, 0)
        XCTAssertEqual(created.withLock { $0 }, [Created(object: 0xABC0, slot: 2)])
    }

    func test_trampoline_ofAFunctionThatDoesntThrowIgnoresTheErrorRegister() throws {
        let trampoline = try route(slot: 1, throwing: false)
        harness.result.pointee = 0xABC0
        harness.error.pointee = 0xE0

        _ = call(trampoline)

        XCTAssertEqual(created.withLock { $0 }, [Created(object: 0xABC0, slot: 1)])
    }

    func test_trampoline_withoutACallbackStillReturnsTheResult() throws {
        brim_probe_set_create_callback(nil)
        let trampoline = try route(slot: 0)
        harness.result.pointee = 0xABC0

        XCTAssertEqual(call(trampoline).arguments.0, 0xABC0)
    }

    func test_route_ofASlotOutOfRangeIsNoTrampoline() {
        XCTAssertEqual(brim_probe_route(-1, harness.original, 0), 0)
        XCTAssertEqual(brim_probe_route(Int(BRIM_PROBE_SLOTS), harness.original, 0), 0)
    }

    func test_route_givesEachSlotItsOwnTrampoline() {
        let trampolines = (0..<Int(BRIM_PROBE_SLOTS)).map { brim_probe_route($0, harness.original, 0) }

        XCTAssertEqual(Set(trampolines).count, Int(BRIM_PROBE_SLOTS))
        XCTAssertFalse(trampolines.contains(0))
    }

    // MARK: - Helpers

    private func route(slot: Int, throwing: Bool = false) throws -> UInt {
        let trampoline = brim_probe_route(slot, harness.original, throwing ? 1 : 0)
        return try XCTUnwrap(trampoline == 0 ? nil : trampoline, "No trampoline for slot \(slot)")
    }

    private func call(_ function: UInt, with registers: Registers = Registers()) -> Registers {
        var registers = registers
        var returned = Registers()
        harness.call(function, &registers, &returned)
        return returned
    }
}

/// What the trampolines reported, in order.
private let created = Mutex<[Created]>([])

private struct Created: Equatable {
    var object: UInt
    var slot: Int
}

/// The registers a call passes or returns: x0 to x7, x8, x20 and x21.
private struct Registers: Equatable {
    var arguments: (UInt, UInt, UInt, UInt, UInt, UInt, UInt, UInt) = (0, 0, 0, 0, 0, 0, 0, 0)
    var indirectResult: UInt = 0
    var swiftSelf: UInt = 0
    var swiftError: UInt = 0

    static func == (a: Registers, b: Registers) -> Bool {
        withUnsafeBytes(of: a) { a in withUnsafeBytes(of: b) { b in a.elementsEqual(b) } }
    }
}

/// The assembly in RegisterHarness.S.
private let harness = Harness()

private struct Harness: @unchecked Sendable {
    let call: @convention(c) (UInt, UnsafeMutableRawPointer, UnsafeMutableRawPointer) -> Void
    let original: UInt
    let seen: UnsafeMutablePointer<Registers>
    let result: UnsafeMutablePointer<UInt>
    let error: UnsafeMutablePointer<UInt>

    init() {
        func symbol(_ name: String) -> UnsafeMutableRawPointer {
            guard let address = dlsym(UnsafeMutableRawPointer(bitPattern: -2), name) else { fatalError("\(name) isn't linked") }
            return address
        }
        call = unsafeBitCast(symbol("brim_test_call"), to: (@convention(c) (UInt, UnsafeMutableRawPointer, UnsafeMutableRawPointer) -> Void).self)
        original = UInt(bitPattern: symbol("brim_test_original"))
        seen = symbol("brim_test_seen").assumingMemoryBound(to: Registers.self)
        result = symbol("brim_test_result").assumingMemoryBound(to: UInt.self)
        error = symbol("brim_test_error").assumingMemoryBound(to: UInt.self)
    }
}
