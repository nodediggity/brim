import BrimCore
import XCTest

final class RuntimeNoteTests: XCTestCase {
    func test_notes_noneForAnIOSRuntimeMatchingTheHost() {
        XCTAssertEqual(RuntimeNote.notes(for: runtime("iOS-27-1"), hostMajor: 27), [])
    }

    func test_notes_hostMismatchWhenTheMajorVersionsDiffer() {
        XCTAssertEqual(RuntimeNote.notes(for: runtime("iOS-27-1"), hostMajor: 26), [.hostMismatch(hostMajor: 26, runtimeMajor: 27)])
        XCTAssertEqual(RuntimeNote.notes(for: runtime("iOS-28-0"), hostMajor: 27), [.hostMismatch(hostMajor: 27, runtimeMajor: 28)])
    }

    func test_notes_noTokenCountsBeforeIOS27() {
        XCTAssertEqual(RuntimeNote.notes(for: runtime("iOS-26-5"), hostMajor: 26), [.noTokenCountsInLog])
    }

    func test_notes_theMismatchComesFirstWhenBothApply() {
        XCTAssertEqual(
            RuntimeNote.notes(for: runtime("iOS-26-5"), hostMajor: 27),
            [.hostMismatch(hostMajor: 27, runtimeMajor: 26), .noTokenCountsInLog])
    }

    func test_notes_noneForOtherPlatformsOrAnUnreadVersion() {
        XCTAssertEqual(RuntimeNote.notes(for: runtime("watchOS-12-0"), hostMajor: 26), [])
        XCTAssertEqual(RuntimeNote.notes(for: runtime("xrOS-3-0-1"), hostMajor: 27), [])
        XCTAssertEqual(RuntimeNote.notes(for: runtime("iOS-beta"), hostMajor: 27), [])
        XCTAssertEqual(RuntimeNote.notes(for: runtime("iOS-99999999999999999999-1"), hostMajor: 27), [])
        XCTAssertEqual(RuntimeNote.notes(for: SimulatorRuntime(identifier: "weird"), hostMajor: 27), [])
    }

    // MARK: - Helpers

    private func runtime(_ suffix: String) -> SimulatorRuntime {
        SimulatorRuntime(identifier: "com.apple.CoreSimulator.SimRuntime.\(suffix)")
    }
}
