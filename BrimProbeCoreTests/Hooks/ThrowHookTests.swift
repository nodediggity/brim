import BrimProbeHooks
import Darwin
import Synchronization
import XCTest

final class ThrowHookTests: XCTestCase {
    override func setUp() {
        super.setUp()
        _ = fixture
        brim_probe_set_throw_callback { error in calls.withLock { $0.append(.callback(UInt(bitPattern: error))) } }
        calls.withLock { $0 = [] }
    }

    override func tearDown() {
        brim_probe_set_throw_callback(nil)
        super.tearDown()
    }

    func test_install_refusesAMissingHook() {
        XCTAssertEqual(fixture.missing, -1)
    }

    func test_install_replacesTheHandler() {
        XCTAssertEqual(fixture.installed, 0)
        XCTAssertNotEqual(fixture.hook.pointee, unsafeBitCast(previousHandler, to: UnsafeRawPointer.self))
    }

    func test_handler_callsThePreviousHandlerFirstThenTheCallback() {
        throwError(0xE0)

        XCTAssertEqual(calls.withLock { $0 }, [.previous(0xE0), .callback(0xE0)])
    }

    func test_handler_withoutAnErrorOnlyChains() {
        throwError(0)

        XCTAssertEqual(calls.withLock { $0 }, [.previous(0)])
    }

    func test_handler_withoutACallbackOnlyChains() {
        brim_probe_set_throw_callback(nil)

        throwError(0xE0)

        XCTAssertEqual(calls.withLock { $0 }, [.previous(0xE0)])
    }

    func test_install_happensOncePerProcess() {
        let handler = fixture.hook.pointee

        XCTAssertEqual(brim_probe_install_throw_hook(fixture.hook), -1)
        XCTAssertEqual(fixture.hook.pointee, handler)
    }

    func test_swiftThrowHook_isTheRuntimes() {
        XCTAssertEqual(brim_probe_swift_throw_hook(), dlsym(UnsafeMutableRawPointer(bitPattern: -2), "_swift_willThrow"))
        XCTAssertNotNil(brim_probe_swift_throw_hook())
    }

    // MARK: - Helpers

    /// Calls what a throw would: the handler now in the hook.
    private func throwError(_ error: UInt) {
        let handler = unsafeBitCast(fixture.hook.pointee, to: (@convention(c) (UnsafeMutableRawPointer?) -> Void).self)
        handler(UnsafeMutableRawPointer(bitPattern: error))
    }
}

private enum Call: Equatable {
    case previous(UInt)
    case callback(UInt)
}

private let calls = Mutex<[Call]>([])

private let previousHandler: @convention(c) (UnsafeMutableRawPointer?) -> Void = { error in
    calls.withLock { $0.append(.previous(UInt(bitPattern: error))) }
}

/// A stand-in for the runtime's hook, holding a handler before the error hook goes in. Installed once,
/// since the error hook can be.
private let fixture = Fixture()

private struct Fixture: @unchecked Sendable {
    let hook: UnsafeMutablePointer<UnsafeRawPointer?>
    let missing: Int32
    let installed: Int32

    init() {
        hook = .allocate(capacity: 1)
        hook.initialize(to: unsafeBitCast(previousHandler, to: UnsafeRawPointer.self))
        missing = brim_probe_install_throw_hook(nil)
        installed = brim_probe_install_throw_hook(hook)
    }
}
