import XCTest
import BrimCore

final class AppGroupTests: XCTestCase {
    func test_id_isTheProcessText() {
        XCTAssertEqual(AppGroup(processID: process, sessions: []).id, "SIM-A/100")
        XCTAssertEqual(AppGroup(processID: ProcessID(pid: 100), sessions: []).id, "host/100")
    }

    func test_bundleID_isTheFirstNonEmptyOneInSessionOrder() {
        let sut = AppGroup(processID: process, sessions: [
            makeSession("100-3", lastActivity: 30),
            makeSession("100-2", lastActivity: 20, bundleID: ""),
            makeSession("100-1", lastActivity: 10, bundleID: "com.example.App"),
        ])

        XCTAssertEqual(sut.bundleID, "com.example.App")
        XCTAssertNil(AppGroup(processID: process, sessions: [makeSession("100-1", lastActivity: 10, bundleID: "")]).bundleID)
    }

    func test_appName_isTheMostRecentlyActiveSessions() {
        let sut = AppGroup(processID: process, sessions: [
            makeSession("100-2", lastActivity: 30, process: "Recipe Remix"),
            makeSession("100-1", lastActivity: 20, process: "Older Name"),
        ])

        XCTAssertEqual(sut.appName, "Recipe Remix")
    }

    func test_appName_fallsBackToAnOlderSessionsProcessNameThenTheGroupsBundleIDThenThePID() {
        let newestWithoutNames = makeSession("100-2", lastActivity: 30, bundleID: "", process: "")

        let withOlderProcess = AppGroup(processID: process, sessions: [
            newestWithoutNames,
            makeSession("100-1", lastActivity: 20, bundleID: "com.example.RecipeRemix", process: "Recipe Remix"),
        ])
        let withOlderBundleID = AppGroup(processID: process, sessions: [
            newestWithoutNames,
            makeSession("100-1", lastActivity: 20, bundleID: "com.example.RecipeRemix"),
        ])
        let withoutNames = AppGroup(processID: process, sessions: [newestWithoutNames])

        XCTAssertEqual(withOlderProcess.appName, "Recipe Remix")
        XCTAssertEqual(withOlderBundleID.appName, "RecipeRemix")
        XCTAssertEqual(withoutNames.appName, "pid 100")
    }

    func test_appInitials_areThoseOfTheGroupsAppName() {
        let sut = AppGroup(processID: process, sessions: [
            makeSession("100-2", lastActivity: 30, process: ""),
            makeSession("100-1", lastActivity: 20, process: "recipe-remix"),
        ])

        XCTAssertEqual(sut.appInitials, "RR")
    }

    func test_lastActivity_isTheMostRecentlyActiveSessions() {
        let sut = AppGroup(processID: process, sessions: [
            makeSession("100-2", lastActivity: 30),
            makeSession("100-1", lastActivity: 20),
        ])

        XCTAssertEqual(sut.lastActivity, 30)
    }

    // MARK: - Helpers

    private let process = ProcessID(udid: "SIM-A", pid: 100)

    private func makeSession(_ session: SessionID, lastActivity: Double, bundleID: String? = nil, process: String? = nil) -> Session {
        Session(
            key: Session.Key(processID: self.process, session: session),
            bundleID: bundleID,
            process: process,
            isImplicit: false,
            startedAt: 0,
            lastActivity: lastActivity)
    }
}
