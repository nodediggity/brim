import XCTest

final class CheckTitleScriptTests: XCTestCase {
    func test_script_showsItsUsageForArgumentsItCantRun() throws {
        for arguments in [[], ["One title", "another"]] {
            let result = try runRepositoryScript("scripts/check-title.sh", arguments)

            XCTAssertEqual(result.status, 64, "\(arguments)")
            XCTAssertTrue(result.errors.hasPrefix("Checks a pull request's title"), "\(arguments): \(result.errors)")
        }
    }

    func test_script_passesAPlainSentence() throws {
        for title in ["Fix the nightly and limit its slow jobs", "Support macOS 26 hosts", "`docs-site.sh` builds both catalogues"] {
            let result = try runRepositoryScript("scripts/check-title.sh", [title])

            XCTAssertEqual(result.status, 0, "\(title): \(result.errors)")
        }
    }

    func test_script_failsACommitStylePrefix() throws {
        for title in ["ci: fix the nightly", "Feat(probe): hook 27.3", "fix!: drop the old store"] {
            let result = try runRepositoryScript("scripts/check-title.sh", [title])

            XCTAssertEqual(result.status, 1, title)
            XCTAssertTrue(result.errors.contains("reads like a commit message"), "\(title): \(result.errors)")
        }
    }

    func test_script_failsALowercaseStart() throws {
        let result = try runRepositoryScript("scripts/check-title.sh", ["fix the nightly"])

        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.errors.contains("starts with a lowercase letter"), result.errors)
    }

    func test_script_failsAFullStop() throws {
        let result = try runRepositoryScript("scripts/check-title.sh", ["Fix the nightly."])

        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.errors.contains("ends with a full stop"), result.errors)
    }

    func test_script_failsATitleOver72Characters() throws {
        let long = "Fix " + String(repeating: "a", count: 69)
        let result = try runRepositoryScript("scripts/check-title.sh", [long])

        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.errors.contains("is 73 characters"), result.errors)
        XCTAssertEqual(try runRepositoryScript("scripts/check-title.sh", [String(long.dropLast())]).status, 0)
    }

    func test_script_listsEveryProblem_andWhereTheGuideIs() throws {
        let result = try runRepositoryScript("scripts/check-title.sh", ["ci: fix the nightly."])

        XCTAssertEqual(result.status, 1)
        XCTAssertTrue(result.errors.contains("reads like a commit message"), result.errors)
        XCTAssertTrue(result.errors.contains("ends with a full stop"), result.errors)
        XCTAssertTrue(result.errors.contains("CONTRIBUTING.md#pull-requests-and-issues"), result.errors)
    }
}
