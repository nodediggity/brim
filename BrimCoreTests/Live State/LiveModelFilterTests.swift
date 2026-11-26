import BrimCore
import Foundation
import XCTest

@MainActor
final class LiveModelFilterTests: XCTestCase {
    func test_filter_keepsTheChosenFilterAndTellsTheObserverOfEachChange() {
        let sut = makeSUT()
        var changes = 0
        sut.onChange = { changes += 1 }

        sut.filter(.critical)
        XCTAssertEqual(sut.sessionFilter, .critical)
        XCTAssertEqual(changes, 1)

        sut.filter(.critical)
        XCTAssertEqual(changes, 1, "Expected no change for the filter already in use")

        sut.filter(nil)
        XCTAssertNil(sut.sessionFilter)
        XCTAssertEqual(changes, 2)
    }

    // MARK: - Helpers

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> LiveModel {
        let sut = LiveModel(menuBar: MenuBarGlyphViewSpy())
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }
}
