import Foundation
import XCTest

@testable import BrimApp

@MainActor
final class EarlierInstallTests: XCTestCase {
    func test_bringOver_copiesTheStore() throws {
        try write("sessions", to: "Data/Library/Application Support/Brim/events/events.sqlite")
        try write("journal", to: "Data/Library/Application Support/Brim/events/events.sqlite-wal")

        XCTAssertEqual(try bringOver(), .broughtOver)

        XCTAssertEqual(try read(storeDirectory.appending(path: "events.sqlite")), "sessions")
        XCTAssertEqual(try read(storeDirectory.appending(path: "events.sqlite-wal")), "journal")
    }

    func test_bringOver_copiesBrimsSettingsAndWindowFramesOnly() throws {
        try writePreferences([
            "settings": Data("levels".utf8), "sessionNames": Data("names".utf8), "inspectorView": "timing",
            "NSWindow Frame Inspector": "0 0 900 600", "unrelated": "value",
        ])

        XCTAssertEqual(try bringOver(), .broughtOver)

        XCTAssertEqual(defaults.data(forKey: "settings"), Data("levels".utf8))
        XCTAssertEqual(defaults.data(forKey: "sessionNames"), Data("names".utf8))
        XCTAssertEqual(defaults.string(forKey: "inspectorView"), "timing")
        XCTAssertEqual(defaults.string(forKey: "NSWindow Frame Inspector"), "0 0 900 600")
        XCTAssertNil(defaults.object(forKey: "unrelated"))
    }

    func test_bringOver_leavesTheEarlierContainerAsItWas() throws {
        try write("sessions", to: "Data/Library/Application Support/Brim/events/events.sqlite")
        try writePreferences(["inspectorView": "timing"])

        _ = try bringOver()

        XCTAssertEqual(
            try read(earlierContainer.appending(path: "Data/Library/Application Support/Brim/events/events.sqlite")), "sessions")
        XCTAssertTrue(FileManager.default.fileExists(atPath: preferencesURL.path))
    }

    func test_bringOver_keepsAStoreAlreadyThere() throws {
        try write("earlier", to: "Data/Library/Application Support/Brim/events/events.sqlite")
        try FileManager.default.createDirectory(at: storeDirectory, withIntermediateDirectories: true)
        try Data("current".utf8).write(to: storeDirectory.appending(path: "events.sqlite"))

        _ = try bringOver()

        XCTAssertEqual(try read(storeDirectory.appending(path: "events.sqlite")), "current")
    }

    func test_bringOver_keepsSettingsAlreadySet() throws {
        try writePreferences(["inspectorView": "timing"])
        defaults.set("tokens", forKey: "inspectorView")

        _ = try bringOver()

        XCTAssertEqual(defaults.string(forKey: "inspectorView"), "tokens")
    }

    func test_bringOver_runsOnce() throws {
        XCTAssertEqual(try bringOver(), .nothingToBring)
        try writePreferences(["inspectorView": "timing"])

        XCTAssertEqual(try bringOver(), .alreadyDone)

        XCTAssertNil(defaults.object(forKey: "inspectorView"))
    }

    func test_bringOver_withNoEarlierInstall_bringsNothing() throws {
        XCTAssertEqual(try bringOver(), .nothingToBring)

        XCTAssertFalse(FileManager.default.fileExists(atPath: storeDirectory.path))
    }

    // MARK: - Helpers

    private nonisolated static let suiteName = "EarlierInstallTests"
    private var defaults: UserDefaults { UserDefaults(suiteName: Self.suiteName)! }
    private let root = URL.temporaryDirectory.appending(path: "EarlierInstallTests", directoryHint: .isDirectory)
    private var earlierContainer: URL { root.appending(path: "sh.brim.app", directoryHint: .isDirectory) }
    private var storeDirectory: URL { root.appending(path: "current/Brim/events", directoryHint: .isDirectory) }
    private var preferencesURL: URL { earlierContainer.appending(path: "Data/Library/Preferences/sh.brim.app.plist") }

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: Self.suiteName)
        try? FileManager.default.removeItem(at: root)
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: Self.suiteName)
        try? FileManager.default.removeItem(at: root)
        super.tearDown()
    }

    private func bringOver() throws -> EarlierInstall.Outcome {
        try EarlierInstall.bringOver(from: earlierContainer, storeDirectory: storeDirectory, defaults: defaults)
    }

    private func write(_ text: String, to path: String) throws {
        let url = earlierContainer.appending(path: path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    private func writePreferences(_ values: [String: Any]) throws {
        try FileManager.default.createDirectory(at: preferencesURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try PropertyListSerialization.data(fromPropertyList: values, format: .binary, options: 0)
        try data.write(to: preferencesURL)
    }

    private func read(_ url: URL) throws -> String {
        String(decoding: try Data(contentsOf: url), as: UTF8.self)
    }
}
