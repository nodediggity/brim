import BrimCore
import XCTest

@MainActor
final class SettingsModelTests: XCTestCase {
    func test_init_startsWithTheSavedSettings() {
        let store = SettingsStoreSpy()
        store.stubbedSettings = Settings(retentionDays: 30)

        let (sut, _) = makeSUT(store: store)

        XCTAssertEqual(sut.settings, Settings(retentionDays: 30))
        XCTAssertEqual(store.savedSettings, [])
    }

    func test_update_savesTheChangeAndTellsOfIt() {
        let store = SettingsStoreSpy()
        let (sut, changes) = makeSUT(store: store)

        sut.update { $0.setWarning(50) }

        XCTAssertEqual(sut.settings.warningPercent, 50)
        XCTAssertEqual(store.savedSettings.map(\.warningPercent), [50])
        XCTAssertEqual(changes.count, 1)
    }

    func test_update_thatChangesNothingNeitherSavesNorTells() {
        let store = SettingsStoreSpy()
        let (sut, changes) = makeSUT(store: store)

        sut.update { $0.setWarning(60) }
        sut.update { $0.restoreDefaultThresholds() }

        XCTAssertEqual(store.savedSettings, [])
        XCTAssertEqual(changes.count, 0)
    }

    // MARK: - Helpers

    @MainActor
    private final class Changes {
        var count = 0
    }

    private func makeSUT(store: SettingsStoreSpy = SettingsStoreSpy(), file: StaticString = #filePath, line: UInt = #line) -> (SettingsModel, Changes)
    {
        let changes = Changes()
        let sut = SettingsModel(store: store) { changes.count += 1 }
        trackForMemoryLeaks(sut, file: file, line: line)
        return (sut, changes)
    }
}
