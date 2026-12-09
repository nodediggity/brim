import BrimCore

/// Answers loads with stubbed settings, and records every save.
@MainActor
final class SettingsStoreSpy: SettingsStore {
    var stubbedSettings = Settings()
    private(set) var savedSettings: [Settings] = []

    func load() -> Settings {
        stubbedSettings
    }

    func save(_ settings: Settings) {
        savedSettings.append(settings)
    }
}
