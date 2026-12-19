import BrimCore
import Foundation

/// The settings window's view model, worded in US English.
func makeSettingsViewModel(
    _ settings: Settings = Settings(), notificationAuthorization: NotificationAuthorization? = nil, isChecking: Bool = false,
    predicateProblem: LogPredicateEditor.Problem? = nil, restored: (events: Int, unreadable: Int) = (1_204, 0)
) -> SettingsViewModel {
    SettingsPresenter.map(
        settings: settings, notificationAuthorization: notificationAuthorization, isChecking: isChecking, predicateProblem: predicateProblem,
        restored: restored,
        storeDirectory: URL(fileURLWithPath: "/Users/me/Library/Containers/bar.brim.BrimApp/Data/Library/Application Support/Brim/events"),
        home: URL(fileURLWithPath: "/Users/me"), locale: Locale(identifier: "en_US"))
}
