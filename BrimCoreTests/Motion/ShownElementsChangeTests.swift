import BrimCore
import XCTest

final class ShownElementsChangeTests: XCTestCase {
    func test_change_withANewKey_hasItAppear() {
        let change = ShownElementsChange(from: ["a": nil], to: ["a": nil, "b": nil])

        XCTAssertEqual(change.appeared, ["b"])
        XCTAssertEqual(change.gone, [])
        XCTAssertEqual(change.eased, [:])
    }

    func test_change_withoutAKeyShownBefore_hasItGone() {
        let change = ShownElementsChange(from: ["a": 1, "b": nil], to: ["b": nil])

        XCTAssertEqual(change.gone, ["a"])
        XCTAssertEqual(change.appeared, [])
    }

    func test_change_ofAKeptKeysValue_easesItFromTheOldValue() {
        let change = ShownElementsChange(from: ["tokens": 400, "fill": 0.1], to: ["tokens": 650, "fill": 0.1])

        XCTAssertEqual(change.eased, ["tokens": .init(from: 400, to: 650)])
    }

    func test_change_toOrFromAnUnknownValue_easesNothing() {
        let change = ShownElementsChange(from: ["a": nil, "b": 3], to: ["a": 2, "b": nil])

        XCTAssertEqual(change.eased, [:])
        XCTAssertEqual(change.appeared, [])
    }

    func test_ease_rollsUpWhenTheValueGrewAndDownWhenItFell() {
        XCTAssertEqual(EasedValue(from: 400, to: 650).roll, .up)
        XCTAssertEqual(EasedValue(from: 650, to: 400).roll, .down)
    }

    func test_change_withNothingShownBefore_hasEverythingAppear() {
        let change = ShownElementsChange(from: [:], to: ["a": nil, "b": 1])

        XCTAssertEqual(change.appeared, ["a", "b"])
        XCTAssertEqual(change.eased, [:])
    }
}
