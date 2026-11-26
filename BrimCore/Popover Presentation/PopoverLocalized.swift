import Foundation

/// `value` from the popover's string catalog, with its arguments formatted for `locale`.
func popoverLocalized(_ value: String.LocalizationValue, locale: Locale) -> String {
    localized(value, table: "Popover", locale: locale)
}
