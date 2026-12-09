/// Where the user's settings are kept between launches.
@MainActor
public protocol SettingsStore: AnyObject {
    /// The settings last saved; the defaults when nothing was saved or what was saved can't be read.
    func load() -> Settings

    func save(_ settings: Settings)
}
