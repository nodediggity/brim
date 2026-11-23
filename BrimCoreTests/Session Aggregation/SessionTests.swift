import XCTest
import BrimCore

final class SessionTests: XCTestCase {
    func test_appName_isTheProcessNameElseTheBundleIDsLastPartElseThePID() {
        XCTAssertEqual(makeSession(bundleID: "com.example.RecipeRemix", process: "Recipe Remix").appName, "Recipe Remix")
        XCTAssertEqual(makeSession(bundleID: "com.example.RecipeRemix", process: "").appName, "RecipeRemix")
        XCTAssertEqual(makeSession(bundleID: "com.example.RecipeRemix").appName, "RecipeRemix")
        XCTAssertEqual(makeSession(bundleID: "RecipeRemix").appName, "RecipeRemix")
        XCTAssertEqual(makeSession(bundleID: "").appName, "pid 100")
        XCTAssertEqual(makeSession().appName, "pid 100")
    }

    func test_appInitials_areTheFirstTwoCapitalsElseTheFirstTwoWordStartsElseTheFirstTwoCharacters() {
        XCTAssertEqual(makeSession(process: "SignalSample").appInitials, "SS")
        XCTAssertEqual(makeSession(process: "Recipe Remix").appInitials, "RR")
        XCTAssertEqual(makeSession(process: "recipe-remix").appInitials, "RR")
        XCTAssertEqual(makeSession(process: "recipe remix 2").appInitials, "RR")
        XCTAssertEqual(makeSession(process: "notes").appInitials, "NO")
        XCTAssertEqual(makeSession(process: "n").appInitials, "N")
        XCTAssertEqual(makeSession().appInitials, "P1")
    }

    // MARK: - Helpers

    private func makeSession(bundleID: String? = nil, process: String? = nil) -> Session {
        Session(
            key: .init(pid: 100, session: "100-1"),
            bundleID: bundleID,
            process: process,
            isImplicit: false,
            startedAt: 10,
            lastActivity: 10)
    }
}
