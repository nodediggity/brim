import Foundation

/// `value` from the inspector's string catalog, with its arguments formatted for `locale`.
func inspectorLocalized(_ value: String.LocalizationValue, locale: Locale) -> String {
    localized(value, table: "Inspector", locale: locale)
}
