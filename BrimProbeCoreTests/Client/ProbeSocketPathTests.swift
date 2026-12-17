import BrimProbeCore
import XCTest

final class ProbeSocketPathTests: XCTestCase {
    func test_path_isBrimSocketWhenSet() {
        let path = ProbeSocketPath.path(in: ["BRIM_SOCKET": "/tmp/brim-1/probe.sock", "SIMULATOR_HOST_HOME": "/Users/ada"])

        XCTAssertEqual(path, "/tmp/brim-1/probe.sock")
    }

    func test_path_isBrimsContainerUnderTheHostsHomeOtherwise() {
        let path = ProbeSocketPath.path(in: ["SIMULATOR_HOST_HOME": "/Users/ada"])

        XCTAssertEqual(path, "/Users/ada/Library/Containers/sh.brim.macos/Data/Brim/probe.sock")
    }

    func test_path_isNoneWithNeither() {
        XCTAssertNil(ProbeSocketPath.path(in: [:]))
    }

    func test_path_takesAnEmptyVariableAsUnset() {
        XCTAssertEqual(
            ProbeSocketPath.path(in: ["BRIM_SOCKET": "", "SIMULATOR_HOST_HOME": "/Users/ada"]),
            "/Users/ada/Library/Containers/sh.brim.macos/Data/Brim/probe.sock")
        XCTAssertNil(ProbeSocketPath.path(in: ["SIMULATOR_HOST_HOME": ""]))
    }

    func test_path_isNoneWhenLongerThanASocketAllows() {
        let fits = "/tmp/" + String(repeating: "a", count: 98)
        let tooLong = fits + "a"

        XCTAssertEqual(ProbeSocketPath.path(in: ["BRIM_SOCKET": fits]), fits)
        XCTAssertNil(ProbeSocketPath.path(in: ["BRIM_SOCKET": tooLong]))
        XCTAssertNil(ProbeSocketPath.path(in: ["SIMULATOR_HOST_HOME": "/Users/" + String(repeating: "a", count: 50)]))
    }

    func test_path_countsBytesRatherThanCharacters() {
        let path = "/tmp/" + String(repeating: "é", count: 50)

        XCTAssertNil(ProbeSocketPath.path(in: ["BRIM_SOCKET": path]))
    }
}
