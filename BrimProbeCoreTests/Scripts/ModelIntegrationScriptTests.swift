import XCTest

final class ModelIntegrationScriptTests: XCTestCase {
    func test_script_showsItsUsageForArgumentsItCantRun() throws {
        for arguments in [["--quick"], ["UDID", "extra"]] {
            let result = try runRepositoryScript("scripts/model-integration.sh", arguments)

            XCTAssertEqual(result.status, 64, "\(arguments)")
            XCTAssertTrue(result.errors.hasPrefix("Runs the golden runs with the model when this Mac can run it"), "\(arguments): \(result.errors)")
        }
    }
}
