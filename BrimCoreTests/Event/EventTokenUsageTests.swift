import BrimCore
import XCTest

final class EventTokenUsageTests: XCTestCase {
    func test_effectiveTotal_isTotalWhenPresent() {
        let usage = makeUsage(input: 800, output: 100, total: 952)

        XCTAssertEqual(usage.effectiveTotal, 952)
    }

    func test_effectiveTotal_isInputPlusOutputWithoutTotal() {
        let usage = makeUsage(input: 812, output: 140)

        XCTAssertEqual(usage.effectiveTotal, 952)
    }

    func test_effectiveTotal_isNilWithoutTotalAndAPartMissing() {
        XCTAssertNil(makeUsage(input: 812).effectiveTotal)
        XCTAssertNil(makeUsage(output: 140).effectiveTotal)
        XCTAssertNil(makeUsage().effectiveTotal)
    }

    func test_effectiveTotal_ignoresCachedTokens() {
        let usage = makeUsage(input: 812, cached: 512, output: 140)

        XCTAssertEqual(usage.effectiveTotal, 952)
    }

    func test_effectiveTotal_isNilWhenInputPlusOutputOverflows() {
        let usage = makeUsage(input: .max, output: 1)

        XCTAssertNil(usage.effectiveTotal)
    }

    // MARK: - Helpers

    private func makeUsage(input: Int? = nil, cached: Int? = nil, output: Int? = nil, total: Int? = nil) -> Event.TokenUsage {
        Event.TokenUsage(input: input, cached: cached, output: output, total: total, exactness: .exact)
    }
}
