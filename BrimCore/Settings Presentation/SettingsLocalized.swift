import Foundation

/// `value` from the Settings catalog.
func settingsLocalized(_ value: String.LocalizationValue, locale: Locale) -> String {
    localized(value, table: "Settings", locale: locale)
}
