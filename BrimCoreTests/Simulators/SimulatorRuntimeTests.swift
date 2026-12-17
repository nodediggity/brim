import BrimCore
import XCTest

final class SimulatorRuntimeTests: XCTestCase {
    func test_init_readsThePlatformAndVersionFromTheIdentifier() {
        let cases = [
            ("com.apple.CoreSimulator.SimRuntime.iOS-27-1", "iOS", "27.1"),
            ("com.apple.CoreSimulator.SimRuntime.iOS-26-4", "iOS", "26.4"),
            ("com.apple.CoreSimulator.SimRuntime.watchOS-12-0", "watchOS", "12.0"),
            ("com.apple.CoreSimulator.SimRuntime.xrOS-3-0-1", "xrOS", "3.0.1"),
        ]

        for (identifier, platform, version) in cases {
            let runtime = SimulatorRuntime(identifier: identifier)

            XCTAssertEqual(runtime.identifier, identifier)
            XCTAssertEqual(runtime.platform, platform, identifier)
            XCTAssertEqual(runtime.version, version, identifier)
            XCTAssertEqual(runtime.description, "\(platform) \(version)", identifier)
        }
    }

    func test_init_leavesAnIdentifierOutOfTheExpectedFormUnparsed() {
        let identifiers = [
            "weird",
            "",
            "com.apple.CoreSimulator.SimRuntime.iOS",
            "com.apple.CoreSimulator.SimRuntime.iOS-beta",
            "com.apple.CoreSimulator.SimRuntime.iOS-27-beta",
            "com.apple.CoreSimulator.SimRuntime.iOS-27-",
            "com.apple.CoreSimulator.SimRuntime.iOS--27",
            "com.apple.CoreSimulator.SimRuntime.iOS-٢٧",
            "com.apple.CoreSimulator.SimRuntime.-27-1",
            "com.example.SimRuntime.iOS-27-1",
        ]

        for identifier in identifiers {
            let runtime = SimulatorRuntime(identifier: identifier)

            XCTAssertNil(runtime.platform, identifier)
            XCTAssertNil(runtime.version, identifier)
            XCTAssertNil(runtime.majorVersion, identifier)
            XCTAssertEqual(runtime.description, identifier)
        }
    }

    func test_majorVersion_isTheVersionsFirstComponent() {
        XCTAssertEqual(SimulatorRuntime(identifier: "com.apple.CoreSimulator.SimRuntime.iOS-27-1").majorVersion, 27)
        XCTAssertEqual(SimulatorRuntime(identifier: "com.apple.CoreSimulator.SimRuntime.iOS-26").majorVersion, 26)
        XCTAssertEqual(SimulatorRuntime(identifier: "com.apple.CoreSimulator.SimRuntime.xrOS-3-0-1").majorVersion, 3)
    }

    func test_majorVersion_isAbsentWhenTooLargeForAnInteger() {
        let runtime = SimulatorRuntime(identifier: "com.apple.CoreSimulator.SimRuntime.iOS-99999999999999999999-1")

        XCTAssertEqual(runtime.version, "99999999999999999999.1")
        XCTAssertNil(runtime.majorVersion)
    }
}
