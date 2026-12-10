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

    func test_createFolder_makesTheFolder() throws {
        let url = try makeTemporaryDirectory().appendingPathComponent("Run")

        try AtomicFileWriter().createFolder(at: url)

        var isFolder: ObjCBool = false
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder))
        XCTAssertTrue(isFolder.boolValue)
    }

    func test_createFolder_keepsAnExistingFolderAndItsFiles() throws {
        let url = try makeTemporaryDirectory().appendingPathComponent("Run")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: false)
        try Data("kept".utf8).write(to: url.appendingPathComponent("notes.txt"))

        try AtomicFileWriter().createFolder(at: url)

        XCTAssertEqual(try Data(contentsOf: url.appendingPathComponent("notes.txt")), Data("kept".utf8))
    }

    func test_createFolder_failsWhereAFileHasTheName() throws {
        let url = try makeTemporaryDirectory().appendingPathComponent("Run")
        try Data("file".utf8).write(to: url)

        XCTAssertThrowsError(try AtomicFileWriter().createFolder(at: url))
    }

    func test_write_failsInAMissingFolder() throws {
        let url = try makeTemporaryDirectory().appendingPathComponent("missing/Run.ndjson")

        XCTAssertThrowsError(try AtomicFileWriter().write(Data("new".utf8), to: url))
    }
}
