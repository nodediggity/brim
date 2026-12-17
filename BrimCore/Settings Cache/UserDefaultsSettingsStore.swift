import Foundation

/// Keeps the settings as JSON in the user's defaults.
@MainActor
public final class UserDefaultsSettingsStore: SettingsStore {
    private let defaults: UserDefaults
    private static let key = "settings"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> Settings {
        guard let data = defaults.data(forKey: Self.key),
            let stored = try? JSONDecoder().decode(StoredSettings.self, from: data)
        else { return Settings() }
        return stored.settings
    }

    public func save(_ settings: Settings) {
        guard let data = try? JSONEncoder().encode(StoredSettings(settings)) else { return }
        defaults.set(data, forKey: Self.key)
    }

    /// The settings as saved, kept apart from the model so the saved format changes only on purpose.
    /// Every key is optional, so a key added later loads as its default from an older save.
    private struct StoredSettings: Codable {
        var warningPercent: Int?
        var criticalPercent: Int?
        var notificationsEnabled: Bool?
        var logSourceEnabled: Bool?
        var probeSourceEnabled: Bool?
        var logPredicateOverride: String?
        var retentionDays: Int?
        var captureText: Bool?

        init(_ settings: Settings) {
            warningPercent = settings.warningPercent
            criticalPercent = settings.criticalPercent
            notificationsEnabled = settings.notificationsEnabled
            logSourceEnabled = settings.logSourceEnabled
            probeSourceEnabled = settings.probeSourceEnabled
            logPredicateOverride = settings.predicateOverride
            retentionDays = settings.retentionDays
            captureText = settings.captureText
        }

        var settings: Settings {
            let defaults = Settings()
            return Settings(
                warningPercent: warningPercent ?? defaults.warningPercent,
                criticalPercent: criticalPercent ?? defaults.criticalPercent,
                notificationsEnabled: notificationsEnabled ?? defaults.notificationsEnabled,
                logSourceEnabled: logSourceEnabled ?? defaults.logSourceEnabled,
                probeSourceEnabled: probeSourceEnabled ?? defaults.probeSourceEnabled,
                predicateOverride: logPredicateOverride,
                retentionDays: retentionDays ?? defaults.retentionDays,
                captureText: captureText ?? defaults.captureText
            )
        }
    }
}
