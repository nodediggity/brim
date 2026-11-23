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

    // MARK: - Helpers

    private let key = Session.Key(udid: "SIM-A", pid: 100, session: "100-1")
    private let otherKey = Session.Key(udid: "SIM-A", pid: 100, session: "100-2")
}
