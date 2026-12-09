import BrimCore
import Foundation
import XCTest

@MainActor
final class UserDefaultsInspectorViewStoreTests: XCTestCase {
    func test_load_withNothingSavedGivesTokens() {
        XCTAssertEqual(makeSUT().load(), .tokens)
    }

    func test_load_givesTheViewLastSaved() {
        let sut = makeSUT()

        sut.save(.timing)

        XCTAssertEqual(makeSUT().load(), .timing)
    }

    func test_load_ofAViewItDoesNotKnowGivesTokens() {
        defaults.set("bars", forKey: "inspectorView")

        XCTAssertEqual(makeSUT().load(), .tokens)
    }

    // MARK: - Helpers

    private nonisolated static let suiteName = "UserDefaultsInspectorViewStoreTests"
    private var defaults: UserDefaults { UserDefaults(suiteName: Self.suiteName)! }

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: Self.suiteName)
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: Self.suiteName)
        super.tearDown()
    }

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> UserDefaultsInspectorViewStore {
        let sut = UserDefaultsInspectorViewStore(defaults: defaults)
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }
}
