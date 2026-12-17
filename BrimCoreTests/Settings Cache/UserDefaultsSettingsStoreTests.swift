import BrimCore
import Foundation
import XCTest

@MainActor
final class UserDefaultsSettingsStoreTests: XCTestCase {
    func test_load_withNothingSavedGivesTheDefaults() {
        XCTAssertEqual(makeSUT().load(), Settings())
    }

    func test_load_givesTheSettingsLastSaved() {
        let sut = makeSUT()
        let last = Settings(
            warningPercent: 50, criticalPercent: 70, notificationsEnabled: false, logSourceEnabled: false, probeSourceEnabled: false,
            predicateOverride: "subsystem == \"x\"", retentionDays: 30, captureText: true)

        sut.save(Settings(retentionDays: 2))
        sut.save(last)

        XCTAssertEqual(sut.load(), last)
    }

    func test_load_isSharedByStoresOnTheSameDefaults() {
        let settings = Settings(retentionDays: 14)

        makeSUT().save(settings)

        XCTAssertEqual(makeSUT().load(), settings)
    }

    func test_load_givesMissingKeysTheirDefaults() {
        defaults.set(Data(#"{"notificationsEnabled": false, "retentionDays": 30}"#.utf8), forKey: "settings")
        XCTAssertEqual(makeSUT().load(), Settings(notificationsEnabled: false, retentionDays: 30))

        defaults.set(Data(#"{"retentionDays": 30}"#.utf8), forKey: "settings")
        XCTAssertEqual(makeSUT().load(), Settings(retentionDays: 30))
    }

    func test_load_validatesWhatItReads() {
        defaults.set(
            Data(#"{"warningPercent": 90, "criticalPercent": 80, "retentionDays": 500, "logPredicateOverride": "  "}"#.utf8), forKey: "settings")

        XCTAssertEqual(makeSUT().load(), Settings(retentionDays: 90))
    }

    func test_load_withUnreadableDataGivesTheDefaults() {
        defaults.set(Data("not json".utf8), forKey: "settings")

        XCTAssertEqual(makeSUT().load(), Settings())
    }

    func test_save_writesTheSavedForm() throws {
        makeSUT().save(
            Settings(
                warningPercent: 50, criticalPercent: 70, notificationsEnabled: false, logSourceEnabled: false, probeSourceEnabled: false,
                predicateOverride: "subsystem == \"x\"", retentionDays: 30, captureText: true))

        let data = try XCTUnwrap(defaults.data(forKey: "settings"))
        let saved = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? NSDictionary)
        XCTAssertEqual(
            saved,
            [
                "warningPercent": 50, "criticalPercent": 70, "notificationsEnabled": false, "logSourceEnabled": false, "probeSourceEnabled": false,
                "logPredicateOverride": "subsystem == \"x\"", "retentionDays": 30, "captureText": true,
            ])
    }

    // MARK: - Helpers

    private nonisolated static let suiteName = "UserDefaultsSettingsStoreTests"
    private var defaults: UserDefaults { UserDefaults(suiteName: Self.suiteName)! }

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: Self.suiteName)
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: Self.suiteName)
        super.tearDown()
    }

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> UserDefaultsSettingsStore {
        let sut = UserDefaultsSettingsStore(defaults: defaults)
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }
}
