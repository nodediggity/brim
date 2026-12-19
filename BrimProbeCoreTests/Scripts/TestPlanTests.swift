import XCTest

final class TestPlanTests: XCTestCase {
    func test_viewSnapshots_runInTheirOwnPlanAndNotTheMainOne() throws {
        let classes = try viewSnapshotClasses()

        XCTAssertFalse(classes.isEmpty)
        XCTAssertEqual(try plan("Snapshots").selected("BrimAppTests"), classes)
        XCTAssertEqual(try plan("Snapshots").targets, ["BrimAppTests"])
        XCTAssertEqual(try plan("CI_macOS").skipped("BrimAppTests"), classes.union(["DocImageTests"]))
    }

    func test_theGoldenTest_runsInItsOwnPlanAndNotTheMainOne() throws {
        XCTAssertEqual(try plan("Golden").selected("BrimProbeCoreTests"), ["ProbeGoldenRunTests"])
        XCTAssertEqual(try plan("Golden").targets, ["BrimProbeCoreTests"])
        XCTAssertEqual(try plan("CI_macOS").skipped("BrimProbeCoreTests"), ["ProbeGoldenRunTests"])
    }

    func test_theDocImages_runInTheirOwnPlanAndNotTheMainOne() throws {
        XCTAssertEqual(try plan("DocImages").selected("BrimAppTests"), ["DocImageTests"])
        XCTAssertEqual(try plan("DocImages").targets, ["BrimAppTests"])
        XCTAssertTrue(try plan("CI_macOS").skipped("BrimAppTests").contains("DocImageTests"))
    }

    func test_theMainPlan_runsEveryTestTarget() throws {
        XCTAssertEqual(try plan("CI_macOS").targets, ["BrimAppTests", "BrimCoreTests", "BrimProbeCoreTests"])
        XCTAssertEqual(try plan("CI_macOS").skipped("BrimCoreTests"), [])
    }

    // MARK: - Helpers

    private struct Plan: Decodable {
        struct Target: Decodable {
            struct Reference: Decodable { let name: String }
            let target: Reference
            let selectedTests: [String]?
            let skippedTests: [String]?
        }
        let testTargets: [Target]

        var targets: [String] { testTargets.map(\.target.name).sorted() }
        func selected(_ name: String) -> Set<String> { Set(testTargets.first { $0.target.name == name }?.selectedTests ?? []) }
        func skipped(_ name: String) -> Set<String> { Set(testTargets.first { $0.target.name == name }?.skippedTests ?? []) }
    }

    private func plan(_ name: String) throws -> Plan {
        try JSONDecoder().decode(Plan.self, from: Data(contentsOf: RepositoryFiles.url("TestPlans/\(name).xctestplan")))
    }

    /// The classes of the app's tests that skip unless the main display is 2×.
    private func viewSnapshotClasses() throws -> Set<String> {
        let folder = RepositoryFiles.url("BrimAppTests")
        let files =
            FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" } ?? []
        var classes = Set<String>()
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            guard source.contains("try skipUnlessTheMainDisplayIs2x()") else { continue }
            for match in source.matches(of: /final class (\w+): XCTestCase/) { classes.insert(String(match.1)) }
        }
        return classes
    }
}
