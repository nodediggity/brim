import XCTest
import BrimCore

final class SessionNamesTests: XCTestCase {
    func test_setName_keepsTheNameTrimmedOfWhitespaceAndNewlinesWithWhenItWasSaved() {
        var sut = SessionNames()

        sut.setName("  Trip planner chat \n", for: key, at: 100)

        XCTAssertEqual(sut.name(for: key), "Trip planner chat")
        XCTAssertEqual(sut.entries, [key: SessionNames.Entry(name: "Trip planner chat", savedAt: 100)])
        XCTAssertNil(sut.name(for: otherKey))
    }

    func test_setName_cutsANameToSixtyCharactersAndTrimsTheCut() {
        var sut = SessionNames()

        sut.setName(String(repeating: "x", count: 80), for: key, at: 100)
        XCTAssertEqual(sut.name(for: key), String(repeating: "x", count: 60))

        sut.setName(String(repeating: "x", count: 59) + " yy", for: key, at: 100)
        XCTAssertEqual(sut.name(for: key), String(repeating: "x", count: 59))
    }

    func test_setName_replacesTheNameAndWhenItWasSaved() {
        var sut = SessionNames()
        sut.setName("Old", for: key, at: 100)

        sut.setName("New", for: key, at: 200)

        XCTAssertEqual(sut.entries, [key: SessionNames.Entry(name: "New", savedAt: 200)])
    }

    func test_setName_removesTheNameWhenBlank() {
        var sut = SessionNames()
        sut.setName("Trip planner chat", for: key, at: 100)
        sut.setName("Other", for: otherKey, at: 100)

        sut.setName(" \n ", for: key, at: 200)

        XCTAssertNil(sut.name(for: key))
        XCTAssertEqual(sut.entries.keys.sorted(), [otherKey])
    }

    func test_prune_dropsTheNamesSavedBeforeTheCutoffAndKeepsOneSavedAtIt() {
        let third = Session.Key(udid: "SIM-A", pid: 100, session: "100-3")
        var sut = SessionNames()
        sut.setName("Before", for: key, at: 50)
        sut.setName("At", for: otherKey, at: 60)
        sut.setName("After", for: third, at: 70)

        sut.prune(before: 60)

        XCTAssertEqual(sut.entries.keys.sorted(), [otherKey, third])
    }

    func test_name_fallsBackToTheFirstNamedMergedKeyByText() {
        let mergedA = Session.Key(udid: "SIM-A", pid: 100, session: "LOG-A")
        let mergedB = Session.Key(udid: "SIM-A", pid: 100, session: "LOG-B")
        var sut = SessionNames()
        sut.setName("From B", for: mergedB, at: 100)
        sut.setName("From A", for: mergedA, at: 100)

        XCTAssertEqual(sut.name(for: key, mergedKeys: [mergedB, mergedA]), "From A")
        XCTAssertEqual(sut.name(for: key, mergedKeys: [otherKey, mergedB]), "From B")
    }

    func test_name_prefersTheSessionsOwnNameToAMergedKeys() {
        let merged = Session.Key(udid: "SIM-A", pid: 100, session: "LOG-A")
        var sut = SessionNames()
        sut.setName("Merged", for: merged, at: 100)
        sut.setName("Own", for: key, at: 100)

        XCTAssertEqual(sut.name(for: key, mergedKeys: [merged]), "Own")
    }

    func test_name_isNoneWhenNoKeyIsNamed() {
        var sut = SessionNames()
        sut.setName("Other", for: otherKey, at: 100)

        XCTAssertNil(sut.name(for: key, mergedKeys: [Session.Key(udid: "SIM-A", pid: 100, session: "LOG-A")]))
    }

    // MARK: - Helpers

    private let key = Session.Key(udid: "SIM-A", pid: 100, session: "100-1")
    private let otherKey = Session.Key(udid: "SIM-A", pid: 100, session: "100-2")
}
