import XCTest
import BrimCore

final class SessionTests: XCTestCase {
    func test_setupTokens_addsTheThreePartsCountingAnUnknownOneAsZero() {
        XCTAssertEqual(makeSession(instructions: 412, toolDefinitions: 300, outputFormat: 50).setupTokens, 762)
        XCTAssertEqual(makeSession(instructions: 412).setupTokens, 412)
        XCTAssertEqual(makeSession(toolDefinitions: 300).setupTokens, 300)
        XCTAssertEqual(makeSession(outputFormat: 50).setupTokens, 50)
        XCTAssertEqual(makeSession().setupTokens, 0)
    }

    // MARK: - Helpers

    private func makeSession(instructions: Int? = nil, toolDefinitions: Int? = nil, outputFormat: Int? = nil) -> Session {
        Session(
            key: .init(pid: 100, session: "100-1"),
            instructionsTokens: instructions,
            toolDefinitionsTokens: toolDefinitions,
            outputFormatTokens: outputFormat,
            isImplicit: false,
            startedAt: 10,
            lastActivity: 10)
    }
}
