import Foundation

/// `value` from Export's string catalog, with its arguments formatted for `locale`.
func exportLocalized(_ value: String.LocalizationValue, locale: Locale) -> String {
    localized(value, table: "Export", locale: locale)
}
