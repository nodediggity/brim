import Foundation
import XCTest
import BrimCore

final class AtomicFileWriterTests: XCTestCase {
    func test_write_writesTheDataReplacingAnExistingFile() throws {
        let url = try makeTemporaryDirectory().appendingPathComponent("Run.ndjson")
        try Data("old".utf8).write(to: url)

        try AtomicFileWriter().write(Data("new".utf8), to: url)

        XCTAssertEqual(try Data(contentsOf: url), Data("new".utf8))
    }

    func test_write_failsInAMissingFolder() throws {
        let url = try makeTemporaryDirectory().appendingPathComponent("missing/Run.ndjson")

        XCTAssertThrowsError(try AtomicFileWriter().write(Data("new".utf8), to: url))
    }
}
