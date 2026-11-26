import Foundation

func menuBarLocalized(_ value: String.LocalizationValue, locale: Locale) -> String {
    localized(value, table: "MenuBar", locale: locale)
}
