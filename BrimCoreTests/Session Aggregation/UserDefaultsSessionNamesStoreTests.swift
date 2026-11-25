import BrimCore
import Foundation
import XCTest

@MainActor
final class UserDefaultsSessionNamesStoreTests: XCTestCase {
    func test_load_withNothingSavedGivesNoNames() {
        let sut = makeSUT()

        XCTAssertEqual(sut.load(), SessionNames())
    }

    func test_load_givesTheNamesLastSaved() {
        let sut = makeSUT()
        var first = SessionNames()
        first.setName("First", for: Session.Key(pid: 1, session: "s1"), at: 1)
        var last = SessionNames()
        last.setName("Checkout", for: Session.Key(udid: "SIM-A", pid: 100, session: "s1"), at: 1_800_000_000_000)
        last.setName("Mac", for: Session.Key(pid: 200, session: "s2"), at: 1_800_000_000_001.5)

        sut.save(first)
        sut.save(last)

        XCTAssertEqual(sut.load(), last)
    }

    func test_load_isSharedByStoresOnTheSameDefaults() {
        var names = SessionNames()
        names.setName("Checkout", for: Session.Key(pid: 1, session: "s1"), at: 1)

        makeSUT().save(names)

        XCTAssertEqual(makeSUT().load(), names)
    }

    func test_load_withUnreadableDataGivesNoNames() {
        let sut = makeSUT()
        defaults.set(Data("not json".utf8), forKey: "sessionNames")

        XCTAssertEqual(sut.load(), SessionNames())
    }

    // MARK: - Helpers

    private nonisolated static let suiteName = "UserDefaultsSessionNamesStoreTests"
    private var defaults: UserDefaults { UserDefaults(suiteName: Self.suiteName)! }

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: Self.suiteName)
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: Self.suiteName)
        super.tearDown()
    }

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> UserDefaultsSessionNamesStore {
        let sut = UserDefaultsSessionNamesStore(defaults: defaults)
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }
}
