/// Displays the Settings window; the presenter calls it only when what it shows changes.
@MainActor
public protocol SettingsView: AnyObject {
    func display(_ viewModel: SettingsViewModel)
}
