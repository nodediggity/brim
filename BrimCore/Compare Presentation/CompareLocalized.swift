import Foundation

/// `value` from Compare's string catalog, with its arguments formatted for `locale`.
func compareLocalized(_ value: String.LocalizationValue, locale: Locale) -> String {
    localized(value, table: "Compare", locale: locale)
}
