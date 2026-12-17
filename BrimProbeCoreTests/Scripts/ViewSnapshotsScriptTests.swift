import XCTest

final class ViewSnapshotsScriptTests: XCTestCase {
    func test_script_showsItsUsageForArgumentsItCantRun() throws {
        let result = try runRepositoryScript("scripts/view-snapshots.sh", ["--help"])

        XCTAssertEqual(result.status, 64)
        XCTAssertTrue(result.errors.hasPrefix("Runs the view snapshots when the main display is 2×"), result.errors)
    }
}
