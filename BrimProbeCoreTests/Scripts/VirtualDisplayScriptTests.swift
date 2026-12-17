import XCTest

final class VirtualDisplayScriptTests: XCTestCase {
    func test_script_showsItsUsageForArgumentsItCantRun() throws {
        let result = try runRepositoryScript("scripts/virtual-display.sh", ["1440"])

        XCTAssertEqual(result.status, 64)
        XCTAssertTrue(result.errors.hasPrefix("Makes a 1440 × 900 point virtual display at 2× the main display"), result.errors)
    }
}
